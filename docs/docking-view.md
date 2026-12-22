# The docking view

`code/modules/space/docking_view.dm` (readings and orders) and
`docking_view_page.dm` (the window). An instrument for the last few metres in
orbit, for whoever flies a module pod or stands at a spacecraft's orbital helm.
A tile is a metre, so 32 pixels of drift a second read as one metre a second.

## Opening it

- **Module pod**: use the pod (clamped to its hull or standing beside it), or
  steer it from an orbit console or the station steward. The view replaces the
  old RCS menu. It closes when the viewer lets go, walks off or passes out.
- **Spacecraft**: the orbital helm's **Docking view** order, while she lies off
  a station, the beacon or a site (in the lanes there is nothing to dock with).

## What it reads

| Reading | Pod | Spacecraft |
| --- | --- | --- |
| Measured from | the pod's centre | the chosen outer hatch |
| Measured to | a free docking site: the tile one module pitch out from a core | the tile outside a docking port's hatch |
| Range, east, north | metres, to the hundredth | whole tiles |
| Closing | the share of the drift that shrinks the range, m/s | her thruster pace while a tile is still to run |
| Heading | degrees, with the error to the nearest of the four sides | fixed |
| Propellant | RCS tank | thruster tank, with the cost of a tile |

The scope is drawn north up and centred on the pod or the hatch: hull and deck
as the server last read them (every two seconds, and at once when another site
or hatch is picked), pods and satellites at their own angles, the dock box, a
dotted lead to it and a line for the next four seconds of drift (for a ship,
the tiles her thrusters still have to run). A target beyond the scope is an
arrow on its rim. The range switches between 4, 8 and 16 m by itself, or by
clicking it.

## Lamps

Every lamp lit means the dock is allowed; the fault of the first dark lamp is
written under them.

- Pod: REST, SQUARE, ON TILE, LINED UP, STEADY (the station's attitude) and
  CLEAR (nothing where the hull unfolds). They are the conditions of
  `dock_refusal()`, read one by one by `docking_lamps()`; the hard dock itself
  is still done with a wrench.
- Spacecraft: REST, FACING (her hatch faces the port's), LINED UP (her hatch
  stands on the tile against the port), WELCOME and STEADY.

## Thrusters

The buttons call the pod's and the helm's own procs, so party checks, costs and
refusals are theirs. A pod pushes north, east, south or west along the plane
or ahead (a key press of thrust, or a quarter of it with FINE), turns by 15 or
1 degree, squares up, turns to a typed heading and brakes. A spacecraft moves
one tile a press. Arrow keys or WASD push; on a pod Q and E turn, the space bar
brakes and F switches fine pushes.

## The instrument panel

`code/_onclick/hud/hud_orbit.dm` puts the same figures on the HUD, in the
corner the vehicle buttons use, with no window open:

- **At the orbital helm** (beside it and facing it, or on its tile):
  propellant dial, range to the nearest port, the state of her thrusters, a
  docking lamp (red, amber once half the lamps are lit, green when all are), a
  thruster button for each of the four ways (a tile a press) and a button that
  opens the docking view.
- **Clamped to a module pod**: propellant, a compass with her nose in green
  and her drift in amber, range to the nearest site, the docking lamp, and
  buttons to push ahead, turn left and right, brake and open the docking view.

Under the tiles a few lines of text give the offset to the dock box, the first
thing still wrong, the drift and any warning. Sprites:
`icons/mob/screen/orbit_panel.dmi`, drawn by
`tests/sprites/create_orbit_panel_hud.py`; the dial, turn buttons and range
window are the tank panel's.

## Guidance and the autopilot

At a port with a lit docking beacon (`docs/space-traffic.md`) the view also
draws the beacon's corridor, a needle for the centre line, a gauge of the
closing speed with the safe speed marked, and TOO FAST or OFF CORRIDOR.

A spacecraft's thrusters have three paces, 2, 1 and 0.5 metres a second: the
pace button or F picks the next. AUTODOCK (P) hands her to the autopilot, which
flies in and hard docks, or undocks and flies out. Any other order but the
pace takes her back.

## Hard docking a ship

`code/modules/space/spacecraft_docking.dm`. A spacecraft lying with an outer
hatch on the tile outside a docking port's hatch, facing it (every lamp of her
docking view lit), can latch on:

- **Hard dock** from her helm's orders or the HARD DOCK button in her docking
  view. She must be at rest, the port must welcome her party, and the station
  must be steady enough to take ships.
- While latched the two hatches are a sealed collar: neither is a breach when
  open, and with both open the two modules share their air. Crews walk across
  without suits or the ferry. The port's bars still stop anyone crossing.
- A latched ship cannot fire her thrusters or leave for the lanes.
- **Undock** from the same order or button, or the station's owners pick
  "Release the docked ship" at the port. Both hatches of the collar must be
  shut first.

The latch is saved on the port (`latched`). If the hatch against it is gone,
the latch is open again.

## Tests

`tests/orbit_world/spacecraft_docking_probe.dm` covers hard docking.

`tests/orbit_world/docking_view_probe.dm` (see `tests/orbit_world/README.md`). `tests/orbit_world/orbit_panel_probe.dm` covers the panel.
