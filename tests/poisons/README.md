# Poison tests

- `test_poisons.py`: offline source contracts (coating hooks, no bullet coatings, DME include, sprite states and generator, poisons are toxins, verified-only preparation, plant climates, curare cap, farmed poison crops, kept snakes and frogs). CI suite `poisons`.
- `probe.dm`: native probe of dose timing (no lethal dose kills in under two minutes), curare's capped collapse and resistance, swallowed curare and venom, lab naming, verified-only steeping, strychnos in water and spirits, poison plant seeding weights, farmed poison crops (seeds from wild patches, every crop's stages and harvest, death caps as mushrooms, no poison seeds from wild bushes), kept snakes and frogs (hook and box, venom from fed snakes, terrarium watering, frog poison, die-off and breeding, verified-only milking and wiping), and weapon coatings (capacities, no bullets, verified-only, armour, three-hit blades, drying, arrow coatings reaching the projectile and surviving a load). Run with the pinned BYOND from `scripts/cloud_byond_setup.sh`:

```
python3 tests/ecology_spawning/run_linux.py . tests/poisons/probe.dm 300
```
