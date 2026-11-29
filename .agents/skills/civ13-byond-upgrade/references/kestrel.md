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
