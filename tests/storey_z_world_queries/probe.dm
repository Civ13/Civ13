// Native probe: storey tile queries (storey_locate,
// code/modules/multiz/storey_world_queries.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_world_queries/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 24
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/scn_probe/New()
	return
/mob/living/human/scn_fixture/New()
	return
/mob/living/human/scn_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/scn_fixture/update_icons()
	return
/mob/living/human/scn_fixture/regenerate_icons()
	return
var/scn_failures = 0
var/scn_runtime_error = FALSE
/proc/scn_check(condition, label)
	if (!condition)
		scn_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	scn_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/scn_probe
		scn_checks()
	catch(var/exception/e)
		scn_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = scn_failures, "runtime_error" = scn_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/scn_human(x, y)
	var/mob/living/human/scn_fixture/H = new
	H.loc = locate(x, y, 1)
	return H

/proc/scn_piece(x, y, storey, type = /obj/structure/loft)
	var/obj/structure/loft/L = new type(locate(x, y, 1))
	L.storey = storey
	if (!(L in loft_pieces))
		L.loft_register()
	return L

/proc/scn_checks()
	var/turf/T = locate(5, 5, 1)
	var/obj/structure/loft/F = scn_piece(5, 5, 1)
	var/mob/living/human/up = scn_human(5, 5)
	up.loft_floor = F
	var/mob/living/human/down = scn_human(5, 5)
	var/obj/structure/bed/B = new(T)
	// Blocked: the bed in the room is not on the loft tile, as on a real z-level.
	scn_check(!storey_locate(/obj/structure/bed, T, up), "loft_does_not_find_room_bed")
	scn_check(storey_locate(/obj/structure/bed, T, down) == B, "room_finds_room_bed")
	up.inducedSSD = TRUE
	down.inducedSSD = TRUE
	scn_check(!up.resting_in_bed(), "loft_sleeper_not_in_room_bed")
	scn_check(down.resting_in_bed(), "room_sleeper_in_bed")
	// Connector: a bed built up there as a fitting is the loft's own.
	var/obj/structure/bed/B2 = new(T)
	B2.storey_fitting = 1
	scn_check(storey_locate(/obj/structure/bed, T, up) == B2, "loft_finds_loft_bed")
	scn_check(storey_locate(/obj/structure/bed, T, down) == B, "room_skips_loft_bed")
	// A table below does not let a loft mover pass a table; a loft table does.
	var/turf/U = locate(8, 8, 1)
	var/obj/structure/loft/G = scn_piece(8, 8, 1)
	var/mob/living/human/up2 = scn_human(8, 8)
	up2.loft_floor = G
	new /obj/structure/table(U)
	scn_check(!storey_locate(/obj/structure/table, U, up2), "loft_mover_not_on_room_table")
	var/obj/structure/table/LT = new(U)
	LT.storey_fitting = 1
	scn_check(storey_locate(/obj/structure/table, U, up2) == LT, "loft_mover_on_loft_table")
	// Stairs connect storeys but a tile query still keeps to the asker's storey.
	new /obj/structure/loft_stairs(locate(9, 9, 1))
	var/obj/structure/bed/B3 = new(locate(9, 9, 1))
	var/mob/living/human/st = scn_human(9, 9)
	scn_check(storey_locate(/obj/structure/bed, locate(9, 9, 1), st) == B3, "ground_by_stairs_finds_bed")
	loft_pieces = null
	scn_check(storey_locate(/obj/structure/bed, T, up) == B, "no_lofts_plain_locate")
