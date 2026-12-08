# Probe support

Shared pieces for native probes (`tests/**/probe.dm` and friends).

## When a failed check gets lost

A probe's checks usually `throw`, and its `world/New` catches the throw and
writes FAIL. On the pinned engine that catch holds across sleeps in the run
itself: `sleep()`, `do_after`, a `New()` that sleeps. It does not hold for a
check that runs, after a sleep, in:

- a `spawn()` block,
- a proc with `set waitfor = FALSE`,
- a game callback (a scheduler process, timer or event handler).

That throw goes to `world/Error`, and the run can still write PASS. A `spawn()`
written inside a `try` block is worse: its throw lands in that `catch` on the
spawned thread, which then runs the rest of the proc a second time.
`engine_probe.dm` pins all of this; `run.py` runs it in a few seconds without
the game:

```bash
python3 tests/probe_support/run.py --byond-bin ~/byond-<pin>/byond/bin
```

## probe_guard.dm

Include it from a probe with a relative path; a runner that stages only its own
folder (`git archive ... tests/<area>`) must stage `tests/probe_support` too.

```dm
#include "../probe_support/probe_guard.dm"

/proc/my_probe_assert(ok, label)
	return probe_guard_check(ok, label)    // records the first failure, then throws

/world/New()
	var/error = null
	try
		my_probe_run()                        // ends with probe_guard_finish()
	catch (var/exception/E)
		error = "[E.name] ([E.file]:[E.line])"
	error = probe_guard_verdict(error)       // also fails a run that never finished
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	del(world)
```

Call `probe_guard_fail(label)` for a failure seen in a spawned frame or
callback without throwing, and from a `world/Error` override that should fail
the run. See `tests/storey_plan/probe.dm`.

## The lint

`test_late_failures.py` scans every probe for a spawn block or no-wait proc
that can reach an uncaught throw without ending the run itself, and for a
`spawn()` inside a `try`. A file whose `world/Error` records errors is safe from
the first kind. It cannot see game callbacks: a check inside an override the
game calls from its scheduler needs `probe_guard_fail` or a recording
`world/Error`.

`tests/ecology_spawning/run_linux.py` accepts either `result.json`
(`{"failures": 0, ...}`) or a storey_plan style `result.txt` line.
