# Tank crew instruments

Every crew seat of a modular vehicle puts up a small instrument panel in the
corner the driving buttons use. The panel goes away when its owner gets up,
moves to another seat or is knocked out.

Code: `code/modules/1713/machinery/modular_vehicles/tank_crew_hud.dm` works
out the station and the reading; `code/_onclick/hud/hud_tanks.dm` holds the
tiles; `code/__defines/tank_crew.dm` the shared defines. Art:
`icons/mob/screen/tank.dmi`, drawn by `tests/sprites/create_tank_crew_hud.py`
(`--check`, `--preview <png>`).

## Stations

| Station | Seat | Tiles (columns 13-15, rows from the top) |
| --- | --- | --- |
| Driver | driver's seat of a car, truck, APC or tank (not aircraft, which have their own row) | under the driving buttons: fuel, hull, engine; notes below |
| Gunner | gunner's seat of a turret | traverse left, bearing, traverse right; range down, range, range up; switch weapon, breech, fire; notes below |
| Loader | loader's seat | breech; notes below |
| Commander | commander's seat | bearing, hull, crew; fuel, breech, engine; notes below |

- **Fuel:** what is left in the engine's tank, with the percentage.
- **Hull:** the hull seen from above, nose up. Each side shows its worst wall:
  green, amber, red, or black with a crack when breached. A broken track or
  wheel shows on its side.
- **Engine:** lamp off, green when running (with the gear: N, F1-F3, R1-R3),
  red when broken.
- **Bearing:** where the gun points against the hull's nose, in 16 steps.
- **Range:** the aim distance in tiles. It stays between 5 and the selected
  weapon's reach: a cannon's `maxrange`, or `TURRET_GUN_AIM_DISTANCE` (30)
  for a gun.
- **Breech:** green with a round in, red when empty, amber while the
  autoloader works. Clicking it (gunner or loader) takes the round out; for an
  autoloader the gunner clears and reloads it from a rack within reach.
- **Crew:** a lamp for each seat (D, G, L, C): dark when nobody sits there,
  green when crewed, red when the crewman is down.
- **Notes:** the weapon and its load for gunner and loader (the loader also
  counts the rounds in racks within reach), and warnings for driver and
  commander: broken or missing engine, fuel low or empty, tracks out,
  breached sides, engine off, and for the commander a crewman down and the
  gun's bearing and range.

Every station also has a display button (12,15; 13,15 for the loader) that
opens the station's pop-out crew displays, see [Vehicle displays](vehicle-mfd.md).

The gunner's buttons work the same controls as the keys and the weapons panel:
traverse moves the gun 15 degrees, range one tile, fire shoots once (one burst
for a gun). They answer only the seated, conscious gunner and follow the
vehicle's lock on its guns (`vehicle_fitting_refusal`).

Panels redraw on each life tick; the turret redraws its crew's panels shortly
after it turns, is aimed, fires or is loaded (`tank_hud_poke()`, batched by a
timer).

## Turret fixes made with the panel

- The weapons panel only answers the gunner in the seat.
- Its breech button said "Load" but only ever unloaded a hand-loaded gun; it
  now says "Unload", or "Reload" for an autoloader, and an empty cannon says
  how to load it.
- The aim range had no upper limit: holding the range key ran it up without
  end, drawing an aiming dot on every tile.
- A trigger pulled with no weapon selected stayed held, so the turret never
  fired again.
- The commander's seat was typed as a loader's seat.

Tests: `tests/siege_engines/test_tank_crew_hud.py` (source contracts and the
sprite sheet check) and the native probe `tests/vehicle_papers/tank_crew_probe.dm`.
