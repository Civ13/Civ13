# Streamed ground

A map far larger than memory could hold filled in, on one z level. Ground is made around living, active
players and taken away after they leave. The goal is Project Zomboid's size: 19,968 x 16,128 tiles.

[Outbreak](outbreak.md) is the map that uses it. The code is in `code/modules/streamed_ground/`, its settings in
`code/__defines/streamed_ground.dm`, its probe in `tests/streamed_ground/`.

## How it works

- The compiled map is small (`32 x 32`). By default (`use_bubble_atlas = TRUE`, backed by `core/core_sparse_atlas.dme`
  in `SPARSE_ATLAS_MODE_VIRTUAL`; set `bubble_atlas=0` in `world.params` to fall back to `1:1` elastic grid sizing),
  `streamed_ground` packs disconnected active player clusters into adaptive `10 x 10`-square (`320 x 320`-tile) micro-slots
  (promoting clusters or safehouses to multi-slot `22 x 22`+ spans on demand and compacting oversized spans back to `1 x 1`
  once trailing squares unload) separated by impassable `2`-square (`64`-tile) void gutters, with a `1`-square (`32 x 32`)
  reserved origin box at `(1..32, 1..32)` for map metadata and staging. Within each bubble, a constant integer square offset
  preserves exact local Euclidean tile geometry (`block()`, `range()`, `get_dist()`, multi-tile vehicles, lighting, and 2.5D
  views work unchanged), while wandering bubbles re-center in place inside their slot once trailing squares unload and
  approaching players merge bubbles off-screen before entering visual range. Four players standing at all four opposite
  corners of a `19,968 x 16,128` county at once occupy a `1,024 x 1,024` physical z-level (`428.1 MB` PrivateMB instead of
  `2.5 GB`, leaving `3,572 MB` of free 32-bit virtual address space). Parked overlay, tree, roof, and block-plan pools
  scale dynamically with active visitor count, and per-square mutation dirty-bits (`possibly_dirty`) skip unnecessary
  1,024-tile pass-through `print_square()` fingerprinting and clean-unload scans. Once all squares unload and nobody is
  online for 10 seconds (`GROUND_GRID_EMPTY_DELAY`), `shrink_grid()` prunes empty bubbles, shrinks `world.maxx` and
  `world.maxy` back to `32 x 32`, drains parked pools and source caches, and hibernates the ephemeral weather grids.
  Unloaded tiles inside active physical slots and gutters are bare filler (`world.turf`), which costs the engine ~6.75 bytes
  each and runs zero DM code.
- The map is cut into squares of 32 x 32 tiles. A process looks for visitors (living players who are not idle)
  and loads the squares within 40 tiles of them, the nearest first. People moving fast also get the ground they
  will reach in a few seconds.
- A square stays while someone is within 72 tiles, and 30 seconds longer. Well-visited ground stays up to 5
  minutes. With more than 3,000 squares loaded, or when 32-bit virtual address headroom drops below the pressure
  threshold (`GROUND_VA_LOW_MB` / `GROUND_VA_BELOW2G_MIN_MB`), unneeded ground goes at once, the coldest first.
- The loader takes at most 60% of a tick and carries on in the next one. Only ground within 5 tiles of a
  visitor is loaded in one go.
- Changes are kept. When a square is unloaded, and every 10 minutes, the tiles that differ from what the seed
  makes there are written to `map_saves/ground/`. A square holding something that cannot be written (a
  person, a vehicle in parts) stays in memory. The 10 minute record and the one at a restart leave people and
  vehicles in parts out and keep everything around them.
- Squares are written one at a time. If the server crashes after something was carried from one square to another and
  only one of them was written since, it comes back twice or not at all. A normal restart writes them all.
- A restart waits, and tells the admins, while the disk refuses a square or the homes.
- `map_saves/ground/map.json` names the map and its ground source. Another map, source or size does not start on
  that folder: move it away first.

