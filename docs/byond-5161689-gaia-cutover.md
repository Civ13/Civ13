# Gaia: BYOND 516.1689 cutover checklist

This is the Gaia preparation for [#6230](https://github.com/Civ13/Civ13/issues/6230).
It is not approval to perform the upgrade, change other instances, or replace
BYOND globally. The source repin is merged ([#7747](https://github.com/Civ13/Civ13/pull/7747)):
master compiles only with 516.1689, so a 516.1688 rollback needs a build from
before that merge. Keep that build with the pre-upgrade save as the rollback pair.

## Prepare without touching the live instance

1. Use a clean candidate checkout. Keep verified x86 BYOND 516.1689 in a
   side-by-side directory; select its compiler and daemon by absolute path for
   the isolated host configuration. The compiler and daemon paths belong to the
   whole group; the daemon is also used for standby and save validation. Do not
   change PATH, install over 516.1688,
   or pass a new compiler to an old-pin source tree.
2. From the private binary distribution, verify the DLL against its SHA-256
   receipt and stage it as `kestrel_gaia_pathscore_516_1689.dll` in the candidate
   Gaia overlay. Keep the old `kestrel_gaia_pathscore_v1.dll` unchanged. The
   adapter still requires explicit instance opt-in and a matching identity
   from the DLL; absence or mismatch uses ordinary DM. The new build is Gaia
   only; TDM remains on its existing supported path.
3. Build exact candidate source with the candidate compiler in a fresh staging
   directory. The stage cache does not key on the compiler version; a tool path
   change alone is not proof of a rebuild. Verify both compiler and daemon
   banners. Use a 516.1688 baseline containing
   [#7705](https://github.com/Civ13/Civ13/pull/7705) and run its existing Gaia
   level-two save regression under both engines before the full rehearsal.
   Restore a
   disposable copy of a known-good 516.1688 Persistence save on an isolated
   Gaia instance with its own data and ports and no production service
   bindings. First test ordinary DM, then the opt-in with the verified DLL.
   Record readiness, successful save and reload under 516.1689, player
   reconnect and at least one representative peer-region start and transfer, and Kestrel's shadow/execution/cleanup
   counters. A DLL smoke test does not prove save compatibility or a speedup.

## Cut over only after the rehearsal passes

- During an approved maintenance window, obtain a completed final 516.1688
  save with travel drained. Preserve that save and required shared records
  together with the matching build, overlay, host config, and toolchain.
- Keep public routing closed until the 516.1689 candidate restores the save
  and reports the expected build and ready state. Validate Kestrel by identity
  and shadow counters before reopening. Upgrade other Persistence regions in
  coordination; do not assume cross-version voyages or rollback are safe.
- If validation fails, stop the candidate and restore the entire old tuple
  from the pre-upgrade checkpoint, not a save written by 516.1689. If only the
  optional adapter fails while world checks pass, the engine can run without
  Kestrel; confirm this explicitly before opening the route.
