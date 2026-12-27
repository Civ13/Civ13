# Weather & Environment Phase B Verification (`weather_phase_b`)

Offline source-contract checks and headless BYOND native probe for PR 3
(`Civ13` Phase B: stateful ocean dynamics, sea surface visuals, naval/fishing
coupling, and durable map schema v9).

## Offline verification suite

Runs statically with Python's standard library (no BYOND runtime required) and
is registered as `'weather_phase_b'` in `scripts/ci_baseline.py`:

```bash
# Windows
py -3 -m unittest tests/weather_phase_b/test_weather_phase_b.py
py -3 scripts/ci_baseline.py unit --suite weather_phase_b --output weather_phase_b_unit.json
py -3 tests/world_save/check-durable-inventory.py
py -3 tests/dme_order/test_define_order.py
py -3 scripts/agent_preflight.py pins
py -3 scripts/agent_preflight.py patterns
py -3 scripts/agent_preflight.py compile

# Linux
python3 -m unittest tests/weather_phase_b/test_weather_phase_b.py
python3 scripts/ci_baseline.py unit --suite weather_phase_b --output /tmp/weather_phase_b_unit.json
python3 tests/world_save/check-durable-inventory.py
python3 tests/dme_order/test_define_order.py
```

The offline suite verifies:
- All 6 `env_ocean_*` core hooks implemented in `code/datums/core_hooks_civ13.dm` and the 4 zero-alloc ocean helpers plus `ocean_state`/`weather_state` fields in `code/game/objects/map_metadata/_map_metadata.dm`.
- `code/modules/naval/sea_currents.dm` reads `SSenv_ocean` when active, keeps legacy `weather_air` fallback, and exports `sea_wave_height_at()`, `sea_wave_state_at()`, and `sea_swell_from_dir_at()`.
- `code/modules/1713/flood_tides.dm` exports `sea_storm_surge_at()` backed by `env_ocean_surge_at()` with `sea_storm_surge_now()` fallback and preserves pure astronomical `sea_tide_level_now()` when `weather_air == null`.
- `code/modules/naval/sea_surface_fx.dm` uses only verified existing `.dmi` icon sheets and states (`water_flow.dmi`, `hull_awash.dmi`, `beach.dmi`), lazy bounded client `C.images` pooling with `I.loc = null`, `FLOOR_PLANE`, `CHECK_TICK`, O(0) calm idle pre-cull, and exports `sea_surface_fx_step()` (wired in `code/processes/weather.dm`) and `sea_surface_fx_state_for_turf()`.
- `civ13.dme` includes `code\modules\naval\sea_surface_fx.dm` once in strict alphabetical order immediately before `sea_surface_life.dm`.
- All `hull_storm.dm`, `hull_roll.dm`, `sea_weather.dm`, and stateless `fish_shoals.dm` pins remain intact.
- `code/modules/persistence/durable_contract.dm` and `durable_world.dm` implement map field schema v9 (140 fields including `ocean_state` and `weather_state`) with `#ifdef CORE_HAS_ENV_OCEAN` snapshot/hydration guards and frozen `map-schema-v9.json`.
- Zero new eager globals, zero new `spawn(` or `in world` beyond baseline, zero `[a, b]` Markdown brackets in `///` doc comments, `probe_guard.dm` safety, and clean `'weather_phase_b'` CI registration.

## Headless native probe

Compiles production Civ13 sources without maps on the pinned BYOND compiler
(`tools/byond/version.json`, `516.1694`) and runs
`tests/weather_phase_b/probe_weather_phase_b.dm` headless on DreamDaemon:

```bash
# Windows
py -3 tests/weather_phase_b/run_probe.py --byond-bin "C:\Program Files (x86)\BYOND\bin"

# Linux
python3 tests/weather_phase_b/run_probe.py --byond-bin "$BYOND_HOME/byond/bin"
```

The native probe verifies end-to-end:
1. Named basin currents across `atlantic`, `pacific`, `indian` (seasonal SW/NE monsoon reversal), `arctic` (`wrap_x`), `southern` (ACC + `wrap_x`), and `gaia`, plus 2x2 water-fraction stencil (`deep=1.0`, `shallow=0.6`, land/fresh/ice=`0`).
2. Stateful wave fetch and duration build-up, lee-shore sheltering behind land, calm decay, and periodic east-west swell advection across `wrap_x`.
3. `sea_storm_surge_at()` and `env_ocean_surge_at()` feeding `env_underwater`'s `env_hydrostatic_kpa()` surge pressure head increase.
4. `hull_storm` heavy-swell beam admission (`storm_beam()`), `sea_swell_from_dir_at()`, `sea_swell_at()`, `sea_weather` sea-spray murk and `sea_state_name()`.
5. Stateless `fish_shoals` current drift bias (clamped within 12 tiles) and current-front upwelling bonus (`+0.25`), returning unchanged when `SSenv_ocean` is inactive.
6. `sea_surface_fx_state_for_turf()` whitecap, swell/current streak, and coastal surf classification plus O(0) calm and non-saltwater idle.
7. Durable map schema v9 `ocean_state` and `weather_state` capture, JSON roundtrip, validation, and `SSenv_ocean` grid hydration (including non-clobbering of synthetic `ocean_state` when `SSenv_ocean` has no live grids).
8. Safe `weather_air == null` fallback preserving `sea_current_probe.dm` and pure astronomical tide invariants.
