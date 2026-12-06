# Armour parts

`python3 tests/armour_parts/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and checks, on a 6x4x1 world
(`code/game/objects/structures/blacksmithing/armour_parts.dm`):

- Leather samurai armour takes 3 leather lame sets and 2 lacing; metal
  lamellar (Varangian and the rest) takes 4 metal lame sets and 2 lacing;
  leather lames need a knife and water; bone armour is laced.
- Without sinew, rope or twine the craft is refused for lacing; with it,
  payment takes 2 lacing from the pile and uses up the lame sets, recording
  each set's maker quality.
- A suit laced from parts carries their quality and a masterwork part's
  mark; without parts the maker's roll applies.
- Tier comes from the weakest lames (steel lames make steel lamellar, cut 78;
  steel and bronze make bronze). Only lamellar takes a tier from lames.
- The anvil forges bronze, iron and steel lames and no longer whole lamellar
  suits.
- Stone-age wood slat, bone and hair-pipe armour protect as families.

Negative controls must fail: `--negative-control no-lames-tier`,
`no-lacing-need` and `parts-ignored`.
