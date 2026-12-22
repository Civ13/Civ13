# Buried sites

A buried site is a lost place cut into a land's own rock, right under the X of a
[treasure map](treasure-maps/README.md). It has no world of its own: digging at
the X clears old steps, the place is laid in one [rock storey](rock-storeys.md)
under them, and after the visit all of it is taken away and the rock is as it
was. Off until the host turns on the group option `ruins`.

| Piece | Where |
| --- | --- |
| The site: fit, choice of place, laying, closing, restore | `code/modules/persistence/buried_sites.dm` |
| Gates, water, bad air, later traps, old books | `code/modules/persistence/buried_works.dm` |
| Written records, the map to the next site | `code/modules/persistence/buried_records.dm` |
| The plans, one file each | `code/modules/persistence/buried_{tomb,barrow,cistern,church,mine,bunker}.dm` |
| The map that leads to it | `code/modules/persistence/ruin_maps.dm` (`buried` on the map) |

## The sites

| Id | Place | Belongs in | From age | In the way |
| --- | --- | --- | --- | --- |
| `tomb` | Rock tomb of a desert official | desert, semiarid, savanna | 0 | a hidden wall, a staked pit, a slab with stones over it |
| `barrow` | Ship burial in a mound | tundra, taiga, polar | 0 | bad air in the burial chamber, a cracked roof timber, a hidden room |
| `cistern` | Roman cistern | semiarid, savanna, temperate | 2 | knee-deep water over drain shafts, a tunnel flooded to the roof |
| `church` | Crypt of a lost abbey | temperate, taiga | 3 | a portcullis, a cistern flooded to the roof, a walled-up room |
| `mine` | Silver mine shut after a fall | all but desert and polar | 4 | firedamp, bad air, a flooded level, a roof fall |
| `bunker` | Command bunker | temperate, taiga, tundra, desert, semiarid | 6 | a rusted door, bad air, a grenade on a wire, a vault that needs current |

`buried_plan_choose` picks for a new map: it samples the land's climates, leaves
out plans younger than the land's age (`min_age`), and takes any plan that
belongs there, or any plan old enough when none does.

Each site can be solved from what is written in it: a rune stone, a dead monk's
tablet, an inscription, a painted board or an order says what to work and why.

## Where a site goes

`buried_site_pick` looks at up to 300 random spots of open ground whose rock has
room for the whole plan, and takes the first one at least 60 tiles from people
in a climate that suits the plan. When there is none, it takes the most remote
of the first 12 that fit; the climate only settles near ties. "People" are the
marked towns (`map.faction_recruitment["towns"]`, read only when it is there),
every roof of the land, and anything built or ploughed within 30 tiles, so
settlements no one marked count too.

A plan fits when every tile of its box, and one tile round it, is untouched rock
on one storey from -3 to -8, as drawn or turned over left to right
(`buried_site_fit`). When someone built or dug there after the map was found,
the dig finds only disturbed earth and the map gets another X.

## What is there while it is open

The steps (`/obj/structure/loft_stairs/buried`) are the site. They hold its plan,
storey, turn, owner's name and the cells opened so far. Every floor, wall and
furnishing is `should_save = FALSE`, so a save holds the steps and nothing else
of it. After a load `buried_sites_restore` lays the place again from the plan
with the same cells opened, and puts people who were saved inside back on their
storey (`loft_wake_missed`).

No one can dig into the box or cut steps into or out of it while it is open
(`buried_site_at`, asked by `rock_storey_dig_refusal` and `rock_steps_refusal`).
Nothing can be built in it. So everything on that storey inside the box belongs
to the site or was brought there by its visitors.

## Water, air, gates and books

- A plan's `works` are the things to turn, crank or pull. Working one opens the
  gates and lights the lamps of its keys, and drains or airs the cells of its
  letters. What was worked is kept on the steps like any opened cell.
- `water` is the flooded passage of the rock storeys (`storey_rock_floods.dm`):
  waded when it is shallow, without air when it reaches the ceiling. A cellar
  pump or a bucket empties it too; `note_dry_water` keeps that over a restart.
  Water only partly pumped out is back at its level after one.
- `bad_air` is the mines' damp (`mine_damp.dm`), which here does not clear by
  itself. A safety lamp and a canary show it, a gas mask or a mine fan answers
  it, and a flame sets firedamp off.
- An old book holds one research chapter, never past the land's age nor the one
  that starts a new age, written in the language of the people who left it. It
  is studied by someone who reads that language, or copied out into another
  (`research_tree/book_language.dm`).

All of it is made of pieces that are never saved and go when the site closes.

## Maps, records and the next site

- A map turns up in mined stone (0.5% of tiles), shovelled or ploughed earth
  (0.1%) and with a landed catch (0.3%), three a day per land in all
  (`ruin_map_found`). Traders sell none: the posts are closed, and players trade
  maps with each other.
- One find of each plan (`clue`) has a map to a site of another kind half of the
  time. These don't count towards the three a day.
- `records` names the furnishings worth writing down, each with its discipline.
  A scholar next to one uses **Record a Find** with a pen and a sheet or a book
  (`research_tree/naturalist_finds.dm`). It counts double, once a book for each
  thing of each kind of site, so study pays even when others took the treasure.
- Opening a site earns the accolade Treasure Hunter, and recording five things
  in one earns Antiquary. Both are listed only while `ruins` is on.

## How it goes

A site closes:

- 10 minutes after the last explorer (someone awake or asleep with a player or
  agent behind them) has left, once someone has been in;
- after 24 hours open, with warnings to those inside at 10, 5 and 1 minutes;
- at once when its steps are deleted for any reason.

`close` brings up everyone still below, the dead included, and every item and
crate left there, beside the steps. It deletes blood and other marks, then every
piece and the steps. Where a gallery was dug up to the edge of the box, natural
rock closes it again. Then `buried_site_residue` looks at every tile of the box
for anything left on that storey. The game log gets a line with the pieces laid,
removed and left; anything left is deleted and reported to admins.

## Adding a plan

Make a `/datum/buried_plan` with its rows (one letter a tile), floors, blocked
cells, furnishings, climates, `min_age`, at least five `records` and a `clue`; `buried_plan_choose` finds it by itself. Finds are
made when their piece is opened (`finds`), so nothing unopened exists to be left
behind. No more than one thing that changes (a find, a trap, a gate, a lamp)
stands on a cell, because what was done is kept by cell. Dangers are real ones:
water, bad air, falling stones, old munitions and the dark. Nothing undead,
nothing magic.

## Test

`python3 tests/buried_sites/run.py --byond-bin <BYOND bin>` runs its parts
in four worlds side by side (under two minutes; name parts, such as `tomb maps`,
to run only those). Each lists everything on every tile of a 150x150 land. For
each of the six plans it then lays the place both ways round, checks that its gates hold, opens
and works everything, takes every find, lights every lamp and closes it, once
drained and once with its water and bad air still in it. It visits the tomb,
leaves a body, a crate, blood and the whole treasure in it, saves and loads the
world with someone inside, lets it close by itself and restarts again. It does
the same with the church drained and its gate open, springs every trap of the
barrow, cistern and bunker, and deletes the steps of another site. The list must
be the same after each.

It digs a site out with a found map and records everything in it worth recording,
and checks how maps are found. It also walks every plan (every tile and find can be reached, every edge is
closed in, every picture exists), and checks where sites are put and which site
a land gets.
