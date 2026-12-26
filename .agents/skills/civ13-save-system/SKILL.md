---
name: civ13-save-system
description: Architecture, invariants, Windows/BYOND 516.1694 format-5 stream pitfalls, safe real-save inspection, 3-stage rehearsal playbook, and verification checklist for Civ13 persistence and world saves. Use when changing code under code/modules/persistence/, tools/savestream/, tools/save_to_map/, debugging save/load crashes or bloat, or rehearsing a real save copy.
---

# Civ13 save system

Use this skill for any change, review, investigation, or rehearsal involving
world saves, loads, level streams, persistence pointers, restore constructors,
or `tools/savestream/`. Historical subsystem notes live in
[Persistence scoped agent notes](../../../docs/agent-guides/persistence/README.md);
this skill consolidates the live contracts, pitfalls, and procedures.

## 1. When to use / Scope & Architecture Map

Read this skill before touching:
- `code/modules/persistence/` (serialization, loading, preflight, restore, zones, durable metadata, stream backend)
- `tools/savestream/` (32-bit `call_ext` shim, 64-bit helper, wire format, shipped Windows binaries)
- `tools/save_to_map/` (read-only stream inspection and map export)
- `tests/save_policy/`, `tests/persistence_pointers/`, `tests/save_movement/`, `tests/load_construction/`, `tests/savestream/`, `tests/world_save/`

### Core DM files

| Path | Role |
| --- | --- |
| `code/modules/persistence/saving.dm` | World/level export, `save_work_check()` yielding/watchdog progress, `save_disk_wait()`, defer-depth framing, cross-level link encoding, scratch staging |
| `code/modules/persistence/loading.dm` | Preflight validation, `validated.json` record, roof area preflight/projection, level & entry import, `restore_level_links()`, reagents rebinding |
| `code/modules/persistence/functions.dm` | Core `/map_storage` state, `get_saved_vars()`, `persistence_runtime_field()`, `persistence_level_link_var()`, `round.json` schema validation, sparse level helpers, age floor |
| `code/modules/persistence/restore_contract.dm` | `/atom/New` restore flag (`restoring` / `persistence_saved_atom_construction`), `on_runtime_spawn()`, `persistence_restore_finished()`, `persistence_reset_omitted_fields()` |
| `code/modules/persistence/derived_assets.dm` | Runtime-only derived asset/recipe exclusions (`cover_overlay`, `wandersounds`, `hostilesounds`, `item_icons`, `use_cycle`, `recipes`) and `after_load()` rebuilds |
| `code/modules/persistence/durable_world.dm` | Opt-in durable world metadata capture/validation (environment, weather, timers, faction symbols, topology binding) |
| `code/modules/persistence/durable_graph.dm` | Separate bounded graph codec (`/datum/durable_save_graph`, budget 100,000 nodes, nesting 128) for durable metadata; handles `/list` and `/alist` explicitly |
| `code/modules/persistence/zone_topology.dm` | Authoritative native area/zone IDs (`map:<type>:<anchor>`), lineage registry epoch, one-shot startup pass |
| `code/modules/persistence/authored_baseline.dm` | Shipped-map sparse baseline prints (`record_authored_map()`) so untouched map cells stay out of saves |
| `code/modules/persistence/stream/save_stream.dm` | `/datum/save_stream` API, private scratch savefile allocator (`new_scratch_savefile()`), sweepers, wire decoding, `decode_value_file()`, `decode_inline_appearance()` |
| `code/modules/persistence/stream/level_stream.dm` | Level format 5 backend (`PERSISTENCE_STREAM_SCRATCH_FILE_CAP = 96`, `PERSISTENCE_STREAM_SHARDS_PER_FILE = 4`), `level_stream_path()`, reader/writer wrappers over format-4 seams |

### C helper, shim, and Python reader

