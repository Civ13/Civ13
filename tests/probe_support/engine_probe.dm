// Pins when the engine loses a probe's thrown check, and that probe_guard.dm
// still reports it. Runs without the game: tests/probe_support/run.py.
/world
	hub = ""
	visibility = 0
	maxx = 1
	maxy = 1
	maxz = 1

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

var/global/engine_probe_lost = 0
var/global/engine_probe_reentries = 0
var/global/list/engine_probe_rows = list()

/world/Error(exception/E)
	engine_probe_lost++

/proc/engine_probe_row(name, ok)
	engine_probe_rows[name] = ok ? TRUE : FALSE

/proc/engine_probe_late_throw()
	sleep(1)
	throw EXCEPTION("late")

/datum/engine_probe_sleeper/New()
	sleep(1)

/proc/engine_probe_after_new()
	new /datum/engine_probe_sleeper
	throw EXCEPTION("after_new")

/proc/engine_probe_nowait()
	set waitfor = FALSE
	sleep(1)
	probe_guard_check(FALSE, "lost_nowait_check")

/proc/engine_probe_spawner()
	spawn(0)
		probe_guard_check(FALSE, "lost_spawn_check")

/proc/engine_probe_run()
	// A plain sleep and a sleeping New() keep the caller's catch.
	var/caught = null
	try
		engine_probe_late_throw()
	catch (var/exception/A)
		caught = A.name
	engine_probe_row("catch_holds_across_sleep", caught == "late")
	caught = null
	try
		engine_probe_after_new()
	catch (var/exception/B)
		caught = B.name
	engine_probe_row("catch_holds_across_sleeping_new", caught == "after_new")

	// A check in a no-wait proc that slept escapes the catch.
	caught = null
	try
		engine_probe_nowait()
	catch (var/exception/C)
		caught = C.name
	sleep(3)
	engine_probe_row("nowait_check_escapes_catch", isnull(caught) && engine_probe_lost == 1)
	engine_probe_row("guard_keeps_nowait_failure", probe_guard_verdict() == "lost_nowait_check")

	// So does one in a spawned frame.
	probe_guard_failure = null
	caught = null
	try
		engine_probe_spawner()
		sleep(2)
	catch (var/exception/D)
		caught = D.name
	engine_probe_row("spawn_check_escapes_catch", isnull(caught) && engine_probe_lost == 2)
	engine_probe_row("guard_keeps_spawn_failure", probe_guard_verdict() == "lost_spawn_check")

	// A spawn() written inside the try block is worse: its throw lands in this
	// catch on the spawned thread, which then runs the rest of the proc again.
	var/reentered = 0
	try
		spawn(0)
			throw EXCEPTION("spawn_in_try")
		sleep(2)
	catch (var/exception/F)
		if (F.name == "spawn_in_try")
			engine_probe_reentries++
			return
	reentered = engine_probe_reentries
	engine_probe_row("spawn_in_try_reenters_catch", reentered == 1 && engine_probe_lost == 2)

	// The verdict also fails a run that never reached its end.
	probe_guard_failure = null
	engine_probe_row("guard_fails_unfinished_run", findtext(probe_guard_verdict(), "the run stopped after"))
	probe_guard_finish()
	engine_probe_row("guard_passes_finished_run", isnull(probe_guard_verdict()) && probe_guard_verdict("boom") == "boom")

/world/New()
	..()
	OpenPort("none")
	var/error = null
	try
		engine_probe_run()
	catch (var/exception/E)
		error = "[E.name] ([E.file]:[E.line])"
	var/failed = list()
	for (var/name in engine_probe_rows)
		if (!engine_probe_rows[name])
			failed += name
	text2file(json_encode(list("passed" = !error && !length(failed) && engine_probe_rows.len == 9, "error" = error, "failed" = failed, "rows" = engine_probe_rows, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
