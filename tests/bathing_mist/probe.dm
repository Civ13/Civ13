// Both kinds of bath fixture should own at most one nearby steam effect.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/bathing_mist_probe/New()
	return
var/bm_failures = 0
var/bm_count = 0
var/bm_engine_fault = FALSE
/proc/bm_check(condition, label)
	bm_count++
	if (!condition)
		bm_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	bm_engine_fault = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/bathing_mist_probe
		Master.start_timer_loop()
		bm_cases()
	catch(var/exception/e)
		bm_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = bm_count, "failures" = bm_failures, "runtime_error" = bm_engine_fault, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
/proc/bm_count_mist(turf/site)
	. = 0
	for (var/obj/effect/mist/M in site)
		if (!QDELETED(M))
			.++
/proc/bm_cases()
	var/turf/shower_site = locate(3, 4, 1)
	var/turf/bath_site = locate(5, 4, 1)
	var/turf/cold_site = locate(7, 4, 1)
	var/obj/structure/shower/shower = new(shower_site)
	var/obj/structure/shower/bathtub/bath = new(bath_site)
	var/obj/structure/shower/cold = new(cold_site)
	var/list/fixtures = list(shower, bath)
	for (var/obj/structure/shower/S in fixtures + list(cold))
		S.on = TRUE
		S.update_icon()
	sleep(10)
	for (var/obj/structure/shower/S in fixtures)
		S.on = FALSE
		S.update_icon()
	cold.watertemp = "freezing"
	cold.update_icon()
	sleep(10)
	for (var/obj/structure/shower/S in fixtures)
		S.on = TRUE
		S.update_icon()
	sleep(65)
	bm_check(shower.ismist && bm_count_mist(shower_site) == 1, "a quickly restarted shower creates exactly one steam effect")
	bm_check(bath.ismist && bm_count_mist(bath_site) == 1 && istype(bath.mymist, /obj/effect/mist/bathtub), "a quickly restarted bath creates exactly one bathtub steam effect")
	bm_check(!cold.ismist && !bm_count_mist(cold_site), "switching to cold before steam appears cancels the old warm delay")
	for (var/obj/structure/shower/S in fixtures)
		S.on = FALSE
		S.update_icon()
	bm_check(bm_count_mist(shower_site) == 1 && bm_count_mist(bath_site) == 1, "steam still lingers once when warm fixtures turn off")
	qdel(shower)
	qdel(bath)
	qdel(cold)
	sleep(1)
	bm_check(!bm_count_mist(shower_site) && !bm_count_mist(bath_site) && !bm_count_mist(cold_site), "removing the fixtures clears their steam")
