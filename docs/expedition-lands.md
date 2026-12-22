# Expedition lands

A land a crew sails to is built from its world-chart template
([world chart](world-chart.md), [plan](https://claude.ai/artifact/61LciJHKi6eKEUsYMfFgwE)).
The chart only keeps the template; the land is generated when a crew decides
to go there. This step is the generator: it turns a template into a region map.
An expedition slot compiles the map as its region map ([expedition slots](expedition-slots.md)).

```sh
python3 -m tools.procedural_maps land --template template.json --out lands/24-16
```

`--out` must not exist yet. The command writes:

| File | What it is |
| --- | --- |
| `land.dmm` | the region map, the surface alone on level 1, map **A New Land** (`/obj/map_metadata/nomads/expedition`) |
| `land.json` | the report: template, attempt, map hash, starts, supplies, timings and `slot_world` |
| `land.heights.txt`, `land.flow.txt`, `land.flood.txt` | the land's hill levels, river currents and flood reaches (below) |
| `bundle/` | the generator's seed manifest and a preview image; `--full-bundle` also keeps the typed IR and its sidecar (about 80 MB for a small land, 880 MB at a million tiles), which `verify` and `playable` read |

## From template to land

A land is built from its relief by the relief generator
([procedural maps](procedural-maps.md#relief-lands)). Its coasts, ranges,
rivers and lakes are shares of its own area, so the same template rules give a
sound land at 200 x 200 and at 700 x 700: a larger land has more rivers, lakes,
ranges and arrival spots, not the same few stretched.

- **Coasts**: every coast side of the template is open sea, with bays, headlands
  and offshore islets. The other sides are land that runs to the map edge. One
  coast side makes about a sixth of the map sea, four sides a little under
  half. The outer 14 tiles of a sea side stay deep, where ships arrive;
  shallows and reefs lie nearer the shore, and every land has a **harbour**: a
  landing with deep water beside it and a clear channel out.
- **Land type** gives the land its character (shares are of the land):

  | Land type | Mountains | Rivers | What you find |
  | --- | --- | --- | --- |
  | Coastal plain | up to 1%, more for chart ridges | 1.4-2.0% | open ground, woods and a few low hills |
  | River delta | as chart ridges | 1.8-2.6% | the largest river splits into branches before the sea; 5-9% wetland |
  | Marsh | as chart ridges | 2.0-2.8% | many lakes, 16-24% wetland |
  | Highlands | 13-18% | 1.4-2.0% | long ranges with passes through them |
  | Plateau | 5-7% | 1.0-1.6% | a tableland ringed by a scarp with gaps |
  | Fjord coast | 14-19% | 1.4-2.0% | deep inlets between rock walls |
  | Archipelago | 4-7% | 1.0-1.6% | separate islands with sounds between them: 4 when tiny, up to 13 at 690 x 690 |
  | Volcanic isle | 7-11% | 1.2-1.8% | a cone with a crater open on one side and old lava running down, 2 to 6 islands |

  A valley shut in by rock gets a pass, so the whole of an island can be walked.
- **Rivers** rise at springs and lakes, gather tributaries and run downhill to
  the sea or a lake; they cut gorges through ranges. Large rivers have a deep
  channel with fords. Hollows fill into lakes that spill by a river. Desert,
  savanna and ice-sheet lands get a third of the rivers; a swamp biome always
  has wetland.
- **Biome** sets the generator's climate and forest share, and then
  `tools/procedural_maps/land_dressing.py` dresses the land: the surface area
  (which sets the in-game climate: ice, tundra, taiga, forest, grassland,
  desert, savanna, jungle), its ground, its trees, and the plants and stones
  between them. Forests have dense hearts and thin edges, undergrowth lies
  under trees, scree under mountains and green banks along desert water.
  The report says `"planted": true`, and the slot world then scatters no plants
  of its own (`seeds_plants()` in `code/modules/persistence/expedition_land.dm`).
  A land made before this has no such flag and is seeded as before.
- **Size** sets the tiles a side. Smaller lands get more stone and supply sites
  per land tile; larger lands get more forage sites. Arrival spots are one per
  5,000 tiles of map, 6 to 48.
- **Seed**: the same template always builds the same land. A rejected candidate
  (for example too few safe arrival spots near fresh water) is retried with a
  derived seed, at most 8 times; the report lists the rejected attempts. In a
  test of 40 lands (every land type in five biomes, at 120 and 200 tiles) all
  built on the first attempt.

Lands already built keep the map they were built with.

## Grove

Every land but an ice sheet names one grove site: radius 6, on dry ground near
fresh water, as close to the middle of the land as it can be. The slot world
grows it when it seeds the map ([wild forage](wild-forage.md#grove-sites)).

## Hills, currents and floods

A hand-made map gets its [hill levels](terrain-height.md), river currents and
[flood reaches](river-flood.md) from three tools its author runs. A generated
land has no author, so `tools/procedural_maps/terrain_files.py` writes all
three beside the map, for the surface level:

- **Hills** follow the land's height above its sea, one level to 70 m of
  relief, from 0.5 on the beach to 15 on the highest ground. The game keeps
  water flat, so every sea, lake, river and swamp tile is level 0 and the
  ground climbs out of it one level a tile: a river high in the hills runs in
  a valley. No two neighbouring tiles differ by more than two levels.
- **Currents** and **flood reaches** come from the same builders the hand-made
  maps use (`scripts/river_flow.py`, `scripts/river_flood.py`), read from the
  land's turfs and hills, so the files are the ones the game already reads.

The host copies them to the slot world as `config/expedition_heights.txt`,
`.flow.txt` and `.flood.txt` ([slots](expedition-slots.md)), and the land's
map reads them from there. A slot without them (a free slot, or a land made
before lands had them) is flat, still and never floods. They add about 6 s to
a 690 x 690 land and well under a second to a tiny one.

## Timings and sizes

Measured in a cloud container with other lands building beside it, one run each:

| Size | Tiles | Total | Python memory |
| --- | --- | --- | --- |
| Tiny | 200 x 200 | about 6 s | 90 MB |
| Small | 300 x 300 | about 14 s | 180 MB |
| Medium (Gaia) | 500 x 350 | about 27 s | 340 MB |
| Massive, at its largest | 690 x 690 | about 75 s | 823 MB |

The host will be faster or slower; the expedition slots will measure the time
on Val's host before a crew waits on it.

A side may be 64 to 1280 tiles, and a template is refused when width x height
is more than 480,000 tiles (`MEASURED_CELLS` in `tools/procedural_maps/land.py`):
692 x 692 at most, which holds the largest massive land (690 x 690). The
generator itself runs past that (a 1132 x 920 relief land takes about 40 s),
but such a map is not a land a slot may open until a world that size has been
measured.

## One level, and its measurement

A land's map is its surface alone. The generator's second level, solid rock
under the whole land, was a boulder on every tile, and it is left out of the
map: mountains stand on the surface as rock to mine, and the land's underground
is rock storeys of the surface ([rock storeys](rock-storeys.md)), which add no
level. Lands used to add a dug cave level at boot; that was retired with the
cave levels.

The largest land, 690 x 690, measured in an isolated world in a cloud
container (BYOND 516.1688, Linux, no players; the limit is 3,072 MB):

| | Two levels (before) | One level |
| --- | --- | --- |
| Cells and boulders under the land | 952,200 and 476,100 | 476,100 and none |
| Start to setup finished | about 2.5 min | about 70 s |
| Memory after start | 1.3 GB | 0.7 GB |
| Saving the world | 15 min, 3.4 GB, and it failed | under 3 min, 1.27 GB peak |
| Reloading the save | not reached | about 4 min, 1.3 GB peak |

No run logged a runtime error. The start times include the two start-up
changes this measurement led to (the turf registry and start-up lighting,
#5355 and #5360): before them the two-level land took over twelve minutes to
start. Not measured: a land with players and buildings on it, and Val's host.

## Ore, rare finds and game

The report's `slot_world` (ore richness, ore kinds, rare finds, game) goes to
the slot's `config/expedition_land.json`, and the land world applies it
(`code/modules/naval/land_resources.dm`):

- **Ore:** every mined wall rolls once more for a lode of one of the land's
  ore kinds: 12% of walls on a rich land, 9% good, 6% fair, 4% thin, 2% poor.
  Iron and zinc need the Classical age and coal, lead, saltpeter and sulphur
  the Medieval age, as in ordinary mining. A volcanic isle adds obsidian.
- **Rare find:** gems (4% of walls give a rough gemstone), a rich gold or
  silver vein (3%, 8 ore) or diamonds (1%).
- **Game:** the land's animals are three times as common as usual, up to
  twice their usual cap (ecology spawning).

Tests: `python3 -I -B tests/procedural_maps/run.py ...` (`test_land.py`).
