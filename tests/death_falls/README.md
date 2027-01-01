# Falls of people who are struck down

`docs/death-falls.md` says how they work.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/death_falls/probe.dm 300
```

The probe runs the real game code headless: where a blow is noted, a real blast around its source, 24 people shot the
same way, a hill, a wall, the pose as still overlays, saving, undressing, getting up, a bed, the switch, and what 1, 50
and 200 bodies cost. `measured` in `result.json` holds the numbers; `own_falls` 0 is the one old fall for comparison.

With an empty file `falls.flag` beside the world it also writes `view_*.json`, dumps that byond-devtools draws
(`cli.js ingame --root . --dump view_shots.json --out shots.png`). That is what the server says bodies look like, not a
capture of Dream Seeker. The falls themselves are checked in civ13-core's smoke test (`smoke_falls()`).
