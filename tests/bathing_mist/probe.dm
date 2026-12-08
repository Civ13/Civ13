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
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/bathing_mist_probe
		Master.start_timer_loop()
		bm_cases()
		bm_temperature_cases()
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

// Script only the input response; exercise the real valve interaction and timer.
/proc/bm_temperature_cases()
	var/turf/site = locate(3, 6, 1)
	var/obj/structure/shower/S = new(site)
	var/mob/living/human/H = new(locate(3, 5, 1))
	H.stat = CONSCIOUS
	H.canmove = TRUE
	H.hand = FALSE
	var/obj/item/weapon/wrench/W = new
	bm_check(H.put_in_r_hand(W), "the player holds the wrench")
	var/datum/agent_character/answers = new
	agent_characters[H] = answers
	S.on = TRUE
	S.update_icon()
	sleep(65)
	bm_check(S.watertemp == "normal" && S.ismist && bm_count_mist(site) == 1, "a running warm shower starts with one steam effect")

	answers.pending_choice = "Cancel"
	answers.pending_choice_until = world.time + 100
	S.attackby(W, H)
	bm_check(isnull(answers.pending_choice), "Cancel answers the real valve prompt")
	bm_check(S.watertemp == "normal" && S.ismist && bm_count_mist(site) == 1, "cancel leaves the original temperature and steam in place")

	answers.pending_choice = "freezing"
	answers.pending_choice_until = world.time + 100
	S.attackby(W, H)
	bm_check(S.watertemp == "freezing", "a valid cold choice changes the valve")
	bm_check(!S.ismist && !bm_count_mist(site), "a running shower loses its steam when the valve turns cold")

	answers.pending_choice = "normal"
	answers.pending_choice_until = world.time + 100
	S.attackby(W, H)
	sleep(65)
	bm_check(S.watertemp == "normal" && S.ismist && bm_count_mist(site) == 1, "warm water returns with one steam effect without turning off the shower")
	qdel(S)
	agent_characters -= H
