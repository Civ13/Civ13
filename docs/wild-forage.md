# Wild forage and the forest floor

Val asked (2026-12-06) for more wild plants to forage, eaten raw for a little or
cooked for more; fuller forests instead of bare grass; trees gathered in dense
groves and sparse elsewhere; more small components per log; and easier walking
around trees. Environment decides what grows where.

Code: `code/modules/ecology/wild_forage.dm`. Probe: `tests/wild_forage/`.
Sprites: `tests/sprites/create_wild_forage.py` (Fable 5.2).

## Forage patches

Pick by hand on help intent; three portions, one regrows every 20 minutes in
season. Raw food gives 1-2 nutriment; the ordinary roasting rule (fire or oven)
multiplies nutriment by 5 and turns bitter food tasty.

| Patch | Grows | Season | Raw |
|---|---|---|---|
| Wild garlic | temperate, 2+ trees within 2 tiles | spring, summer | mild |
| Stinging nettles | temperate/taiga, water within 3 tiles or a tree within 2 | spring-fall | stings (-2) |
| Chanterelles | temperate/taiga/jungle, 3+ trees within 2 tiles | summer, fall, wet | mild |
| Fallen acorns | temperate, a tree within 1 tile | fall | bitter (-4), 2 nutriment |
| Cattails | most climates, fresh water beside it | all but winter | chewy, 2 nutriment |
| Fiddleheads | temperate/taiga/jungle, 2+ trees within 2 tiles | spring, wet | bitter |
| Fire morels | temperate/taiga, burned ground beside it | spring-fall | food poisoning until roasted |

Fire morels come up 20 minutes to 6 hours after a grass fire burns, beside the
burn, never regrow once picked. Burn memory is runtime only (a restart forgets
recent fires). Out-of-season patches die back when unseen.

## Forest floor

The flora regrowth worker (`flora_regrowth.dm`, once a minute) samples 150
turfs and adds up to `map.forest_floor_per_cycle` (12) plants to unseen, unsettled,
empty natural ground with 5+ trees within 3 tiles (3+ in jungle), until the 3x3
around a spot holds 3 undergrowth plants. Ferns, tall grass and bushes by
climate; 15% are forage patches, capped at `map.wild_forage_cap` (400). Saved
worlds fill in gradually.

## Groves on fresh maps

`seed_the_map` tree chances in temperate, taiga, tundra and jungle are scaled
by a smooth 14-tile value noise: grove cores x2.2 (with undergrowth), edges x1,
open land x0.2. The map-wide tree count stays about the same. Existing saved
worlds keep their trees.

## Logs

One log now splits into 3 small wood pieces, 2 crude planks (mallet and wedge)
or 2 axe planks; a hand saw still cuts 4. See `docs/primitive-woodworking.md`.

## Trees

Trunks block a 10x8 box (jungle 14 wide), down from 14x12 (20). Walking straight
into a trunk with a held key slips sideways around it
(`human_subtile_trunk_slides`), toward the side the body's centre is on, or the
other side if that is blocked.