| Path | Role |
| --- | --- |
| `tools/savestream/src/savestream_format.h` | Format 1 stream binary layout (`C13STRM\0` header, `V`/`B` records, front-coded index, `C13SIDX\0` trailer), value tags (`n`/`f`/`s`/`p`/`l`/`d`/`x`/`y`), wire tokens, pipe ops (`OP_WRITE`, `OP_FINISH`, `OP_ABORT`, `OP_GET`, `OP_DIR`, `OP_ITER`, `OP_SEEK`, `OP_TEXT`, `OP_STATS`, `OP_QUIT`) |
| `tools/savestream/src/savestream_shim.c` | 32-bit `call_ext` library loaded by Dream Daemon; spawns the 64-bit helper, forwards pipe requests, provides threaded file reads/copies (`savestream_file_*`), holds no save tree |
| `tools/savestream/src/savestream_helper.c` | 64-bit helper process owning sequential write, blob deduplication (`blob_intern()`), structural validation, index lookup, and `OP_TEXT` rendering |
| `tools/savestream/shipped.json` | SHA-256 pins for shipped Windows `savestream.dll` and `savestream_helper.exe` plus their source files (`savestream_format.h`, `savestream_helper.c`, `savestream_shim.c`) |
| `tools/save_to_map/savestream_reader.py` | Pure-Python read-only `StreamFile` decoder for `<z>.stream.sav` (no helper process, no BYOND, no evaluation; blobs/raw savefile text return `Opaque`) |

### `map_saves/` layout: format-5 stream vs index `.sav`

- `map_saves/<z>.sav` is a **format-5 index savefile** (header, `/format_version` 5, turf grid, zone capture, `/stream/file`), small enough that Dream Daemon never builds the full level tree in 32-bit memory.
- `map_saves/<z>.stream.sav` holds the level's actual entries and lists, written sequentially by the 64-bit helper and indexed last with the `C13SIDX\0` trailer (an incomplete stream without the trailer is never read).
- Legacy **format-3** (monolithic `<z>.sav`) and **format-4** (`<z>.sav` index plus `<z>.part<k>.sav` segments) still load; setting `PERSISTENCE_NO_STREAM_SAVES` in `config.txt` disables format 5.
- Control files in `map_saves/`: `map.txt`, `round.json`, `save_complete.txt` (deleted at save start, written last), `validated.json` (written by full preflight on disk, not ordinary saves), and `restart_intent.json` (present during restart handover).
- `data/scratch-saves/<realtime>-<port>-<rand>/` holds private Windows scratch savefiles and value files per boot; stale runs over a day old are swept on first use.

## 2. Core Invariants & Contracts

### Restore contract

- Load builds each saved atom with `new type(loc)` before saved fields arrive, applies saved fields, calls `persistence_import_fields()`, then calls `after_load()` once the whole level is loaded.
- `restoring` is `TRUE` from `/atom/New` until `after_load()` completes (code running before `..()` reads `persistence_saved_atom_construction`).
- First-spawn work (random looks, pixel offsets, starting inventory, initial reagents, startup loops) belongs in `on_runtime_spawn()`, called by `/atom/New` for every non-restore creation including map placement.
- Anything derived from a saved field is rebuilt in `after_load()` (or `persistence_import_fields()` when omitted vs present fields matter), never in `New()` and never by a timer.
- The saver omits fields still at their compiled default (`initial()`), so constructor drift survives load unless reset (for example `pixel_x`/`pixel_y` in `persistence_reset_omitted_fields()`).
- `tests/load_construction` builds every saveable type under restore twice and enforces the drift ratchet (`known_drift.txt`, `known_failures.txt`).

### Derived visuals vs player-authored art

- Savefiles embed a full copy of every `.dmi`/`.ogg` resource held in a saved field, per entry. Exclude only **derived** visuals, sounds, or rebuildable caches that `after_load()` or constructors reconstruct deterministically from type defaults and saved scalar state (see `code/modules/persistence/derived_assets.dm`: `cover_overlay`, `wandersounds`, `hostilesounds`, `item_icons`, `use_cycle`, and `recipes` on material stacks and `/material`).
- **Never** exclude player-authored overlays or art: painted/custom flags, banners, holybooks, custom clothing, posters, statues, gun customizations, or bundle `overlays`. If a field can carry player creativity that cannot be rebuilt from type defaults, keep it saved.

### Pointers, cross-level links, and fail-closed validation

- Per-level saves reject cross-z object references; do not clear live pointers or suppress guards to force an export through.
- Approved cross-level links are opt-in via `persistence_level_link_var(key)` (e.g. `following_mob`, stair/ladder `target`) and serialized in `round.json` under `level_links`.
- Validation is fail-closed: unknown link types, malformed `level_links` rows, or invalid target entries reject the save/load. See `docs/persistence-pointer-audit.md` and `tests/persistence_pointers/`.
- Note: reading an absent savefile key creates a null entry in the directory; check directory membership before reading optional fields. Never walk large savefile directories (`for(x in S.dir)` or `S.dir.Copy()`) - cost is quadratic.

