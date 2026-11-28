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

CI runs the sweep in the build job on every change that compiles the game, and
its three negative controls when the suite is introduced or extensive
regressions are requested. Every complete run verifies an ordered roster of
saveable types from the compiled game against the constructor results.

Use `--shards 2` or `--shards 3` to sweep disjoint ranges with isolated daemons
from the same compile. CI pulls run the serial layout by default. To compare
layouts, dispatch **CI** with `load_construction_benchmark` enabled, a full
comparison-base SHA, and the candidate branch. This runs all three layouts on
one standard hosted runner and retains timings and coverage evidence. Each
compiled type must complete exactly once per layout, with the same known
failures and drift; the three serial defect controls still run. To recheck only
one layout and its controls, dispatch with `load_construction_control_shards`
set to its daemon count instead. Before making a layout the ordinary PR default,
all three controls must detect their injected defect in that layout too.

Progress lines in the evidence `runtime.log` (one every 200 types) narrow a
stall down. Use `--range START STOP` to bisect it.

Negative controls each revert one fix and must fail:

- `--negative-control zero-timer` stalls on the Professor Snip spawner.
- `--negative-control vehicle-names` runs out of Soviet vehicle names.
- `--negative-control restore-offsets` disables the loader's offset reset and
  reports new drift.

The sweep takes about a minute after compilation. It only covers construction.
Field restoration and `after_load` are covered by the world save tests and the
focused load probes, such as `tests/vending_load`.
