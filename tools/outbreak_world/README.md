# Outbreak World Sidecar (`outbreak_world` + `outbreak_shim`)

Split-process 64-bit persistence, Project Zomboid `PZMC` tile-pack streaming,
and spatial-simulation sidecar for Civ13's `19,968 x 16,128` (`322,043,904` tile)
streamed ground, keeping all world state out of 32-bit BYOND DreamDaemon's 4 GiB
virtual address space.

## Architecture

- **`sapphire/world_store.asm`** (64-bit `win64_x64` / `sysv_x64` Sapphire — **260 proven, 0 violated, 0 unproven, 0 findings**):
  Contract-verified C-ABI object library providing Sapphire `std/ds/hashmap.asm`
  (`init`, `get`, `put`, `remove`, `clear`, `next_entry`, `rehash`), `std/compress/lz4.asm`,
  `std/hash/crc32c.asm`, `std/crypto/blake3.asm`, `std/storage/spk.asm`, and 64-bit
  spatial simulation kernels (`ow_dead_sum`, `ow_dead_sum_rect`, `ow_dead_delta_sum`,
  `ow_dead_come_back`, `ow_hottest_scan`, `ow_heat_decay_batch`, `ow_horde_pull_ring`).
- **`sapphire/shim_proc.asm`** (32-bit `win32_x86` / `sysv_x86` Sapphire — **3 proven, 0 violated, 0 unproven, 0 findings**):
  Contract-verified `std/i386/proc.asm` detached process/job query wrapper.
- **`src/outbreak_world_main.c`** (`outbreak_world.exe` / `outbreak_world`):
  64-bit sidecar holding crash-safe LZ4+CRC32C WAL square storage (`squares.kkv`) with
  single-pass sequential atomic WAL compaction (`squares.kkv.compact` + fsync + atomic
  replace + tombstone-free HashMap rebuild), torn-tail truncation recovery, 64-cell LRU
  cached `PZMC` / raw `.spk` Knox County tile-pack streaming (including binary
  `OW_OP_SPK_SQUARE_META_BIN`), and full `624 x 504` (`314,496` square) virtual dead,
  signed `dead_moved`, and fixed-point heat arrays in 64-bit RAM.
- **`src/outbreak_shim.c`** (`outbreak_shim.dll` / `liboutbreak_shim.so`):
  32-bit BYOND `516.1694` `byondapi.h` shim with 256 KiB OS pipe buffers, zero-copy
  scatter framing up to 4 MiB per square, inline 4 KiB fast-reply buffer, pre-send cap
  deadlock prevention, Linux `SIGPIPE` + `FD_CLOEXEC` protection, live 32-bit VA pressure
  telemetry (`byond:va_pressure`), zero-string-table C direct decoders/serializers and
  bulk square/floor/schema scanners, and v1-compatible (`civ13-outbreak-world-v1`,
  `protocol_rev: 4`, features `compact`, `sim_v2`, `pzmc`, `batch_sim`, `byond_bridge`,
  `bulk_v4`) exports.

## Exported `byond:*` ABI (`civ13-outbreak-world-v1`, rev 4)

- **Lifecycle & telemetry**: `world_info`, `va_pressure`, `open_world`, `world_stats`, `close_world`
- **Square KKV WAL**: `put_square`, `put_square_list`, `get_square`, `get_square_list`, `del_square`, `flush_world`, `compact_world`
- **64-bit Spatial Sim**: `sim_set_dead`, `sim_get_dead`, `sim_add_dead_delta`, `sim_get_dead_delta`,
  `sim_dead_deltas_dump`, `sim_dead_deltas_load`, `sim_dead_come_back`, `sim_dead_sum_rect`,
  `sim_horde_pull`, `sim_horde_pull_deltas`, `sim_warm`, `sim_warm_batch`, `sim_heat_get`,
  `sim_heat_batch`, `sim_heat_set`, `sim_heat_decay`, `sim_hottest`
- **SPK / `PZMC` Tile Packs**: `spk_square` (1024-char terrain), `spk_square_meta` (`{"t","r","p"}` JSON),
  `spk_square_meta_list` (binary zero-JSON direct DM list)
- **In-Process `byondapi.h` Bulk Bridge**: `hash_value`, `values_equal`, `register_turf_schema`,
  `turf_dirty`, `register_obj_schema`, `print_square`, `scan_square_dirty`, `tile_c_match`,
  `scan_square_untouched`, `scan_floor_edges`

## CLI Tooling (`outbreak_world`)

- `outbreak_world --pack-knox-demo <out.spk>` — packs a `78 x 63` Knox County `PZMC` multi-layer `.spk`
- `outbreak_world --pack-pz-grid <src_dir> <out.spk> [cells_x] [cells_y]` — packs external `cell_<ci>_<cj>.pzmc/.txt/.bin` exports
- `outbreak_world --inspect-spk <in.spk>` — validates CRC32C/BLAKE3 archive integrity and prints dedup/manifest stats
- `outbreak_world --self-test <tmp_dir>` — runs 4 MiB LZ4, 1,200-square churn, WAL compaction, torn-tail, `PZMC`, and Sapphire sim benchmarks

## Build & Verify

Windows (priority):

```powershell
powershell -ExecutionPolicy Bypass -File tools/outbreak_world/build.ps1
```

Linux (WSL2 / x86_64 + i386 multilib):

```bash
bash tools/outbreak_world/build.sh
```
