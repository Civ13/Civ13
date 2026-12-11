// Native probe: storey connectors (storey_connected, storey_open_above/below,
// storey_blocks in code/modules/multiz/loft_storeys.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_connectors/probe.dm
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
	var/turf/T = locate(2, 2, 1)
	var/mob/living/human/a = scn_human(2, 2)
	var/mob/living/human/b = scn_human(3, 2)
	b.loft_floor = new /obj/structure/loft(null)
	b.loft_floor.storey = 1
	loft_pieces = null
	scn_check(storey_connected(a, b) && !storey_blocks(a, b), "no_lofts_free")
	scn_check(storey_open_above(T, 0) && storey_open_below(T, 1), "no_lofts_open")

	// A loft floor at (5,5) storey 1, open loft floor at (6,5).
	var/obj/structure/loft/F = scn_piece(5, 5, 1)
	var/mob/living/human/up = scn_human(5, 5)
	up.loft_floor = F
	var/mob/living/human/down = scn_human(5, 5)
	scn_check(!storey_open_above(locate(5, 5, 1), 0), "boards_close_above")
	scn_check(!storey_open_below(locate(5, 5, 1), 1), "boards_close_below")
	scn_check(storey_open_above(locate(6, 5, 1), 0), "open_tile_above")
	scn_check(storey_blocks(up, down) && !storey_connected(up, down), "boards_block")
	var/mob/living/human/down2 = scn_human(6, 5)
	scn_check(storey_connected(up, down2), "open_loft_floor_links")
	var/obj/structure/loft_stairs/S = new(locate(7, 5, 1))
	scn_check(storey_connected(up, S) && storey_connected(S, down), "stairs_connect")
	var/mob/living/human/same = scn_human(5, 5)
	same.loft_floor = F
	scn_check(storey_connected(up, same), "same_storey")

	// Stacked: storey 2 over open storey 1 at (10,10); storey 1 boards at (11,10).
	var/obj/structure/loft/G = scn_piece(10, 10, 2)
	var/mob/living/human/top = scn_human(10, 10)
	top.loft_floor = G
	var/mob/living/human/ground = scn_human(10, 10)
	scn_check(storey_blocks(top, ground), "storey2_boards_block_ground")
	var/mob/living/human/ground2 = scn_human(10, 11)
	scn_check(storey_connected(top, ground2), "open_column_links_two_storeys")
	scn_piece(10, 11, 1)
	scn_check(storey_blocks(top, ground2), "loft_floor_between_blocks")
	scn_check(loft_floor_between(locate(10, 11, 1), 2) && !storey_column_open(locate(10, 11, 1), 0, 2), "matches_floor_between")

	// Crawlspace at (15,15): its boards separate it from the room.
	var/obj/structure/loft/C = scn_piece(15, 15, -1, /obj/structure/loft/crawlspace)
	var/mob/living/human/crawl = scn_human(15, 15)
	crawl.loft_floor = C
	var/mob/living/human/room = scn_human(15, 15)
	scn_check(!storey_open_above(locate(15, 15, 1), -1) && !storey_open_below(locate(15, 15, 1), 0), "crawl_boards")
	scn_check(storey_blocks(crawl, room), "crawl_blocks_room")
	var/obj/structure/loft/H = scn_piece(16, 15, -1, /obj/structure/loft/crawlspace)
	var/mob/living/human/crawl2 = scn_human(16, 15)
	crawl2.loft_floor = H
	scn_check(storey_connected(crawl, crawl2), "crawl_same_storey")
	var/mob/living/human/room2 = scn_human(17, 15)
	scn_check(storey_blocks(crawl2, room2) == FALSE, "crawl_open_tile_beside")
