# Canopies Test Suite (`tests/canopies/`)

Covers framed canopies, ship deck canopies (`/obj/structure/canopy/ship` subtypes), staked and pole ground canopies (`/obj/structure/canopy_stake`, `/obj/structure/canopy_pole`, `/obj/structure/canopy_rope`, `/obj/structure/canopy/staked` subtypes), and ship roof removal upper-deck teardown (`hull_storey_roof_drop`).

## Offline checks

```bash
python3 -m unittest tests/canopies/test_canopies.py
python3 tests/sprites/create_canopies.py --check
```

## Native headless DreamDaemon probe

```bash
python3 tests/canopies/run.py
```
