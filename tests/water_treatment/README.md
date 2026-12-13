# Water storage and treatment

Code: `code/modules/1713/water_treatment.dm` (docs/water-treatment.md).

- `test_sources.py`: offline checks for the hooks, recipes, research gates and sprites.
- `probe.dm`: native probe (`bash scripts/cloud_byond_setup.sh` once):

```bash
python3 tests/ecology_spawning/run_linux.py . tests/water_treatment/probe.dm 300
```
