// A real harvest, followed by an ordinary disk reload of a depleted bush.
/world
	hub = ""
	hub_password = ""
	maxx = 9
	maxy = 7
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/berry_regrowth_probe/New()
	map = src
	berryeffects = list()

/mob/living/human/berry_regrowth_probe/New()
	icon_update = FALSE

var/berry_regrowth_failures = 0
var/berry_regrowth_runtime = FALSE

/proc/berry_regrowth_check(ok, label)
	if (!ok)
		berry_regrowth_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	berry_regrowth_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	makeDatumRefLists()
	Master.start_timer_loop()
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/berry_regrowth_probe
		initialize_chemical_reactions()
		berry_regrowth_checks()
	catch(var/exception/e)
		berry_regrowth_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = berry_regrowth_failures, "runtime_error" = berry_regrowth_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/berry_disk_reload(obj/structure/wild/berrybush/B, label)
	var/turf/site = get_turf(B)
	var/savefile/state = new("[label].sav")
	state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/entry = map_storage.BuildVarDirectory(state, B, 1)
	state.Flush()
	state = null
	state = new("[label].sav")
	qdel(B)
	map_storage.clear_bookkeeping()
	return map_storage.Load_Entry(state, entry, starting_loc = site)

/proc/berry_regrowth_checks()
	var/turf/site = locate(4, 4, 1)
	var/mob/living/human/berry_regrowth_probe/H = new(locate(4, 3, 1))
	var/obj/structure/wild/berrybush/tinto/B = new(site)
	H.a_intent = I_GRAB
	B.attack_hand(H)
	berry_regrowth_check(B.berries == 0 && (locate(/obj/item/weapon/reagent_containers/food/snacks/grown/berries/tinto) in site), "a normal harvest consumes the ripe stock and gives a berry")
	// Advance only the fixture's pre-save countdown to its final seconds.
	if ("berry_regrow_due" in B.vars)
		B.vars["berry_regrow_due"] = world.time + 25
	var/obj/structure/wild/berrybush/restored = berry_disk_reload(B, "picked")
	berry_regrowth_check(restored && restored.berries == 0, "picked bush is still empty immediately after disk load")
	if (!restored)
		return
	restored.after_load()
	restored.after_load()
	berry_regrowth_check(restored.berries == 0, "the save does not give an early harvest")
	sleep(35)
	berry_regrowth_check(restored.berries == 1, "regrowth finishes once after the preserved countdown")
	sleep(12)
	berry_regrowth_check(restored.berries == 1, "repeated restore hooks do not add extra stock")

	var/obj/structure/wild/berrybush/azul/full_bush = new(locate(5, 4, 1))
	var/obj/structure/wild/berrybush/full_reload = berry_disk_reload(full_bush, "full")
	full_reload?.after_load()
	berry_regrowth_check(full_reload && full_reload.berries == 1, "a ripe bush remains harvestable immediately after load")
	var/obj/structure/wild/berrybush/empty_base = new(locate(6, 4, 1))
	var/obj/structure/wild/berrybush/empty_reload = berry_disk_reload(empty_base, "empty")
	empty_reload?.after_load()
	berry_regrowth_check(empty_reload && empty_reload.berries == 0, "an empty base bush does not gain a different initial stock")
