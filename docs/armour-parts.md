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

## Mail

Mail is riveted by hand from forged parts, with a hammer:

| Part | Anvil cost | Research |
| --- | --- | --- |
| Iron mail rings | 3 iron | bronze weapons (as early chainmail) |
| Steel mail rings | 3 steel | mail and plate |
| Bronze / iron rivets | 1 bronze / 1 iron | bronze weapons |
| Steel rivets | 1 steel | mail and plate |

| Piece | Rings | Rivets |
| --- | --- | --- |
| Early chainmail, chainmail, mail coif | 3 | 1 |
| Hauberk | 4 | 1 |
| Emirate armour | 4 | 2 |

Each row also takes one leather for the edging. A mail piece takes the tier
of the weakest rings in it (iron or steel), so steel rings make steel mail.
Rivets are a shared part for later riveted armour.

## Assembled designs

| Piece | Family | Made from (by hand) | Slowdown |
| --- | --- | --- | --- |
| Gambeson | padded, laced tier (35) | 6 cloth + 4 stuffing (wool, cotton or flax) | 0.25 |
| Coat of plates | plate, tier from its lames (iron by default) | 2 leather + 3 metal lame sets + 2 rivets, hammer | 0.9 |
| Brigandine | plate, tier from its lames (steel by default) | 3 cloth + 5 metal lame sets + 3 rivets, hammer | 1.0 |

Coat of plates and brigandine need mail and plate research, the gambeson
padded armour. Both riveted coats cover the torso only, so they are lighter
than full plate (slowdown 1.5) for less cover. Sprites by Fable 5.2
(`tests/sprites/create_armour_parts.py`).

## Re-lacing

Click a worn lamellar-family suit (samurai, scale, bronze lamellar, wood slat,
bone, chitin, varangian, imperial Chinese) with sinew, rope or twine to
re-lace it by hand (5 seconds, 1 binding). Each lacing gives back 30% of the
suit's condition, scaled by the lacer's crafting skill, up to 75% of its
condition. Past that the plates themselves are worn, and only the armourer's
bench rebuilds the rest. `try_relace` is called from the base
`/obj/item/clothing/attackby`; `commit_relace` pays and restores without
sleeping. The armour_parts probe covers it (control `relace-no-cap`).
