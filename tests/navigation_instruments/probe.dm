// Native probe for navigation instruments (code/modules/1713/navigation_instruments.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/navigation_instruments/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 15
	maxy = 15
	maxz = 1
	turf = /turf/floor/grass
	area = /area/navigation_sight_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/area/navigation_sight_probe
	location = AREA_OUTSIDE

/obj/map_metadata/navigation_sight_probe/New()
	map = src
	sun_latitude = 12
	world_longitude = -30

var/navigation_instruments_checks = 0
var/navigation_instruments_failures = 0
var/navigation_instruments_runtime_error = FALSE
/proc/navigation_instruments_check(condition, label)
	navigation_instruments_checks++
	if (!condition)
		navigation_instruments_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	navigation_instruments_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		navigation_instruments_probe_run()
		navigation_sight_probe_run()
	catch(var/exception/e)
		navigation_instruments_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = navigation_instruments_checks, "failures" = navigation_instruments_failures, "runtime_error" = navigation_instruments_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/navigation_instruments_probe_run()
	navigation_instruments_check(navigation_voyage_factor(FALSE, FALSE, FALSE) == 1, "no instruments: no saving")
	navigation_instruments_check(navigation_voyage_factor(TRUE, FALSE, FALSE) == 0.95, "an astrolabe saves 5%")
	navigation_instruments_check(navigation_voyage_factor(TRUE, TRUE, FALSE) == 0.9, "a sextant saves 10%")
	navigation_instruments_check(navigation_voyage_factor(FALSE, TRUE, TRUE) == 0.8, "sextant and chronometer save 20%")
	navigation_instruments_check(navigation_voyage_factor(FALSE, FALSE, TRUE) == 1, "a chronometer alone saves nothing")
	var/obj/item/navigation_instrument/sextant/S = new(locate(2, 2, 1))
	var/obj/item/navigation_instrument/chronometer/C = new(locate(2, 2, 1))
	var/obj/item/navigation_instrument/astrolabe/A = new(locate(2, 2, 1))
	navigation_instruments_check(S.icon_state == "sextant" && C.icon_state == "chronometer" && A.icon_state == "astrolabe", "the instruments have their sprites")

/proc/navigation_sight_probe_start(obj/item/navigation_instrument/sextant/S, mob/living/human/H)
	set waitfor = FALSE
	S.attack_self(H)

/proc/navigation_sight_probe_has(datum/agent_character/capture, phrase)
	for (var/list/message in capture.messages)
		if (findtext(message["text"], phrase))
			return TRUE
	return FALSE

/proc/navigation_sight_probe_run()
	new /obj/map_metadata/navigation_sight_probe
	var/mob/living/human/H = new(locate(5, 5, 1))
	var/obj/item/navigation_instrument/sextant/S = new
	var/obj/item/navigation_instrument/chronometer/C = new
	H.hand = 0
	navigation_instruments_check(H.put_in_r_hand(S) && H.put_in_l_hand(C), "the reader holds a sextant and chronometer")
	var/datum/agent_character/capture = new
	capture.body = H
	agent_characters[H] = capture

	time_of_day = "Midday"
	S.attack_self(H)
	navigation_instruments_check(navigation_sight_probe_has(capture, "12 degrees north, 30 degrees west"), "an uninterrupted daylight sight still reports latitude and longitude")

	capture.messages.Cut()
	time_of_day = "Evening"
	navigation_sight_probe_start(S, H)
	navigation_instruments_check(!H.may_do_after, "the sextant sight is underway before nightfall")
	time_of_day = "Night"
	var/deadline = world.time + 100
	while (!H.may_do_after && world.time < deadline)
		sleep(1)
	navigation_instruments_check(H.may_do_after && !navigation_sight_probe_has(capture, "Your noon sight puts you"), "nightfall prevents an in-progress sight from giving coordinates")
	navigation_instruments_check(navigation_sight_probe_has(capture, "You need the sun"), "nightfall explains why the sight failed")

	capture.messages.Cut()
	time_of_day = "Midday"
	var/turf/site = get_turf(H)
	navigation_sight_probe_start(S, H)
	navigation_instruments_check(!H.may_do_after, "the daytime sight starts before a lean-to covers it")
	var/obj/structure/lean_to/shelter = new(site)
	deadline = world.time + 100
	while (!H.may_do_after && world.time < deadline)
		sleep(1)
	navigation_instruments_check(H.may_do_after && !navigation_sight_probe_has(capture, "Your noon sight puts you"), "a new lean-to interrupts a daylight sight")
	navigation_instruments_check(navigation_sight_probe_has(capture, "You need the open sky"), "a lean-to refusal explains the missing view")
	qdel(shelter)

	capture.messages.Cut()
	var/obj/structure/loft/boards = new(site)
	S.attack_self(H)
	navigation_instruments_check(!navigation_sight_probe_has(capture, "Your noon sight puts you") && navigation_sight_probe_has(capture, "You need the open sky"), "a sight beneath loft boards is refused")
	capture.messages.Cut()
	H.loft_floor = boards
	S.attack_self(H)
	navigation_instruments_check(navigation_sight_probe_has(capture, "12 degrees north, 30 degrees west"), "the same tile on top of the open loft still permits a sight")
	H.loft_floor = null
	qdel(boards)
	agent_characters -= H