### `CIV13_VARIABLE_OBSERVABILITY` `#ifdef`/`#ifndef` contract

- `CIV13_VARIABLE_OBSERVABILITY` is defined in `code/__defines/persistence.dm` (guarded with `#ifndef` in `code/modules/persistence/variable_observability.dm`) and referenced across `functions.dm`, `loading.dm`, and `nomads_lifecycle.dm`.
- Offline source checks inspect the **literal** preprocessor blocks, not a full DM preprocessor:
  - `tests/save_policy/test_runtime_var_cache.py` slices `functions.dm` starting at literal `#ifdef CIV13_VARIABLE_OBSERVABILITY\n\t\t\t// Every field` through `#endif` and checks `observed = runtime_cache[key]`.
  - `tests/nomads_lifecycle/test_variable_observability.py` validates the observability reader and production source contracts (note the test lives under `tests/nomads_lifecycle/`, not `tests/variable_observability/`).
  - `tests/save_movement/source_adapter.py` parses column-zero `#ifdef` directives explicitly; malformed or unhandled directives fail offline parsing even in inactive branches.
- Preserve exact `#ifdef`/`#endif` boundaries and comments when editing `functions.dm`, `loading.dm`, or `nomads_lifecycle.dm`.

### `tests/forbidden_patterns` `hard_del` ratchet

- `tools/lint/forbidden_patterns_baseline.json` pins `hard_del` (`del()`) for `code/modules/persistence/stream/save_stream.dm` at **3** calls (closing scratch/value `/savefile` handles in `sweep_released_scratch_savefiles()`, `decode_value_file()`, and the value writer helper).
- Do not add another `del()` in `save_stream.dm` without auditing and understanding the baseline ratchet; if you remove one, lower the baseline with `py -3 scripts/agent_preflight.py patterns --write`.

### Global init limit rule

- The world's global initializer is at BYOND's proc size limit. **Never** add an eagerly initialized global list.
- Use lazy initialization (`if(!decoded_values) decoded_values = list()`, or helper getters initialized on first use). Follow [`civ13-global-init-limit`](../civ13-global-init-limit/SKILL.md).

## 3. Format-5 Stream & Windows / BYOND `516.1694` Pitfalls

### Pinned prebuilt Windows binaries

- `savestream.dll` and `savestream_helper.exe` at the repo root are prebuilt and SHA-256-pinned alongside their C sources in `tools/savestream/shipped.json`.
- **Do not** modify `tools/savestream/src/*` unless you can rebuild Windows binaries with `mingw-w64` (`bash tools/savestream/build.sh windows`), copy `tools/savestream/bin/windows/*` to the repo root, and update `tools/savestream/shipped.json` in the same commit. `tests/savestream/test_helper.py` fails on any source/pin mismatch.

### Windows UCRT 512 open-FD limit

- Windows UCRT limits a process to **512 open file descriptors** shared across the entire Dream Daemon world. Each open `/savefile` consumes 2 FDs (data file + `.lk` lock file), leaving room for only ~251-254 simultaneous `/savefile`s before `errno 24` kills saves/loads.
- `code/modules/persistence/stream/level_stream.dm` enforces `#define PERSISTENCE_STREAM_SCRATCH_FILE_CAP 96` (guarded to `<= 512 // 4` by `tests/save_policy/test_stream_scratch_cap.py`). Keep scratch caches well below that ceiling.
- Scratch files default to `data/scratch-saves/<run>/`, with an opt-in `PERSISTENCE_SCRATCH_DIR` absolute-path override validated in `configuration.dm` and `save_stream.dm` (falls back to `data/scratch-saves/` if invalid or unwritable).

### BYOND `516.1694` `Sfile::Open` lock-entry reuse bug (`byondcore.dll`)

