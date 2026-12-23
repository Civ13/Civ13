# Sun and shadows

`code/modules/1713/sun_shadows.dm` gives continent maps a sun that moves through the day.

## The sun's path

The day already runs in phases (`code/__defines/time_of_day.dm`). Each daylight phase draws the sun at a fixed share of the local day, from sunrise (0) to sunset (1):

| Phase | Share of the day |
| --- | --- |
| Early Morning | 0.1 |
| Morning | 0.3 |
| Midday | 0.5 |
| Afternoon | 0.7 |
| Evening | 0.9 |

Night has no sun, except where the sun does not set. The sun's azimuth and elevation come from standard solar geometry (`sun_position`), using:

- the map's `sun_latitude` (degrees, south negative);
- the season's declination (`sun_declination`). Summer and the wet season give the local midsummer sun (23.44 degrees toward the local pole's side), winter and the dry season give the midwinter sun, and spring and autumn give the equinox.

So the sun rises in the east and sets in the west everywhere, stands south of overhead at noon in the northern hemisphere and north of it in the southern one, climbs higher in summer, and may not rise at all in a polar winter. A sun lower than 2 degrees counts as no sun. `sun_angles()` caches the answer per latitude, season and phase.

Some of the latitudes (the map files in `nomads/` hold them all):

| Region | `sun_latitude` |
| --- | --- |
| North America | 35 |
| South America | -20 |
| Gaia | 45 |
| Europe | 50 |
| Desert | 25 |
| Jungle | 2 |
| Asia | 40 |

An expedition land takes its latitude from its row on the [world chart](world-chart.md) (`expedition_land_latitude()`): the middle row is the equator and the top and bottom rows are 75 degrees north and south. A free slot and a land off the chart have no sun.

Mars (25) and the Moon (45) have their own `sun_axial_tilt`, 25.19 and 1.54 degrees, so the Moon's sun takes the same path all year, and their own `sun_sky`. `SUN_SKY_DUST` makes Martian daylight butterscotch with a bluish dawn and dusk. `SUN_SKY_NONE` keeps the Moon's sunlight white at any height and never fades its shadows under cloud. A Martian winter sun gives solar panels about a tenth less at noon.

Other maps leave `sun_latitude` null and keep the old grey daylight with no sun shadows. `sun_latitude` is map data and is never saved.

## What the sun changes

