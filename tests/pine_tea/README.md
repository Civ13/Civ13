# Pine bark tea tests

- `test_pine_tea.py`: offline source contracts (DME include, sprite state, the pine knife hook, the strip verb, oven, wooden-mug and handbook hooks, the treatment matrix entry, unique reagent ids, no `spawn`). CI suite `pine_tea`.
- `probe.dm`: native probe of stripping a pine with a knife or by hand (harm intent, knife only, rest time, dead pines, broadleaf trees), putting needles in a pot, brewing in a pot and a wooden mug, and the tea's capped vitamins and the handbook's scurvy lines. Run with the pinned BYOND from `scripts/cloud_byond_setup.sh`:

```
python3 tests/ecology_spawning/run_linux.py . tests/pine_tea/probe.dm 300
```
