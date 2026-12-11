# Clay workshop floor probe

Run with the pinned BYOND build.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/clay_lime_fire/floor_probe.dm 180
```

The headless probe selects the real clay cup and cement brick recipes and runs their timed production. It checks the exact inputs and outputs on the ground, on a loft with a pile below it, and aboard an airship above a ground pile. The nearly full loft pile also checks that overflow creates a reachable pile on the same floor.