- On Windows under BYOND `516.1694` (`tools/byond/version.json`), when locking `<path>.lk` fails briefly (e.g. AV scanner or transient sharing conflict), `Sfile::Open` closes and zeroes `obj->fp` before the destructor runs, skipping `RemoveLockEntry(fp)`.
- The freed `FILE*` returns to the UCRT freelist while a stale `{fp, old_path.lk}` lock entry remains registered, so immediate same-tick retries on brand-new paths reuse that `FILE*` and collide with the old locked `.lk` file.
- **Mitigations (merged in PR #10555):**
  - `sleep(2)` between retry attempts in `new_scratch_savefile()`.
  - Backoff, `decoded_values` re-check, and `fcopy()` fallback with unconditional 0-byte destination cleanup in `decode_value_file()`.

### Windows `fcopy()` on `FILE_SHARE_NONE`-locked files

- On Windows, calling `fcopy()` against a file locked with `FILE_SHARE_NONE` returns `0` **and still creates a 0-byte destination file**.
- Any `fcopy()` fallback (such as in `decode_value_file()`) must unconditionally delete the destination path on failure so 0-byte corrupt files are never left behind.

### Stale `region.dyn.rsc` crashes

- Reusing a stale `region.dyn.rsc` across fresh rehearsal launches triggers `Removing corrupt rsc entry` errors/crashes and corrupts cached icons.
- Always delete `region.dyn.rsc` (and any leftover `*.lk` files) before launching a fresh rehearsal instance.

### Historical silent exit note (~100 scratch files / ~677 MB)

- Historical Windows 516.1689 rehearsal notes ([docs/byond-5161689.md](../../../docs/byond-5161689.md)) recorded two silent exits while loading level 2 (cause unknown; observed around ~100 scratch files / ~677 MB in related Windows runs), alongside one "file is in use" scratch-savefile failure.
- Treat silent level-2 exits on Windows as a real risk to monitor via RAM/scratch-file counts during rehearsals (see `sweep_released_scratch_savefiles_soon()` in `save_stream.dm`).

## 4. Safe Real-Save Inspection & 3-Stage Rehearsal Playbook

### Rules before starting

- **`D:\Civ13Regions` is strictly read-only.** Never launch Dream Daemon against it, never edit files in it, and never delete anything from it.
- Copy the target save generation into an isolated rehearsal workspace (e.g. `D:\Civ13Rehearsal\<tag>\`).

### Read-only inspection with `savestream_reader.py`

Use `tools/save_to_map/savestream_reader.py` (no BYOND, no helper process) to inspect `1.stream.sav` (or any `<z>.stream.sav`) as pure data:

```powershell
py -3 -c "
import sys
from collections import Counter
sys.path.insert(0, 'tools/save_to_map')
import savestream_reader as sr
sf = sr.StreamFile(r'D:\Civ13Rehearsal\<tag>\map_saves\1.stream.sav')
print('file_bytes:', len(sf.data), 'nodes:', len(sf.paths))
print('entries:', len(sf.children('/entries')), 'lists:', len(sf.children('/lists')))
"
```

When auditing bloat or anomalies on a real stream, inspect:
- Total file size and data/index split (check `index_offset` from the last 24 bytes: `struct.unpack_from('<QQ', data, len(data) - 24)`).
- Node count, top-level `/entries` and `/lists` child counts.
- Path/value patterns for `/matrix`, `/image`, `reagents_null` (null reagent holders serialized as entries/fields), and unique `y`/`d` blob counts (inspect raw value tag byte at `sf.offsets[i]`).

### Isolated build & detached launch (Windows)

1. Build against an isolated copy of the repo/worktree. In `region.dme`, replace the **entire** `// BEGIN_SELECTED_MAP` ... `// END_SELECTED_MAP` block so `#ifdef` guards do not mask the target map (for example `maps\nomads\nomads_gaia.dmm`).
2. Use an offline `config/config.txt` (no live bots, webhooks, MySQL, or external endpoints).
3. Delete stale `region.dyn.rsc` and `*.lk` files before launching.
4. Launch `dd.exe` detached via `Invoke-CimMethod -ClassName Win32_Process -MethodName Create`:
   - **Never** pass the GUI-only `-close` flag for headless server rehearsals (verify exact flags match the target host config).
   - **Never** rely on `Start-Process` for long rehearsals - its child process can die with the parent shell's job object.

```powershell
$cmd = '"C:\Program Files (x86)\BYOND\bin\dd.exe" region.dmb 25000 -trusted -log rehearsal.log'
Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
    CommandLine = $cmd
    CurrentDirectory = 'D:\Civ13Rehearsal\<tag>'
}
```

### 3-stage rehearsal sequence

1. **Stage 1 - Cold load of live baseline copy**
   - Ensure `map_saves/validated.json` is absent so full preflight runs from scratch.
   - Start `dd.exe` detached; wait for boot completion; record load timings, peak/steady RAM, scratch-file count, and any runtime errors.
2. **Stage 2 - Shutdown save (`save_shutdown`)**
   - Trigger `save_shutdown` via the loopback `nomads_lifecycle` Topic action (matching `code/modules/persistence/nomads_lifecycle.dm`).
   - Record save timings, helper summary log lines (`Stream level N: ...`), and wait for `dd.exe` to exit cleanly.
   - Analyze the newly written `map_saves/1.stream.sav` with `savestream_reader.py` (compare size, nodes, entries, lists, blobs against the baseline copy).
3. **Stage 3 - Cold reload of the new save (preserving it)**
   - Before relaunching, delete `map_saves/validated.json`, `map_saves/restart_intent.json`, `region.dyn.rsc`, `*.lk`, and any leftover `*.value*.sav` files. **Do not delete or overwrite the newly saved `map_saves/*.sav` / `*.stream.sav` / `round.json` / `map.txt`.**
   - Start `dd.exe` detached; record reload timings, RAM, and runtime errors.
4. **Compare & clean up**
   - Compare Stage 1 vs Stage 3 load timings, RAM, and runtime errors, plus baseline vs Stage 2 stream sizes.
   - Stop `dd.exe`, verify the listening port is closed, and remove the temporary rehearsal directory (`D:\Civ13Rehearsal\<tag>`) once results are recorded.

## 5. Verification Checklist

Always use `py -3` on Windows (never bare `python`/`python3`). Run the smallest checks covering what you changed:

```powershell
# Compile (full game)
dm.exe civ13.dme

# Offline persistence & ratchet suites
py -3 -m unittest discover -s tests/save_policy -p "test_*.py"
py -3 scripts/ci_baseline.py unit --suite save_policy --output .ci/save_policy.json
py -3 scripts/ci_baseline.py unit --suite persistence_pointers --output .ci/persistence_pointers.json
py -3 scripts/ci_baseline.py unit --suite save_movement --output .ci/save_movement.json
py -3 scripts/ci_baseline.py unit --suite forbidden_patterns --output .ci/forbidden_patterns.json
py -3 -B -m unittest discover -s tests/nomads_lifecycle -p test_variable_observability.py -v
py -3 scripts/ci_baseline.py unit --suite savestream --output .ci/savestream.json

# Preflight (docs-only PRs still validate baseline/selection/patterns)
py -3 -m unittest tests/test_ci_baseline.py tests/test_ci_selection.py
py -3 scripts/agent_preflight.py all --write
```

Native/Linux checks (run when persistence or stream code changes and toolchain is available):

```bash
# Stream-backed world save round trip (tests/world_save/stream_roundtrip.dme)
bash tests/world_save/run-stream.sh

# Constructor restore drift ratchet (runs automatically on every CI game build)
python3 tests/load_construction/run.py
```

Note on `tests/save_policy`: `test_stream_scratch_cap.py` and `test_window_state_unsaved.py` live in `tests/save_policy/` alongside the files registered in `scripts/ci_baseline.py` `SUITES['save_policy']`; running `unittest discover -s tests/save_policy` covers both.

## 6. Helper Features Shipped & Remaining Opportunities

- **Shipped in PR `#10561`** (rebuilt pinned Windows `savestream.dll` + `savestream_helper.exe` and `tools/savestream/shipped.json`):
  - `OP_PREFLIGHT` (`'P'` / `savestream_preflight`, invoked in `loading.dm`): runs structural preflight validation in the 64-bit helper before the DM-side load walk.
  - `OP_SEED_BLOBS` (`'B'` / `savestream_seed_blobs`, wired into `level_stream.dm`): seeds cross-save blob deduplication metadata from `map_backups/<z>.stream.sav` and reports verified reuse counts.
- **Remaining deferred opportunities:**
  - The cold-load DM validation walk in `loading.dm` still runs after helper `OP_PREFLIGHT` to populate runtime turf, roof, and player projections.
  - `OP_SEED_BLOBS` verifies and counts reused blobs across generations while keeping each `<z>.stream.sav` self-contained on disk (no cross-file blob store indirection yet).
