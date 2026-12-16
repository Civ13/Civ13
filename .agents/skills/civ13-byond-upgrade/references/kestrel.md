# Kestrel: exact-build Windows x86 handoff

Kestrel is Civ13's optional server-side path-score DLL loaded by DreamDaemon.
It is not a BYOND engine replacement, a launcher option, or a general-purpose
DM JIT. No client install is required. A running world may be using ordinary
DM even if a DLL is present.

## Inputs and scope

- Start from the maintainer-approved **last accepted private Kestrel source
  bundle and release receipt**, not an old binary or a reconstruction from
  public Civ13. Ask the maintainer for authorized access if the task's
  environment lacks them. In the historical accepted-source handoff, the
  bundle root is `kestrel-dm`; the Gaia implementation and build recipe are
  under `review/gaia-pathscore-pilot-02/private/` (`build-only.cmd`,
  `build-only.ps1`, `prepare.mjs`, `pathscore-kernel.dm`,
  `native/adapter.cpp`, `native/adapter.def`, `native/generated/`).
  Prefer any newer accepted bundle identified by the latest private receipt.
  Do not infer release readiness from a historical smoke or review bundle.
- Work in authorized scratch space with fresh output. Preserve the original
  bundle, old DLL and old BYOND install. Do not write to the user's protected
  game checkout or a live region directory. Keep private source, artifact
  locations, binaries, host config and saves out of a public PR and its logs.
- Obtain the **exact target** official portable Windows BYOND archive, e.g.
  `https://secure.byond.com/download/build/<major>/<major>.<build>_byond.zip`.
  Record archive bytes and SHA-256 and cross-check the Civ13 pin when one
  exists. Use its `byondapi/byondapi.h`, `byondapi/byondapi.lib`, and
  `bin/byondcore.dll` together; pin the three hashes and confirm the target
  runtime version. Do not mix files from different archives.
- Use an x86-target MSVC environment (the previous recipe used
  `vcvarsall.bat x64_x86`, MSVC v14.44, Windows SDK 10.0.26100, and
  PowerShell 7). Use the versions pinned by the accepted recipe or review and
  record toolchain changes rather than silently changing dependencies.

## Quick path: retarget the last accepted build tree (used for 516.1690)

The original `kestrel-dm` bundle (with `prepare.mjs` and
`pathscore-kernel.dm`) is gone from the maintainer's PC. Each release scratch
folder in the maintainer's user folder (`Kestrel-516<build>-release-scratch`,
found through Remote Control) keeps the `native/` build tree the DLL was built
from (`adapter.cpp`, `adapter.def`, headers, `generated/`) plus `RECEIPT.txt`.
For a BYOND-only retarget, copy the newest one to a new
`Kestrel-516<NEWBUILD>-release-scratch` and change exactly four lines, then
build as below:

1. Adapter identity string: `kestrel-gaia-pathscore-v1;516.<NEWBUILD>;windows-x86;ordered3`.
2. `generated/target.inc`: the build number.
3. `generated/kernels.inc`: the KIR1 packet's build field, bytes 6-7 as an
   unsigned 16-bit little-endian value (1690 is `154,6`). Decode the packet
   afterwards: `KIR1`, 516, NEWBUILD, instruction bytes unchanged.
4. `adapter.def`: `LIBRARY kestrel_gaia_pathscore_516_<NEWBUILD>`.

Diff the new tree against the old one: those four lines and nothing else.
Read the new `byondapi.h` for changed contracts (1690 only reworded comments on
string reference counting; the adapter's `SetStr` calls return their strings to
BYOND). Write a `RECEIPT.txt` in the new scratch folder with the same fields as
the old one. Then run the native probe from the old scratch folder against the
NEW DreamDaemon (all checks pass) and the OLD DreamDaemon (identity, enable and
run refused). Building a DLL does not turn it on: installing is a separate
step that needs the user's go-ahead (Val chose to leave Kestrel off on
2026-12-16 after the 1690 DLL was built and probed).

## Build and inspect

1. Retarget the exact Windows x86 profile in the private generator and
   regenerate `native/generated/target.inc` and `native/generated/kernels.inc`
   using the accepted generation recipe (`node prepare.mjs` in the historical
   bundle, with its source dependencies and pinned Node version). The C++ target
   and KIR1 packet must agree. As an independent check the packet's major and
   build are unsigned 16-bit little-endian at byte offsets 4 and 6; keep the
   architecture tag and ordered three-input kernel unchanged. Do not copy a
   past one-byte increment, which fails when the low byte wraps. Verify the
   numeric instruction payload is unchanged for a BYOND-only retarget.
2. Update the private adapter identity string to
   `kestrel-gaia-pathscore-v1;<major>.<build>;windows-x86;ordered3` and align
   the DEF library name and build output with
   `kestrel_gaia_pathscore_<major>_<build>.dll`. Keep exact runtime version
   admission, checked result handling, and ordinary DM fallback. Do not widen
   the admission gate to cover future builds or change the numeric contract.
