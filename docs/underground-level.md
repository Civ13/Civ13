# Underground levels: mine floors

Only a mine world has underground levels now
([deep mines](multi-depth-mining.md),
[mine_world.dm](../code/modules/persistence/mine_world.dm)). A land has no cave
level: its underground is rock storeys of the surface
([rock storeys](rock-storeys.md)). The code is in
[dug_underground.dm](../code/modules/multiz/dug_underground.dm).

## Unformed rock

A mine's first floor is compiled into its map (`underground_compiled_z = 1`,
written by `tools/procedural_maps/mine.py`) as one key,
`/turf/sky/building/unformed`: solid rock nobody has reached, with no
constructor work and no lighting (`lighting_never`).

Each deeper floor is added under it as a new plane, physically
`world.maxz + 1`. `world.turf` cannot change at runtime (probe 2026-11-16,
516.1688: "Cannot write to world.turf"), so the plane is grown as the world's
native fill, `/turf/sky/building`, with every constructor skipped
(`building_allocating_z`). On a mine floor that fill means **unformed rock**
too. It has no icon, lighting, registry entry or saved field, and
`/turf/sky/building/Enter` refuses everything but ghosts there. Growing a
1020 x 1020 plane natively took 0.44 s and 6 MB; putting it in the cave area
took 0.23 s and 8 MB.

A bedrock cell at (1, 1) marks an added floor, so a restored world recognises
it from its saved cells alone. `underground_levels()` caches the floors in
`underground_live_levels` while those markers stand.

## Deeper levels

A mine has `underground_depth` floors, set from the host's record of the mine
(`floors` in `config/mine.json`). A deeper floor is added the first time
someone digs down from the deepest one (shovel or ant Dig > Tunnel, "Down";
each floor down takes another 100 deciseconds, `underground_shaft_time`).
Tunnels up go the other way between floors. A floor is only ever added under
the deepest one, so the added floors' z order is their depth order, and a
restore, which recreates levels in z order, keeps it: `underground_levels()`
lists them shallowest first, `underground_depth_of(z)` gives a floor's depth
and `underground_z_at(depth)` the reverse.

`multiz_column()` orders every level as a ladder climbs them: the deepest
floor first, then the other levels; `multiz_level_below`/`above` step through
it. The practice level and a retired cave (below) are left out.

Each depth forms from its own seed (`pocket2`, `vein2`, ...); a mine's seed is
its generation's own (`underground_seed`), so a mine that formed again has new
veins.

Admission (`underground_admitted` in the world level budget): a floor is added
only as the next one down, while the world's plane is within
`DUG_UNFORMED_MEASURED_CELLS` (1,050,000 cells). An unformed plane costs about
14 bytes a cell until dug, so the floors are left out of the charged cells and
the total-cell ceiling (`free_planes`), count as ground planes so they never
use up a roof level (`ground_planes`), and a restore, which cannot see its
floors before the cells load, counts every one the mine may add
([level budget](new-z-budget.md)).

## Lifts in dug shafts

A lift can travel between mine floors through dug openings lined up in the
same column. Leave each opening clear and open any floor hatches before moving
the lift. Closed hatches, flooring, and fixed obstructions still block the
shaft. The platform holds riders at the hole only while it is at that stop.
Use an iron lift car for heavy cargo.

## What each depth holds

Every depth has its own ore table (`underground_ores.dm`). Its factor
multiplies an ore's chance in `continent_ore_factor`, together with the land's
own rate, so every era gate and continent rate still applies: depth makes an
ore richer where it is already found, never earlier. A mine floor uses its
true depth below the surface (`underground_true_depth`: the mine's top depth
plus the floor), and rock storeys use the depth of their band
([rock storeys](rock-storeys.md)). Depth 1 keeps the ordinary table
(factor 1). Factors for depths 2, 3 and 4:

| Ore | 2 | 3 | 4 |
| --- | --- | --- | --- |
| copper, tin, iron, calamine | 1.5 | 1.25 | 1 |
| lead | 1.5 | 1.5 | 1.25 |
| coal | 2 | 1.5 | 1 |
| saltpetre | 1.25 | 2 | 1.5 |
| sulphur | 1.25 | 2 | 2.5 |
| silver, gold (and their lodes) | 1.5 | 2.5 | 3 |
| diamond | 1.5 | 2.5 | 4 |
| uranium, rough gemstones | 1.5 | 2 | 3 |
| nickel | 1.5 | 2 | 2 |
| cobalt, chromite | 1.25 | 1.5 | 2 |
| obsidian, cinnabar | 1 | 1.5 | 2 |
| bauxite | 0.5 | 0.25 | 0.25 |
| flint | 0.5 | 0 | 0 |

So depth 2 is the iron, copper, tin and coal level, depth 3 the silver, gold,
gems, sulphur and saltpetre level, and depth 4 the richest precious veins,
diamonds, uranium and alloy ores. Bauxite is weathered surface rock and flint
is chalk, so they thin out with depth. Depths 5 to 8 are reached only in a
deep shaft ([deep mines](multi-depth-mining.md), "Depth and ore").

