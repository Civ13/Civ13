// Isolated gangplank alignment probe with real covers, gate and movement.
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
/obj/map_metadata/gangplank_probe/New()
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
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/gangplank_probe
		Master.start_timer_loop()
		gangplank_checks()
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = vr_checks_run, "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/gangplank_checks()
	var/datum/craft/checker = new
	var/turf/w1 = locate(8, 8, 1)
	var/turf/w2 = locate(9, 8, 1)
	w1.ChangeTurf(/turf/floor/beach/water)
	w2.ChangeTurf(/turf/floor/beach/water)
	var/obj/structure/railing/built/gunwale/gangway/way = new(locate(7, 8, 1))
	way.set_dir(EAST)
	vr_check(isnull(hull_run_out_gangplank(way)) && way.planks.len == 2 && way.gate_open && (way in hull_gangways_out), "a correctly aligned gangway lays two planks across water")
	var/obj/covers/repairedfloor/rope/boarding/gangplank/first = way.planks[1]
	var/obj/covers/repairedfloor/rope/boarding/gangplank/second = way.planks[2]
	checker.gangplank_refusal()
	vr_check(!QDELETED(first) && !QDELETED(second) && way.planks.len == 2, "checking a straight gangplank leaves it in place")
	way.forceMove(locate(7, 9, 1))
	vr_check(get_dist(way, first) == 1 && get_step(get_turf(way), way.dir) != first.loc, "a one-tile sideways move leaves both planks beside but not facing the gate")
	checker.gangplank_refusal()
	vr_check(QDELETED(first) && QDELETED(second) && !way.planks.len && !(way in hull_gangways_out), "a gangplank no longer spans the gap after a sideways shift")

	way.forceMove(locate(7, 8, 1))
	hull_take_in_gangplank(way)
	vr_check(isnull(hull_run_out_gangplank(way)) && way.planks.len == 2, "returning alongside permits a fresh gangplank")
	first = way.planks[1]
	second = way.planks[2]
	way.set_dir(NORTH)
	checker.gangplank_refusal()
	vr_check(QDELETED(first) && QDELETED(second) && !way.planks.len && !(way in hull_gangways_out), "turning the gate away also takes in its old gangplank")
