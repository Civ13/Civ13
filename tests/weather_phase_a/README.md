# Weather & Environment Phase A Verification (`weather_phase_a`)

Offline source-contract checks and headless BYOND native probe for PR 1
(`Civ13` Phase A: environmental hot-loop optimizations and realism fixes).

## Offline verification suite

Runs statically with Python's standard library (no BYOND runtime required) and
is registered as `'weather_phase_a'` in `scripts/ci_baseline.py`:

```bash
# Windows
py -3 -m unittest tests/weather_phase_a/test_weather_phase_a.py
py -3 scripts/ci_baseline.py unit --suite weather_phase_a --output weather_phase_a_unit.json
py -3 tests/dme_order/test_define_order.py
py -3 scripts/agent_preflight.py pins
py -3 scripts/agent_preflight.py patterns
py -3 scripts/agent_preflight.py compile

# Linux
python3 -m unittest tests/weather_phase_a/test_weather_phase_a.py
python3 scripts/ci_baseline.py unit --suite weather_phase_a --output /tmp/weather_phase_a_unit.json
python3 tests/dme_order/test_define_order.py
```

The offline suite verifies:
- Zero new `spawn(` or `in world` occurrences beyond `tools/lint/forbidden_patterns_baseline.json` across all edited Phase A files, and zero implicit world sink scans in `durable_environment.dm`.
- Zero new eager global lists or datums in Phase A sources (including lazy `climate_humidity` in `weather_air.dm`).
- `sync_all_weather_planes` hoisted out of `apply_area_weather()` in `weather.dm` and gated on storm state flip in `weather_chunks.dm` (preserving `render_target = "*weather_roof"` and weather pins).
- Coarse air-cell glaze pre-cull and per-client dirty cache in `weather_glaze.dm`.
- Budgeted `weather_air_grid` stepping (`CHECK_TICK` / sliced survey & settle) and O(0) warm-water idle gate in `ice_dynamics.dm`.
- `life.dm` has no `view(7)` rain scan and no `next_weather_sound`, keeps `SOUND_CHANNEL_RAIN` and lighting-plane pins, and expands reactive weather audio.
- Lazy snowwall and sink live registries (`LAZYADD` / `LAZYREMOVE`) wired into `season_world_candidates()` and `durable_environment.dm`, plus synced-shard gating of `map.wind()`.
- Wet-only precipitation extinguishing and downwind spread bias in `oil_fires.dm`, downwind bias (with pinned breathing loop) in `fire_smoke.dm`, and guarded downwind drift inside `/obj/effect/effect/smoke/chem` in `chemsmoke.dm`.
- Coastal storm surge in `sea_tide_level_now()` (`flood_tides.dm`), pooled `flood_image()` (`flood_effects.dm`), and universal `sea_current_at()` coupling in `hull_anchors.dm`, `swimming.dm` (plus bounded disconnect shore lookup), `small_boat_upkeep.dm`, `river_flow.dm` (with `/proc/river_carryable` preserved), and `sea_flotsam_drift_step()` on `/process/river_current`.
- Native probe late-failure safety via `tests/probe_support/probe_guard.dm` and clean `'weather_phase_a'` CI registration.

## Headless native probe

Compiles production Civ13 sources without maps on the pinned BYOND compiler
(`tools/byond/version.json`, `516.1694`) and runs
`tests/weather_phase_a/probe_weather_phase_a.dm` headless on DreamDaemon:

```bash
# Windows
py -3 tests/weather_phase_a/run_probe.py --byond-bin "C:\Program Files (x86)\BYOND\bin"

# Linux
python3 tests/weather_phase_a/run_probe.py --byond-bin "$BYOND_HOME/byond/bin"
```

The native probe verifies end-to-end:
1. `weather_air_grid` budgeted `survey()` and `settle()` produce finite temperature, dew point, pressure, cloud, wind, fog, and lift fields.
2. Warm-water `ice_front_step()` O(0) idle gate skips water scans when above freezing with no active ice, and runs when freezing or ice is present.
3. `sea_tide_level_now()` matches pure astronomical tide when `weather_air` is absent, and rises cleanly under low pressure and onshore wind storm surge.
4. `oil_fires` survives a dry `WEATHER_EXTREME` sandstorm, extinguishes in wet rain/monsoon, and biases fire spread downwind.
5. `fire_smoke` biases outdoor smoke spread downwind.
6. Snowwall and sink lazy registries register on `New()`, appear in `season_world_candidates()`, clean up completely on `qdel()`, and support `durable_heat_start()` / `durable_heat_end()`.
7. `flood_image()` reuses pooled flyweight images without cross-turf `loc` aliasing.
8. Universal ocean current coupling (`hull_anchors`, `swimming`, `small_boat_upkeep`, `river_flow`, and `sea_flotsam_drift_step`) activates when `sea_motion_on()` is TRUE and stays a safe no-op when `sea_motion_on()` is FALSE.
