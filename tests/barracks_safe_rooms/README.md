# Barracks safe rooms

`code/modules/tdm_barracks/barracks_safe_rooms.dm` and
`barracks_safe_room_trade.dm` give TDM Barracks players a claimable safe room
(see [the Barracks guide](../../docs/tdm-barracks.md#safe-rooms) and
[the record format](../../docs/safe-room-records.md)).

`probe.dm` lays the real Barracks map onto a blank probe world and checks: 26
rooms with panels and corridor exits; claiming, one room per player, the
record lease; filling, unloading and the saved record (unkeepable things are
dropped); reclaiming a different room puts things back where they lay; party
entry; owner-only storage; no fighting; a completed trade; a lease held by
another world blocks a claim until it runs out; an unreadable record blocks
the claim and is left as it was; and the watch loop unloads and saves rooms
whose owners left.

```bash
bash scripts/cloud_byond_setup.sh   # once per container
CIV13_BARRACKS_MAP="$PWD/maps/special/tdm_barracks.dmm" \
    python3 tests/ecology_spawning/run_linux.py . tests/barracks_safe_rooms/probe.dm 600
```
