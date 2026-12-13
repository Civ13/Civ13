# AC/DC current on the cable grid

```
bash scripts/cloud_byond_setup.sh   # once per container
python3 tests/ecology_spawning/run_linux.py . tests/power_current/probe.dm 300
```

Builds the full game without maps or startup, adds `probe.dm` and runs it
headless. Checked: a run with a dynamo engine and a larger alternator engine
carries AC, only the AC engine supplies, the DC engine is reported idle and is
not billed; an either-kind lamp runs, a DC-only load is refused without
counting as a shortage; swapping the engine to a dynamo makes the grid DC and
the DC load runs; swapping back drops its reservation at once. A rotary
converter between an AC run and a DC run cuts the link between its cables,
finds its input behind it, offers a standing output, follows a DC load's
demand, bills the feeding engine for output over efficiency, and stops with a
reason when its input carries the wrong kind. A reversed motor-generator set
turns DC into AC. A lead-acid bank idles and does not charge on an AC grid; a
lithium-ion bank adds to it.

Not covered: a connected client using the verbs, the once-a-second scheduler
(the probe calls `settle_generation` itself) and save/load.
