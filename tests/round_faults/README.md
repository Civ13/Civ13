# Round faults found while filming

`test_round_faults.py` (offline, CI suite `round_faults`) checks that every gun is
loaded with cartridges and that job outfits do not read a player's client.

`native_probe.py` plays the Wild West Battle Royale map without a client and
checks the same in the game, that closing a zone does not hold the server and
leaves no tile showing old light, and that a walking character without a
player keeps the football:

```bash
bash scripts/cloud_byond_setup.sh   # once per container
python3 tests/round_faults/native_probe.py --byond-bin ~/byond-516.1694/byond/bin --output /fresh/dir
```

`goal_probe.py` runs the same way on the football map: a goal counts once, the
ball lies in the net where nobody can take it, and goes back to its spot after
2.5 seconds, or later when a save holds it.

`team_probe.py` runs the same way too: football teams made by players keep their
names and kits in the save file, as do all the others.

A crowd that dances for minutes must not make a new limb mask at every turn: the
source test keeps the core's `cuts_for()` working each one out once.

Every vehicle frame, turret and mosaic floor must say that it exists when it is
made: players look those up instead of going through all that lies around them. A
dancer nobody can see rests, and must be brought up to date when they come into
sight.
