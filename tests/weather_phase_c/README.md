# Weather & Environment Phase C Verification (`weather_phase_c`)

Offline source-contract checks and headless BYOND native probe for PR 4
(`Civ13` Phase C: core weather field grid backing, soil moisture, movement
mud/gale coupling, farming/soil recovery, wildfire suppression, wildlife
sheltering/migration, and durable v9 `weather_state` persistence).

## Offline verification suite

Runs statically with Python's standard library (no BYOND runtime required) and
is registered as `'weather_phase_c'` in `scripts/ci_baseline.py`:

```bash
# Windows
py -3 -m unittest tests/weather_phase_c/test_weather_phase_c.py
py -3 scripts/ci_baseline.py unit --suite weather_phase_c --output weather_phase_c_unit.json
py -3 tests/dme_order/test_define_order.py
py -3 scripts/agent_preflight.py pins
py -3 scripts/agent_preflight.py patterns
py -3 scripts/agent_preflight.py compile

# Linux
python3 -m unittest tests/weather_phase_c/test_weather_phase_c.py
python3 scripts/ci_baseline.py unit --suite weather_phase_c --output /tmp/weather_phase_c_unit.json
python3 tests/dme_order/test_define_order.py
```

The offline suite verifies:
- All 3 `env_weather_*` core hooks implemented in `code/datums/core_hooks_civ13.dm` (`env_weather_enabled`, `env_weather_wrap_x`, `env_weather_cell_target`).
- `code/modules/1713/weather_air.dm` ensures `env_weather_grid_for(...)` in `weather_air_step()`, exports zero-alloc `/proc/weather_soil_moisture_at(atom/A)`, and backs weather readers (`weather_air.dm`, `weather_wind.dm`, `weather_precip.dm`, `weather_fog.dm`) onto surveyed `SSenv_weather` grids with full legacy fallback when inactive.
- `code/modules/persistence/durable_world.dm` snapshots and restores `map.weather_state` under `#ifdef CORE_HAS_ENV_WEATHER` without clobbering synthetic `weather_state` when `SSenv_weather.grids` is empty.
- `code/game/mob/mob_movement.dm` adds persistent mud on moist dirt and outdoor gale movement delay strictly inside `/client/Move()`, clear of SHA-256 pinned `/mob/CanPass`.
- `code/modules/1713/crop_watering.dm` preserves the pinned `max_water * crop_waterings_per_season(climate) / crop_season_minutes()` formula, scales drain by `weather_soil_moisture_at`, `#undef`s all file-local macros, and leaves `code/game/objects/farming.dm` intact.
- `code/processes/soil_recovery.dm` boosts recovery on moist soil.
- `code/modules/1713/weather_lightning.dm` and `code/modules/1713/oil_fires.dm` suppress outdoor ignition and spread using `weather_soil_moisture_at`.
- `code/modules/ecology/land_wildlife.dm` and `code/game/mob/living/simple_animal/simple_ai.dm` implement seasonal/thermal migration weighting and storm-sheltering wander bias.
- Zero new eager globals, zero new `spawn(` or `in world` beyond baseline, zero `[a, b]` Markdown brackets in `///` doc comments, `probe_guard.dm` safety, and clean `'weather_phase_c'` CI registration.

## Headless native probe

Compiles production Civ13 sources without maps on the pinned BYOND compiler
(`tools/byond/version.json`, `516.1694`) and runs
`tests/weather_phase_c/probe_weather_phase_c.dm` headless on DreamDaemon:

```bash
# Windows
py -3 tests/weather_phase_c/run_probe.py --byond-bin "C:\Program Files (x86)\BYOND\bin"

# Linux
python3 tests/weather_phase_c/run_probe.py --byond-bin "$BYOND_HOME/byond/bin"
```

The native probe verifies end-to-end:
1. `SSenv_weather` hooks (`env_weather_enabled`, `env_weather_wrap_x`, `env_weather_cell_target`), `weather_air`/`weather_wind`/`weather_precip`/`weather_fog` grid backing, and `SSenv_atmos` `env_portal` live exterior pressure + temperature coupling.
2. `weather_soil_moisture_at()` rain wetting and drying curve (plus 0 inactive fallback).
3. Persistent mud on moist dirt and outdoor gale movement delay invariants.
4. `crop_water_drain()` soil-moisture reduction (up to 45% lower on saturated soil) and exact 1.0x fallback when `SSenv_weather` is inactive.
5. `soil_recovery` moist-soil recovery delay boost when `weather_soil_moisture_at >= 0.4`.
6. `weather_lightning_fire()` and `oil_fires` moisture suppression on saturated vs dry ground.
7. `land_wildlife` seasonal/thermal weighting and `WEATHER_EXTREME` spawn avoidance plus `simple_ai` storm-sheltering wander bias.
8. Durable map schema v9 `weather_state` save/restore roundtrip and synthetic non-clobber when `SSenv_weather.grids` is empty.
