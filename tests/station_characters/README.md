# Characters of the persistent station

Native probe for `code/modules/station_persistence/station_characters.dm`
([docs](../../docs/persistent-station.md)) in a small world without a map. A
crew member with a post, a badge, a headset, things in a satchel and wounds:

1. is put away as they leave on the station shuttle (nobody is on a server that
   saves nothing, nor without an account);
2. is built from that record in a region of the main world, and is the same in
   every part an admin transfer compares (`region_admin_send_fingerprint`);
3. comes back aboard the station with the same post, badge, access and channels.

```
source <byond>/bin/byondsetup
python3 tests/station_characters/run.py --byond-bin <byond>/bin
```

Negative controls: `not-put-away`, `badge-forgotten`, `post-forgotten`. No
client connects, so the hand-over of a body to its player
(`region_travel_claim`) is not part of it.
