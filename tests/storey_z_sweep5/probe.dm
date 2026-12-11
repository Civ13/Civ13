// Native probe: storey connectors (storey_connected, storey_open_above/below,
// storey_blocks in code/modules/multiz/loft_storeys.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_sweep5/probe.dm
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
	var/obj/structure/loft/F = scn_piece(5, 5, 1)
	var/mob/living/human/up = scn_human(5, 5)
	up.loft_floor = F
	var/obj/structure/place_landmark/L = new(locate(5, 5, 1))
	var/mob/living/human/down = scn_human(5, 5)
	scn_check(place_landmark_walkable(down, L), "ground_walkable")
	scn_check(!place_landmark_walkable(up, L), "loft_boards_block_landmark")
	var/mob/living/human/up2 = scn_human(6, 5)
	scn_check(place_landmark_walkable(up2, L), "open_loft_floor_connects")
	var/obj/structure/mine_fan/fan = new(locate(5, 5, 1))
	scn_check(storey_blocks(up, fan) && !storey_blocks(down, fan), "fan_storey_gate")
