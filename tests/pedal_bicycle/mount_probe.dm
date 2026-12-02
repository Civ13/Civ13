// Run with tests/ecology_spawning/run_linux.py . tests/pedal_bicycle/mount_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/bike_mounts_probe/New()
	return
var/bike_mount_failures = 0
var/bike_mount_runtime_error = FALSE
/proc/bike_mount_check(condition, label)
	if (!condition)
		bike_mount_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	bike_mount_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new /decl/observ/name_set
		GLOB.stat_set_event = new /decl/observ/stat_set
		makeDatumRefLists()
		movementMachine = new
		map = new /obj/map_metadata/bike_mounts_probe
		bike_mount_checks()
	catch(var/exception/e)
		bike_mount_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = bike_mount_failures, "runtime_error" = bike_mount_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/bike_mount_checks()
	var/turf/stand = locate(4, 4, 1)
	var/mob/living/human/H = new(stand)
	var/obj/structure/vehicle/bicycle/B = new(stand)
	var/obj/item/weapon/wrench/first = new(stand)
	var/obj/item/weapon/wrench/second = new(stand)
	bike_mount_check(H.put_in_active_hand(first) && H.put_in_inactive_hand(second), "both test items are held")
	B.MouseDrop_T(H, H)
	bike_mount_check(!B.driver && B.dwheel.loc == B, "a rider with full hands leaves the handlebars on the bicycle")
	H.drop_from_inventory(second)
	bike_mount_check(H.get_active_hand() == first && !H.get_inactive_hand(), "only the inactive hand is free")
	B.MouseDrop_T(H, H)
	bike_mount_check(B.driver == H && H.buckled == B, "a rider with one free hand mounts")
	bike_mount_check(H.get_active_hand() == first && H.get_inactive_hand() == B.dwheel, "the rider keeps the held item and takes the handlebars in the free hand")
