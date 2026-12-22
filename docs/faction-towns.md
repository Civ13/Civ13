# Faction towns

Code: `code/game/mob/groups/faction_towns.dm`. Tests: `python3 tests/faction_towns/test_source.py`;
native probe `python3 tests/ecology_spawning/run_linux.py . tests/faction_towns/probe.dm`.
Player guide: `wiki/src/guides/Guide_to_Factions.md`, "Towns".

Val (2026-12-22): factions should be able to name their towns and designate areas and buildings to
them. Marks may overlap another faction's, because they identify a place and are not claims.

## What a mark does

It gives ground a name. It is never read by an access rule, the land registry, province stake or
building permits, and nothing refuses a mark for lying over another faction's.

| kind | made from | stored as |
| --- | --- | --- |
| area | two opposite corners, both walked to, at most 128 tiles on a side | its rectangle |
| building | the roofed rooms around the marker, through inner doors, with their walls, at most 900 tiles | its box and the runs of tiles in it |

- **Who:** `can_manage_towns()`, the leader or an office with the registry power.
- **Storeys:** a mark covers its ground on every storey. Someone flying over or diving under it is
  not in it.
- **Limits:** 8 towns a faction, 40 marks a town. A town begins with its first mark and ends with
  its last.
- **Growing:** **Expand an area to here** stretches an area's rectangle to take in the spot where the
  marker stands. New areas can be added to a town at any time.
- **Rebuilding:** a building keeps the shape it had when marked. Marking it again under the same
  name replaces the old shape.
- **Dead factions:** a registrar standing on a mark whose faction has nobody alive may remove it.

## Where names show

- Walking onto a mark names it once in the Flavor chat tab (`faction_town_step()`, called from
  `room_description_step()`), and not again for 3 minutes. Every faction marking the spot is named.
- Look Around and the Towns verb (Faction tab, for everyone) list the towns underfoot.
- **Show the borders** tints the edges of every faction's marks within 30 tiles for one viewer.
- A settlement whose seat stands in a town of the seat's own faction is listed by that name in the
  lobby and the heartbeat: "Town of Newport (Rivermen) in the Lowlands" (`town_title()`).

A step is one lookup in `faction_town_index`, a runtime list of the marks touching each 16-tile
square. It is rebuilt after a change and when a world load replaces the saved list.

## Saved state

`map.faction_recruitment["towns"]`: faction -> towns (name, by, at, places), each place a name,
kind, box, level and, for a building, its runs. Renamed in `recruitment_rename_faction()`.

## Not checked

The verb, the borders and the chat line have not been seen in Dream Seeker, and no town has been
through a full world save and load.
