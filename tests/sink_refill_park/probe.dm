// Native probe: a full sink stops its refill loop until water is drawn.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/sink_refill_park/probe.dm 120
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/sink_refill_park_probe/New()
	return
var/srp_failures = 0
var/srp_runtime_error = FALSE
/proc/srp_check(condition, label)
	if (!condition)
		srp_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	srp_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/srp_checks()
	var/obj/structure/sink/kitchen/S = new(locate(2, 2, 1))
	srp_check(S.volume >= S.max_volume && S.refill_parked, "a full sink parks its refill loop")
	S.volume = S.max_volume - 25
	S.sink_wake()
	srp_check(!S.refill_parked, "drawing water wakes the loop")
	sleep(200) // the loop tops it up 10 every 6 s
	srp_check(S.volume >= S.max_volume && S.refill_parked, "the woken sink refills and parks again ([S.volume]/[S.max_volume])")
	S.sink_wake()
	sleep(70)
	srp_check(S.refill_parked && S.volume == S.max_volume, "a full sink woken by mistake parks again after one step")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/sink_refill_park_probe
	catch(var/exception/e)
		srp_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		try
			srp_checks()
		catch(var/exception/e2)
			srp_check(FALSE, "exception [e2] [e2.file]:[e2.line] [e2.desc]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = srp_failures, "runtime_error" = srp_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
