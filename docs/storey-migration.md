# Moving the upper building levels to storeys

The persistent maps used to grow houses upward through open-air levels added
over the surface (`code/game/objects/building_levels.dm`): a roof on the
surface made a walkable floor on the level above, and people built rooms,
walls, stairs and roofs up there. Storeys (`code/modules/multiz/loft_storeys.dm`,
`storey_building.dm`, `storey_support.dm`) do the same on the surface itself,
so those levels are being retired. This is the first step: a one-off migration
of a region's save that moves what stands on the upper levels down onto
storeys. Later steps point the remaining ways up (roof climbing, lifts,
cranes) at storeys, stop roofs from making upper floors, move flight onto the
surface and finally remove the empty levels.

## What moves where

`code/modules/multiz/storey_upper_migration.dm` counts the levels over the
surface in climbing order (`multiz_column()`, skipping any underground level
and the practice level): the first is storey 1, the next storey 2.

| On an upper level | Becomes, on the surface tile under it |
| --- | --- |
| A floor under a roof of the same level | A loft floor of that storey (`/obj/structure/loft/built`), with the floor's look. The room below sees it faintly overhead. |
| A floor with no roof over it (the walkable top of the roof under it) | A rooftop (`/obj/structure/loft/built/roof_top`): a storey open to the sky, which the room below does not see. |
| A wall | A loft wall on a floor of that storey: stone (`/obj/structure/loft/wall/built/stone`) for stone, brick, clay, concrete and metal, wood otherwise. |
| Stairs or a full ramp (on the surface or a level) that climb to the level above | Built loft stairs (`/obj/structure/loft_stairs/built`) with their look, facing a floor of the storey above where one is beside them. |
| A ladder or stair pair between two levels | A ladder between the two storeys on the same tile (`/obj/structure/loft_stairs/upper_ladder`, click to climb), with a floor at its top. |
| Any other structure, or a machine | A fitting of that storey (`storey_fittings.dm`). |
| An item, a blood stain | On that storey's floor. |
| A person (or a body) | Standing on that storey; saved and restored there (`loft_saved_storey`). |
| An animal | On the ground of the room under it: animals keep to the ground. |
| A roof | The surface tile keeps its own roof. A tile that had none gets the roof from up the column. Floor-and-roof pairs are taken apart. |

An airship or aircraft up there comes down to the surface first, with
everything aboard: flying, it goes on flying in the sky storey of the surface
(`airships_brought_down`, `aircraft_brought_down`); a parked aircraft lands on
the ground. A loose vehicle frame with no aircraft up there comes down onto the
ground (`loose_frames_brought_down`). Anything else on a vehicle's tiles (a
pedal airship) is left where it is and counted in `vehicle_tiles`.

