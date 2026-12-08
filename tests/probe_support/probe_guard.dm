// Shared result guard for native probes.
//
// A probe's checks usually throw, and its world/New catches the throw and
// writes FAIL. On the pinned engine that catch holds across sleeps in the run
// (sleep, do_after, a New() that sleeps), but not for a check that runs in a
// spawn() block, a proc with `set waitfor = FALSE`, or a game callback
// (scheduler process, timer, event) that has slept: that throw goes to
// world/Error and the run can still write PASS. engine_probe.dm pins this.
//
// probe_guard_check() records the first failure before it throws, so the
// verdict sees it from any frame, and probe_guard_verdict() also fails a run
// that never called probe_guard_finish(). Include it with a path relative to
// the probe, e.g. #include "../probe_support/probe_guard.dm"; runners that
// stage only their own folder must stage tests/probe_support too.
//
// Globals start at constants so they add nothing to the world's global
// initialiser (civ13-global-init-limit).

var/global/probe_guard_checks = 0
var/global/probe_guard_failure = null
var/global/probe_guard_finished = FALSE

/proc/probe_guard_check(ok, label)
	probe_guard_checks++
	if (!ok)
		probe_guard_fail(label)
		throw EXCEPTION("[label]")
	return TRUE

// Records a failure without throwing: for checks in a spawned frame or a
// callback, and for world/Error overrides that should fail the run.
/proc/probe_guard_fail(label)
	if (isnull(probe_guard_failure))
		probe_guard_failure = "[label]"

/proc/probe_guard_finish()
	probe_guard_finished = TRUE

// The run's verdict: null when it passed, otherwise why it failed. caught is
// the text of an exception the caller's catch saw, if any.
/proc/probe_guard_verdict(caught = null)
	if (!isnull(probe_guard_failure))
		return probe_guard_failure
	if (caught)
		return "[caught]"
	if (!probe_guard_finished)
		return "the run stopped after [probe_guard_checks] checks"
	return null
