# Household fixtures on the mains

Code: `code/modules/1713/mains_fixtures.dm` (docs/mains-fixtures.md).

- `test_sources.py`: offline checks that the hooks into the sink, toilet,
  urinal, shower, tub, aqueduct and sewer code stay in place.
- `probe.dm`: native probe. Run with the pinned BYOND
  (`bash scripts/cloud_byond_setup.sh` once):

```bash
python3 tests/ecology_spawning/run_linux.py . tests/mains_fixtures/probe.dm 300
```
