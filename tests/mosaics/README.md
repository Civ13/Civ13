# Mosaics

Trays of tesserae are designed in the painting editor and set into a floor,
one tile up to 5x5 (`code/modules/1713/mosaics.dm`, docs/mosaics.md).

- `test_mosaics.py`: offline contracts: sizes, recipes, research, the home and
  mood hooks, and that every state the code draws is in `icons/obj/mosaics.dmi`.
  CI suite `mosaics`.
- `probe.dm`: native probe of the footprint, the drawn icon, cover and art
  rules and lifting:

```
python3 tests/ecology_spawning/run_linux.py . tests/mosaics/probe.dm 300
```
