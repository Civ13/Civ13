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
/obj/map_metadata/bike_mounts_probe/uses_durable_metadata()
	return TRUE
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

	// Exercise the restored-player preparation against the real mount links.
	H.persistence_owner_ckey = "@2bicyclefixture"
	map_storage.reset_player_restoration()
	map_storage.register_restored_player(H)
	persistence_player_restore_ready = TRUE
	B.persistence_restore_finished()
	bike_mount_check(!map_storage.character_recovery_unready() && map_storage.find_restored_player(H.persistence_owner_ckey) == H, "the original rider is ready to be claimed in their saved slot")
	bike_mount_check(map_storage.prepare_character_return(H), "a rider in a valid saved bicycle seat can return in place")
	bike_mount_check(H.loc == stand && H.buckled == B && B.buckled_mob == H && B.driver == H && H.get_inactive_hand() == B.dwheel, "return preparation preserves the seat and original handlebars")
	B.buckled_mob = null
	bike_mount_check(!map_storage.prepare_character_return(H), "an incomplete bicycle seat relationship still holds character return")
	B.buckled_mob = H

	// Simulate the same control return the human inventory uses when a rider
	// loses consciousness. A conscious rider can then click to take it back.
	bike_mount_check(H.return_vehicle_control(B.dwheel), "returning the handlebars leaves the rider seated")
	bike_mount_check(H.get_active_hand() == first && !H.get_inactive_hand() && B.dwheel.loc == B, "only the inactive hand is available for recovery")
	B.attack_hand(H)
	bike_mount_check(B.driver == H && H.buckled == B && (H in B.ontop), "clicking with a free inactive hand does not dismount the rider")
	bike_mount_check(H.get_active_hand() == first && H.get_inactive_hand() == B.dwheel, "the rider recovers the original handlebars without dropping the other item")
