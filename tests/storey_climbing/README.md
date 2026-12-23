# Climbs between storeys

How players see somebody go from one storey to another: stairs, ladders
(`code/modules/multiz/storey_climbing.dm`) and climbs by hand
(`code/modules/multiz/hand_climbs.dm`).

- `python3 -m unittest tests/storey_climbing/test_sources.py` - offline suite
  `storey_climbing`: every wait of a climb lets the climber down again when it
  fails, and the poses don't move the rig (see `limb_climbs.dm`).
- `python3 tests/ecology_spawning/run_linux.py . tests/storey_climbing/probe.dm 300` -
  native probe on the working tree: the way up and down stairs, a ladder and a
  wall runs on without a jump and ends where the body is, it fades out before
  the turn and in after it, what is pulled along goes the same way, a climb by
  hand goes on from where its first part got to, the body has the look of the storey it left until the turn, and
  climbs that nobody sees are over at once.

Neither shows how a climb looks. For that, play it in Dream Seeker, in the flat
view and in the Tilted View.
