# Environmental Simulation (`env_sim`) Verification

Verification tests, headless native probe, and O(zones) performance benchmark for the unified environmental simulation (atmospherics, underwater hydrostatics, solar wind/radiation, and gravity) split across `core/modules/env_sim/` (`civ13-core`) and `code/modules/env_sim/` (`Civ13`).

## Offline verification suite

Runs statically with Python's standard library (no BYOND runtime required):

```bash
# Windows
py -3 -m unittest tests/env_sim/test_env_sim_offline.py
py -3 scripts/ci_baseline.py unit --suite env_sim --output env_sim_unit.json
py -3 tests/dme_order/test_define_order.py
py -3 scripts/agent_preflight.py pins
py -3 scripts/agent_preflight.py patterns
py -3 scripts/agent_preflight.py compile

# Linux
python3 -m unittest tests/env_sim/test_env_sim_offline.py
python3 scripts/ci_baseline.py unit --suite env_sim --output /tmp/env_sim_unit.json
python3 tests/dme_order/test_define_order.py
```

The offline suite verifies:
- Opt-in default (`env_sim_enabled()` returns `FALSE` by default so existing Civ13 maps keep identical behavior).
- Zero eagerly initialized global lists or datums in `env_sim` sources (`civ13-global-init-limit` headroom preservation).
- Zero `spawn(` or `in world` usage in `env_sim` sources.
- Alphabetical `civ13.dme` includes for `code/modules/env_sim/*.dm` inside `// BEGIN_INCLUDE ... // END_INCLUDE` and `core/core_env_sim.dme` above `// BEGIN_INCLUDE`.
- Full coverage of all 12 `/datum/core_hooks/civ13` environmental virtuals in `code/datums/core_hooks_civ13.dm` plus surgical hook wiring in `compartments.dm`, `outside_exposure.dm`, and `areas.dm`.
- Zero `CanPass` / `CheckExit` / `parent_type` regressions against `tests/movement_save_chunks/collision_overrides.json`.
- Native probe late-failure safety via `tests/probe_support/probe_guard.dm`.

## Headless native probe and 100-room O(zones) benchmark

Compiles the production Civ13 codebase on the pinned BYOND compiler (`tools/byond/version.json`, `516.1694`) without maps and runs `tests/env_sim/probe_env_sim.dm` headless on DreamDaemon using `tests/probe_support/probe_guard.dm`:

```bash
# Windows
py -3 tests/env_sim/run_probe.py --byond-bin "C:\Program Files (x86)\BYOND\bin"

# Linux
python3 tests/env_sim/run_probe.py --byond-bin "$BYOND_HOME/byond/bin"
```

The native probe verifies end-to-end:
1. Sealed room construction, ideal-gas molar and thermal conservation, door open/close merge and split conservation, and pure-scalar `to_list()` / `from_list()` persistence roundtrip.
2. Orbital vacuum hull breach depressurization, bounded breach pull, life-support machinery (vent, scrubber, thermal regulator, canister, atmosphere alarm), vacuum 7-state airlock cycling, and EVA breathing/pressure suit exposure.
3. Underwater base at shelf (300 kPa) and deep (3000 kPa) hydrostatic pressures, hull structural crush leak, automatic air-pocket compression on water ingress, bilge pump draining, wet/dry airlock cycling, and drowning/diving breathing tank protection.
4. Planetary ambient profiles (Mars thin CO2, cryo, toxic) confirming exterior turfs keep `env_zone == null` with zero per-turf allocations.
5. Solar wind baseline, CME flare escalation, cached roof/hull/water-column shielding attenuation, localized inverse-square radiation source with wall attenuation, personal dosimeter smoothing, and `human.rad_act()` integration.
6. Gravity resolver (`0.0`, `0.16`, `0.38`, `1.0` G), gravity generator zone and z-level overrides, `has_gravity()` delegation, magboots traction, and demand-driven zero-G drift idling at zero cost when empty.
7. 100-room O(zones) performance benchmark proving converged rooms sleep at 0 active zones/ticks and active-zone step time scales with active zones rather than total turfs.