## Setting up a map

Set three variables on its `/obj/map_metadata`:

```dm
streamed_width = 19968 // multiples of 32
streamed_height = 16128
streamed_source = /datum/ground_source/open_country
```

Two more are for maps played as rounds: `streamed_folder` keeps its files apart from another map's, and
`streamed_fresh = TRUE` throws them away at the start.

A `/datum/ground_source` says what the seed makes: `turf_path(x, y)`, `area_at(x, y)` and `furnish(turf/T)`.
`turn_to(S)` and `prepare(S)` let it work out once what a whole square shares. It must give the same answer every
time, use `ground_hash()` rather than `rand()` for the lay of the land, and never sleep. `open_country` is the test
source.

`ground_hash()` is not linear: neighbouring places get unrelated numbers. A linear one drew the same blocks and
tent-shaped lakes along diagonals.

A thing wider than a tile is in the contents of every tile it lies over. The records count it only on the one it stands
on (`AM.loc == T`); so must any new loop over a tile here.

Things that work out a field a moment after they are made (a table's shape, the size of a bite) would count as changed.
List such a field in `ground_settled()`.

Set no variables on ground the source makes: a tile that ever had one changed keeps its per-instance var table until
the server restarts, and slows down later loading. Pick a turf type instead. Streamed floor and wall types guard their
`New()` work on `ground_placing`, keep default `flooring` implicit via `effective_flooring()`, skip perimeter filler
edges in `draw_floors()`, and stay out of map-wide registries while clean, bringing long-run soak retention down to
0.0 B/tile on Windows and 1.3 B/tile on Linux across 307,200 unique tiles (and loaded-tile weight down to 19 B/tile on
Windows / 35 B/tile on Linux).

## Loot

A source registers a container with `stock_first(O)` and fills it in `stock(O)`. Initial stocking is deferred until
someone first opens, examines or empties the container (`ground_unstocked` / `ground_ensure_stocked()`), so containers
in pass-through towns cost zero item atoms until touched and unopened containers do not mark a square changed. One that
was opened fills again once nobody has opened it for `streamed_loot_days` game days (two real hours each, counted on
the real clock; 30 unless the map says otherwise, 0 for never). It fills as its ground loads or as it is next opened. It
does not fill:

- in a safehouse,
- away from the tile it was stocked on,
- with a lock on it,
- while it still holds more than 5 things.

A container that was destroyed does not come back.

## Vehicles

A frame vehicle belongs to the square its axis stands on, and is written there whole by the vehicle codec that moves vehicles
between regions (`ground_vehicles.dm`, `extraction/vehicle_codec.dm`), with what lies in it. Its parts on a neighbouring
square are left out of that square's record. It is built again when that square loads. Animals in a trailer are written with
it; animals anywhere else belong to the ground they stand on, and wild ones that wander are not written at all.

## Safehouses

Players claim a building, ask others in and give it up on the [Safehouse display](vehicle-mfd.md#safehouse). A mode can
hand them out with `set_home()`. A claimed safehouse is free
again when nobody who lives there has been online for `streamed_home_days` real days (7; 0 for never). Time the server
is down does not count, and what stands in it stays.

## For game code

| Call | Use |
| --- | --- |
| `streamed_ground.is_filler(T)` | TRUE when `T` is unloaded filler (or null beyond the current physical grid); nothing may be put there |
| `streamed_ground.turf_at(x, y, create_bubble = TRUE)` | translates logical `x, y` (`1..width`, `1..height`) into its physical bubble slot (allocating or growing the slot grid when `create_bubble` is TRUE) and returns the physical `/turf` |
| `streamed_ground.world_x(A)`, `world_y(A)`, `world_xy(A)` | O(1) logical county coordinates for a physical atom or turf (`world_xy(A)` returns `null` inside a void gutter) |
| `streamed_ground.square_at(x, y)`, `square_at_turf(T)` | the loaded `/datum/ground_square` at logical `x, y` or physical turf `T` (`S.left()`/`S.bottom()` are physical; `S.world_left()`/`S.world_bottom()` are logical) |
| `streamed_ground.require(x, y)` | make the ground at logical `x, y` stand now, before moving something to it; never sleeps |
| `streamed_ground.set_home(name, x1, y1, x2, y2, people)` | a safehouse, at most 96 tiles a side: loaded while any of these ckeys is online, wherever they are. It holds at once; a write the disk refuses is tried again every minute |
| `streamed_ground.drop_home(name)` | forget it |
| `streamed_ground.home_at(x, y)`, `home_of(ckey)` | the name of the home there, or where they live |
| `streamed_ground.heat_at(x, y)` | how much people have been there lately (halves every 10 minutes) |
| `streamed_ground.hottest_near(x, y, reach)` | where a horde should head |

## Light

A lighting overlay with its corners was three quarters of a tile's memory. Here the area draws plain daylight for all
its tiles, and a tile gets an overlay and corners only when a lamp reaches it (`ground_daylight.dm`). A tile that changes area
in play, under a new roof or a tent, needs `light_new_area()`; `area_take_turf()` calls it. The same Area-Driven Lazy
Daylight architecture (`core/core_lazy_daylight.dme` and `code/modules/lighting/civ13_lazy_daylight.dm`) also runs on fixed
`1:1` maps including Persistence continents (`maps/nomads/nomads_gaia.dmm`), Ocean/Open Sea regions, Extended Station, and
maps of at least 150,000 tiles, cutting upfront `lighting_overlay_list` allocations on `nomads_gaia.dmm` (`175,000` turfs)
down to `0` at boot and reducing time-of-day transitions to `< 1 ms` (`O(#areas)`).

Someone who outruns the loader is held at the edge of the loaded ground until the next square stands.

## 64-bit Sapphire sidecar and SPK tile packs

An optional split-process 64-bit sidecar (`tools/outbreak_world/`, wired in `ground_sidecar.dm`, `ground_heat.dm`,
`ground_spk_source.dm`, `the_dead.dm`, and `decline.dm`) keeps compressed square records, virtual dead/heat grids,
and pre-packed tile archives outside Dream Daemon's 32-bit address space:

- **32-bit `byondapi.h` shim** (`outbreak_shim.dll` on Windows, `liboutbreak_shim.so` on Linux; `shim_proc.asm` 3 proven
  Sapphire contracts) reports live 32-bit virtual address pressure (`byond:va_pressure()`) with hysteresis via
  `VirtualQuery` (Windows) or `/proc/self/maps` (Linux) and streams up to 4 MiB square payloads zero-copy over local
  pipes (with `SIGPIPE` ignore, `FD_CLOEXEC`, and single-retry reopen failover without loose-JSON split-brain).
- **64-bit Sapphire sidecar** (`outbreak_world.exe` / `outbreak_world`; `world_store.asm` 261 proven Sapphire contracts
  linking `std/ds/hashmap.asm`, `std/compress/lz4.asm`, `std/hash/crc32c.asm`, `std/crypto/blake3.asm`, and
  `std/storage/spk.asm`, Protocol Rev 5) stores modified squares in an LZ4-compressed, CRC32C-checked write-ahead log
  (`squares.kkv`) with torn-tail recovery on open and atomic WAL compaction (`byond:compact_world()`, triggered
  automatically at `>= 16 MiB` with `>= 50%` dead bytes). It falls back seamlessly to pure-DM JSON persistence whenever the
  shim is absent.
- **64-bit spatial simulation and procedural offload** routes `ground_heat` (`warm()`, `heat_at()`, `hottest_near()`,
  fixed-point LUT half-life `heat_decay`), Outbreak `the_dead` (`moved` signed deltas, `come_back()` sweep, rect dead sum,
  ring horde pull), batched `ow_ground_hash_batch` (`byond:sim_hash_batch`), and 1,024-tile `draw_country` terrain/flora
  generation (`byond:country_square`) into native C/Sapphire kernels while keeping 100% pure-DM fallback.
- **Project Zomboid-layout `PZMC` SPK source** (`/datum/ground_source/spk_pack`) memory-maps (`MapViewOfFile` / `mmap`)
  fixed-grid tile packs such as a 78 x 63 grid of 256 x 256 cells (19,968 x 16,128 tiles) in `< 2.1 ms` with a 1-cell
  LZ4 cache, streaming multi-layer terrain, roofs/indoors, doors/windows/props, and deferred-loot containers behind
  `/datum/ground_source` (`byond:spk_square_meta()`, with legacy 1024-char strip fallback).

## Measured

Full game, 19,968 x 16,128 tiles (322,043,904 tiles on one z level), BYOND 516.1694, 2026-12-26. BYOND can address
4 GiB (4,096 MiB) of 32-bit virtual address space.

| Metric (`19,968 x 16,128`) | Windows x64 (`dd.exe` 516.1694) | Linux x64 WSL2 (`DreamDaemon` 516.1694) |
| --- | --- | --- |
| Empty `19,968 x 16,128` server (`32 x 32` idle grid, round running) | `PrivateMB=408` (`508 MiB` VA used, ~3,588 MiB free VA), `world.cpu < 1` | `VmSize=429 MiB` (`VmRSS=412 MiB`, ~3,667 MiB free VA), `world.cpu ~ 1` |
| 4 simultaneous opposite corners of `19,968 x 16,128` (`corners`, Sparse Bubble Atlas `VIRTUAL` `10 x 10` micro-slots) | `1,024 x 1,024` physical grid (`4` bubbles, `49` squares), `PrivateMB=428.1` (`524 MiB` VA used, `3,572 MiB` free VA; -83% vs `1:1` full-corner `2.50 GiB`, -75% physical grid tiles vs `20 x 20` slots) | `1,024 x 1,024` physical grid (`4` bubbles, `49` squares), `~445 MiB` `VmSize` |
| `1:1` legacy opt-out (`bubble_atlas=0`) middle-town / full-corner peak | ~1,005 MiB middle-town; 2,496 MiB committed (`PrivateMB=2454`, 1,544 MiB free VA) at far NE corner | ~1,020 MiB middle-town; 2,438 MiB committed (`VmRSS=1,989 MiB`, 1,624 MiB free VA) at far NE corner |
| Largest contiguous free VA block | 812 MiB above 2G, 265 MiB below 2G | 1,338 MiB below 2G, 125 MiB above 2G |
| One loaded tile (`weigh`, 210 squares) | 19 B/tile at 10.8 ms/load (was 69 B/tile at 15.5 ms) | 35 B/tile at 13.7 ms/load (was 212 B/tile on Dec 22) |
| `soak` permanent retention (307,200 unique tiles) | 0 KB (0.0 B/tile), 0 registry growth | 132 KB (1.3 B/tile; was 536 KB / 5.4 B/tile), 0 registry growth |
| `soak` load / unload speed (300 squares) | 8.2 ms / 5.8 ms (max 14 ms; was 11.3 / 6.4 ms) | 10.2 ms / 7.4 ms (max 15 ms; was 13.9 / 8.0 ms) |
| `sidecar` Rev 5 + 78 x 63 Knox `PZMC` `.spk` (`4,914` cells, 71/71 PASS) | 16.2 ms load / 7.1 ms unload (compact 6.3 ms, `open_world` 1.98 ms, `PrivateMB=415.7`) | 12.0 ms load / 13.1 ms unload (compact 4.1 ms, `open_world` 1.17 ms) |
| Compiled resource bundle (`civ13.rsc`) | `99.11 MiB` (`103,919,866` B; down from `114.48 MiB` / `120,037,993` B via lazy `civ13_sound_file()`) | `99.11 MiB` |
| Persistence `nomads_gaia.dmm` (`500 x 350`, `175,000` turfs, Area-Driven Lazy Daylight) | `0` upfront turf overlays across `9` lit areas (`PrivateMB=544.9`), `0.78 ms` time-of-day transition, on-demand lamp pool (`cap=32` empty) | `0` upfront turf overlays, `< 1 ms` time-of-day transition |
| 20 players travelling alone, 5 at 15 tiles/s (`travel`, 30 s) | ready 7.5 s, 98.8% speed, 38% CPU, 11.9 ms/load, 0/1,200 late (`PrivateMB=2485`) | ready 9.1 s, 98.1% speed, 47% CPU, 14.6 ms/load, 0/1,220 late (`VmRSS=2,022 MiB`) |
| 100 players travelling alone, 25 at 15 tiles/s (`travel`, 30 s) | ready 44.1 s (1,221 sq, `PrivateMB=2510`), 79.2% speed, 95% CPU, 11.9 ms/load, 4/4,800 (0.08%) late (`PrivateMB=2541` at 1,855 sq) | — |

The `travel` rows are a worst case: nobody shares ground, and every player crosses new ground all the time.

Startup-to-round-ready (Windows x64, `dd.exe` 516.1694, 2026-12-26):

| Map | DM boot -> lobby (Before -> After) | Breakdown & Notes |
| --- | --- | --- |
| `maps/nomads/nomads_gaia.dmm` (`500 x 350`, default `civ13.dme`) | `13.97 s` -> `5.58 s` (-60.1%, 2.50x faster; external wall `18.96 s` -> `11.25 s`) | `.dmm` load `2.89 s -> 1.51 s`, `refresh_deferred_floor_icons` `2.29 s` (`172,254` floors) -> `1.32 s` (`33,255` floors), `callHook("startup")` `7.86 s -> 2.19 s`, `ticker.setup()` `0.01 s` |
| `maps/outbreak/outbreak_scenario.dmm` (`2,304 x 2,304`) | `1.53 s` -> `1.45 s` (external wall `6.51 s`) | Pre-resize `0.41 s`, grid grow `1.04 s`, `ticker.setup()` `0.01 s` |
| `maps/outbreak/outbreak.dmm` (`19,968 x 16,128`) | `67.48 s` -> `~1.5 s` | Elastic `32 x 32` boot skips upfront 322M-tile expansion completely (`world.maxx`/`world.maxy` grow in 512-tile steps on demand and shrink back to `32 x 32` when empty) |

## Limits

- Effects and decals (blood, footprints) on a square go when it unloads.
- Damage to a square nobody has been within 24 tiles of (a stray shell) is noticed only when it changes a tile's
  type or the number of things there.
- A reference to a thing on a square goes stale when that square unloads.
- A mapped world save must not run on such a map: it would walk every tile. The ground's own records replace it. The
  same goes for admin verbs that walk the whole world, such as mass edits of turfs, and for the change of season,
  which has to be told to look at loaded squares only (`season_world_candidates()`).
- Whatever keeps a value for every so many tiles, or goes over all of them, must be bounded on such a map. The
  weather's cells get wider ([weather-air.md](weather-air.md)), the sea currents' grid isn't made, and the planting
  at the start of a round is skipped. An empty county can be profiled with `world.Profile()` once its round runs.
- `locate("\ref[T]")` fails for tiles past the first 16.7 million; plain references and `locate(x, y, z)` work.
- Dream Seeker draws an area's own pictures higher the further from the map's corner they are, by 2 to 3 layers at
  19,800 x 16,000. Give an area picture a plane of its own, or a layer well under what must lie over it. Layers of
  objects and turfs keep their order everywhere.
- It runs on one z level, with storeys for height.
- Headless server probes and the 64-bit Sapphire sidecar are verified on both Windows and Linux (BYOND 516.1694);
  Dream Seeker visual checks were verified under Wine.
