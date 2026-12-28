# Stream saves

World-save serialization runs in a 64-bit helper instead of the 32-bit Dream
Daemon process. Since level format 5, `Save_World` writes every level's
entries and lists through it (`code/modules/persistence/stream/level_stream.dm`)
whenever the shim and helper sit beside `civ13.dmb` and `call_ext` works
(`-trusted`). Otherwise saves fall back to `/savefile` levels (format 3 or 4)
on their own; `PERSISTENCE_NO_STREAM_SAVES` in `config.txt` forces that.

## Why

A level `/savefile` is materialized in Dream Daemon as an in-memory tree at
about 5 to 7 times the file size, and BYOND never returns that memory to the
OS. On Gaia that tree, not the world, is what pushes save and load peaks
toward the 32-bit ceiling. A stream save never builds that tree in Dream
Daemon: the game hands each path and value to the helper, which writes the
file sequentially and keeps the index and validation state in its own 64-bit
address space.

## Pieces

| Path | What |
| --- | --- |
| `src/savestream_shim.c` | 32-bit library loaded with `call_ext` (classic string interface). Spawns the helper and forwards framed requests over a pipe. Holds no save data. Also reads and copies whole files on threads (`savestream_file_*`) and says whether the helper has answered (`savestream_waiting`), so a slow disk does not stop the world. |
| `src/savestream_helper.c` | 64-bit helper: `write` (stream writer, blob deduplication, structural validation), `read` (index lookups, directory listing, ordered iteration), `dump`. |
| `src/savestream_format.h` | File format, wire tokens and pipe protocol. |
| `code/modules/persistence/stream/save_stream.dm` | DM API: `/datum/save_stream` with `open_write`/`put`/`put_text`/`finish` and `open_read`/`get`/`dir`/`iterate`/`seek`/`subtree`. |
| `code/modules/persistence/stream/level_stream.dm` | Level format 5: the stream writer and reader behind the format-4 segment seams. |
| `code/modules/persistence/stream/native_fields.dm` | Lets the shim read and write things' plain fields straight from the engine during a stream save; `PERSISTENCE_NO_NATIVE_FIELDS` in the config turns it off. |
| `../../savestream.dll`, `../../savestream_helper.exe` | Windows builds shipped at the repository root (like `rust_g.dll`); `shipped.json` pins their bytes and sources. |
| `code/_helpers/async_files.dm` | DM API for the background file reads and copies. |
| `bench/` | Converter and benchmark modes (one Dream Daemon process per mode). |
| `diagnosis/address_space.py` | Scriptable VMMap summary for a running Dream Daemon (Windows `VirtualQueryEx`, Linux `/proc`). |
| `diagnosis/run_bench.py` | Runs the benchmark modes and samples each process. |

The file stores the same logical tree as a level savefile: absolute paths
(`/entries/0/17/name`, `/map/2/5/9`, `/lists/3/1/key`) mapped to values. Values
are null, float32 numbers, text, type paths, lists (with associations), file
data (icons and sounds, stored once per distinct file and referenced by id) and
raw BYOND savefile text for anything else (appearances). The index is written
last, so a file whose writer died has no trailer and is never read; the
writer publishes `<file>` from `<file>.tmp` only after the structure validates
(every referenced entry and list exists) or when `finish(force = TRUE)`.

A save can also be read while it is being written: a checkpoint in a write batch makes
what came before it readable through `<file>.live` (`core/tools/savestream/README.md`).
A handover uses it so that the new world loads while the old one saves
(`code/modules/persistence/stream/live_handoff.dm`).

## Build and test

```bash
bash tools/savestream/build.sh linux     # needs gcc-multilib
bash tools/savestream/build.sh windows   # needs mingw-w64; savestream.dll (x86) + savestream_helper.exe (x64)
python3 -m unittest tests/savestream/test_helper.py tests/savestream/test_shim.py   # offline, host compiler only (CI suite "savestream")
python3 tests/async_files/run.py                      # Linux Dream Daemon against disks that do not answer
python3 tests/savestream/run_native.py                # Linux Dream Daemon round trip (pinned BYOND)
python3 tests/savestream/run_native_fields.py         # the shim's field exports against the same work in DM
```

Binaries go to `tools/savestream/bin/` and are not committed. To use them in
a game directory, put the shim and helper next to the `.dmb`
(`savestream.dll` + `savestream_helper.exe`, or `libsavestream.so` +
`savestream_helper`); `call_ext` needs `-trusted`.

## Benchmark on a save copy

