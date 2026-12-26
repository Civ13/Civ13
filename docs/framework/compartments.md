# Room compartments and hull construction

Game-neutral pieces a map turns on through its map settings.

## Open space (`code/modules/space/orbit_eva.dm`)

`/obj/map_metadata/proc/open_space_eva()` answers FALSE by default. A map that
answers TRUE gets orbit's spacewalks on its vacuum (`/turf/floor/space/orbit`):
push-off drift, handholds (anything anchored or dense, trusses, lattices),
tethers and magboots. Breathing and cold need no switch; the vacuum turf
answers them on any map. `open_space_eva()` is the global check.

## Rooms (`code/modules/compartments/compartments.dm`)

`/obj/map_metadata/proc/room_compartments()` answers FALSE by default. When
TRUE, every room is one air pocket with one habitat ledger:

- `compartment_at(turf)` finds the room the first time a tile is asked
  (breathing asks every life tick), so nothing scans at start;
- a room is bounded by walls, closed doors and full windows; thin windows close
  only their edge; vacuum next to a room tile is a breach;
- a barrier change (`power_point_barrier_changed`, called by doors, windows,
  structures and `ChangeTurf`) is gathered and settled next tick by
  `compartment_flush()`: the rooms there are dissolved, and each room found
  again takes the share of air each of its tiles held in its old room (a tile
  that was in no room brings none, so a wall knocked through spreads the air;
  a room none of whose tiles held air, such as a deck just laid, starts fresh);
- nothing ticks: a room keeps `settled_at`, and `air()` settles leaking and
  cooling since then in one exponential step whenever anyone reads it;
  `compartment_breath()` takes each breath's oxygen during the breath a person
  already takes (`outside_exposure_step`);
- a room found with a breach sets one wake for when its pressure will cross
  the fire-door line (`compartment_shutter_wake`), so shutters still close when
  nobody reads the air;
- `/turf/proc/outside_air_breathable` and `outside_ambient_c` answer from the
  room, so suffocation, pressure suits and cold work unchanged.

### Storeys

A room is a set of cells: a tile on a storey (`loft_storeys.dm`). The ground
storey's cell is the turf; a cell above it is a loft floor piece on that tile.

- `compartment_at(turf, storey)` and `compartment_of(atom)` (the atom's own
  storey); `compartment_get/put(turf, storey)` read and record a cell's room
  without searching (the ground in `turf.compartment`, other storeys in
  `turf.compartment_storeys`);
- walls, shut doors and windows close a cell only on their own storey
  (`storey_fitting`); a loft wall closes its cell;
- where a storey has no floor piece, air drops to the first floor below
  (`compartment_landing`), so a hole in a deck joins the room above to the
  room below, and a hole down to open space vents it;
- a rooftop (`/obj/structure/loft/built/roof_top`) is vacuum where
  `open_space_eva()` holds;
- a loft piece built or removed (`loft_register`/`loft_unregister`) is a
  barrier change;
- breathing and temperature take the breather's storey
  (`compartment_breathable(storey)`, `outside_air_breathable(breather)`);
  air over a hole is the air it drops into.

Not yet: saving room air (the persistent station server).

### Rooms on a barren world

On a map that turns `room_compartments()` on, open barren ground
(`barren_open_ground()`) is vacuum (`/turf/proc/compartment_vacuum()`), and so
is a printed floor without a roof (`/turf/floor/printed`, whose
`compartment_needs_roof()` has a roof coming or going report a barrier change).
Every floor out in the open on such a map has to answer `barren_open_ground()`.

- `/obj/map_metadata/proc/rooms_outside_c()` is what a room cools towards: the
  surface (`barren_ambient_c()`) on a barren world and on a map whose rooms
  start empty, else open space.
- `/obj/map_metadata/proc/rooms_start_aired()` answers TRUE by default. Where
  it answers FALSE a room found for the first time holds nothing until a
  machine fills it, and its alarms stay quiet until it has held good air.

## The Loom and printed rooms (`code/modules/landing_party/`)

`/obj/structure/print_loom` prints floor, wall, window, hatch and roof pieces
and an air unit out of sand, stone and metal (`loom.dm`); the pieces are carried
and set down by hand (`loom_pieces.dm`) and become the room (`loom_room.dm`).
`/obj/structure/life_support/air_unit` (`loom_air.dm`) fills the room it stands
in. `room_leaks(turf, storey)` lists the open places of a room, nearest first,
with what is missing at each. `loom_starting_stock(turf)` puts down about half
of the feed a room of three by three tiles takes.

`python3 tests/ecology_spawning/run_linux.py . tests/loom/probe.dm 400` prints,
builds, fills, opens and breaks such a room. The pictures come from
`tests/sprites/create_loom.py`.

## Life support in rooms

