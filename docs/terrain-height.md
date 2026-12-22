# Terrain height (hills)

Optional per-tile hill levels for a map's ground. A step uphill costs extra
move delay, a step downhill saves a little, and slopes are shaded so players
can see them. It is off unless a map names a height file; every tile then
reads height 0. Gaia's surface (z 1) uses `maps/heights/nomads_gaia.txt`, designed from its terrain by the tool's
`design` command with `maps/heights/nomads_gaia.design.json`. The Nomads
maps of the other earth regions, Europe (z 1), Jungle (z 2), Desert (z 2) and
Asia (z 1), have their own `maps/heights/nomads_<map>.txt` and
`.design.json` made the same way.

This is separate from [geographic elevation](elevation.md) (metres per
rectangle, used for climate). Native z-levels still model caves, floors and
buildings; terrain height only shapes the ground within one z-level.

## Height files

`/obj/map_metadata` has `terrain_height_file`, a project-relative path such as
`maps/heights/nomads_gaia.txt`. The file is plain ASCII:

```
civ13-terrain-heights 2
size 500 350
z 1
<350 rows, north row first, 500 characters each>
```

Levels come in halves from 0 to 31.5 (`TERRAIN_MAX_LEVEL`). Each character is
one level: `0`-`9` then `a`-`v` for the whole levels 0 to 31, and `A`-`Z`
then `!#$%&+` for the half levels 0.5 to 31.5 (`A` is 0.5, `B` 1.5 and so
on). Version 1 files (`civ13-terrain-heights 1`, `0`-`9` then `a`-`f`, whole
levels 0 to 15) still load, which keeps small test fixtures readable. Several `z`
blocks may follow; z-levels without a block are flat. The size must match the
world. Any error (wrong header, size, row length, character or a repeated z)
leaves the whole map flat and logs the reason with `log_debug`.

The file is read once, on the first lookup, and kept as row strings (about one
byte per tile). Heights are map data, not world state: they are not saved, and
`terrain_height_file` and the cache are excluded from map metadata persistence.

## Movement

`client/Move` adds a slope term after the movement-intent costs, for living
mobs walking between turfs (not when buckled). The step's delay is multiplied
by `terrain_grade_factor(grade)`, where the grade is levels climbed (+) or
descended (-) per tile, capped at 4:

- uphill: `1 + 0.4 g + 0.1 g^2` (1.5 at one level, 2.2 at two, 4.2 at four),
  so every extra level costs more than the last; onto tamped earth the extra
  is halved;
- downhill: `1 / (1 + 0.45 g)`, fastest (0.55) at two levels; steeper drops are
  picked down more carefully again (0.65 at three, 0.75 at four).

Tile steps (tap to step, pulling, riding and the other tile paths, plus agent
and bicycle movement) use `terrain_slope_delay(from, to, step_delay)`: the
level change between the two tiles, once per tile.

Free slides (`terrain_free_slope_delay`) read the hill continuously:

- the grade is the blended height one tile ahead of the body's exact pixel
  position minus the height under it (`terrain_heights.sample`, bilinear
  between tile centres), divided by 1.41 on diagonals, so the pace changes
  smoothly as you slide across a slope instead of once per tile;
- held slides build momentum (0-1) going downhill, +0.25 per level. Momentum
  makes later steps up to 20% quicker, fades over about three flat tiles, pays
  up to 60% of the extra cost of the next climb (spending 0.5 per level), and
  is lost when you turn back or stop for more than about two steps' time. The
  first time it is full a player reads "You gather speed down the slope.";
- held pace is whole server ticks plus one (`human_subtile_held_pace`), which
  used to swallow most of a gentle slope. A held slide therefore aims at
  factor x the flat pace and carries the leftover part of a tick into the next
  step (`terrain_pace_carry`), so over a few steps the pace follows the curve
  exactly. Flat ground keeps exactly the flat pace.
- the speed itself eases: a held slide's speed (share of the flat speed,
  `terrain_pace_speed`) moves toward the speed the slope and momentum ask for
  at `TERRAIN_PACE_RAMP` (0.04 flat speeds per decisecond), so setting off up
  or down a hill starts at the flat speed and changes in a straight line. Each
  step takes the eased speed at its midpoint; while easing, no step's whole
  ticks go against the ramp (`terrain_pace_ticks`). Pausing or turning back
  resets it to the flat speed.