Copy a level file into a scratch folder with `bench.dmb` (compile
`bench/bench.dme`), the shim and the helper, then:

```bash
python3 tools/savestream/diagnosis/run_bench.py --work <folder> --dd DreamDaemon --level 2
py -3 tools\savestream\diagnosis\run_bench.py --work <folder> --dd "C:\Program Files (x86)\BYOND\bin\dd.exe" --level 2
```

Modes: `read_savefile` and `write_savefile` are today's load and save memory
for that level; `read_stream` and `write_stream` are the same work through the
helper. `convert` turns a format-3 level into a stream (the converter itself
materializes the source savefile) and `verify` compares every leaf both ways.
`read_text` and `read_wire` time the level reader's two ways to build every
entry shard and list block of a stream (`src=<z>.stream.sav`); `compare_text`
builds each both ways and fails on any difference. Never point it at a live
server's `map_saves/`. `run_bench.py --modes read_text,read_wire,compare_text`
runs them with a fresh `bench.dyn.rsc` per mode; a stale one corrupts cached
icons and slows reads. On copies of Gaia's saves (Windows, 2026-11-06), level 2
(50 MB stream) took 29 s with `read_text` and 78 s with `read_wire`, level 1
17 s and 36 s, with no `compare_text` differences. The first run after a build
is slower while BYOND warms its cache.

`bench/run_level_bench.sh [size]` times save, full preflight and import of a
generated size x size x 2 world in formats 3, 4 and 5 through the real
persistence code (Linux, BYOND and gcc-multilib).

## Level format 5

`map_saves/<z>.sav` stays a small savefile index (`/format_version` 5, turf
grid, zone capture, header, `/stream/file`), so every tool that checks for
`<z>.sav` keeps working. Entries and lists go to `map_saves/<z>.stream.sav`.
The save still fills one small scratch savefile per segment
(`PERSISTENCE_SEGMENT_SIZE`) and hands it to the helper when it closes; the
few late appends to an earlier turf's contents (roster drain, animal sweep)
read that node back from the helper. On load, `level_entry_file()` and
`level_list_file()` materialise one entry shard (512 entries) or list block
(512 lists) at a time from the stream: one `savestream_text` request renders it
as BYOND savefile text and one native `ImportText()` builds the scratch
savefile. Nodes with no exact text form (text macros, inf/nan, value files,
objects with child lines, odd node names) come back by path and are read with
`savestream_get`. An older shim without `savestream_text` falls back to
per-token decoding. Backups, rollback, the validation record and the
completion marker treat the stream like a segment file.

Formats 3 and 4 still load. Builds before format 5 refuse a format-5 save, so
the first stream save keeps the last full-file generation in `map_rollback/`
as format 4 did.

## Shipping the Windows binaries

```bash
bash tools/savestream/build.sh windows      # mingw-w64, no link timestamp: same bytes every build
cp tools/savestream/bin/windows/* .         # then update tools/savestream/shipped.json
python3 -m unittest tests/savestream/test_helper.py
```

The test fails when a source file changed without updating `shipped.json`, and
with mingw-w64 installed it rebuilds and compares the shipped bytes.

## Native check

`bash tests/world_save/run-stream.sh` runs the world-save fixture with stream
levels through the real `Save_World`/`Load_World` (needs gcc-multilib and the
pinned BYOND).

## Optional `rigmesh-ram` scratch space

`tools/savestream/ram_scratch.py` is an opt-in stdlib helper that discovers an
explicitly configured `rigmesh-ram` mount or scratch directory (via `--ram-dir`
or `RIGMESH_RAM_DIR`) for 64-bit helper indexes and build scratch files.

- **Architecture limit:** `rigmesh-ram` accelerates **64-bit helpers and
  tooling** (`savestream_helper.exe` / `savestream_helper` indexes, OS page
  cache, and build scratch RAM disks). It does **not** expand or bypass 32-bit
  `dreamdaemon.exe`'s own 4 GB virtual address space ceiling.
- Discovery is opt-in only (no implicit mount scanning). It rejects relative
  paths, `..` traversal, symlinks (on the mount or parent chain), paths outside
  an optional `--allowed-root`, unwritable directories, and mounts below
  `--min-free-mb` (default 256 MiB), falling back gracefully to the normal temp
  directory whenever unavailable or too small.

```bash
python3 tools/savestream/ram_scratch.py --ram-dir /path/to/rigmesh-ram \
    --purpose savestream --min-free-mb 256 --json
```

