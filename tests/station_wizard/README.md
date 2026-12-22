# Station wizard

`python3 tests/station_wizard/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 48x34
world of open space with a small two-storey piece of station in it. It checks
`code/modules/station_wizard/`:

- the wizard needs a crew of seven, and when nobody accepts, `begin()` leaves
  no den, piece or role behind;
- the den is sealed, holds air, has no way out, is invisible to anyone under
  it, is never picked by debris and comes down without a trace once empty;
- the role gives a robe, a hat, a spellbook, a wizard's name, two objectives
  from the pool the traitors use and one to stay alive;
- ten points; learning, a second level (a quarter less rest), refunds in the
  den only, goods bought and given back, and the pages and links of the book;
- what spells need: robe and hat, free hands, a voice, standing, rest and
  room; the button counts the rest down;
- each of the twelve spells does its work, on the caster's own storey only, and
  none of them holes the hull, opens a door onto a vacuum or puts anyone out;
- teleport, the circle and the scroll land only on a floor with good air;
- lights, machines and radios put out by Disable Technology all come back.

Negative controls, each of which must fail its own check: `no-robe` (spells
ignore the robe), `every-storey` (a fireball reaches through the decks),
`any-air` (travel spells land in a room open to space), `free-refund` (points
come back outside the den) and `den-stays` (the empty den is left standing).

The same spells are cast and timed aboard the real station by
`tests/station_crew/native_probe.py` (its `wizard` check).
