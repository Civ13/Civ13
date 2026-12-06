# Armour parts: lamellar laced from lames

`code/game/objects/structures/blacksmithing/armour_parts.dm`. Lamellar and
scale armour is many small plates laced together, so it is built that way.

| Part | Made | Where |
| --- | --- | --- |
| Set of leather lames | 3 leather, a knife, 10 water | By hand |
| Set of bronze / iron / steel lames | 2 bronze, 3 iron or 3 steel ("armour parts") | Anvil |
| Lacing | Sinew, rope or crude twine (the `lacing` craft need) | Already in game |

| Piece | Recipe (by hand, on leather) |
| --- | --- |
| Leather samurai armour (all colours) | 1 leather + 3 leather lame sets + 2 lacing |
| Leather samurai helmet (all colours) | 1 leather + 1 leather lame set + 1 lacing |
| Bronze and Chinese lamellar, scaled, segmented, Varangian, Imperial Chinese, metal samurai armour | 1 leather + 4 metal lame sets + 2 lacing |
| Kote, tsuranuki | 1 leather + 2 metal lame sets + 1 lacing |
| Bone armour | 10 bone + 2 lacing |
| Primitive wood armour, hair-pipe armour | as before + 1 lacing |

- A metal lamellar piece takes its tier from the weakest lames laced into it
  (`armour_parts_crafted`), so steel lames make steel lamellar.
- `craft_needs_pay` records each part used (`armor_part_record`); the piece is
  an assembly of them (`apply_crafted_quality`, crafting_quality.dm).
- Research gates are unchanged: leather lames with Primitive Armor, bronze
  lames with bronze weapons, iron and steel lames, kote and tsuranuki with
  Mail & Plate.
- Stone-age armour joins the families: wood slats are hide-tier lamellar
  (slowdown 0.3, torso only), bone armour chitin-tier lamellar (0.5),
  hair-pipe armour hide-tier padding (0.2, torso only).

Tests: `tests/armour_parts`.
