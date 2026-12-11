# Local vehicle level shifts

Run the offline suite:

```sh
python3 scripts/ci_baseline.py unit --suite vehicle_level_shift --output /tmp/vehicle-level-shift.json
```

`test_shift.py` projects the shared native load-transfer utility, the axis
wrapper, its aircraft and submarine callers, and guard cleanup into a small
movement model. A frozen original provides differential checks for successful
boundary and offset cases; the new tests deliberately differ when a move
refuses, a movement hook retires an admitted participant, or an exception
interrupts the move. These checks are not native BYOND evidence.

The machine supplies its own ordered list of top-level riders, parts, and
cargo and the destination of each. Containers move without detaching their
contents. A successful transfer is reported only if the whole load still
occupies its planned destinations. On failure the helper tries to return
relocated survivors under the existing persistence and movement guards; it
cannot resurrect objects removed by engine hooks or guarantee rollback when
a guard itself disallows it. Aircraft flight policy and submarine depth and
ballast policy remain in their respective callers. Setup and bookkeeping are
never persisted as part of the helper.

Native coverage runs through the aircraft fixture
(`tests/aircraft/level_shift.dm`) and the lift fixture (`tests/lifts/probe.dm`).
The lift fixture also exercises checked placement between shared-grid floors
and reloading a parked freight lift, loaded cart, and loose cargo from actual
save entries. A connected client and a production-world save are separate
verification.
