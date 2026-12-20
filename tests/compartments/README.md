# Room compartments

`python3 tests/compartments/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 12x8
vacuum world whose map settings turn rooms on. It checks
`code/modules/compartments/compartments.dm`:

- a sealed room is found with fresh air, a closed door splits two rooms, and
  vacuum and walls belong to no room;
- a room tile answers breathing and temperature from its room's air;
- a sealed room keeps its air for an hour with nothing ticking, and a breath
  uses the room's oxygen;
- opening the door joins the rooms and closing it splits them with the same air;
- a hole in the hull is a breach that vents and freezes its room while the
  closed door keeps the next room's air;
- a patched room keeps the air it had (none) instead of refilling itself;
- an electrolyser and a heater refill and warm a room with nobody reading it,
  a scrubber strips its carbon dioxide, and units join and leave their room.

`--negative-control doors-leak` lets air through closed doors and must fail
on the first room check. `--negative-control no-pooling` gives refound rooms
fresh air and must fail on the patched room check. `--negative-control
no-settle` stops oxygen leaking when the air is settled and must fail on the
vent check.
`--negative-control no-machines` stops the units working and must fail on the
life support check.
