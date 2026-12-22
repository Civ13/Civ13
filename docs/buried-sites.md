# Buried sites

A buried site is a lost place cut into a land's own rock, right under the X of a
[treasure map](treasure-maps/README.md). It has no world of its own: digging at
the X clears old steps, the place is laid in one [rock storey](rock-storeys.md)
under them, and after the visit all of it is taken away and the rock is as it
was. Off until the host turns on the group option `ruins`.

| Piece | Where |
| --- | --- |
| The site: fit, choice of place, laying, closing, restore | `code/modules/persistence/buried_sites.dm` |
| The first plan, a rock tomb | `code/modules/persistence/buried_tomb.dm` |
| The map that leads to it | `code/modules/persistence/ruin_maps.dm` (`buried` on the map) |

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
cells and furnishings, and point maps at its id in `ruin_map_issue`. Finds are
made when their piece is opened (`finds`), so nothing unopened exists to be left
behind. Dangers are pits, falling stones and the dark: nothing undead, nothing
magic.

## Test

`python3 tests/buried_sites/run.py --byond-bin <BYOND bin>` lists everything on
every tile of a 150x150 land, then lays and closes the tomb both ways up, visits
it, leaves a body, a crate, blood and the whole treasure in it, saves and loads
the world with someone inside, lets it close by itself, restarts again, and
deletes the steps of another. The list must be the same after each. It also
walks the plan (every tile and find can be reached, every edge is closed in, the
burial is shut until the hidden wall is found) and checks where sites are put.
