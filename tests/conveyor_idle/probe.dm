// Native probe: belts tick only while running and switches act when flipped.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/conveyor_idle/probe.dm 120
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
/obj/map_metadata/conveyor_idle_probe/New()
	return
/mob/living/human/conveyor_idle_probe/New(loc)
	src.loc = loc
/mob/living/human/conveyor_idle_probe/incapacitated()
	return FALSE
var/ci_failures = 0
var/ci_runtime_error = FALSE
/proc/ci_check(condition, label)
	if (!condition)
		ci_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	ci_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/ci_checks()
	var/obj/machinery/conveyor/A = new(locate(2, 2, 1), EAST)
	var/obj/machinery/conveyor/B = new(locate(3, 2, 1), EAST)
	A.id = "idle-line"
	B.id = "idle-line"
	ci_check(!(A in processing_objects) && !(B in processing_objects), "stopped belts are off the object loop")
	ci_check((A in conveyor_belts()) && (B in conveyor_belts()), "belts are in the belt registry")
	var/obj/machinery/conveyor_switch/S = new(locate(2, 3, 1), "idle-line")
	ci_check(!(S in processing_objects), "a switch is never on the object loop")
	ci_check(S in conveyor_switches(), "the switch is in the switch registry")
	sleep(10) // the placement pass applies the switch's position
	var/mob/living/human/conveyor_idle_probe/H = new(locate(3, 3, 1))
	S.attack_hand(H)
	ci_check(S.position && A.operating == S.position && B.operating == S.position, "flipping the switch runs the belts at once ([S.position])")
	ci_check((A in processing_objects) && (B in processing_objects), "running belts join the object loop")
	S.attack_hand(H)
	ci_check(!S.position && !A.operating && !B.operating, "flipping again stops the belts at once")
	ci_check(!(A in processing_objects) && !(B in processing_objects), "stopped belts leave the object loop")
	A.operating = 1
	A.setmove()
	A.broken()
	ci_check(A.process_interval(2) == PROCESS_KILL, "a broken belt leaves the object loop")
	var/obj/machinery/conveyor/C = new(locate(5, 5, 1), EAST, TRUE)
	ci_check(C in processing_objects, "a belt built running joins the object loop")
	qdel(C)
	ci_check(!(C in processing_objects) && !(C in conveyor_belts()), "a removed belt leaves the loop and the registry")
	qdel(S)
	ci_check(!(S in conveyor_switches()), "a removed switch leaves the registry")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/conveyor_idle_probe
	catch(var/exception/e)
		ci_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		try
			ci_checks()
		catch(var/exception/e2)
			ci_check(FALSE, "exception [e2] [e2.file]:[e2.line] [e2.desc]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ci_failures, "runtime_error" = ci_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
