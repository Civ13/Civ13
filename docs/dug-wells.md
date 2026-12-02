# Dug wells

`code/modules/1713/dug_wells.dm`. Players dig their own wells instead of
needing a natural puddle to build one over. Nothing ticks: a dug well works
out its water when someone uses or examines it.

## Digging

A shovel's dig menu has **Well**. The first spit makes a waterhole
(`/obj/structure/sink/puddle/waterhole`, `dug_depth` 1); choosing Well again on
the tile, or using the shovel on the hole, digs a spit deeper or fills it in.
Each spit takes 15 seconds plus 5 for each spit already dug (faster with a
better shovel and more strength), leaves one dirt pile, and tells the digger
what the earth at the bottom is like: dry, damp (water a few spits down), wet
(one more spit) or seeping.

A well cannot be dug on built floors, in water, in a drain, cesspit or latrine,
at a tunnel entrance, or where a puddle or well already is.

## The water table

`well_water_table(turf)` is the depth to water in spits:

    1 + 0.5 x (terrain height - river stage of the tile's reach)

plus 2 in desert, 1 in semiarid and 0.5 in savanna areas, less 0.5 in jungle,
never under 0.5; 0 under floodwater. A dug well adds 1 while its `dry` flag is
set (dry season, heat wave event) and 1 under a heat weather system. The
standing water is `dug_depth` less that. Without a height file the land counts
as level 0.

On Gaia about 60% of the land is under level 2, 87% under level 8 and almost
all under level 14, which are the limits of the three kinds of well.

## Linings

| | Deepest | Made with | Notes |
| --- | --- | --- | --- |
| Waterhole | 2 spits | shovel | A puddle: muddy water (the puddle illness rolls), half the recharge |
| Timber-lined well | 5 | 4 wood, Primitive Construction | `/obj/structure/sink/well/timber` |
| Stone well | 8 | the stone, sandstone and marble well recipes | The existing well types |

Well recipes need a puddle or a dug hole on the builder's tile
(`well_build_site()`), and a lining may replace another kind on a dug well
(`well_relining()`). The new well takes over the hole in
`/obj/structure/sink/well/on_runtime_spawn()`: depth, water, the dry flag and,
from a well, the foul flag and its existing windlass or pump. A well over a natural puddle has `dug_depth` 0 and
is a spring as before: 750 units, refilled by the old loop.

## Water

A dug well holds 150 units for each level of standing water (at most 750) and
gains 100 a minute per level, counting at most 3 levels; a waterhole gains
half. `dug_settle()` adds what has seeped in since the last use. Water more
than 2 spits down cannot be drunk from the hands and takes longer to draw into
a container. A drink from the hands takes 10 units.

Dug wells are wells and waterholes are puddles to the rest of the game, so
waste and sewage nearby, floodwater and soap still affect them.

### Cleaning a fouled well without soap

Right-click a lined well and choose **Clean Out Well** while holding an
empty, open bucket and a shovel. Wait out any flood and clear the nearby
waste or stop sewage or other pollution reaching the well first. You bail
out and discard the foul water, then scrape out the mud and debris. Stay
next to the well with both tools until both steps finish. Bailing takes 18
seconds by hand, 10 with a windlass or 6 with a pump; scraping takes 12
seconds at base work speed. If scraping is interrupted, the well starts
refilling again but stays fouled. After a successful cleaning, let fresh
water seep back in. This clears fecal fouling only, not mercury, radiation
or an ongoing source of contamination.

### Keeping runoff out

Right-click a lined well and choose **Improve Well**. Hold the tool in one
hand and the requested materials in the other. These improvements do not
clean an already-fouled well or stop contamination seeping in from waste,
sewage, or industrial pollution:

| Improvement | Materials | Protection |
| --- | --- | --- |
| Raised rim | Hammer and 3 stone | Keeps out floodwater below waist depth |
| Wooden cover | Hammer and 2 planks | A closed cover keeps out ankle-deep runoff; open it for manual access or windlass use. A hand pump still works while shut. |
| Runoff drain | Shovel and 2 stone | Diverts ankle-deep runoff to lower, dry ground or into an adjoining drain ditch. Build while standing on the lower tile directly north, south, east, or west of the well. A silted, blocked, or submerged outlet stops protecting the shaft. |

The same tool removes an improvement through **Improve Well** without
materials. The Improve Well window shows what each improvement does and
whether it is fitted, and greys out a row with the reason when the tool,
materials or standing tile are wrong. Replacing a dug well's lining retains its improvements. No
combination of these upgrades stops a waist-deep flood.

## Fittings

`/obj/structure/well_fitting` is built standing on any lined well (a craft
guard refuses it elsewhere) and stays on the well's tile as its own object;
clicks on it go to the well, a newer fitting replaces the older, and it is
deleted with the well.

| | Made with | Draw |
| --- | --- | --- |
| Windlass and pail | 4 wood and 2 rope, Cooperage & Containers | 2 seconds |
| Cast iron hand pump | 6 iron, Iron Tools | 1 second |

With a fitting, one drawing fills the whole container (`draw_into()`, with the
same foul-water rule as the sink code) and water at any depth can be drunk
from the hands.

## Taking a well apart

Every well can be removed, map-placed and older ones included.

- A hammer on a well takes its fitting down first (8 seconds; half the
  materials back), then, after a confirmation, breaks up the lining (20
  seconds; 3 stone or 2 wood back). `well_break_lining()` leaves a bare
  waterhole of at most 2 spits where the well was dug, or the puddle where it
  was built over a spring.
- A shovel fills a bare waterhole in. It refuses on a lined well.
- A blast at severity 1 fills a well or a waterhole in; at severity 2 it fills
  a waterhole and half the time knocks a lining out with nothing salvaged.
- Breaking a lining and filling a hole in are written to the game log with the
  player and the tile. Deleting the well by any other means takes the fitting
  with it.

## Tests

- `python3 tests/ecology_spawning/run_linux.py . tests/river_flow/wells_probe.dm` (native).
- `tests/river_flow/test_flood.py` `DugWellsTest` (wiring, recipe, art states).
- `python3 tests/sprites/create_wells.py --check`.

## Municipal Waterworks (1903 and later)

On book-research worlds, a lined well can be a public workshop and research site:

1. Right-click the well and choose **Survey Municipal Well**. This records an
   observation about the water supply and nearby runoff or waste, not a
   safety certificate. The first survey teaches Medicine, with a smaller
   share for Natural Science. Before 1903 the municipal choices say so and
   do nothing.
2. Fit a cast iron hand pump. A character who has studied **Germ Theory** can
   hold one cloth and one charcoal and choose **Fit or Service Municipal
   Filter**. The shared pump works for anyone who can reach it.
3. Stop the source of pollution at a surveyed, fouled well, then draw at least
   10 units with the pump into an
   empty open vessel while there is enough media to treat the whole draw.
   This records a field trial. Clean wells, short or partial batches, mixed
   vessels, and radioactive draws do not count. Do not foul or neglect a
   working well just to get an observation; only the first trial at each well
   counts and the repeat bonus is capped.
4. At a research bench working on **Municipal Waterworks** (after Germ Theory
   and Steam Power), contributors can report the survey, fitting and trials.
   Different people can do each task. The first trial is worth more than the
   bonus for one operator completing trials at three separate wells. The
   survey, fitting, and initial trial can still come from different people.
   Read or copy the
   published chapter as for existing research; someone who knows it can fit
   longer-lasting replacement media.

The in-game filter reduces fecal contamination in the water drawn through the
pump, not in the well itself. It does not remove salt, metals or radiation,
and it never makes a contaminated draw sterile. Keep using the existing
cleanup, runoff protection and boiling mechanics. This loop does not require
a shop, buyer or outside faction.
