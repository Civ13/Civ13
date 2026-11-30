// Native probe for military bridges (code/modules/1713/military_bridges.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/military_bridges/probe.dm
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

var/military_bridges_failures = 0
var/military_bridges_runtime_error = FALSE
/proc/military_bridges_check(condition, label)
	if (!condition)
		military_bridges_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	military_bridges_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		military_bridges_probe_run()
	catch(var/exception/e)
		military_bridges_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = military_bridges_failures, "runtime_error" = military_bridges_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/military_bridges_probe_run()
	for (var/turf/T in block(locate(4, 2, 1), locate(9, 2, 1)))
		T.ChangeTurf(/turf/floor/beach/water/deep)
	var/turf/start = locate(4, 2, 1)
	var/list/gap = bailey_gap(start, EAST)
	military_bridges_check(islist(gap) && gap.len == 6, "a six-tile gap to the far bank can be spanned")
	for (var/turf/T in block(locate(4, 6, 1), locate(11, 6, 1)))
		T.ChangeTurf(/turf/floor/beach/water/deep)
	military_bridges_check(istext(bailey_gap(locate(4, 6, 1), EAST)), "a gap wider than six tiles cannot")
	military_bridges_check(istext(bailey_gap(locate(2, 10, 1), EAST)), "a Bailey bridge goes over water only")
	var/obj/item/weapon/bridge_span/pontoon/P = new(locate(1, 1, 1))
	var/obj/item/weapon/bridge_span/S = new(locate(1, 1, 1))
	military_bridges_check(P.build_time < S.build_time, "a pontoon section floats into place faster than a steel span")
	var/obj/covers/bridge/pontoon/D = new(locate(5, 2, 1))
	military_bridges_check(D.span_type == /obj/item/weapon/bridge_span/pontoon, "a pontoon deck comes back as a pontoon section")
	var/obj/covers/bridge/bailey/BD = new(locate(5, 6, 1))
	military_bridges_check(BD.span_type == /obj/item/weapon/bridge_span/bailey, "a Bailey deck comes back as a single section")
