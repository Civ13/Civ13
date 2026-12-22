# How modular cars and boats are drawn

```bash
python3 tests/ecology_spawning/run_linux.py . tests/vehicle_looks/probe.dm 300
python3 tests/sprites/create_car_bodies.py --check
python3 tests/sprites/create_boat_hulls.py --check
python3 tests/sprites/create_boat_frames.py --check
```

The probe runs `modular_vehicles/vehicle_body_art.dm` and `ships/hull_shape.dm` in the shared fixture:

- **Cars:** every works car and truck is one whole body in all four headings, from pictures that exist; a car with a frame missing goes back to plain walls until it is mended.
- **Boats:** decks one to nine tiles wide, square or stepped at the bow, ask only for hull pieces in the sheet; the hull hangs from the outer deck tiles and is no object on the water; a side shot through shows its hole; a frame taken off leaves the hull behind.

The `--check` runs fail when a sheet no longer matches the script that draws it.

Not covered: how it looks. Look at it in Dream Seeker.