Since step 4 (`aircraft_surface_flight.dm`), aircraft on every map fly on the
level they take off from: airborne, the airframe and what was aboard at liftoff
are a storey of the sky (`AIRCRAFT_SKY_STOREY`), drawn on the roof plane, and
houses count as tall as their storeys. An aircraft found aloft over the open air
of an old upper level comes down to the level below as before.
Crewed airships (`naval/air_hull_sky.dm`) and pedal airships
(`pedal_airship.dm`) lift off into the same sky storey: what stood on the deck
or in the gondola at liftoff, and what the crew set up or put down aboard
since, is marked aboard (`aloft_in` names the carrier: an aircraft's axis, an
airship's craft or a pedal airship). The ground under them stays where it is;
roofs, upper storeys, ladders, cliffs and other aircraft up there stop them; a
voyage from another land arrives in the sky storey of the surface. One already
flying over the open air of an upper level flies on there until it comes down.
Anything the migration cannot place stays where it was and is listed under
`left_behind` in the report. Supports are not rechecked during the move, so
nothing collapses because of it; the report counts storey floors that their
supports would not hold (`unsupported`), which sag and fall only once
something near them changes.

## Running it

On the Windows host, after `update.bat` has built the region on a master that
has the migration, and with the region saved and stopped:

```
migrate-storeys.bat gaia dry
```

migrates a private copy in memory and prints the report without saving or
changing anything. Then

```
migrate-storeys.bat gaia
```

backs the save up to `data\shard-host\storey-migration\<time>`, migrates a
private copy and saves it, validates it with the outside save validator, and
swaps it in only when both succeed (`scripts/shard-group/underground_migration.py`,
`shard_group.py migrate-storeys --region gaia [--dry]`). Start the region
afterwards as usual. The upper levels stay allocated, empty, until they are
removed.

## Removing the upper levels

Once storeys replace the upper levels (`storeys_replace_levels`), the levels
themselves go (`code/modules/multiz/storey_level_drop.dm`). BYOND only takes
levels away from the top, so any level added after the upper levels comes down
over them:

1. the storey migration above runs first, in the same world;
2. the upper levels must then hold nothing but open air (or a floor that broke
   away). Anything still up there (a pedal airship, or a craft that could not
   come down: `craft_left_up`) stops the removal, and the
   report names it under `left_on_upper_levels`;
3. every level above them moves down by the number of upper levels under it,
   cell by cell: the turf and its saved fields and zone, then everything on it.
   Unformed rock stays unformed;
4. what remembers a level follows it: saved `..._z` fields and tiles kept in
   fields of objects (a ruin map's X, a depot job's spot), death records and the
   record of where players have been. A removed level points at the surface;
5. `world.maxz` drops to the new top and the world saves.

An aircraft carrier's island (`naval/vessel_storeys.dm`) is a storey of its
flight deck on such a map, or wherever there is no level above: island deck
floors, the helm, radar and searchlights as fittings of storey 1, and one
ladder up from the flight deck, all carried with the ship. A carrier laid down
earlier with its island on an upper level stops the removal (its island deck
turfs are listed under `left_on_upper_levels`); the storey migration leaves
carrier decks alone. The catapult throws planes into the sky storey and the
radar and sea chart see planes flying there.

A deck below a turf-built vessel's surface deck (`naval/vessel_lower_storeys.dm`)
is a storey under that deck on such a map, or wherever there is no level
below: the carrier's hangar deck, and the hold of a slipway freighter or
cruiser until she is turned into a built hull, which takes it over as her own
hold. Its floors, hull and bulkheads are storey pieces carried with the ship,
its blast doors, levers and racks fittings of that storey, and the ladder a
deck hatch. Water is kept per compartment on the vessel (`lower_water`, saved
with her) at the turf carrier's rates: breaches are shored and welded, and
flooded compartments slow and sink her as before. The carrier's elevators
(`naval/carrier_storey_hangar.dm`) carry crew and cargo between the storeys
and strike parked aircraft below as packed records on the flight deck lever,
three to an elevator; an aircraft struck below cannot be boarded or serviced
until it is brought back up. A vessel restored with a deck on a level that no
longer exists gets that deck laid again as a storey, empty. Where a real
level lies below (maps that keep their levels), the deck is built on it as
turfs, as before.

A map with `storeys_replace_levels` no longer adds a standing upper level at
startup (`standing_building_level.dm`), so the levels do not come back.

```
drop-upper-levels.bat gaia dry
drop-upper-levels.bat gaia
```

work like `migrate-storeys.bat` (`shard_group.py drop-upper-levels --region gaia
[--dry]`, report `storey_level_drop.json`, backup in
`data\shard-host\level-drop\<time>`). Run it at a planned restart with the
region saved and stopped; it replaces `migrate-storeys.bat`, which it runs
first.

## Tests

- `tests/gaia_host/test_underground_migration.py`: the host command, offline.
- `tests/storey_migration/migration.py`: the whole path on a real map with the
  pinned BYOND build: seed a save with rooms, a wall, a rooftop with a body, a
  ladder and a flying airship deck on the upper levels; migrate it; validate
  it; load it again and check every piece is on its storey.

- `tests/storey_migration/level_drop.py`: the level removal on a real map: seed
  a save with upper levels, run it dry and for real, validate, load it again
  and check everything is where it should be.

```
source <byond>/bin/byondsetup
python3 -B tests/storey_migration/migration.py --byond-bin <byond>/bin \
    --map maps/nomads/nomads_desert.dmm --output <fresh dir>
```

## After the migration (storeys_replace_levels)

A map with `storeys_replace_levels` (every Nomads land and the tutorial) builds up in storeys of the surface
only (`code/modules/multiz/storey_levels_retired.dm`):

- a new roof lays a rooftop (`/obj/structure/loft/built/roof_top`) one storey over
  the highest floor and stairs under it, and makes nothing on the level above;
- loft floors and stairs built under a rooftop lift it; stairs or boards built on
  top of a rooftop make it an ordinary floor and lay a new rooftop over them;
- a roof that comes down drops its rooftop, and whoever stands on it falls;
- nothing is built on the upper levels, cover stairs that would climb to them are
  refused, and placed ladders up to them are refused;
- a wooden ladder stands against a storey as `/obj/structure/loft_stairs/upper_ladder`
  (in place under a floor, or leaning onto the floor or rooftop beside it, never
  through a roof), and Climb Up on a wall lands on the storey over it.

Probe: `python3 tests/storey_levels_retired/run.py --byond-bin <byond>/bin`.

### Under the open sky

The roof turns its tile's area into a roofed one, so "is this out of doors" is asked of the
person or thing and not of the tile (`code/modules/multiz/storey_sky.dm`):

- `storey_open_sky(A)`: out of doors with no storey over it, or up on a rooftop with nothing
  built over it. A cellar, a rock gallery and the room under a floor are not.
- `storey_rooftop_sky(A)`: the outdoor area the roof was laid in, for whoever is up on it.
  Rain, snow, the air temperature, wind chill, hail, weather instruments, solar panels,
  wind generators and windmills all use it, and a tornado takes whoever is up on the roof
  of a sealed house.
- Under an open field the earth keeps the weather off: no wind chill, hail or tornado in a
  cellar or gallery, no output from a solar panel or rotor built down there, and no
  fallout (`ground_storey_of()`), as on the old underground level.

Probe: `python3 tests/ecology_spawning/run_linux.py . tests/storey_sky/rooftop_probe.dm`.

### What shares a tile

A cellar, a ground floor and an upper floor can all stand on one tile, so "everything on
this tile" is too wide for anything that acts on one floor:

- Filling a grave takes only what lies on the grave's own storey
  (`/obj/structure/religious/grave/proc/grave_takes()`). Whoever stands in the cellar under
  it or on the floor over it stays where they are, and a seat down there does not refuse
  the fill.
- Plague and a flu sneeze find people with `storey_dview()`, which sees every storey
  (`dview()` sees nobody on one), and `storey_blocks()` keeps both to one floor.

Probe: `python3 tests/ecology_spawning/run_linux.py . tests/storey_reach/grave_plague_probe.dm`.
