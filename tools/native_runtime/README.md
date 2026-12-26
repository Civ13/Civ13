# Native Runtime Diagnostics (`civ13_runtime`)

Portable 32-bit x86 BYOND 516 (`516.1693` and `516.1694`) runtime diagnostic
library built strictly against the public `byondapi.h` C ABI.

## Design Rules

- **Zero engine struct offsets**: uses only public `byondapi.h` exports
  (`Byond_GetVersion`, `Byond_GetDMBVersion`, `Byond_GetStrId`,
  `Byond_ReadVarByStrId`, `Byond_ReadList`, `Byond_ReadListAssoc`,
  `Byond_Refcount`, `Byond_TestRef`, `Byond_ToString`, `ByondValue_*`).
- **No background threads**: every call executes synchronously on BYOND's main
  thread inside `call_ext(..., "byond:...")` so no persistent references are
  held or leaked across ticks.
- **DMB-version cache invalidation**: cached string IDs (`type`, `gcDestroyed`,
  `gc_destroyed`, `vars`, and discovered var names) reset if
  `Byond_GetDMBVersion()` changes.
- **Bounded traversal**: `audit_refcounts` caps at `10000` scanned entries and
  `64` output type buckets; `scan_object_refs` caps at `max_depth <= 16` and
  `max_slots <= 8192` with a `(type, ref)` cycle guard.

## Exports

- `byond:runtime_info()` -> JSON metadata (`abi`, `byond_major`, `byond_build`, `dmb_version`, `arch`).
- `byond:audit_refcounts(list, max_scan = 1000)` -> bounded refcount and type census JSON.
- `byond:scan_object_refs(roots_list, target, max_depth = 6, max_slots = 2048)` -> bounded BFS reference paths JSON.

## Build & Test

Windows (MSVC x86):

```powershell
powershell -ExecutionPolicy Bypass -File tools/native_runtime/build.ps1
```

Linux (`g++ -m32`):

```bash
bash tools/native_runtime/build.sh
```

Live DreamDaemon verification & before/after benchmark:

```powershell
py -3 tests/native_runtime/run.py --byond-bin "C:\Program Files (x86)\BYOND\bin"
```
