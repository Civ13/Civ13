# Streamed ground

A map far larger than memory could hold filled in, on one z level. Ground is made around living, active
players and taken away after they leave. The goal is Project Zomboid's size: 19,968 x 16,128 tiles.

[Outbreak](outbreak.md) is the map that uses it. The code is in `code/modules/streamed_ground/`, its settings in
`code/__defines/streamed_ground.dm`, its probe in `tests/streamed_ground/`.

## How it works

- The compiled map is small. After startup `streamed_ground_start()` grows the grid to its full size. The new
  tiles are filler (`world.turf`), which costs the engine a few bytes each and runs no code.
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
`New()` work on `ground_placing`, keep default `flooring` implicit via `effective_flooring()`, and stay out of map-wide
registries while clean, bringing long-run soak retention down to 0 B/tile on Windows and 5.4 B/tile on Linux across
307,200 unique tiles.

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
| `streamed_ground.is_filler(T)` | nothing may be put on such a tile |
| `streamed_ground.require(x, y)` | make the ground there stand now, before moving something to it; never sleeps |
| `streamed_ground.set_home(name, x1, y1, x2, y2, people)` | a safehouse, at most 96 tiles a side: loaded while any of these ckeys is online, wherever they are. It holds at once; a write the disk refuses is tried again every minute |
| `streamed_ground.drop_home(name)` | forget it |
| `streamed_ground.home_at(x, y)`, `home_of(ckey)` | the name of the home there, or where they live |
| `streamed_ground.heat_at(x, y)` | how much people have been there lately (halves every 10 minutes) |
| `streamed_ground.hottest_near(x, y, reach)` | where a horde should head |

## Light

A lighting overlay with its corners was three quarters of a tile's memory. Here the area draws plain daylight for all
its tiles, and a tile gets an overlay and corners only when a lamp reaches it (`ground_daylight.dm`). A tile that changes area
in play, under a new roof or a tent, needs `light_new_area()`; `area_take_turf()` calls it.

Someone who outruns the loader is held at the edge of the loaded ground until the next square stands.

## 64-bit Sapphire sidecar and SPK tile packs

An optional split-process 64-bit sidecar (`tools/outbreak_world/`, wired in `ground_sidecar.dm` and
`ground_spk_source.dm`) keeps compressed square records, virtual dead/heat grids and pre-packed tile archives outside
Dream Daemon's 32-bit address space:

- **32-bit `byondapi.h` shim** (`outbreak_shim.dll` on Windows, `liboutbreak_shim.so` on Linux) reports live 32-bit
  virtual address pressure (`byond:va_pressure()`) via `VirtualQuery` (Windows) or `/proc/self/maps` (Linux) and talks
  to the 64-bit sidecar over local pipes.
- **64-bit Sapphire sidecar** (`outbreak_world.exe` / `outbreak_world`, linking Sapphire `std/ds/hashmap.asm`,
  `std/compress/lz4.asm`, `std/hash/crc32c.asm`, `std/crypto/blake3.asm` and `std/storage/spk.asm`) stores modified
  squares in an LZ4-compressed, CRC32C-checked write-ahead log (`squares.kkv`) and falls back seamlessly to plain
  `map_saves/ground/` JSON files whenever the shim is not present.
- **Project Zomboid-layout SPK source** (`/datum/ground_source/spk_pack`) streams fixed-grid tile packs such as a
  78 x 63 grid of 256 x 256 cells (19,968 x 16,128 tiles) directly from a Sapphire `.spk` archive mounted in the
  64-bit sidecar, alongside the procedural Outbreak county source.

## Measured

Full game, 19,968 x 16,128 tiles (322,043,904 tiles on one z level), BYOND 516.1694, 2026-12-26. BYOND can address
4 GiB (4,096 MiB) of 32-bit virtual address space.

| Metric | Windows x64 (`dd.exe` 516.1694) | Linux x64 WSL2 (`DreamDaemon` 516.1694) |
| --- | --- | --- |
| Full `19,968 x 16,128` 32-bit VA used / free | 2,552 MiB used / 1,544 MiB free | 2,473 MiB used / 1,624 MiB free |
| Committed / private memory at `19,968 x 16,128` | 2,496 MiB committed (`PrivateMB=2454`) | 2,438 MiB committed (`VmRSS=1,990 MiB`) |
| Largest contiguous free VA block | 816 MiB above 2G, 265 MiB below 2G | 1,344 MiB below 2G, 124 MiB above 2G |
| `soak` permanent retention (307,200 unique tiles) | 0 KB (0.0 B/tile), 0 registry growth | 536 KB (5.4 B/tile), 0 registry growth |
| `soak` load / unload speed (300 squares) | 11.2 ms / 6.3 ms (max 17 ms) | 13.9 ms / 8.0 ms (max 35 ms) |
| `sidecar` + 78 x 63 Knox `.spk` (`4,914` cells) | 11.5 ms load / 13.0 ms unload (19/19 PASS) | 14.6 ms load / 16.1 ms unload (19/19 PASS) |

Earlier Linux cloud benchmark (BYOND 516.1693, 2026-12-22, 19,968 x 16,128 tiles):

| | |
| --- | --- |
| Growing the map at startup | 108 s, once |
| One loaded tile | 212 bytes (1,029 before areas drew the daylight) |
| 100 players far apart, 1,233 squares | 2.25 GB used, 2.8 GB of address space |
| 30 players standing still | full speed, 4% of a tick |
| 20 players travelling alone, 5 of them at 15 tiles a second | 89% of full speed, nobody ahead of the ground |
| 100 players travelling alone, 25 of them at 15 tiles a second | game at about 40% speed, 0.6% of steps ahead of the ground |

The last rows are a worst case: nobody shares ground, and every player crosses new ground all the time.

## Limits

- Effects and decals (blood, footprints) on a square go when it unloads.
- Damage to a square nobody has been within 24 tiles of (a stray shell) is noticed only when it changes a tile's
  type or the number of things there.
- A reference to a thing on a square goes stale when that square unloads.
- A mapped world save must not run on such a map: it would walk every tile. The ground's own records replace it. The
  same goes for admin verbs that walk the whole world, such as mass edits of turfs, and for the change of season,
  which has to be told to look at loaded squares only (`season_world_candidates()`).
- `locate("\ref[T]")` fails for tiles past the first 16.7 million; plain references and `locate(x, y, z)` work.
- Dream Seeker draws an area's own pictures higher the further from the map's corner they are, by 2 to 3 layers at
  19,800 x 16,000. Give an area picture a plane of its own, or a layer well under what must lie over it. Layers of
  objects and turfs keep their order everywhere.
- It runs on one z level, with storeys for height.
- Headless server probes and the 64-bit Sapphire sidecar are verified on both Windows and Linux (BYOND 516.1694);
  Dream Seeker visual checks were verified under Wine.
