# The air grid

`code/modules/1713/weather_air.dm` keeps a coarse field of air over the map:
temperature, dew point, pressure and cloud cover. It is the base the later
meteorology steps build on (fronts in [weather-fronts.md](weather-fronts.md), the wind field in
[weather-wind.md](weather-wind.md), then fog, dew and frost).
Players feel its wind and its temperature: `get_temp()` starts from this air
([climate-normals.md](climate-normals.md)).

## Cells

The grid has one cell per 16 x 16 tiles, one grid for the whole sky like the
weather systems. Gaia (500 x 350) has 32 x 22 cells. A map that would need more
than 16,384 of them (larger than 2048 x 2048) gets wider cells instead: the
Outbreak county (19,968 x 16,128) has 139 x 112 cells of 144 tiles. With cells
of 16 tiles it had 1.26 million, which kept a processor core busy with nobody on
and took about 160 MB. Read the width from the grid's `cell`, never write 16.
Rain itself is worked out for each tile, so it is as sharp as on a small map.
When the grid is built,
each cell takes the most common climate at nine points across it, read from the
highest open-sky ground there, and is marked as water when most of those
points are open water. The grid is not saved: after a restart it is built
straight at the values below, so there is nothing to spin up. On a
[streamed-ground](streamed-ground.md) map, the air grid and weather systems always
size themselves to the full logical county (`weather_map_maxx()` x
`weather_map_maxy()`) rather than the currently allocated physical bubble grid,
translating physical bubble turfs to logical county coordinates via
`sparse_atlas_world_x()` / `sparse_atlas_world_y()`. Across both virtualized
streamed-ground worlds and fixed `1:1` maps tracked in `SPARSE_ATLAS_MODE_OVERLAY`
(Persistence continents, Ocean regions, Open Sea, Orbit, Extended Station, and
maps of at least 150,000 tiles), `weather_air`, `SSenv_weather`, and
`SSenv_ocean` hibernate (`0` solver ticks) whenever `SSsparse_atlas` reports
zero active interest bubbles (`sparse_atlas_should_hibernate_env(z)`), and step
dormant wilderness cells outside active 128-tile player/bed/craft bubbles at
`1/8` cadence (`SPARSE_ATLAS_DORMANT_STRIDE`). Ambient fixed-map world processes
(`river_current`, `self_cleaning`, `cleanable_piles`, `mouse_nests`, and
`ambient_dormant_ok` objects on `obj`) consult `sparse_atlas_atom_active()` and
`sparse_atlas_should_tick_ambient()` under the same `OVERLAY` dormancy schedule.

## Each weather tick

`weather_air_step()` runs from `weather_systems_step()` every 10 seconds. Each
cell moves part of the way toward its target:

| Value | Target | Share closed per tick |
| --- | --- | --- |
| Temperature | climate mean for the season's progress plus the daily offset (halved over water, a third under thick cloud), 2 C colder under a storm (3 C under a severe one, 10 C when that is over freezing land, a blizzard), 6 C warmer under a heat system, plus the warm and cold sides of a low | 10% |
| Dew point | from the climate's normal humidity (`climate_humidity`) at the day's mean temperature, so the air grows more humid as it cools at night, 10 points wetter over water, toward 97% under a storm, 20 points drier under heat | 8% |
| Pressure | 1013 hPa, down to 995 under a storm (983 severe), up to 1023 under a heat system, plus the lows and highs of [weather-fronts.md](weather-fronts.md) | 15% |
| Cloud | the storm's strength, or by day a grey sky when humidity passes 90% (by night saturated air lies as fog, [weather-fog.md](weather-fog.md)) | 20% |

The dew point never rises above the temperature.

## Readers

Each reader blends the four nearest cells, so values change smoothly:

| Proc | Answer |
| --- | --- |
| `weather_air_temp_at(atom)` | open-sky air temperature, C |
| `weather_dew_point_at(atom)` | dew point, C |
| `weather_humidity_at(atom)` | relative humidity, % |
| `weather_pressure_at(atom)` | sea-level pressure, hPa |
| `weather_cloud_at(atom)` | cloud cover, 0 to 1; the sun's shadows fade with the same grid ([sun and shadows](sun-and-shadows.md)) |

`weather_dew_point(temp, rh)` and `weather_relative_humidity(temp, dew)` use
the Magnus formula.

## Admin tools

The **Admin Map** has an *Air* menu that shades every cell by temperature,
humidity, pressure or cloud. Clicking a spot or a player also lists the air
there.

## Tests

```sh
python3 tests/ecology_spawning/run_linux.py . tests/weather_air/probe.dm
```

The probe checks the formulas, the starting values, gradual cooling at night,
pressure, cloud and humidity under a storm and a heat system, water cells,
the map data and the weather-tick hook. 200 settles of 24 cells take about
0.06 s, so Gaia's 704 cells cost a few milliseconds every 10 seconds.