- **Daylight strength.** `daylight_level()` is what every daylight reader asks. On a map with a sun it is `sun_light_at()`: the phase table (`time_of_day2luminosity`) is the light of a spring day at 45 degrees, and a lower sun than that dims its phase, to 70% with the sun on the horizon. A phase whose sun is below the horizon gets twilight, 0.25 at the horizon fading to the night's 0.1 twelve degrees below it, so a polar winter day is dark with a little light at noon. A midnight sun lights the night. The moon adds up to 0.08 to the night's light at full (`moon_fullness()`, the tides' own month in [sea-tides.md](sea-tides.md)) and nothing at new; it is read once a phase, and only under a sky with `SUN_SKY_AIR`. Day length does not change elsewhere: five phases of light and one of night. On the server's own daylight path the level is kept until the next phase, because it is baked into each tile. Solar panels scale by `sun_strength_at()`, and daylight switches, sun sights and lookouts ask `sun_is_down()`.
- **Daylight colour.** `sun_daylight_tint()` multiplies the daylight term per colour channel by `sun_elevation_tint()`: white with the sun 40 degrees or more up, warming toward 1.18 / 1.00 / 0.78 at the horizon, so a low winter noon is a little warm too. Any phase with no sun is slightly cool (0.84 / 0.93 / 1.14). Both daylight paths use it: the server's overlay matrix (`lighting_overlay.dm`) and the client's light-mask plane master (`plane_master.dm`, live servers with `DAYNIGHT_CLIENT_TINT`).
- **Tree shadows.** Trees, jungle trees and palms register in `sun_shadow_casters` and wear one shared overlay image (`icons/effects/sun_shadow.dmi`, drawn by `tests/sprites/create_sun_tree_shadow.py`) on the floor plane, below every object and never clickable. A matrix turns it away from the sun and stretches it by `1 / tan(elevation)`, capped at 2.2 times the tree's height. A soft contact pool at the trunk foot, strongest under a high sun, keeps noon shade visible. Images are shared per shape, size, trunk position and sun, so a phase change is one overlay swap per tree. The black sprite only darkens the ground: it cannot tint the black background beyond line of sight. Shadows go at night.
- **Bush and rock shadows.** Bushes, berry bushes, cinchona, the large jungle ferns, bamboo, tree stumps, charred trunks and rocks cast their own outline (`sun_shadow_shape = "silhouette"`): the shared shadow object wears the caster's icon and state in black, laid over away from the sun about the sprite's foot and stretched like a tree's shadow, with the same contact pool. `sun_silhouette_fit()` reads each sprite's foot and width from its pixels once and caches them; shadows are shared per icon, state and sun. `sun_shadow_state()` returns null for sprites that lie flat (pebbles, the jungle rock fields, burned twigs). Tall grass, flowers and the small jungle ground cover cast nothing.
- **Mast shadows.** A ship's mast casts its outline the same way (`code/modules/naval/sea_shadows.dm`). The shadow rides in the vis_contents of whatever draws the mast, so it moves with the ship: the mast itself on a built hull's deck, or the frame it is fitted to on a workshop ship. A mast joins `sun_mast_casters` the first time it draws itself (`update_icon`), and `sun_shadows_phase` refreshes them all. Night takes the shadow away. Each mast keeps one shadow object, painted anew from the shared shadows as she leans, swings or the sun moves, and each player whose map is turned keeps one picture on it: a new object and a picture on it sent in the same tick could reach a client the wrong way round, and the shadow fell the wrong way for a moment.
- **Wall shadows.** On the surface of maps with a sun, opaque modular walls and closed opaque doors share thin shadows with adjoining sections. Shadows reach up to three outdoor ground tiles and stop at opaque tiles, roofs and indoor areas. Joined walls along a straight run cast one continuous silhouette. Roofs and independent obstacles still clip rays where they cross, including at corners. Ground tiles carry one combined black mask below objects, so overlaps do not darken twice. The mask is put together from ready-made rectangles in `icons/effects/sun_wall_shadow.dmi`, drawn by `tests/sprites/create_sun_wall_shadow.py`; the game never builds an icon for it, because every icon made at run time is a disk write the whole world waits for. The shapes come from the grid and the sun, not from wall sprites, so new wall art needs no new sheet. `tests/sun_wall_shadows/test_sheet.py` fails when the sheet, its script and the game's grid differ. The masks follow the sun phase and refresh near construction, movement, roof and opacity changes.
- **Hills.** On maps with a height file the slope shading is lit from the sun and higher ground casts shadows (`sun_hills.dm`). The shadow's edge is soft: the march toward the sun reads the ground between corners along grid lines, and a corner darkens by how far the ground stands above the sun's ray (`SUN_PENUMBRA` levels for full shadow, more for a far blocker), so edges do not follow the tile grid and half-level bumps cast nothing. The terrace lines are lit from the sun's side of the compass (see [terrain height](terrain-height.md)).
- **Cloud.** Shadows fade under cloud (`cloud_shadows.dm`). The air grid's cloud cover changes nothing up to 0.2 and counts as overcast from 0.8; between them a tile takes one of four steps, blended from the cells round it. An overcast sky leaves 10% of a tree, bush, rock, mast or wall shadow and half of the shade pooled under a crown, which is shade from the whole sky. `cloud_shadows_step()` looks every 30 seconds, only at shadows near a cell whose cloud has changed by 0.1, and at every mast, because ships sail from one cloud to the next. The faded shadows are shared like the crisp ones (`cloud_softened()`). Cloud does not touch the daylight term: the storms' drawn cloud shadow ([weather systems](weather-systems.md)) already darkens the ground under them by about 30%. The hill shading does not fade.
- **Ambient shadow.** The game plane's soft drop shadow leans away from the sun and likewise leaves black pixels black.

`sun_shadows_phase()` runs when the time of day settles (`apply_time_of_day_effects`). A season change takes effect at the next phase.

## Cost

Measured on Gaia (about 3,000 casters): about 60 ms of CPU per phase change for the tree shadows, spread over a few ticks, and under 1 MB of memory. The tint costs nothing on the client-tint path.

## Tests

`python3 tests/sun_shadows/run.py --byond-bin <BYOND bin>` compiles the full game with an isolated probe that checks the sun's path on every continent and season, polar night and midnight sun, the sunless default, and tree shadow sharing, swapping, night removal and registry clean-up, and the bush and rock outline shadows (sprite match, pixel fitting, flat sprites casting nothing), and shadows fading under cloud and sharpening again.

The surface wall fixture uses the pinned Linux BYOND compiler and daemon with sockets disabled by `strace`. Run `python3 tests/sun_wall_shadows/probe.py --byond-bin <BYOND bin>` from the checkout. Its evidence directory contains phase and invalidation work counts and the sprite exports. Run `python3 tests/sun_wall_shadows/render.py <evidence directory> <comparison.png>` with Pillow and DejaVu Sans to assemble the comparison. Add `--before <baseline evidence directory>` for a matched dusk comparison of the long wall and the open doorway. The exported masks and hitbox properties can be checked in the fixture; live client composition, click targeting and frame times need Dream Seeker.
