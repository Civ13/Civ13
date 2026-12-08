// A real Move() attempt and buckle on an isolated one-level test map.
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
/obj/map_metadata/roller_movement_probe/New()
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
		map = new /obj/map_metadata/roller_movement_probe
		Master.start_timer_loop()
		roller_movement_checks()
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = vr_checks_run, "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/mob/living/human/roller_movement_probe/ssd_check()
	return FALSE

/obj/structure/roller_movement_blocker
	density = TRUE
	anchored = TRUE

/proc/roller_movement_checks()
	var/turf/start = locate(8, 8, 1)
	var/turf/next = locate(9, 8, 1)
	var/turf/west = locate(7, 8, 1)
	var/obj/structure/bed/roller/bed = new(start)
	var/mob/living/human/roller_movement_probe/patient = new(start)
	var/obj/structure/roller_movement_blocker/obstacle = new(next)
	vr_check(!QDELETED(bed) && bed.buckle_mob(patient) && patient.buckled == bed, "the patient is buckled to the roller bed")
	vr_check(!bed.Move(next, EAST), "an occupied bed reports that a blocked step failed")
	vr_check(bed.loc == start && patient.loc == start && patient.buckled == bed, "a failed step leaves the bed and patient together")
	qdel(obstacle)
	vr_check(bed.Move(next, EAST) && bed.loc == next && patient.loc == next && patient.buckled == bed, "clearing the path lets the bed and patient move together")
	bed.unbuckle_mob()
	vr_check(bed.Move(start, WEST) && bed.loc == start && patient.loc == next && !patient.buckled, "the bed leaves an unbuckled patient behind")
	var/obj/structure/roller_movement_blocker/other = new(west)
	vr_check(!bed.Move(west, WEST) && bed.loc == start, "an empty roller bed also reports a blocked step accurately")
	qdel(other)
