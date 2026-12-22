# The persistent station

The Extended station (`maps/EFT/station_extended.dmm`, map ID
`station_extended`) kept for good on a server of its own: always Extended, no
antagonists and no shift end. It saves every hour. Its save format, region kind
and character records are the main world's, so a later world could take the
station into its region group without converting anything.

On an ordinary round server the same map plays as before; nothing on this page
applies there.

## When a world is one

`ALLOWED_GAMEMODES PERSISTENCE` in `config.txt` with the `station_extended` map.
That sets `map.persistence`, and the station's own code asks for nothing else.
There is no second switch. The region kind `STATION` is only for the group
config (see [Hosting](#hosting)).

`map.persistence` also brings the rules every persistent world has: names are
masked until people get to know each other, characters stay aboard when their
player logs out, and saved bodies return to their owners. Ages, factions, book
research and automatic research are off (`persistent_world_begins()`).

## What is saved

- **Her cells** (one tile with everything on every storey over it), only those that differ from the shipped map
  ([sparse baselines](sparse-baselines.md)). An untouched station writes no
  cell, and a cell taken down to open space costs one number.
- **Her record** (`map_record` in `round.json`, `station_record.dm`): alert
  level, who left, the shuttle and its join points, the roster (post,
  department, head), task boards, the budget, requests and paid orders, research
  points, security records, running cell timers, events and the station goal,
  traffic control's log, how every generator and battery is switched, and the
  air of every room that is not as a new station's.
- **Her people**, with everything on them, in the cells they stand in, and
  those away on the shuttle in the record.

Batteries, the reactor's salt and fuel, machines' state, door access, badges
and whatever lies in lockers are fields of things in her cells and come back
with them.

A part a save lacks (an older save, a new part) is left as a new station has
it.

### Map updates

Ship a changed map and restart. Cells players changed stay as players left
them; all others take the new map. The size of the map must stay 144x100: a
save of another size is refused, as on every map.

Untouched cells are rebuilt at each start, so whatever the map draws at random
there (what a crate holds) is drawn again. Markings painted on a floor belong to
the map: a changed cell keeps them as long as it has the floor the map gives it.

## Time

Time runs only while someone plays a living character. With nobody on:

- the reactor, generators, machines, chemistry, belts and bodies stop;
- room air does not change;
- the shuttle, the cargo freighter, the next event and brig timers keep the
  time they had left.

The same timers hold still while a save runs, so the record and the cells tell
one story. The world's clock itself goes on, so a deadline that some object
keeps in world time (food going off) still passes on an empty station.

## The shuttle

It keeps coming and going as in a round. A save made while it is docked brings
it back docked, one made while it is out brings it back at its holding point
with the rest of its time away; if it was flying in, it comes in as soon as
someone plays. Those who are leaving when a save starts leave after it.

Join points come from the save only while the shuttle is out; at the dock they
are where today's map has them. An update that moves the dock is therefore made
over a save with the shuttle docked: one with the shuttle out would bring the old
shuttle back beside the new map's.

## Characters

- **Logging out** leaves the body aboard, asleep, as on every persistent world.
  Logging in wakes it. After a restart body, belongings, badge, headset and
  post are there again.
- **New characters** arrive on the shuttle, wherever it is.
- **Leaving on the shuttle** puts the character away as a travel record
  (`region_travel_payload`, the one the main world's regions write for a
  traveller), with its department and post. What a traveller cannot take stays
  in the cabin, and the player is told. If a record cannot be written the
  character stays aboard and admins are told.
- **Coming back:** the next time that player presses Join, their character is
  built from the record aboard the shuttle and takes its post back. A head whose
  department has another head by then comes back as one of its crew.

Guests have no account to keep a character under: theirs is gone when they
leave.

## Loose things

Every five minutes a loose thing in open space, out of reach of anything to
hold, drifts three tiles away from the station. At the map's east or west edge
it is gone. People and things holding people never drift.

## Hosting

The station is a region group of its own with one region, beside the main
world's group on the same machine. A host who does nothing has no station.

**Turning it on.** In the launcher: Host server > All regions > More > **Station
server…**. It says what it will do, asks, and leaves the station stopped; **Start**
then builds and starts it. Without the launcher:

```
python shard_group.py --config earth.json add-station [--port N] [--apply]
```

and restart the host service (`restart-host.bat`). Without `--apply` it only
prints the plan. It writes `station.json` beside the main group's file, makes
the folder `station` beside the main group's root, and adds that file to the
main group's `also_serve`, which makes the host service run both
([one host service](../scripts/gaia-host/README.md#one-host-service-for-gaia-and-region-groups)).
Running worlds are left alone. Run again it carries on from what is there, and
changes nothing once the station is set up. Afterwards:

- Forward the station's port on the router. The first free port from 1901 is
  taken unless `--port` names one.
- Its hub name, sleep, update and maintenance settings are its own. Daily
  maintenance is set one hour after the main world's.
- The main world's admin list is copied once; later changes to one list do not
  reach the other.
- The shared overlay is used too, unless it holds the bot's link: the bot
  belongs to the main world.
- A station someone stopped stays stopped through daily maintenance and
  deploys. Its next start installs the newest build.

**Turning it off.** Stop the station, remove its line from `also_serve` in the
main group's file and restart the host service. Its folder and saves stay; run
`add-station` again to bring it back.

A group file can also be written by hand, from
[scripts/shard-group/station.example.json](../scripts/shard-group/station.example.json).
`shard_group.py setup` writes `ALLOWED_GAMEMODES PERSISTENCE`, turns
`SKIP_PERSISTENCE_SAVING` off and selects the map, as for every persistent
group.

| Field | Value | Why |
| --- | --- | --- |
| `group` | `station` | not the main world's group: they must not share a root |
| `persistent` | `true` | saves, and `ALLOWED_GAMEMODES PERSISTENCE` |
| `regions` | one: `"id": "station"`, `"kind": "STATION"`, `"map": "maps/EFT/station_extended.dmm"` | it is also the mainland |
| `port` | any free port | the example's 1761 is only an example |
| `served_by` | the main group's file | lets the port checks see both groups; the main file names this one in `also_serve` |
| `save_minutes` | `60` | an empty group region otherwise saves every 15 minutes |
| `transfers`, `relay_port`, `gate`, `links` | leave out | nobody travels to or from the station yet |
| `freeze_idle_minutes` | any | the group's mainland is never frozen; the game stops the station's time itself |

What the host scripts and the launcher rely on:

1. The kind `STATION` (`KINDS` in `shard_group.py`) makes the station a server
   of its own, with its own port, root, backups and start/stop.
2. Start it without asking for a round start: with the kind `STATION` the world
   starts its round by itself, without a countdown.
3. Load only by starting a process. A load into a world people have played on is
   refused ("Restart the server to load this save."), so an admin's "load save"
   button must restart the region. Standby handovers are starts and work.
4. Give a start time to record the map: about 20 seconds in the lobby before
   the round begins, or before a save is loaded. No setting is needed;
   `start_timeout_seconds` (300) is ample.
5. Ship the stream library (`libsavestream.so` and `savestream_helper`, or the
   Windows build) as for other regions. Without it levels save as BYOND
   savefiles.

The hourly save is the game's own: with players on it is the checkpoint every
persistent region has, on an hour instead of four, with two minutes' warning in
chat. The host needs no timer for it.

### Joining the main world later

A region group can take the station in as another region with the kind
`STATION`: the game and `KINDS` already accept it beside other regions, with its
`map_saves/` as it is. Characters of the main world and of the station use the
same record. What such a group would still have to decide is where travellers
arrive and who may go; nothing of that is built.

## Size and time

Measured on the real map (14,400 tiles, 10,366 of them empty space) by
`tests/persistent_station` in a cloud container with the stream library:

| Save | Cells written | Size | Time |
| --- | --- | --- | --- |
| a new station | 0 | 55 KB | 14 to 16 s |
| 13 cells changed, three people aboard | 12, and 1 as a number | 2.3 MB, nearly all of it the people | 16 to 17 s |
| the same with the shuttle out | 155, and 124 as a number: the shuttle, and the dock she left | 2.9 MB | 17 to 18 s |

A load takes 25 to 32 seconds, 17 to 19 of them for recording the shipped map. Nearly
all of a save's time goes into comparing the station's own cells with the
shipped map, so it hardly grows with what players change. The save yields as
every world save does.

## Limits

- A thing linked to something on another cell makes both cells be written.
- A hold traffic control put on the shuttle is not kept, nor is a radiation
  storm under way or a strike or storm that was only warned of. A save or an
  empty station holds them where they stand; only a restart drops them.
- The station's goal does not renew once it is reached.
- Away characters are kept in `round.json`, a few kilobytes each.

## Code and checks

| File | |
| --- | --- |
| `code/modules/station_persistence/persistent_station.dm` | time, the hourly save, loose things |
| `code/modules/station_persistence/station_record.dm` | the record |
| `code/modules/station_persistence/station_characters.dm` | leaving, coming back, badges |
| `code/modules/persistence/map_record.dm` | the hooks a map answers |
| `code/modules/persistence/authored_baseline.dm` | the shipped map as a baseline |

- `tests/persistent_station/run.py`: the real map, saved, loaded and saved
  again in three processes.
- `tests/station_characters/run.py`: the character record in a region of the
  main world and back aboard.
- `tests/sparse_baselines/run.py`: the baselines.
