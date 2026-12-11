// Native probe: storey connectors (storey_connected, storey_open_above/below,
// storey_blocks in code/modules/multiz/loft_storeys.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_sweep3/probe.dm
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
	var/mob/living/human/H = scn_human(5, 5)
	var/obj/structure/fire_pump/P = new(locate(6, 5, 1))
	scn_check(!storey_blocks(H, P), "same storey: hose not blocked")
	scn_piece(5, 5, 1)
	scn_piece(6, 5, 1)
	H.loft_floor = loft_at(locate(5, 5, 1), 1)
	scn_check(storey_of(H) == 1, "human is on the loft")
	scn_check(storey_blocks(H, P), "solid boards: hose blocked like a z-level")
	var/obj/item/weapon/fire_nozzle/N = new(locate(5,5,1))
	N.pump = P
	scn_check(!N.spray(locate(7,5,1), H), "spray refused across solid floor")
