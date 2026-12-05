# Spirit observe tests

- `test_spirit_observe.py`, `test_spirit_hud.py`: offline source contracts for spirits on persistent worlds (limited sight, local hearing, haunt targets, walls and doors, the HUD, and a dead body's movement keys releasing the spirit before any crawl or posture check). CI suite `spirit_observe`.
- `probe.dm`: native probe of a bound spirit's drifting steps (off the body's tile, walls and closed doors, the 15-tile leash). Run with the pinned BYOND from `scripts/cloud_byond_setup.sh`:

```
python3 tests/ecology_spawning/run_linux.py . tests/spirit_observe/probe.dm 120
```