3. Adapt the accepted build-only script to take the verified target SDK/bin,
   compiler and new output directory. The recorded recipe is C++17, `/LD /O2
   /MT /fp:strict /arch:SSE2`, `KESTREL_ENABLE_NATIVE=1`, with
   `/MACHINE:X86 /INCREMENTAL:NO /NXCOMPAT /DYNAMICBASE`, the adapter DEF
   and target `byondapi.lib`. Preserve strict floating-point ordering; no
   fast-math rewrite. Compile/link and save compiler identity, output size,
   SHA-256, and `dumpbin /headers /exports /imports` output. Expect PE32 x86,
   `byondcore.dll` imports, and the four existing named exports:
   `kestrel_gaia_identity`, `kestrel_configure`, `kestrel_run`,
   `kestrel_stats`. Compare other imports and the export table against the
   prior accepted receipt; investigate unexplained drift. No DLL load is
   implied by this step.

## Native acceptance and release

1. In an authorized isolated Windows x86 runner, compile the approved probe
   with the exact target DreamMaker and run it with the matching DreamDaemon
   under the repository's native test controls. Record the exact banners and
   DLL hash. Check the returned identity, successful configure, actual native
   results equal to ordinary DM on representative scores and boundary cases,
   and nonzero native execution and shadow counts with zero mismatches. Check
   disabled, wrong-build/identity and invalid-input refusal or fallback, and
   cleanup on disable (no owned allocations, published/cache bytes or
   incomplete cleanup). A build-only result, a successful boot without native
   counts, and correctness without timing are not proof of native execution,
   acceleration, or speedup, respectively.
2. Review Civ13's existing exact pin and gate in
   [`gaia_pilot.dm`](../../../../code/modules/kestrel/gaia_pilot.dm) and the
   [Gaia overlay copy list](../../../../scripts/windows/host/make-gaia-overlay.bat).
   Use a candidate source checkout with the matching gate and filename for
   rehearsal. Keep old overlay artifacts for rollback. Use the instance's
   existing explicit `config/kestrel-jit.json` opt-in with
   `contract: kestrel-gaia-pathscore-v1` and the matching instance/map
   allowlist; Gaia uses `gaia-test`. Do not assume TDM or Linux support from
   a Gaia receipt. A config edit is not a live toggle.
3. For Gaia, follow the parent skill's copied-save rehearsal. Check
   `KESTREL_GAIA` log receipts in addition to readiness, save/reload and
   peer travel. Check fallback with the library absent or disabled. Preserve
   the complete old toolchain, build, overlay, config and pre-upgrade save.
4. Hand off candidate filename, target/platform, source revision or bundle
   hash, SDK/member and compiler hashes, DLL SHA-256/size, PE report and
   probe/rehearsal receipts, including what did not run. If approved to
   distribute, use the previous accepted **private** channel and read the
   delivered artifact back to verify its hash. If prior distribution or
   access cannot be verified, stop at the handoff and ask. Deployment and
   activation require separate live-host authority. Do not relabel an old DLL
   or substitute a public download for the accepted private artifact.

## Turning Kestrel on for a region (Gaia or any other)

What a region needs, in order. Steps 1-2 are source PRs; 3-5 are live-host work
that needs the user's go-ahead.

1. **Admission gate.** `initialize_pilot()` in `code/modules/kestrel/gaia_pilot.dm`
   admits only explicit `server_id`/map pairs: `gaia-test` with
   `/obj/map_metadata/nomads/gaia`, and `tdm-aotd` with
   `/obj/map_metadata/art_of_the_deal`. Another region needs its own pair added
   there (one `explicit_<region>` line, its map type, and a test), never a
   wildcard. The DLL, contract and build check stay shared: one DLL serves
   every admitted region of the same BYOND build. Only path scoring
   (`code/pathfinding.dm`) uses it, so it only helps regions with heavy
   pathfinding.
2. **Windows only.** The DLL is Windows x86 and the gate refuses other systems,
   so the Linux TDM box always runs ordinary DM, whatever `tdm-aotd` says.
3. **Overlay files.** The host copies a group overlay and then the region's own
   overlay (`overlay` in the group config's region entry, e.g.
   `D:\Civ13Regions\overlay\gaia`) over the region after every checkout
   (`apply_overlays` in `scripts/shard-group/shard_group.py`). Put in that
   region's overlay: `kestrel_gaia_pathscore_516_<build>.dll` and
   `config/kestrel-jit.json` with `"contract": "kestrel-gaia-pathscore-v1"`, the
   region's `server_id`, and `"enabled": true` (copy Gaia's file, if its overlay has one, and change
   `server_id`). A region without an `overlay` entry needs one added to the
   group config (back it up first). Keep the old DLLs beside the new one for
   rollback. `scripts/windows/host/make-gaia-overlay.bat` is Gaia's older
   one-checkout helper; the group overlay folder is what the launcher uses.
4. **Restart the region** through the launcher (Restart if running, Start if
   stopped). The overlay is applied on the next checkout or start.
5. **Check the log.** world.log's `KESTREL_GAIA` line must change from
   `ordinary DM: ...` to `enabled: continuous path-score acceleration`, and
   later report lines must show nonzero native and shadow counts with zero
   mismatches. Any `ordinary DM:` reason names what is missing (no config,
   wrong `server_id`/map pair, wrong build, DLL missing, identity mismatch).

To turn it off: remove `config/kestrel-jit.json` (or set `"enabled": false`) from the
region's overlay and its worktree, then restart. Removing only the DLL also
falls back to ordinary DM, with an "artifact missing" note.
