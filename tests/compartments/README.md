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
  a scrubber strips its carbon dioxide, and units join and leave their room;
- a deck laid over the hull (storey 1) leaves the room under it as it was,
  has rooms of its own split by its walls, and a breath up there uses the
  deck's air;
- a hole in the deck joins the deck room to the room below, and the air over
  the hole is the air it drops into;
- an open rooftop beside a deck room vents that room, not the one below.

`--negative-control doors-leak` lets air through closed doors and must fail
on the first room check. `--negative-control no-pooling` gives refound rooms
fresh air instead of their tiles' shares and must fail on the patched room check. `--negative-control
no-settle` stops oxygen leaking when the air is settled and must fail on the
vent check.
`--negative-control no-machines` stops the units working and must fail on the
life support check.
`--negative-control no-holes` stops air dropping through a hole and must fail
on the hole check. `--negative-control no-deck-walls` lets air through deck
walls and must fail on the deck room check.
