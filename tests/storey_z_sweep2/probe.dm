// Native probe: cart hitch refuses a draft animal across a solid storey floor
// (code/game/objects/structures/cart_hitch.dm hitch_refusal).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_sweep2/probe.dm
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
	var/obj/structure/closet/crate/cart/C = new(locate(5, 5, 1))
	var/mob/living/simple_animal/horse/A = new(locate(6, 5, 1))
	A.stat = CONSCIOUS
	scn_check(isnull(C.hitch_refusal(A)), "same_storey_hitches")
	var/obj/structure/loft/F = scn_piece(6, 5, 1)
	scn_piece(5, 5, 1)
	A.loft_floor = F
	var/r = C.hitch_refusal(A)
	scn_check(r && findtext(r, "next to"), "solid_floor_refuses")
	A.loft_floor = null
	scn_check(isnull(C.hitch_refusal(A)), "back_down_hitches")