- whole-tick rounding (`human_subtile_held_pace` and the flat pace here)
  treats a twentieth of a tick as float noise, so a hill pace meant as whole
  ticks no longer costs a random extra tick.
- no step gets faster than 0.45 x its delay.

Average held pace compared with flat ground (tick 0.4 ds, walk 2.85 ds, run
1.9 ds, no momentum):

| Levels per tile | Walk before | Walk now | Run before | Run now |
|---|---|---|---|---|
| -2 | +29% | +82% | +20% | +82% |
| -1 | +29% | +45% | +20% | +45% |
| +1 | -18% | -33% | -33% | -33% |
| +2 | -36% | -55% | -45% | -55% |
| +3 | -44% | -68% | -57% | -68% |
| +4 | -53% | -76% | -62% | -76% |

Steep steps (3 or more levels in one tile, `TERRAIN_STEEP_LEVELS`) are felt as
well as paid for. `terrain_climb_effects` runs for humans after the slope
cost: scrambling up spends 0.5 stamina per level (half of that onto tamped
earth, scaled by the share of a tile actually moved, never below 0), and either
direction prints a short notice, at most one per 10 seconds per player.
Running down a steep step can trip (`terrain_trip_check`, also called for
agent characters): 10% per level past 2 (so 10% at three levels, 20% at four),
+10% at full momentum and +10% on an empty stamina bar, at most 50%. Walking,
stealth, blocked moves, partial steps, nudges and gentler steps never trip.
Once the step finishes the runner is knocked down (`Weaken(2)`) and rolls (`terrain_tumble`): the path
follows the steepest neighbour while each tile drops at least 2 levels (per
tile travelled), up to 6 tiles, and the body is thrown along it, spinning,
taking 2 brute for each tile reached, not for blocked or untravelled tiles.
Walls, blocking structures and water stop the roll; collision effects remain
separate. With nowhere to roll the runner just falls.

`terrain_step_levels(from, to)` is the shared signed, capped level change
that both procs use; it is 0 across built ground or without a height file.

Built ground is laid level: a step onto, off or across a built floor (any
`/turf/floor` except grass, dirt, snow, beach, rocky, gravel, mined floor,
trench and lava) or a built wall has no slope cost, and those turfs are not
shaded (`terrain_smoothed()`). Building or removing a floor updates the
shading through `ChangeTurf`.

Animals and computer-controlled people drawn as simple animals climb by the
same grade factor (`npc_slope_factor()`, applied in `ai_step()`), so a chase
uphill slows both sides. Their AI paces each step by its own delay, so going
down is never quicker than level ground. Flying ones ignore the slope, and an
animal no player is near walks natively, without the cost.

## Shading

Each tile corner gets a light level from -2 (shadow) to 2 (lit), computed from
the heights around it, with light from the north-west (`light_rows`). A tile
shows the sprite for its four corner levels, blended across the tile, so
neighbouring tiles join without seams; flat tiles (all corners 0) and water
show nothing. The 624 sprites in `icons/turf/terrain_shade.dmi` are made by
`scripts/terrain_heights.py bake-shading`; the tool's `corner_lights` and the
game's `light_rows` use the same maths, and the native test compares them.

The sprites are shared images in the turf's own `overlays`, on the floor plane
and layer 2.035 (above the ground, floor decals and fallen snow, below objects),
with `mouse_opacity = 0`, so they are never clicked and never saved. They were
first turf `vis_contents` objects: the server held them, but the real client
never drew them, so live hills looked flat (2026-11-09). The ticker places them
once per round (`terrain_shading_check`), `ChangeTurf` puts them back on
replaced turfs, including turfs rebuilt by a save load, and a floor icon rebuild
(`update_icon`, which clears overlays) re-adds them through `terrain_shade_icon()`.

The shadow is a faint dark blue-green (`DARK_COLOUR`) and the lit side a faint
warm straw yellow (near-white looked like snow), so grass keeps its colour and the hills do not read as lighting.

### Terrace lines

