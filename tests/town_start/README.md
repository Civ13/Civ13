# Starting near a town

New characters may start near a settlement of Village rank or higher, and the
world heartbeat lists those towns for the Discord bot
(`code/modules/provinces/province_town_start.dm`, docs/provinces.md,
"Starting near a town").

- `test_town_start.py`: offline source contracts. CI suite `town_start`.
- `tests/gaia_spawn/test_spawn.py` covers where it sits in the start order.
- `probe.dm`: native probe of the offered towns, their order, the start tile,
  re-checking at character creation and the heartbeat field:

```
python3 tests/ecology_spawning/run_linux.py . tests/town_start/probe.dm 300
```
