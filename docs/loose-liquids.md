# Loose water and lava

Code: `code/modules/1713/liquids/` (`loose_liquid.dm` the liquid, `liquid_feeds.dm` where it comes from,
`crater_eruptions.dm` the volcanoes), defines in `code/__defines/liquids.dm`, moved by the `liquids`
process (`code/processes/liquids.dm`). Art: `icons/effects/loose_liquid.dmi`, cut from the game's own
floodwater and lava by `tests/sprites/create_loose_liquid.py`. The rules come from Pocket Stronghold 13's
flowing water and magma, fitted to Civ13's terrain heights, trenches and storeys.

Rivers, lakes, canals and the lava of a crater are turfs: they never run dry and never rise. What is let
out of them is a `/obj/structure/loose_liquid`, 1 to 7 units deep on one tile and one storey. Five units
are one terrain level, and a trench is a full tile (7 units) deeper than the ground beside it.

## How it moves

A turn is half a second. Only liquids that were stirred take one; the rest are looked at again every
10 seconds, so a wall taken down or a door opened needs no hook of its own.

| Rule | Water | Lava |
| --- | --- | --- |
| Falls down cellar and rock steps, unless a trapdoor is shut | yes | yes |
| Evens out with the four tiles beside it, over the terrain, so it runs downhill | every turn | every 8th turn |
| Left behind as it runs | nothing | a skin of 1 unit |
| How far it goes | until it is a film | 40 steps from where it came out |
| Each 10 seconds | 50% to lose a unit into soil; on other ground a film dries at 30% | 10% to lose a unit; the last one hardens |
| On meeting the other | boils away unit for unit | hardens |

Walls, shut doors, windows, shut sluice gates, standing flood walls and undug rock hold both back
(`holds_back_liquid()` for objects, `liquid_open()` for the tile). No more than 1200 tiles are covered at
once. Hardened lava turns soil and trenches into cooled lava (`/turf/floor/dirt/dry_lava`), and leaves an
obsidian nodule 10% of the time, 30% when water did it. Paved ground and storeys keep their floor.

## Where it comes from

| Source | What happens |
| --- | --- |
| A trench dug beside a crater | Fills with lava, as far as lava runs. The crater doesn't run dry. |
| A canal at the head of cellar or rock steps | Pours down the steps until the storey is full. |
| A gallery dug beside a flooded cavern passage | The passage's water runs in until it stands level on both sides. It is taken from the passage. |
| A gallery dug beside molten cave rock | Up to 12 units from each pool tile run in. Examining a rock face beside molten rock says that it is hot. |
| An erupting crater | See below. |

Canals, open passages, molten pools and trenches that stood before this came in stay as they were until
somebody digs beside them. Trenches beside water still flood as `docs/canals.md` says; a shut sluice gate
in a trench now stops that water too.

## Craters that erupt

Only on a persistent land with a height file, from its pools of lasting lava (`/turf/floor/lava/permanent`).
Val, 2026-12-28: "Rarely, with a warning".

1. Each minute that someone is playing there is a 1 in 15000 chance, about once in 250 hours of play, and
   none within 72 hours of the last while the world runs.
2. Everyone on the level is told that the ground trembles and in which direction the volcano lies. A
   second message comes two minutes before the eruption.
3. After ten minutes 400 units of lava come over the lowest dry part of the rim, 7 every four seconds.

The lava runs down the slope and stops within its 40 steps. On the real craters it reached about 18 tiles
at most (worked out on their height files). The warning is not saved, so a world that restarts during it
doesn't erupt. An eruption that has begun is saved with what it has left. The Africa and Island Nomads maps
keep their own eruptions (`natural_disasters.dm`).

**Erupt Volcano** (admin, Special) has the nearest crater erupt, at once or after the warning.

## What it does

- Loose water counts in `flood_depth_at()` and `storey_water_share()`, so wading, swimming, choking,
  drowned crops and doused fires work in it as in floodwater. Only river floodwater pours down cellar steps
  by `flood_storey_cellars.dm`, and only it is drawn by `flood_effects.dm` (`river_flood_depth_at()`).
- Lava burns and lights whoever stands in it, and burns up what is flammable, including a wooden door
  or cover that holds it back. A bridge over a trench keeps people off it.
- Loose lava within 3 tiles heats a geothermal well head like a crater does.
- An open container bails water, and 20 units of water poured on lava harden one unit of it.
- Cellar pumps lift loose water within their reach once a minute, the deepest first.
- Click-to-move goes round lava and water over a person's head. Nobody is put to bed in lava.
- Depth, kind, steps left and storey are saved.

## Tests

    python3 tests/loose_liquids/test_source.py
    python3 tests/ecology_spawning/run_linux.py . tests/loose_liquids/probe.dm 90
    python3 tests/ecology_spawning/run_linux.py . tests/loose_liquids/save_probe.dm
    python3 tests/sprites/create_loose_liquid.py --check
