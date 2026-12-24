# Boiling a pot on a brazier

- `test_brazier_boil.py`: offline source contracts. CI suite `brazier_boil`.
- `probe.dm`: native probe. On every brazier, the potbelly stove and the iron furnace it sets a clay pot of bad water on through the normal click, lights the fire and waits for it to boil, sets one on a lit fire, takes one off, and tries a full and an empty mug. Run with the pinned BYOND from `scripts/cloud_byond_setup.sh`:

```
python3 tests/ecology_spawning/run_linux.py . tests/brazier_boil/probe.dm 300
```
