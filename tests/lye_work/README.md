# Lye work tests

- `test_lye_work.py`: offline source contracts (DME include, hooks and their order, registry rows, sprites). CI suite `lye_work`.
- `probe.dm`: native probe of soaking hides and food, boiling paper fibre and pressing paper, bleaching and dyeing garments, washing with lye and the retting trough. Run with the pinned BYOND from `scripts/cloud_byond_setup.sh`:

```
python3 tests/ecology_spawning/run_linux.py . tests/lye_work/probe.dm 300
```
