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
  `compartment_flush()`: the rooms there are dissolved, their air pooled by
  tile and shared among the rooms found again;
- nothing ticks: a room keeps `settled_at`, and `air()` settles leaking and
  cooling since then in one exponential step whenever anyone reads it;
  `compartment_breath()` takes each breath's oxygen during the breath a person
  already takes (`outside_exposure_step`);
- a room found with a breach sets one wake for when its pressure will cross
  the fire-door line (`compartment_shutter_wake`), so shutters still close when
  nobody reads the air;
- `/turf/proc/outside_air_breathable` and `outside_ambient_c` answer from the
  room, so suffocation, pressure suits and cold work unchanged.

Not yet: rooms on storeys (they come with the storey map pipeline), saving room
air (the persistent station server).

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
  open fire doors of a breached room below 80 kPa, once per room.
- Sprites: `icons/obj/structures/airlock_panel.dmi` from
  `tests/sprites/create_airlock_panel.py`. Keycard access comes with the access
  wave.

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
