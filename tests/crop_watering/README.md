# Crop watering

Crops need watering once or twice a season (`code/modules/1713/crop_watering.dm`).

- Offline source contracts: `python3 -B -m unittest tests/crop_watering/test_source.py`
- Native probe (pinned BYOND from `scripts/cloud_byond_setup.sh`):
  `python3 tests/ecology_spawning/run_linux.py . tests/crop_watering/probe.dm`
