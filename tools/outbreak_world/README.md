# Outbreak World Sidecar (`outbreak_world` + `outbreak_shim`)

Split-process 64-bit persistence, tile-pack streaming, and spatial-simulation
sidecar for Civ13's `19,968 x 16,128` streamed ground, keeping all world state
out of 32-bit BYOND DreamDaemon's 4 GiB virtual address space.

## Architecture

- **`sapphire/world_store.asm`** (64-bit `win64_x64` / `sysv_x64` Sapphire):
  Contract-verified C-ABI object library providing Sapphire `std/ds/hashmap.asm`,
  `std/compress/lz4.asm`, `std/hash/crc32c.asm`, `std/crypto/blake3.asm`,
  `std/storage/spk.asm` (Project Zomboid `78 x 63` Knox County tile-pack archive
  reader/builder), and 64-bit `ow_dead_sum` / `ow_hottest_scan` kernels.
- **`sapphire/shim_proc.asm`** (32-bit `win32_x86` / `sysv_x86` Sapphire):
  Contract-verified `std/i386/proc.asm` detached process/job query wrapper.
- **`src/outbreak_world_main.c`** (`outbreak_world.exe` / `outbreak_world`):
  64-bit sidecar holding crash-safe LZ4+CRC32C WAL square storage (`squares.kkv`),
  optional mounted Knox County `.spk` archive, and all `624 x 504` (`314,496`)
  virtual dead and heat simulation cells in 64-bit RAM.
- **`src/outbreak_shim.c`** (`outbreak_shim.dll` / `liboutbreak_shim.so`):
  32-bit BYOND `516.1694` `byondapi.h` shim exposing `byond:world_info`,
  `byond:va_pressure`, `byond:open_world`, `byond:put_square`, `byond:get_square`,
  `byond:del_square`, `byond:flush_world`, `byond:sim_*`, `byond:spk_square`,
  `byond:world_stats`, and `byond:close_world`.

## Build

Windows (priority):

```powershell
powershell -ExecutionPolicy Bypass -File tools/outbreak_world/build.ps1
```

Linux (WSL2 / x86_64 + i386 multilib):

```bash
bash tools/outbreak_world/build.sh
```
