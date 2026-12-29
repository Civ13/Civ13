# Trains over linked map edges

Code: `code/modules/persistence/train_edge_crossing.dm`. Tests: `tests/train_edge/`
(offline contracts and a one-world native probe) and the `edge_*` checks in
`tests/train_transfer_codec/run.py`.

Where one land carries on into the next over a map edge (the walk links of
`region_edge.dm`, from `world_links` in the earth group or a map's
`edge_crossings`), a railway carries on too.

## Driving over the border

1. Lay straight track up to the border tile on both sides, near the same place
   along the edge (within about 24 tiles of where a walker would come out).
   The far side needs one inward-facing border rail followed by at least one
   connected rail tile per train section. The route can bend or follow the
   currently selected route through a switch, provided the deck is clear.
2. Drive the train forward, front car first, to the end of the track at the
   border. Keep the throttle open to cross without a prompt. The player who
   opened the throttle must still be awake and aboard.
3. Everyone aboard is held still, the far land is woken if it
   sleeps, and the whole train goes as one party: every rider as an ordinary
   region traveller in one transfer (`depart_party()`), the driver carrying the
   train record. The crew, train and loads stay in place while escrow is
   pending. The source train is removed after journaled acceptance and forwarded
   immediately; if an older source checkpoint reloads before the next save,
   `train_edge_replayed()` removes the identified train and captured cargo while
   setting down items loaded after that checkpoint.
4. On the far side the train is built on the line nearest the matching place,
   tail one tile in from the border, with each section following the track and
   the train standing still, and
   each rider stands on the deck they rode (`rail_seat`).

The train goes whole or stays on the source rails. If departure is refused,
the original cab, coupled stock, cargo and riders stay where they were,
including anyone already buckled. If an accepted crossing later turns back,
it uses the recorded `from` tiles on the source map.

## What can go

The bounded train codec (`train_transfer_codec.dm`, manifest version 2)
admits supported train types in `train_transfer_path()`, car
working state, closed crates, large crates, closets and lockers with their
items (wall-mounted closets refuse), freight-codec items and the
whitelisted fittings (benches, booths, tables, brake wheels, hopper levers,
tank valves). Riders are not encoded in the manifest (`riders` capture mode):
they travel as characters, so the manifest's `accounts` must be empty.
Electric locomotives and trams cross with their complete cars. They arrive
stopped with their collectors down; the destination supplies power, not the
source line. The arrival prefers a clear line with live overhead wire above
the electric units. If none is clear, the train can still arrive intact on
ordinary track, but it needs a local power connection or a tow to move on.
Installed overhead masts stay with the rails. Hand cars, chaldron wagons and
the light armored locomotive cross too.

A storage wagon's bin travels: each item in it becomes a freight entry in the
segment's optional `extra["bin"]` and is put back in the rebuilt bin. Any
other contained object, or a bin item the freight codec cannot keep, refuses
the crossing and names the item. If departure is replayed from an earlier
checkpoint, bin cargo that was not captured is set down on the source tile.
A loaded container (a box of ammo, a backpack in a crate) that the equipment
codec cannot rebuild whole travels as a freight "nest" entry
(`party_freight.dm`): the container alone, then each thing inside, at most
4 levels deep and 60 items per container. A secured crate on a legacy
flatbed is put back on the car's `transporting` list, so it moves with it.

A segment may carry optional `extra` fields: `reversed` (a car coupled back
to front, rebuilt facing the same way), `reverser` and `route` (an
engine's reverser and set train route) and `bin`. Records without `extra`
still load. An engine that was running arrives running when it could be
started where it stands (fuel, boiler water, a live overhead line); else it
arrives stopped. Speed is always zero: the train must stop to cross.

Refused, with the reason told to the driver: a moving train, a front car
coupled back to front (a train pushed tail first), derailed cars, track that is not straight under the whole train, animals,
corpses, unsupported loads or fittings, logged-out or guest riders,
unconscious or restrained riders, someone riding a mount, and no matching
line on the far side.

## Railheads

Each land's shard status carries `railheads` (`train_edge_railheads()`,
cached on `rail_network_serial`): `list(side, region beyond, fraction along
that stretch, route length, fraction window)` for every rail on a linked
border row, at most 32. Peers keep them (`train_edge_clean_railheads()`), and
a driver is refused before setting off when none on the far side meets the
crossing within its window or the run is too short. The arrival rechecks the
real track; if every line there is blocked, fresh straight track is laid on
bare dry ground nearby (logged), and only when even that fails are the loads
(items, crates and closets of their own type, fittings and bin items) put
down where walkers come out and the admins told (as a ship with no
anchorage); the train itself is then lost. A driver setting off towards a
sleeping land has the far railhead checked again once it wakes.

## Journeys

`train_journeys.dm` plans journeys over these crossings: at a named station
board, with an empty hand, pick a station on this line or lands away. The
engine by the board is told the way, border by border; the journey rides with
the driver (`rail_journey`) and ends at the destination's board. See
[docs/interregion-trains-plan.md](interregion-trains-plan.md).

## Payload fields

| Field | Who | Meaning |
| --- | --- | --- |
| `rail_trip` | every rider | the trip (manifest journey, 32 hex) |
| `rail_seat` | every rider | `list(segment, slot)` on the train, optionally `list(segment, slot, seated)`: a seated rider is sat back down on a free seat (or the car) on that tile |
| `train` | the driver | `list(manifest, from, heading, edge)` |
| `rail_journey` | the driver, optional | `list(to, station, legs)` (train_journeys.dm) |

A departure replayed after a reload (`train_edge_replayed()`) removes the
train the older save still holds at the record's `from` tiles.

## Not verified

A live trip between two running worlds, real clients, and save/load of an
arrived train. Separate headless probes cover source refusal and retry, and
capture, payload, arrival and turned-back rebuild in one world.
