// Real wet-trough action and its on-disk persistence between worlds.
/world
	hub = ""
	hub_password = ""
	maxx = 9
	maxy = 7
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/retting_probe/New()
	return

/mob/living/human/retting_probe/New()
	species = new /datum/species/human
	body_build = new /datum/body_build
	icon_update = FALSE

var/retting_failures = 0
var/retting_runtime = FALSE

/proc/retting_check(ok, label)
	if (!ok)
		retting_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	retting_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	makeDatumRefLists()
	Master.start_timer_loop()
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		map = new /obj/map_metadata/retting_probe
		map.ordinal_age = 0
		build_research_tree()
		retting_checks()
	catch (var/exception/e)
		retting_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = retting_failures, "runtime_error" = retting_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/retting_output(turf/site)
	var/units = 0
	for (var/obj/item/stack/material/rettedfabric/R in site)
		units += R.amount
	return units

/proc/retting_checks()
	var/turf/site = locate(5, 4, 1)
	var/mob/living/human/retting_probe/U = new(locate(5, 3, 1))
	U.civilization = "retting_probe"
	var/list/entry = map.ensure_node_entry(U.civilization, "weaving")
	entry[RNODE_ENTRY_STATUS] = RNODE_DONE
	var/obj/structure/converter/retting_trough/T = new(site)
	T.delay = 5
	T.water_store = 60
	var/obj/item/stack/material/flax/F = new(U, 6, FALSE)
	U.l_hand = F
	T.attackby(F, U)
	retting_check(T.filled && T.water_store == 30 && F.amount == 4 && !retting_output(site), "one real use loads two flax and pays water once")
	if (!T.filled)
		return
	T.attackby(F, U)
	retting_check(T.water_store == 30 && F.amount == 4, "a second click while busy spends nothing")
	var/savefile/state = new("retting-trough.sav")
	state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(state, T, 1)
	state.Flush()
	state = null
	state = new("retting-trough.sav")
	qdel(T)
	map_storage.clear_bookkeeping()
	var/obj/structure/converter/retting_trough/restored = map_storage.Load_Entry(state, ref, starting_loc = site)
	retting_check(restored && restored.filled && restored.water_store == 30 && !retting_output(site), "save restores the paid batch without repaying or imaginary output")
	if (!restored)
		return
	// Finishing is deferred while a save is in progress.
	restored.after_load()
	restored.after_load() // A repeated restore hook must not queue two outputs.
	persistence_save_in_progress = TRUE
	sleep(12)
	retting_check(restored.filled && !retting_output(site), "neither the old object nor the restored job produces during a save")
	persistence_save_in_progress = FALSE
	sleep(15)
	retting_check(!restored.filled && restored.icon_state == restored.idlesprite && retting_output(site) == 1 && restored.water_store == 30, "the restored batch finishes once and empties the trough")
	if (restored.filled)
		return
	restored.attackby(F, U)
	retting_check(restored.filled && restored.water_store == 0 && F.amount == 2, "the trough accepts another batch after its saved batch completes")
	sleep(12)
	retting_check(!restored.filled && retting_output(site) == 2, "a second batch and the restored batch each produce exactly one")
	restored.attackby(F, U)
	retting_check(F.amount == 2 && !restored.filled && retting_output(site) == 2, "an empty tank still refuses new work without consuming flax")
