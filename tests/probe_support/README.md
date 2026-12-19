# Probe support

Shared pieces for native probes (`tests/**/probe.dm` and friends).

## Dream Seeker clients: hidden desktop first

A runner that connects a real Dream Seeker client starts it through
`client_desktop.py`, never with a bare `subprocess.Popen`:

```python
import client_desktop                       # sys.path: tests/probe_support
client_desktop.add_arguments(parser)        # --client-desktop, --keep-client-cache
with client_desktop.ClientDesktop.from_args(args) as desk:
    client = desk.launch([str(byond_bin / 'dreamseeker.exe'), f'byond://127.0.0.1:{port}'])
    shot = desk.capture(client.pid, output / 'shots' / 'start.png')   # PNG + raw pixels
```

- The client opens on a hidden desktop of its own, so nothing appears on the
  maintainer's screen or takes focus. Captures use PrintWindow, which works
  there with hardware graphics on.
- Cleanup after every step: closing the `ClientDesktop` kills everything it
  launched (one kill-on-close Job), frees the desktop, and removes the folders
  Dream Seeker added under `Documents\BYOND\cache` during the step
  (`--keep-client-cache` keeps them).
- `--client-desktop auto` (default, or `CIV13_CLIENT_DESKTOP`) falls back to the
  visible desktop where a hidden one cannot be made; `hidden` fails instead;
  `visible` is the old behaviour.
- Whether hidden captures match visible ones on a machine:
  `py -3 tests/probe_support/client_desktop_check.py --byond-bin <bin>`
  (passed on the maintainer's PC 2026-12-19, BYOND 516.1690: identical colour mix).
- Screen recorders (ffmpeg `gdigrab`) and full-screen `BitBlt` timing see only
  the visible desktop. Those runners stay on it and are listed, with the
  reason, in `test_client_desktop.py`, which fails for any new runner that
  starts Dream Seeker directly.

The order for client evidence is in the
[verification guide](../../docs/agent-guides/verification/README.md#dream-seeker-client-windows).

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
