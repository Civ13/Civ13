// Native probe: storey sight matches z-levels (storey_sight_hidden).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_sight/probe.dm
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
	var/mob/living/human/a = scn_human(2, 2)
	var/mob/living/human/b = scn_human(3, 2)
	loft_pieces = null
	scn_check(!storey_sight_hidden(a, b), "no_lofts_free")
	// Boards at (5,5) storey 1; (6,5) left open.
	var/obj/structure/loft/F = scn_piece(5, 5, 1)
	var/obj/structure/loft/G = scn_piece(7, 7, 1)
	var/mob/living/human/up = scn_human(5, 5)
	up.loft_floor = F
	var/mob/living/human/down = scn_human(5, 6)
	scn_check(storey_sight_hidden(down, up), "below_cannot_see_up_through_boards")
	scn_check(storey_sight_hidden(up, scn_human(5, 5)), "above_cannot_see_down_through_boards")
	var/mob/living/human/open = scn_human(6, 5)
	scn_check(!storey_sight_hidden(up, open), "above_sees_down_open_floor")
	var/mob/living/human/up2 = scn_human(7, 7)
	up2.loft_floor = G
	scn_check(!storey_sight_hidden(up, up2) && !storey_sight_hidden(down, open), "same_storey_seen")
	var/obj/structure/loft_stairs/S = new(locate(8, 8, 1))
	scn_check(!storey_sight_hidden(up, S), "stairs_seen")
