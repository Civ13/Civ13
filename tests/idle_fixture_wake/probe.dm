// Native probe: idle fixtures stay off the object loop until they have work.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/idle_fixture_wake/probe.dm 120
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
/obj/map_metadata/idle_fixture_wake_probe/New()
	return
var/ifw_failures = 0
var/ifw_runtime_error = FALSE
/proc/ifw_check(condition, label)
	if (!condition)
		ifw_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	ifw_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/ifw_checks()
	// Shower: only a running shower ticks; turning it off drops it on the next pass.
	var/obj/structure/shower/S = new(locate(2, 2, 1))
	ifw_check(!(S in processing_objects), "a new shower is off the loop")
	S.on = TRUE
	S.update_icon()
	ifw_check(S in processing_objects, "turning the shower on puts it on the loop")
	ifw_check(S.process_interval(2) != PROCESS_KILL, "a running shower keeps ticking")
	S.on = FALSE
	S.update_icon()
	ifw_check(S.process_interval(2) == PROCESS_KILL, "a shower that was turned off leaves the loop")

	// Bathtub: a filled tub ticks, an empty one does not.
	var/obj/structure/shower/bathtub/B = new(locate(3, 3, 1))
	ifw_check(!(B in processing_objects), "an empty bathtub is off the loop")
	B.on = TRUE
	B.update_icon()
	ifw_check(B in processing_objects, "a filled bathtub is on the loop")

	// Cooking pot: only boiling ingredients need a tick.
	var/obj/structure/pot/P = new(locate(4, 4, 1))
	ifw_check(!(P in processing_objects), "a new pot is off the loop")
	ifw_check(P.process_interval(2) == PROCESS_KILL, "an idle pot leaves the loop")
	P.state = STATE_BOILING
	P.update_icon()
	ifw_check(P in processing_objects, "a boiling pot is on the loop")
	P.state = STATE_STEWING
	ifw_check(P.process_interval(2) == PROCESS_KILL, "a pot of finished stew leaves the loop")

	// Field kitchen: a lit firebox ticks so it can burn out.
	var/obj/structure/pot/field_kitchen/K = new(locate(5, 5, 1))
	ifw_check(!(K in processing_objects), "a cold field kitchen is off the loop")
	K.fuel = 1
	K.burning = TRUE
	K.last_burn = world.time
	K.update_icon()
	ifw_check(K in processing_objects, "a lit field kitchen is on the loop")
	ifw_check(K.process_interval(2) != PROCESS_KILL, "a lit field kitchen keeps ticking")
	K.fuel = 0.0001
	sleep(10)
	K.process_interval(2)
	ifw_check(!K.burning, "the firebox still burns out while on the loop")
	ifw_check(K.process_interval(2) == PROCESS_KILL, "a cold field kitchen leaves the loop")

	// IV drip: unattached drips do nothing.
	var/obj/structure/iv_drip/D = new(locate(6, 6, 1))
	ifw_check(!(D in processing_objects), "an unattached IV drip is off the loop")
	ifw_check(D.process_interval(2) == PROCESS_KILL, "an unattached IV drip leaves the loop")

	// Operating table: nothing to tick at all.
	var/obj/structure/optable/O = new(locate(7, 7, 1))
	ifw_check(!(O in processing_objects), "an operating table is off the loop")

	// Punishment frames: empty frames run one clearing pass, then leave.
	var/list/frames = list(/obj/structure/noose, /obj/structure/gallows, /obj/structure/cross, /obj/structure/pillory, /obj/structure/post_execution)
	var/x = 1
	for (var/path in frames)
		var/obj/structure/F = new path(locate(x++, 8, 1))
		ifw_check(!(F in processing_objects), "an empty [path] is off the loop")
		ifw_check(F.process_interval(2) == PROCESS_KILL, "an empty [path] leaves the loop")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/idle_fixture_wake_probe
	catch(var/exception/e)
		ifw_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		try
			ifw_checks()
		catch(var/exception/e2)
			ifw_check(FALSE, "exception [e2] [e2.file]:[e2.line] [e2.desc]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ifw_failures, "runtime_error" = ifw_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
