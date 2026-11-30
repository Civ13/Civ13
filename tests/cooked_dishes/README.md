# Cooked dishes tests

- `test_cooked_dishes.py`: offline source contracts (DME include, station rows on all four stations, dish art states exist in the reused icons, lazy global, shared defines, hooks in oven.dm, snacks.dm, cooked_meals.dm and preserves.dm). CI suite `cooked_dishes`.
- `probe.dm`: native probe of station dishes (grill, griddle, fryer, oven, campfire, subtypes, rotten food, crumbed chicken, salted meat, re-cooking), seasonings and garnishes, and the mood credit. Run with the pinned BYOND from `scripts/cloud_byond_setup.sh`:

```
python3 tests/ecology_spawning/run_linux.py . tests/cooked_dishes/probe.dm 300
```
