// Native probe for balloons (code/modules/1713/balloons.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/balloons/probe.dm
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

var/balloons_failures = 0
var/balloons_runtime_error = FALSE
/proc/balloons_check(condition, label)
	if (!condition)
		balloons_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	balloons_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		balloons_probe_run()
	catch(var/exception/e)
		balloons_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = balloons_failures, "runtime_error" = balloons_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/balloons_probe_run()
	var/obj/structure/balloon/hot_air/HA = new(locate(3, 3, 1))
	balloons_check(HA.lift_problem() != null, "a cold hot-air balloon cannot rise")
	HA.fuel = 600
	balloons_check(HA.lift_problem() == null, "a fed brazier gives lift")
	var/obj/structure/balloon/gas/barrage/B = new(locate(8, 8, 1))
	balloons_check(B.lift_problem() != null, "an empty barrage balloon cannot rise")
	var/obj/item/weapon/reagent_containers/glass/beaker/large/flask = new(locate(8, 7, 1))
	flask.reagents.add_reagent("hydrogen", 100)
	B.attackby(flask, null)
	balloons_check(B.gas == 100, "gas goes into the balloon")
	flask.reagents.add_reagent("hydrogen", 100)
	B.attackby(flask, null)
	balloons_check(B.gas == 120 && B.lift_problem() == null, "a full barrage balloon has lift")
	var/turf/G = locate(8, 8, 1)
	balloons_check(balloon_cable_height(G) == 0 && aircraft_obstacle_height(G) < 12, "a grounded barrage balloon stands no cable")
	B.aloft = TRUE
	balloons_check(aircraft_obstacle_height(G) == 12, "an aloft barrage balloon's cable reaches low-flying aircraft")
	B.shot_down()
	balloons_check(!B.aloft && B.gas == 0, "a shot balloon falls and loses its gas")
	var/obj/structure/balloon/gas/observation/O = new(locate(12, 3, 1))
	balloons_check(O.has_basket && !B.has_basket, "an observation balloon has a basket; a barrage balloon has none")
