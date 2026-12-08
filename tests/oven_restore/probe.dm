// Real cooking actions and an on-disk restart with one paid cycle pending.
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

/obj/map_metadata/oven_restore_probe/New()
	return

/mob/living/human/oven_restore_probe/New()
	species = new /datum/species/human
	body_build = new /datum/body_build
	icon_update = FALSE

var/oven_restore_failures = 0
var/oven_restore_runtime = FALSE

/proc/oven_restore_check(ok, label)
	if (!ok)
		oven_restore_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	oven_restore_runtime = TRUE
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
		map = new /obj/map_metadata/oven_restore_probe
		map.ordinal_age = 0
		movementMachine = new
		initialize_chemical_reactions()
		oven_restore_checks()
	catch (var/exception/e)
		oven_restore_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = oven_restore_failures, "runtime_error" = oven_restore_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/oven_restore_count_beans(turf/T)
	var/count = 0
	for (var/obj/item/weapon/reagent_containers/food/snacks/roasted_coffee/R in T)
		count++
	return count

/proc/oven_restore_checks()
	var/turf/site = locate(5, 4, 1)
	var/mob/living/human/oven_restore_probe/U = new(locate(5, 3, 1))
	var/obj/structure/oven/woodstove/O = new(site)
	O.fuel = 1
	O.cooking_time = 8
	new /obj/item/weapon/reagent_containers/food/snacks/grown/coffee(O)
	O.attack_hand(U)
	oven_restore_check(O.on && O.fuel == 0 && O.icon_state == "[O.base_state]_on", "starting a roast pays the last unit of fuel immediately")

	var/savefile/state = new("oven.sav")
	state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(state, O, 1)
	state.Flush()
	state = null
	state = new("oven.sav")
	qdel(O)
	map_storage.clear_bookkeeping()
	var/obj/structure/oven/woodstove/restored = map_storage.Load_Entry(state, ref, starting_loc = site)
	oven_restore_check(restored && restored.on && restored.fuel == 0 && (locate(/obj/item/weapon/reagent_containers/food/snacks/grown/coffee) in restored), "disk load restores the paid cycle and its raw ingredients")
	if (!restored)
		return

	restored.after_load()
	restored.after_load() // A duplicate restore hook must not finish twice.
	persistence_save_in_progress = TRUE
	sleep(16)
	oven_restore_check(restored.on && !oven_restore_count_beans(site), "the pending roast does not finish during a save")
	persistence_save_in_progress = FALSE
	sleep(18)
	oven_restore_check(!restored.on && restored.icon_state == restored.base_state, "the restored stove switches itself off")
	oven_restore_check(!restored.fuel && oven_restore_count_beans(site) == 1, "the saved roast finishes exactly once without paying again")
	oven_restore_check(!(locate(/obj/item/weapon/reagent_containers/food/snacks/grown/coffee) in restored), "the successfully roasted input is not left in the stove")

	var/turf/other = locate(6, 4, 1)
	var/obj/structure/oven/grill/idle = new(other)
	idle.fuel = 2
	idle.cooking_time = 5
	new /obj/item/weapon/reagent_containers/food/snacks/grown/coffee(idle)
	idle.after_load()
	sleep(10)
	oven_restore_check(!idle.on && idle.fuel == 2 && !oven_restore_count_beans(other), "a saved idle grill does not start by itself")
	idle.attack_hand(U)
	sleep(12)
	oven_restore_check(!idle.on && idle.fuel == 1 && oven_restore_count_beans(other) == 1, "a fresh manual cycle still pays and cooks once")
