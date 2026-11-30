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
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/navigation_instruments_failures = 0
var/navigation_instruments_runtime_error = FALSE
/proc/navigation_instruments_check(condition, label)
	if (!condition)
		navigation_instruments_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	navigation_instruments_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		navigation_instruments_probe_run()
	catch(var/exception/e)
		navigation_instruments_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = navigation_instruments_failures, "runtime_error" = navigation_instruments_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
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
