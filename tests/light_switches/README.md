# Light switches

```
bash scripts/cloud_byond_setup.sh   # once per container
python3 tests/ecology_spawning/run_linux.py . tests/light_switches/probe.dm 300
```

Builds the full game without maps or startup, adds `probe.dm` and runs it
headless against `code/modules/1713/light_switches.dm`. Checked outdoors: a
switch is drawn onto its wall side, works the electric lights within five tiles
and not one farther off, turns them all on, and a second switch that sees one
of them on turns them all off (two-way switching). A switch with no lights in
reach does nothing. The sprite states exist. The closed-room case uses
`room_description_tiles` (room_descriptions.dm), covered by its own tests.