## Forming on demand

Real turfs form only where play reaches:

- `dug_underground_form(T)` turns one unformed cell into the turf the
  generator gives it and lights it.
- Every `ChangeTurf` on a floor that leaves an open (non-dense) turf calls
  `underground_opened()`, which forms the eight neighbours. So an open cell
  never touches unformed rock, and nothing needs to see or enter it.
- Breaking into a natural pocket forms the pocket too, up to 400 open cells;
  past that the pocket's far side forms as rock.
- Falling, holes and explosions that reach an unformed cell form it before
  they act on it (`/turf/sky/building/ex_act`); anything that does arrive on
  an unformed cell (not during a save) forms it as dirt first.

The generator `dug_underground_cell(x, y)` is deterministic: lattice noise
seeded by the map's underground seed (md5 per lattice point), plus the tile
straight above (`dug_underground_rock`). A cell always forms the same way, so
nothing but formed cells needs saving. The map edge forms as bedrock.

## Saves and loads

An added floor saves sparse, kind `building`, around the unformed baseline:
the saver's sleeping-cell shortcut (`building_cell_asleep`) skips unformed
cells without comparing fields. A floor nobody has dug saves only its marker.
The compiled first floor saves as kind `ground`; its baseline is the unformed
subtype, so only formed cells are written.

The restore allocates added floors the same way (constructors skipped) and
loads the formed cells on top. `restore_dug_underground()` then puts cells the
load left in the world's default area back into the cave area and lights
formed cells.

## Water above

`underground_above(surface)` reads the tile straight above a first-floor cell
(`underground_surface_z()`, which on a mine, with no land over it, falls back
to z 1):

| Above | Forms as | When opened |
| --- | --- | --- |
| Deep saltwater (sea) | `/turf/wall/rockwall` (cannot be dug) | - |
| Deep fresh water, or water on a river reach | wet rock, `/turf/floor/dirt/underground/wet` | breach: pours like a tunnel mouth while the water above stays |
| Shallows, swamp, coast water | wet earth, `/turf/floor/dirt/underground/mud` | seeps 0.3 deep (`MUD_SEEP`); bailing or a pump keeps it back |
| Lava | hot rock, `/turf/floor/dirt/underground/hot` | never: it cannot be dug and burns whoever touches it |

Deeper floors take only the sea floor and lava from above, and their open
cells never breach. No natural pockets form under water or lava. Breaches
(`tunnel_breaches`, [flood_cellars.dm](../code/modules/1713/flood_cellars.dm))
feed the existing tunnel water; packing the breached cell with earth stops it.
Breaches are not saved; the restore finds them again with
`underground_breach_scan()`. Tunnel water needs the map's river flood file.

## Retired compiled caves

Desert and Jungle were compiled with a cave at z 1 under a z 2 surface. That
level stays allocated as a retired cave (`retired_cave_z = 1`), because the
saved surface has to stay on the level its map file puts it: unformed rock
that nothing reaches, left out of `underground_levels()` and
`multiz_column()`. Gaia had one too until 2026-12-13, and Mars and the Moon
until 2026-12-14, when their empty z 1 was cut from the map file and their
surface became z 1 (docs/retired-level-cut.md).

Other maps:

- Single-level maps (every other land, expedition lands, round maps) get no
  dug cave; their underground is rock storeys and cellars.
- Round maps built with several levels (TDM and the like) keep their own
  levels and authored tunnels.
- Legacy Tunnel digging (shovel) and ant digging only dig to a level that
  exists in the vertical column (`multiz_level_below`/`above`); with none,
  the bedrock is right below.
- Saves made when lands still had caves may hold `/obj/caves_retired_marker`
  on the surface corner; it loads and does nothing.

The migrations that moved the lands' caves and Gaia's sea layer onto storeys
ran on every region in December 2026 and were removed
([rock storeys](rock-storeys.md), "Retired migrations").

## Admin view

Admin > Debug > **Level Report** lists every level: ground, a retired cave,
each mine floor by depth (compiled or added), open air and practice rooms,
with the number of formed cells and how many of them are open. It walks each
plane, so it takes a few seconds on a large map.

## Quarrying at the bottom

On a mine's last floor, a reinforced quarry charge can loosen a new layer of
bedrock beneath an exposed, clear floor. If the blast opens no neighbouring
solid rock, it leaves one cluster under the charge. Mine it with a pickaxe,
then clear the loose stone before repeating. Each cluster yields 20 stone
blocks and no ore of its own; crushing the blocks can still turn up the
land's trace ores (`stone_crushing.dm`), but ore seams need virgin rock. This
does not make a shaft or change the floor level. A built floor, structure,
ladder, floodwater or unfinished cluster blocks a new floor cluster.
