# How modular vehicles are drawn

```bash
python3 tests/ecology_spawning/run_linux.py . tests/vehicle_looks/probe.dm 300
python3 tests/sprites/create_car_bodies.py --check
python3 tests/sprites/create_special_bodies.py --check
python3 tests/sprites/create_armour_bodies.py --check
python3 tests/sprites/create_aircraft_skins.py --check
python3 tests/sprites/create_airframe_fittings.py --check
python3 tests/sprites/create_airframe_damage.py --check
python3 tests/sprites/create_boat_hulls.py --check
python3 tests/sprites/create_boat_frames.py --check
python3 tests/sprites/create_license_plates.py --check
```

The probe runs `modular_vehicles/vehicle_body_art.dm`, `vehicle_armour_art.dm`, `aircraft/aircraft_skin.dm` and `ships/hull_shape.dm` in the shared fixture:

- **Cars:** every works car and truck is one whole body in all four headings, from pictures that exist; a car with a frame missing goes back to plain walls until it is mended.
- **Buses, special trucks, rovers, traction engine:** each gets its own body, a project in the workshop too; the traction engine draws her own plates and wheels; a covered bus has her upper storey over her riders, and only a rider upstairs sees the deck.
- **Tanks, carriers, half-tracks:** every premade one is one hull in all four headings, with a picture for each part inside and out; tracks run, stop and break; a tank with a frame missing gets plain frames back. A driver stays in the seat as she comes round, and it is drawn further in by the near and the far wall.
- **Planes:** every hangar model has a picture for every section after each quarter turn, and gliders, twins, jets and bombers get theirs.
- **Turned views and leaning:** nothing on a car, bus, tank, plane or boat hangs on a pixel offset or on an offset in its transform, so it all stays on when the player's view is turned (bow-up at sea, Free View) and when the vehicle leans through a turn. `placed_pictures.dm` says how such a picture is placed.
- **Free View and the tilted (2.5D) view:** roofs, turrets and the biggest tank hulls turn with the ground, each once and about its own tile, and the player's own pictures come back afterwards; what is under a roof is not drawn through it.
- **Boats:** decks one to nine tiles wide, square or stepped at the bow, ask only for hull pieces in the sheet; the hull hangs from the outer deck tiles and is no object on the water; a side shot through shows its hole; a frame taken off leaves the hull behind.

The `--check` runs fail when a sheet no longer matches the script that draws it.

Not covered: how it looks. Look at it in Dream Seeker.
