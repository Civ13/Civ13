# Tides

`code/modules/1713/flood_tides.dm`. On a map with a flood sidecar
([River stages and flood depth](river-flood.md)) the sea rises and falls, and
high water stands on low land by the shore.

## The clock

The tide follows the real clock through the world calendar
(`sea_tide_tenths_mod`, counting whole tenths of a minute so the cycle stays
exact across midnight), so every region shares the same moon:

- High water comes every 62.1 real minutes, the 12 h 25 m of a game day's half
  tide. Each region is moved by its `world_longitude` (two tidal cycles per
  turn of the globe).
- Springs come twice a lunar month of game days (3,543.6 real minutes), when
  the range grows by 30%; neaps, between them, shrink it by 30%.
- `moon_fullness()` reads the same month, new at its start and full halfway,
  and lights the night ([sun-and-shadows.md](sun-and-shadows.md)).
- The sea's level is `amplitude * spring factor * cos(phase)`, in terrain
  levels above mean sea level. The usual amplitude is 0.6 levels, so spring high
  water stands at 0.78 and neap high water at 0.42. A map sets
  `tide_amplitude` to change it, or 0 for no tide.

`F.tide_step()` runs from the river tick once a minute, keeps `tide_level` and
bumps `flood_draw_revision` whenever the level moves by a twentieth of a level.

## Tidal land

Land counts as tidal where the sea reaches it over the ground. The first time
the tide tops a tile's ground, the 16 x 16 cell holding it runs the sea's own
priority flood from the salt water in the cell and 8 tiles around it, using
`flood_tile_ground` (graded ground plus half-walls and flood walls), up to
1 level. The cell keeps the level the sea must reach for each land tile.
`flood_ground_changed` drops the cell and its neighbours, so a sea wall of
sandbags or a raised bank keeps the land behind it dry from the next look.
Nothing is saved; cells are worked out again as they are asked for.

Depth on a tidal tile is the tide's level above its terrain height, and
`flood_depth_at()` takes the deeper of that and any river or hollow water. So
every flood effect applies to high water: wading bands, crops drowning,
fouled wells, fires going out, things on the floor floating, and the drawing.
`may_be_wet` lets the drawing look at land below the tide's level, and
`flood_refresh_view` draws while the tide is above mean sea level.

## Low water: the flats

When the tide falls 0.3 levels below mean sea level, the shallow salt water
touching the shore is bare; at 0.65 below (spring low water) it is bare two
tiles out. `sea_flats_bare(T)` asks the tile's distance to the shore
(`flats_shore_distance`, searched once and cached, dropped by
`tide_ground_changed`) against `F.flats_width()`. Deep water, ice and fresh
water never dry.

- A built hull refuses a bare tile like land (`tile_refusal`), so a hull lying
  on the flats as the tide falls stays there until it makes again.
- A modular ship stops when a frame would move onto one (`axis/ship` move
  check) and says she has taken the ground.
- The drawing shows mud (`silt3`) on bare flats in view.
- Examining bare flats and Check Movement say so.

## Tidal streams

Within 4 tiles of the shore the tide runs as a stream (`sea_tide_stream_at`):
towards the land while it rises, out to sea while it falls, strongest at
mid-tide (0.1 tiles a second beside the shore at an average tide, scaled by the
spring factor and the map's amplitude) and slack at high and low water. It
fades with distance from the shore. The bearing to the shore is the sum of
directions to land tiles in reach weighted by 1/d², searched once per tile and
cached (`shore_bearing_now`, dropped by `tide_ground_changed`). The stream adds
to the sea's current in `sea_current_at` (naval/sea_currents.dm), so ships feel
it and a log line reports it like any other set.

## What players see

- Examining salt water says whether it is high or low water, rising or
  falling with the minutes to the next turn, and whether it is a spring or neap
  tide (`sea_tide_text`).
- Check Movement names high tide instead of river floodwater on tidal land.

## Tests

`python3 tests/ecology_spawning/run_linux.py . tests/river_flow/tide_probe.dm`
checks the clock (high and low water, neaps), the beach flooding while the
hollow behind a ridge stays dry, a sea wall, the redraw and the player text.

## Not yet

Walking on bare flats is as slow as wading the shallows.