The habitat module machines (`/obj/structure/life_support`: electrolyser,
CO2 scrubber, heater, water recycler, oxygen reclaimer) also work on a room's
air. A room finds its units the first time it settles (`room_machines()`,
skipping units a habitat module runs) and runs them inside `settle()` over the
time since it was last read, in steps of about 10 seconds and at most 30 steps
at once, so a long quiet span costs a handful of calls. Breaches leak inside
each step, so what the units make leaks as it would have. A water recycler in a
room counts the living people in the room and tops up the room's electrolysers.
Building, unbolting or
removing a unit (`New`, `anchor_changed`, `Destroy` in `habitat_modules.dm`)
calls `compartment_machine_changed(turf, unit)`: the room settles up to now
with the old units (a unit being unbolted or removed is passed in, so it still
works that time while it stands and draws power), then looks for its units
again.

## Hull construction (`code/modules/hull_construction/hull_construction.dm`)

Staged building for any map with rooms or open space:

| From | Use | Gives |
| --- | --- | --- |
| vacuum | 1 metal rod | lattice (a handhold) |
| lattice | 1 steel sheet | plating |
| plating | crowbar (open-space maps) | lattice and the sheet back |
| plating | 2 steel sheets | girder (lets air through) |
| girder | 2 steel sheets | hull wall |
| girder | wrench | 2 steel sheets |
| hull wall | wrench, then welder | girder and 2 sheets |
| hull wall | 4 metal rods | reinforced hull wall |
| reinforced wall | screwdriver, welder, crowbar | hull wall and 4 rods |

A welder on a tight hull wall repairs it (internal bulkhead behaviour). Stage
procs (`hull_lay_plating`, `hull_raise_girder`, `hull_plate_wall`,
`hull_reinforce`, `hull_pry_cover`, `hull_strip_to_girder`, `hull_pry_plating`)
do the change; `attackby` adds the tools and timing. Sprites:
`icons/obj/structures/hull_construction.dmi` from
`tests/sprites/create_hull_construction.py`.

## Airlocks and pressure shutters (`code/modules/compartments/airlocks.dm`)

- Doors carry `airlock_id` and `airlock_side` ("inner" or "outer"); an
  `/obj/structure/airlock_panel` with the same id hangs in the chamber.
- Pulling a closed airlock door (`canOpen` calls `airlock_refuses`) asks the
  panel to cycle towards it: the other door shuts, the chamber is pumped into
  the panel's tank (going out) or filled back from it and topped up to fresh
  air (coming in), then the door opens. Clicking the panel cycles it too.
- `compartment_pressure_check(room)`, woken at the computed moment, shuts the
  open fire doors of a breached room below 80 kPa, once per room, and sets off
  its air alarms.
- Sprites: `icons/obj/structures/airlock_panel.dmi` from
  `tests/sprites/create_airlock_panel.py`. Keycard access comes with the access
  wave.

## Air alarms (`code/modules/compartments/air_alarms.dm`)

`/obj/structure/air_alarm` hangs on a wall tile and watches the room it faces
(`dir`), or stands in a room and watches that one, always on its own storey.
Used or examined, it shows the pressure, the temperature and whether the room
leaks. Nothing ticks; `/datum/compartment/proc/alarm_check()` runs where a
room's air can have changed for the worse:

- at the fire-door wake (`compartment_pressure_check`);
- when rooms are found again after a door, wall or hull changed
  (`compartment_flush`);
- after a breath (`compartment_breath`), for oxygen used up or CO2 built up.

`air_bad()` (nobody can breathe it, or under 80 kPa while leaking, 70 kPa while
sealed) calls `raise_alarm()`: the room's quiet alarms flash, sound once and
tell the "Engineering" crew channel which rooms they are in. The same alarm
tells the channel nothing more for three minutes. `air_good()` (sealed, and a
little better than the least that can be breathed) calls `calm_alarm()`, also
from `air()`.

A room alarms only while `alarm_ready`: it, or a room it was cut from, held good
air. A pumped-out airlock chamber and a gap in the hull that never held air stay
silent. Code that empties a room on purpose sets `alarm_ready = FALSE`, as
`cycle_pump` does.

## Other air owners

Habitat modules, landed landers and sealed rovers keep one
`/datum/habitat_ledger` each and settle it the same way rooms do: nothing
ticks, and reading the air (`habitat_core.air()`, `landed_lander.cabin()`,
`rover_sealed.cabin()`) runs the owner's own step for the time owed. The
ledger keeps the clock: `owed_seconds()` returns the seconds since the last
settle (at least 2, at most 300, so an empty world never replays a backlog)
and `owed_steps()` splits them into steps of at most 10 seconds; a step run by
hand calls `mark_settled()`. The barren-world hazards and orbit upkeep that
used to ride on module ticks have their own once-a-minute clock
(`barren_hazards_clock`, `code/modules/space/surface_hazards.dm`). Frame
submarines already settle on read (`air_step` with `last_air_step`); the
personal submersible steps its cabin in its own vehicle tick.
