// Uses a real timed cattle-plough action while the handler is waiting.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/plough_interrupt_probe/New()
	return
var/vr_failures = 0
var/vr_checks_run = 0
var/vr_runtime_error = FALSE
/proc/vr_check(condition, label)
	vr_checks_run++
	if (!condition)
		vr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	vr_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/plough_interrupt_probe
		Master.start_timer_loop()
		plough_interrupt_checks()
		plough_harness_checks(6, TRUE)
		plough_harness_checks(8, FALSE)
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = vr_checks_run, "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/mob/living/human/plough_interrupt_probe/ssd_check()
	return FALSE

/proc/plough_interrupt_checks()
	var/mob/living/human/plough_interrupt_probe/H = new(locate(4, 4, 1))
	var/mob/living/simple_animal/cattle/bull/C = new(locate(5, 4, 1))
	// The headless fixture has no client to invoke the pull verb. Install
	// the same reciprocal pull relationship it would, then use real work.
	H.pulling = C
	C.pulledby = H
	C.plough = TRUE
	C.plough_raised = FALSE
	C.plough_material = "iron"
	C.plough_road = FALSE
	C.simplehunger = 750
	spawn(4)
		C.plough_raised = TRUE
	C.do_plough(C)
	vr_check(C.plough_raised && istype(get_turf(C), /turf/floor/dirt) && !istype(get_turf(C), /turf/floor/dirt/ploughed) && C.simplehunger == 750, "raising the plough during work leaves the soil and the animal unchanged")

	var/turf/origin = get_turf(C)
	origin.ChangeTurf(/turf/floor/dirt/flooded)
	C.plough_raised = FALSE
	C.simplehunger = 750
	spawn(4)
		H.stop_pulling()
	C.do_plough(C)
	vr_check(!C.pulledby && istype(get_turf(C), /turf/floor/dirt/flooded) && C.simplehunger == 750, "stopping the pull during work leaves the flooded soil untouched")

	origin = get_turf(C)
	origin.ChangeTurf(/turf/floor/dirt/flooded)
	H.pulling = C
	C.pulledby = H
	C.plough_road = FALSE
	C.simplehunger = 750
	spawn(4)
		C.plough_road = TRUE
	C.do_plough(C)
	vr_check(C.plough_road && !(locate(/obj/covers/roads/dirt) in get_turf(C)) && C.simplehunger == 750, "switching to road mode mid-action does not pave the field")

	origin = get_turf(C)
	for (var/obj/covers/roads/dirt/R in origin)
		qdel(R)
	origin.ChangeTurf(/turf/floor/dirt/flooded)
	C.plough_road = FALSE
	C.simplehunger = 750
	C.do_plough(C)
	vr_check(istype(get_turf(C), /turf/floor/dirt/ploughed/flooded) && C.simplehunger == 685, "stable pulling still ploughs flooded soil and charges the usual effort")

/proc/plough_harness_checks(row, drop_rope)
	var/mob/living/human/plough_interrupt_probe/H = new(locate(4, row, 1))
	var/mob/living/simple_animal/cattle/bull/C = new(locate(5, row, 1))
	C.stop_automated_movement = TRUE
	H.a_intent = I_HELP
	H.hand = 0
	var/obj/item/weapon/plough/iron/P = new(H.loc)
	var/obj/item/stack/material/rope/R = new(H.loc, 3, FALSE)
	vr_check(H.put_in_r_hand(P) && H.put_in_l_hand(R) && H.get_active_hand() == P && H.Adjacent(C), "handler starts with a plough in the active hand and rope in the other")
	if (drop_rope)
		spawn(4)
			H.drop_from_inventory(R)
		C.attackby(P, H)
		vr_check(!C.plough && !QDELETED(P) && P.loc == H && R.loc == H.loc && R.amount == 3, "dropping the rope during fitting leaves the rope, plough and animal unchanged")
	else
		C.attackby(P, H)
		vr_check(C.plough && C.plough_material == "iron" && QDELETED(P) && R.loc == H && R.amount == 1, "keeping the ropes in hand fits the iron plough and spends exactly two")
