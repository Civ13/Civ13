// An active weight machine goes through the production save/load serializer.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/weight_machine_probe/New()
	map = src

var/weight_machine_failures = 0
var/weight_machine_runtime_error = FALSE

/proc/weight_machine_check(condition, label)
	if (!condition)
		weight_machine_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	weight_machine_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.dir_set_event = new
		movementMachine = new
		new /obj/map_metadata/weight_machine_probe
		weight_machine_restore_checks()
	catch(var/exception/e)
		weight_machine_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = weight_machine_failures, "runtime_error" = weight_machine_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/weight_machine_restore_checks()
	var/turf/start = locate(2, 2, 1)
	var/obj/structure/fitness/weightlifter/M = new(start)
	var/mob/living/human/H = new(start)
	H.calories = CALORIE_LOW + 100
	H.water = 100
	var/obj/item/weapon/wrench/W = new(start)
	M.attackby(W, H)
	weight_machine_check(M.weight == 2, "a wrench selects the second weight when the machine is idle")
	spawn(0)
		M.attack_hand(H)
	sleep(3)
	weight_machine_check(M.being_used && !H.may_do_after, "a real lift is under way")
	M.attackby(W, H)
	weight_machine_check(M.weight == 2, "the wrench cannot adjust the weight of a machine in active use")

	var/savefile/F = new("weight-machine.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, M, 1)
	F.cd = map_storage.entry_path(F, ref)
	weight_machine_check(!("being_used" in F.dir) && M.being_used, "saving omits the transient busy flag without interrupting the live lift")
	map_storage.clear_bookkeeping()
	var/obj/structure/fitness/weightlifter/restored = map_storage.Load_Entry(F, ref, starting_loc = locate(4, 2, 1))
	restored.after_load()
	weight_machine_check(restored.weight == 2 && !restored.being_used, "a restored machine retains its weight and is ready to use")

	// Old saves may have stored being_used = 1 during a lift.
	F.cd = map_storage.entry_path(F, ref)
	F["being_used"] << 1
	map_storage.clear_bookkeeping()
	var/obj/structure/fitness/weightlifter/legacy = map_storage.Load_Entry(F, ref, starting_loc = locate(6, 2, 1))
	legacy.after_load()
	weight_machine_check(legacy.weight == 2 && !legacy.being_used, "a stale busy flag does not lock an old save")
	var/mob/living/human/lifter = new(get_turf(legacy))
	var/obj/item/weapon/wrench/after_restart = new(get_turf(legacy))
	legacy.attackby(after_restart, lifter)
	weight_machine_check(legacy.weight == 3, "a player can adjust the old machine after restart")