The tint alone read as lighting or cloud shadow, so every whole height level
also gets a soft lip line: dark where the drop faces away from the light, warm
where it faces it. Lines close together mean steep ground, no lines means
flat. A tile's sprite is chosen by its four corner heights (the mean of the
four tiles around each corner, rounded to half levels): the key is the lowest
corner's half-level remainder, then each corner's half levels above the lowest,
capped at 6, as nw, ne, sw, se (`terrace_key` in the tool and the game; the
native test compares them on every fixture tile). Neighbours share corners, so
lines join across tiles, and each sprite looks 12 pixels past its tile so a
line near an edge spills softly into the next tile. Lines are wide and soft
(10 pixels, fading out) so they sit quietly on grass. The 2,194 sprites are in
`icons/turf/terrain_terrace.dmi`, a second shared overlay beside the tint
(`terrain_terrace_overlay`), placed, refreshed and restored with it.
Where the sun lights the hills ([sun and shadows](sun-and-shadows.md)) the lines
are lit from the sun's side of the compass, one of eight. Two baked sets cover
them: the north-west set above, turned by quarter turns, gives the four
diagonals, and `icons/turf/terrain_terrace_n.dmi` (lit from the north) gives the
four cardinals the same way (`terrain_terrace_image`; a test checks that every
turned sprite equals the tile's own lines lit from that side).
Snow turfs (`/turf/floor/winter`) wear the same tint and line sprites through a
colour matrix (`TERRAIN_SNOW_COLOUR`) that turns the warm highlight near-white
and the shadow blue; a straw highlight on snow looked like stains.

Tuning: `TERRACE_DARK`, `TERRACE_LIGHT` (alpha by pixels below the lip) and
`TERRACE_CREST` (share of the first step drawn one pixel above the lip) in the tool; re-bake after changing them.

Tuning: `RELIEF`, `LIGHT_STEP`, `DARK_ALPHA` and `LIGHT_ALPHA` at the top of the
shading section of the tool (and `TERRAIN_RELIEF`/`TERRAIN_LIGHT_STEP` in the
game for the first two). Re-bake after changing the alphas.

## Floor covers and tamped earth

Built ground is level: `/turf/floor` subtypes other than natural ground,
built walls, and any floor or road cover (`/obj/covers` that is not a cover
wall) on a natural tile. `terrain_smoothed()` covers all three, so these tiles
have no slope cost and no shading. Covers refresh their tile's shading when
they are laid (`updateturf`) and removed (`Destroy`).

The stone rammer (`code/modules/1713/road_tamping.dm`, crafted from 2 stone and a wood handle
with no research) packs bare dirt into `/turf/floor/tamped_earth` in about
3 seconds (faster with strength). Tamped earth is packed, not levelled: it
keeps its height and shading, but a step uphill onto it costs half
(`terrain_packed()`, `TERRAIN_PACKED_UPHILL_SHARE`); downhill is unchanged.
Grass must be cleared with a shovel first, and snow, covers or crops block it.
Tamped earth never turns to mud, and a shovel breaks it back into plain dirt.

Grading changes the heights themselves, one level at a time. A shovel on
disarm intent cuts a dirt or tamped-earth tile down a level (about 10 seconds,
faster with strength), leaves loose dirt and drops a dirt pile
(`/obj/item/weapon/barrier`). The rammer levels toward the user's own tile
(`stone_rammer_level_direction`): on a tile higher than the one the user
stands on it pounds the tile down a level in the same time, leaves tamped
earth and drops the loosened dirt pile at the user's feet, so repeated blows
keep cutting until the tile is level with the user (or at the grade limit). On
level or lower ground it only tamps, and on lower ground it says to ram a dirt
pile in. The rammer on a tile with a dirt pile on it packs the pile in, raises
the tile a level and leaves tamped earth. A tile
moves at most `TERRAIN_GRADE_LIMIT` (2) levels from the file's height and
stays within 0-31.5; snow, covers, crops, dense objects or water within one tile
block it. The change is `turf.terrain_grade` (saved only when non-zero,
carried across `ChangeTurf`, re-applied by `after_load`). `set_level` patches
the height rows and recomputes the corner lights around the tile
(`light_char`, the same maths as `light_rows`); the original file rows stay in
`base_rows_by_z`.

Underground levels have no height rows; dirt there comes from shovelling out
cave rock, rubble and tunnel shafts (docs/underground-excavation.md).

## Tools

`scripts/terrain_heights.py`:

- `generate --map maps/nomads/nomads_gaia.dmm --z 1 --out maps/heights/nomads_gaia.txt [--seed N]`
  builds gentle heights from the turfs: water 0, beaches at most 1, rounded
  hills from smooth seeded noise on land that rises gently inland, and ridges
  near rock walls, with neighbouring tiles never more than 2 levels apart.
- `design --map maps/nomads/nomads_gaia.dmm --z 1 --spec maps/heights/nomads_gaia.design.json --out maps/heights/nomads_gaia.txt`
  builds heights that read the terrain, and is how Gaia's file is made. Rock
  walls, bare rock floors and lava are highland plateaus (level 8 at the edge,
  rising to 13, lava at 15). The land around a highland climbs steeply (3
  levels per tile) where the range is within 12 tiles of the sea and gently
  (1 per tile) inland. The coast is a low plain with rolling hills behind it;
  rocky shores that are already 4 or higher stay up as sea cliffs, and sandy
  beaches stay at most 1. Narrow arms of the sea are rivers: their valleys are
  low, but a bank that is already high stays as a gorge wall. Desert lakes get
  crater rims (level 4-5 right at the water), other lakes get gentle basins.
  Marshes stay flat. The JSON spec adds hand-placed features in game
  coordinates: `ridges` (a polyline, `height`, `width`, a steep and a gentle
  side), `passes` (rectangles where highland approaches are gentle), `scarps`
  (steep, with an optional `grade`), `craters` (lakes that get rims) and
  `flat` rectangles (optionally with a `height`). The ground around every
  spawn landmark is levelled, and each authored building or ruin (plating and
  built wall turfs) sits on one level; natural rock walls are highland, built
  walls are not. Any tuning value in `DESIGN_DEFAULTS` can be
  overridden in the spec. Walkable neighbours never differ by more than 4
  levels, the most the game counts for one step. Heights are rounded to the
  nearest half level, and nothing is designed above `max_level` (15 unless
  the spec raises it, up to 31.5); half levels give gentle slopes and low
  river banks the detail that floods need.
- `to-png` / `from-png` convert one z-level to and from a greyscale PNG (one
  pixel per tile, level x 8) so heights can be painted by hand.
- `check --heights FILE [--map FILE.dmm]` validates a file.
- `bake-shading [--out icons/turf/terrain_shade.dmi] [--terrace-out icons/turf/terrain_terrace.dmi]`
  `[--terrace-north-out icons/turf/terrain_terrace_n.dmi]`
  writes the shading and terrace line sprites.

## Line of sight

Ground between a player's eye and a target hides the target when it rises
above the sight line (`code/modules/visibility/los_terrain.dm`). Ridges hide
what lies behind them, the top of a plateau above eye level is hidden from
below, and a player on high ground sees further down the far slope. Hidden
tiles are drawn black by the geometric visibility presenter and refuse hover
and examine, like tiles behind a wall.

- The eye is 1.5 levels above the ground standing and 0.5 lying, resting or
  prone. A target shows when its top does: bare ground 0.25 above its level,
  items 0.5, dense objects 1, people 1.5 (0.5 lying), walls 3 and trees 5. So
  a person's head or a tree shows over a crest before the ground under it.
- Ground counts half its height for sight (`LOS_TERRAIN_RELIEF` 0.5) and a
  target still shows when its top is within 0.5 of the sight line
  (`LOS_TERRAIN_ALLOWANCE`). Height levels are steep for movement, so at full
  weight gentle slopes and small rises hid about a third of a Gaia view; now
  about a tenth is hidden, mostly behind ridges, cliffs and plateau edges. A
  3-level rise hides the ground just behind it but not a person; an 8-level
  ridge hides both. NPC sight uses the same rule; gunfire and seeing over walls
  use the real heights.
- The answer for one eye position is a ring sweep outward from the eye: each
  cell's sight-line floor comes from the two cells of the previous ring that
  the ray passes between, interpolated (like XDraw), so a whole view costs one
  pass instead of one ray per target. Hidden ground with at most two hidden
  neighbours is shown, which removes specks from one-level dips.
- Heights only change by grading, so the answer is cached per eye position
  (tile, sampled eye offset, posture, view radius; 96 entries) and shared by all
  players. Grading (`terrain_heights/set_level`) clears the cache and refreshes
  nearby viewers. Flat ground and levels without heights skip all of it.
- The displayed eye samples its half-tile offset when entering a different
  16-by-16 pixel quadrant. Movement within a quadrant does not resample it;
  crossing to another tile still refreshes the view. Sub-tile resampling pauses
  above `world.cpu` 85 and resumes below 60, and only for a player who moves:
  a player standing still keeps
  the same eye whatever the server load. Hover and examine use the exact offset.

A fresh answer for a 19x19 field costs about 2.3 ms on the pinned DreamDaemon
(`tests/los_terrain/run.py`); cached lookups are a list read. NPC sight and
gunfire do not use heights yet.

### Seeing over walls and trees

From high ground a viewer sees over lower blockers. Each blocker cell gets an
absolute top (its ground plus 3 for walls, doors and other opaque things, 5 for
trees), and a blocker that the 2D rule says is in the way is skipped when the
sight line from the eye to the target's top passes above it, measured at the
blocker's centre (`los_height_clears`). Inside roofed areas (`AREA_INSIDE`)
nothing is seen over walls: a roofed target or blocker keeps the flat rule.
Ground right behind a wall stays hidden; the further behind it, the more shows.

BYOND hides everything behind an opaque atom for the client whatever our
geometry says, so this needs the `SEE_TURFS|SEE_OBJS|SEE_MOBS` sight flags
(`mob.los_height_sight`). A viewer gets them only while its last published
snapshot has a blocker whose top is below the eye (`see_over`), and only
after that publication has masked every atom it cannot see. Every path that
leaves the presentation unpublished (retired context, failed capture or
publish, world reconstruction, ineligible body) drops them first.
`handle_vision` keeps them across its sight reset, and they are left out of the
presentation policy key. Because `viewers()` follows these flags,
`visible_message` checks the height rule (`los_height_message_hidden`) for such
a viewer. Remaining exposure while the flags are on: an atom created behind a
wall without moving is unmasked until the next refresh or the 1-second audit,
and `view()`-based checks for that viewer reach past walls (clicks on hidden
atoms still act on their tile).

### NPC sight

NPCs use a single-ray version of the same rule (`los_terrain_ray_blocked`):
one height sample per tile along the line from the NPC's eye to the target's
top, skipping the NPC's neighbours and the target's tile. It costs about
0.03 ms and agrees with the player sweep on about 98% of random pairs on Gaia.
`FindTarget` skips targets it hides, ranged human NPCs treat a hidden target as
out of sight (they move up, peek or suppress its last position instead of
firing), `ai_check_los` counts a ridge as cover and blocks peeks and raid
sightings over it, and nomad raiders do not fire over a crest. NPCs do not see
over walls from high ground; `view()` still decides walls for them.

### Gunfire

Bullets follow the same heights (`code/modules/projectiles/projectile_heights.dm`).
When a shot is first moved, `height_plan` draws a straight line from the
muzzle (the firer's ground plus 1.4 standing, 0.4 lying or prone) to the aim
point (the target's ground plus the clicked height on a mob, see Bullet drop,
or the firer's muzzle height above a clicked tile). For every tile it enters, `height_enter`
compares the line with the ground:

- Ground above the line stops the shot there: a ridge between shooter and
  target takes the bullet, and a shot fired downhill that misses lands in the
  ground beyond the target.
- Under the open sky, people, cover, walls and trees are passed over only when
  the line is above their top (the `los_target_top` values) by at least a
  standing body's height. A level shot over flat ground never is, so cover and
  bystanders work there as before; height advantage is what takes them away.
- Over a roofed tile the line either passes above the roof (ground plus 3) and
  skips the tile with everything under it, or keeps the ordinary rules.

#### Bullet drop

The line is really an arc: `height_at(d)` adds `drop_rate * d * (zero - d)`,
so the shot rises a little above the aim line, crosses it again at the
weapon's zero range and falls below it beyond. Zero and rate by class:

| Class | Zero (tiles) | Drop at twice the zero |
| --- | --- | --- |
| Rifle (default) | 12 | 1.5 levels at 24 tiles |
| Pistol | 7 | 1.5 levels at 14 tiles |
| Shotgun pellets, musket balls | 6 | 1.5 levels at 12 tiles |
| Musket pistol balls | 5 | 1.25 levels at 10 tiles |
| Arrows and bolts | 5 | 1.5 levels at 10 tiles |

The aim height comes from where the target was clicked (`p_y`): the bottom
of a standing mob's sprite is its feet, the top 0.85 of its height, and the
default mid-body. A mob lying down is aimed at 0.25 wherever it is clicked.
Holding over (clicking higher) reaches past the zero; a shot held too high
passes over the aimed-at mob (`height_misses`). A tile has depth, so across
the target's tile the arc covers half its slope either side of its centre
(`height_span`): when the ground takes the arc inside a tile, what stands
there can still be hit first, and a steep shot down from high ground
forgives more drop than a flat one. Drop applies only where the shot has a
height plan, so maps without a height file keep straight shots.

Shrapnel, shells, aircraft guns and redirected shots keep the flat rules. The
work is two height lookups and a square root per tile, about 0.008 ms against
0.001 ms without heights, and maps without a height file skip it entirely.

#### Lobbed arrows

Bows (not crossbows or slings) have two firing arcs, switched by alt-clicking
the bow in hand, the **Toggle Firing Arc** verb, and shown on examine. Direct
is the shot above: straight at the target, with arrow drop on hill maps
(sighted in at 5 tiles). Lobbed (`code/modules/projectiles/projectile_lob.dm`)
sends the arrow up a high arc that comes down on the clicked tile:

- The landing tile scatters around the aim point with a standard deviation of
  `0.25 + 0.08 * distance + |dispersion| / 25` tiles, so moving or a long
  lob lands less precisely.
- The arc rises `3 + 0.5 * distance` levels above the straight line from the
  bow (ground plus 1.4) to the landing point (ground plus 0.5). On the way it
  passes over people, cover, walls, trees and roofs; only ground above the
  arc stops it ("strikes the hillside"). Without a height file nothing stops
  it before it lands.
- On the landing tile it hits the aimed-at person with 70% chance (others
  standing there 42%), striking from above (head, chest and arms most often).
  A roofed tile takes it on the roof and a wall stops it; otherwise it sticks
  in the ground.
- Flight takes `0.3 + 0.06 * distance` seconds instead of a fraction of one,
  so a moving target can walk out from under it.
- It cannot be lobbed from under a roof. In flight the arrow sprite grows and
  rises toward the top of the arc.

Admins can use **Debug > Show Terrain Heights** to label every tile in view
with its level; use it again to hide the labels.

## Tests

- `python3 -m unittest tests/terrain_height/test_terrain_height.py` (offline:
  generator, file format, baked sprites, Gaia's file, movement and shading hooks).
- `python3 tests/los_terrain/run.py --byond-bin <dir>` (native: line of sight
  over hills on Gaia's heights against a Python reference, sweep cost, cache
  clearing on grading, and NPC sight rays against a reference and the sweep).
- `python3 tests/gunfire_heights/run.py --byond-bin <dir>` (native: real
  projectiles on a 16x8 hill world: ridge, hilltop over a wall, roof, people
  below the line, uphill to a crest, bullet drop with and without hold-over,
  a cliff shot forgiving drop, flat-ground controls and cost;
  NPC sight over the ridge; `--negative-control ridge|cover|margin|npc|drop|span|holdover` must fail).
- `python3 tests/bow_lob/run.py --byond-bin <dir>` (native: lobbed arrows on
  a 16x6 world: over a wall to a target the direct shot cannot reach, over a
  bystander, into a ridge, onto a roof, scatter growing with distance, flight
  time and the bow's toggle; `--negative-control arc|ridge|roof|scatter` must fail).
- `python3 tests/terrain_height/run.py --byond-bin <dir>` (native: the game's
  parser, lookup, slope cost and shading on a 12x12 fixture world, and the
  game's corner lights against the tool's).
