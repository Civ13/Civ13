# Saveable types built the way a load builds them

`python3 tests/load_construction/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and constructs every saveable
`/datum` type on a 40x40x1 world, the way `Load_Entry` does. Atoms use
`new type(loc)` while `persistence_saved_atom_construction` is set, and other
datums use `new type()`.

A constructor that throws aborts the whole import, as the vending product
record did on Gaia on 2026-11-05 (#3681). A constructor that keeps
rescheduling itself in the same tick, such as a spawner with `timer = 0`,
stalls the server.

Each atom type is built four times, each build from its own seed derived from
the type path, after the loader's omitted-offset reset. A scalar field that any
build moved off its default and that differs between builds is restore drift
(two builds missed a coin flip such as `female = prob(50)` half the time): the saver omits a field at its default, so that object would come back
with a fresh random value on every load. Move the work into
`on_runtime_spawn()` (see `code/modules/persistence/restore_contract.dm`).

The run fails in any of these cases:

- a type fails that `known_failures.txt` does not list;
- a listed type now constructs cleanly (remove it from the list);
- a type/field pair drifts that `known_drift.txt` does not list, or a listed
  pair no longer drifts (remove it);
- the sweep does not finish within `--timeout` seconds.

Ordinary CI on the public Civ13 repository runs the sweep in its dedicated
job alongside game compilation. Private/fork and manual workflows use the
build-job fallback instead, never both. Every complete run compares the ordered
roster from the compiled game against its constructor results.

Use `--shards 2` or `--shards 3` to sweep disjoint ranges with isolated daemons
from the same compile. Ordinary public PRs use three daemons. Master pushes,
extensive runs, and private/fork fallback keep the single, uninterrupted
shared-state sweep. To compare layouts, dispatch **CI** with
`load_construction_benchmark` enabled, a full comparison-base SHA, and the
candidate branch. This runs all three layouts on one standard hosted runner
and retains timing and coverage evidence. Every layout must complete each
compiled type exactly once and match the known failures and drift.

To validate one layout alongside the restore-offsets and vehicle-names negative
controls, dispatch **CI** with `load_construction_control_shards` set to its
daemon count. The zero-timer canary is independent of layout. Dispatch with
`load_construction_control_shards=canary` to check only the exact fixed and
mutated versions of Professor Snip's callback, without the other controls.

Progress lines in the evidence `runtime.log` (one every 200 types) narrow a
stall down. Use `--range START STOP` to bisect it.

Negative controls each revert one fix and must fail:

- `--zero-timer-canary` reaches and completes only the Professor Snip spawner.
  `--negative-control zero-timer` must reach that same constructor but never
  complete it. A slow sweep, startup, or shutdown is not the defect.
- `--negative-control vehicle-names` runs out of Soviet vehicle names.
- `--negative-control restore-offsets` disables the loader's offset reset and
  reports new drift.

[The same-build reference run](https://github.com/Civ13/Civ13/actions/runs/46185725468)
took 493.7 seconds serial, 299.0 with two daemons, and 233.2 with three, excluding
the shared 25.9-second fixture compile. These are measured fixture timings,
not end-to-end PR check durations. The sweep only covers construction.
Field restoration and `after_load` are covered by the world save tests and the
focused load probes, such as `tests/vending_load`.
