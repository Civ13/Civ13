# Free view

A view each player can turn to any angle (`code/modules/free_view/`).

```bash
python3 tests/ecology_spawning/run_linux.py . tests/free_view/probe.dm 200
python3 tests/ecology_spawning/run_linux.py . tests/free_view/tilt_probe.dm 200
```

The probe has no client, so it checks the parts that need none: what lies and what stands, which pictures lean with a deck, how a view
goes round with a ship, the angles and matrices, the depth order and the held movement keys. How a turned view is drawn is seen in a real Dream Seeker only.

`tilt_probe.dm` does the same for the tilted (2.5D) view: that a wall's side, a table's top and a person's feet meet the
ground at every angle, the drawing order, which furniture has a shape, that a straight wall is cut away as a whole, and that hills
bend the ground to the right place and the pointer finds the tile drawn under it.

Vehicles in both views are checked by `tests/vehicle_looks/probe.dm`.

`hall_rate.dm` is a measurement, not a check: it turns one real client's view in the concert hall (`maps/WIP/rave_venue.dmm`),
flat and tilted, empty and with 120 dancers, and writes what the server spent to `rate.txt`. On Windows, `hall_rate.py` builds
it, runs it with a Dream Seeker kept off the screen and counts the frames that client draws in each phase:

```bash
py -3 tests/free_view/hall_rate.py --byond-bin "C:\Program Files (x86)\BYOND\bin" --output <new folder>
```

Where the BYOND hub can't be reached, DreamDaemon may drop the client; let `hub.byond.com` resolve to an address that answers.
