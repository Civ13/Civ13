// Native probe: sweep 8 call sites (nano z_state, magic_repo_altar_near).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_sweep8/probe.dm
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
	var/obj/item/O = new /obj/item(locate(5, 5, 1))
	scn_check(z_state.can_use_topic(O, up) == STATUS_CLOSE, "nano_closed_through_boards")
	var/mob/living/human/down = scn_human(4, 5)
	scn_check(z_state.can_use_topic(O, down) == STATUS_INTERACTIVE, "nano_same_storey_open")
	var/obj/item/O2 = new /obj/item(locate(6, 5, 1))
	scn_check(z_state.can_use_topic(O2, up) == STATUS_INTERACTIVE, "nano_open_loft_floor")
	var/obj/structure/loft/F2 = scn_piece(8, 8, 1)
	var/obj/item/altar = new /obj/item(locate(8, 8, 1))
	altar.loft_item = TRUE
	F2.storey = 1
	var/obj/item/repo = new /obj/item(locate(8, 8, 1))
	scn_check(!repo.magic_repo_altar_near(altar), "altar_on_loft_not_near")
	var/obj/item/altar2 = new /obj/item(locate(8, 10, 1))
	scn_check(repo.magic_repo_altar_near(altar2), "altar_same_storey_near")
