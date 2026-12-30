"""Offline source and contract checks for PR 1 (Civ13 Weather Phase A).

Stdlib-only; runs without BYOND and is registered as the 'weather_phase_a'
suite in scripts/ci_baseline.py.
"""
import importlib.util
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]

PHASE_A_FILES = (
    'code/modules/1713/weather.dm',
    'code/modules/1713/weather_chunks.dm',
    'code/modules/1713/weather_glaze.dm',
    'code/modules/1713/weather_air.dm',
    'code/modules/1713/weather_wind.dm',
    'code/modules/1713/weather_precip.dm',
    'code/modules/1713/weather_fog.dm',
    'code/modules/1713/ice_dynamics.dm',
    'code/game/mob/living/life.dm',
    'code/game/objects/map_metadata/_map_metadata.dm',
    'code/modules/persistence/durable_environment.dm',
    'code/modules/1713/barriers/snow_walls.dm',
    'code/game/objects/structures/watercloset.dm',
    'code/game/objects/structures/wild.dm',
    'code/modules/1713/oil_fires.dm',
    'code/modules/1713/fire_smoke.dm',
    'code/game/objects/effects/chem/chemsmoke.dm',
    'code/modules/1713/flood_tides.dm',
    'code/modules/1713/flood_effects.dm',
    'code/modules/naval/hull_anchors.dm',
    'code/modules/1713/swimming.dm',
    'code/modules/naval/small_boat_upkeep.dm',
    'code/modules/1713/river_flow.dm',
    'code/modules/naval/sea_hazards.dm',
    'code/processes/river_current.dm',
)

# Pre-existing eager global list counts on origin/master before Phase A.
# Phase A must not increase any file's eager global initializer count and
# ratchets weather_air.dm, weather_wind.dm, weather_glaze.dm, flood_effects.dm,
# and hull_anchors.dm down to 0.
PREEXISTING_EAGER_GLOBAL_CAPS = {
    'code/modules/1713/weather_chunks.dm': 2,
    'code/modules/1713/river_flow.dm': 3,
    'code/game/objects/map_metadata/_map_metadata.dm': 3,
    'code/modules/1713/oil_fires.dm': 1,
}


def read_text(rel_path):
    return (ROOT / rel_path).read_text(encoding='utf-8', errors='replace')


def strip_comments_and_strings(text):
    """Strip // and /* */ comments and blank string contents while keeping line breaks."""
    out = []
    i = 0
    n = len(text)
    in_block = False
    quote = None
    while i < n:
        ch = text[i]
        if in_block:
            if ch == '*' and i + 1 < n and text[i + 1] == '/':
                in_block = False
                i += 2
            else:
                if ch == '\n':
                    out.append('\n')
                i += 1
            continue
        if quote:
            if ch == '\\' and i + 1 < n:
                if text[i + 1] == '\n':
                    out.append('\n')
                i += 2
                continue
            if ch == quote:
                quote = None
                out.append(ch)
            elif ch == '\n':
                out.append('\n')
            else:
                out.append(' ')
            i += 1
            continue
        if ch == '/' and i + 1 < n and text[i + 1] == '/':
            while i < n and text[i] != '\n':
                i += 1
            continue
        if ch == '/' and i + 1 < n and text[i + 1] == '*':
            in_block = True
            i += 2
            continue
        if ch in ('"', "'"):
            quote = ch
            out.append(ch)
            i += 1
            continue
        out.append(ch)
        i += 1
    return ''.join(out)


def extract_proc_body(text, signature_regex):
    """Return the indented body of a DM proc matching signature_regex, or None."""
    lines = text.splitlines()
    for idx, line in enumerate(lines):
        if re.match(signature_regex, line):
            body = [line]
            for j in range(idx + 1, len(lines)):
                nxt = lines[j]
                if nxt.strip() and not nxt[0].isspace() and not nxt.startswith('#'):
                    break
                body.append(nxt)
            return '\n'.join(body)
    return None


class WeatherPhaseAOfflineTests(unittest.TestCase):
    def test_zero_new_spawn_or_in_world_in_phase_a_files(self):
        baseline_path = ROOT / 'tools/lint/forbidden_patterns_baseline.json'
        baseline = json.loads(baseline_path.read_text(encoding='utf-8'))['patterns']
        spawn_base = baseline.get('spawn', {})
        world_base = baseline.get('in_world', {})

        spawn_re = re.compile(r'(?<![\w.])spawn\s*\(')
        in_world_re = re.compile(r'\bin\s+world\b')
        violations = []
        for rel in PHASE_A_FILES:
            clean = strip_comments_and_strings(read_text(rel))
            spawn_count = len(spawn_re.findall(clean))
            world_count = len(in_world_re.findall(clean))
            if spawn_count > spawn_base.get(rel, 0):
                violations.append(
                    f'{rel}: spawn() count {spawn_count} exceeds baseline {spawn_base.get(rel, 0)}')
            if world_count > world_base.get(rel, 0):
                violations.append(
                    f'{rel}: "in world" count {world_count} exceeds baseline {world_base.get(rel, 0)}')
        self.assertEqual(violations, [], 'Forbidden pattern regressions:\n' + '\n'.join(violations))

    def test_zero_new_eager_globals_and_lazy_climate_humidity(self):
        eager_re = re.compile(
            r'^/?var/(?:global/)?(?:tmp/)?(?:list(?:/\w+)*\s*=\s*list\s*\(|global(?:/\w+)*\s*=\s*new\b)'
            r'|GLOBAL_LIST_(?:INIT|EMPTY)\s*\(',
            re.M,
        )
        violations = []
        for rel in PHASE_A_FILES:
            clean = strip_comments_and_strings(read_text(rel))
            hits = [line.strip() for line in clean.splitlines() if eager_re.search(line)]
            cap = PREEXISTING_EAGER_GLOBAL_CAPS.get(rel, 0)
            if len(hits) > cap:
                violations.append(f'{rel}: {len(hits)} eager globals exceeds cap {cap}: {hits}')
        self.assertEqual(violations, [], 'New eager globals found:\n' + '\n'.join(violations))

        weather_air_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_air.dm'))
        self.assertNotRegex(
            weather_air_clean,
            r'(?m)^/?var/global/list/climate_humidity\s*=\s*list\s*\(',
            'climate_humidity in weather_air.dm must be converted to a lazy getter (zero eager global init)',
        )

    def test_sync_all_weather_planes_hoisted_and_chunks_gated(self):
        weather_raw = read_text('code/modules/1713/weather.dm')
        weather_clean = strip_comments_and_strings(weather_raw)
        apply_body = extract_proc_body(weather_clean, r'^/proc/apply_area_weather\s*\(')
        self.assertIsNotNone(apply_body, 'Missing /proc/apply_area_weather in weather.dm')
        self.assertNotIn(
            'sync_all_weather_planes(',
            apply_body,
            'sync_all_weather_planes() must be hoisted out of apply_area_weather()',
        )
        change_body = extract_proc_body(weather_clean, r'^/proc/change_weather\s*\(')
        self.assertIsNotNone(change_body, 'Missing /proc/change_weather in weather.dm')
        self.assertIn(
            'sync_all_weather_planes(',
            change_body,
            'change_weather() must still sync weather planes once per sweep',
        )
        # Preserve key weather.dm source pins.
        self.assertIn('/proc/climate_weather_state(', weather_raw)
        self.assertIn('/proc/change_weather_somehow(', weather_raw)
        self.assertIn('possibilities = list(', weather_raw)
        self.assertEqual(weather_raw.count('room_climate_temperature('), 2)
        self.assertIn('building_room_mass_offset(room, A, mob_area)', weather_raw)

        chunks_raw = read_text('code/modules/1713/weather_chunks.dm')
        chunks_clean = strip_comments_and_strings(chunks_raw)
        self.assertIn('render_target = "*weather_roof"', chunks_raw)
        step_body = extract_proc_body(chunks_clean, r'^/proc/weather_chunks_step\s*\(')
        self.assertIsNotNone(step_body, 'Missing /proc/weather_chunks_step in weather_chunks.dm')
        # Ensure sync_all_weather_planes(TRUE) is gated rather than unconditional at top-level indent (\t).
        self.assertNotRegex(
            step_body,
            r'(?m)^\tsync_all_weather_planes\s*\(\s*TRUE\s*\)',
            'weather_chunks_step() must gate sync_all_weather_planes(TRUE) on storm state flip, not run unconditionally every 2s',
        )
        self.assertIn(
            'sync_all_weather_planes(',
            step_body,
            'weather_chunks_step() must still call sync_all_weather_planes() on storm state transition',
        )

    def test_glaze_cell_precull_and_client_dirty_cache(self):
        glaze_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_glaze.dm'))
        step_body = extract_proc_body(glaze_clean, r'^/proc/weather_glaze_view_step\s*\(')
        self.assertIsNotNone(step_body, 'Missing /proc/weather_glaze_view_step in weather_glaze.dm')
        # Coarse cell pre-cull: must check coarse air cells (glaze_until / helper) before full turf block scan.
        self.assertRegex(
            glaze_clean,
            r'glaze_until|weather_glaze_cells_near|weather_glaze_in_bounds|weather_glaze_box|weather_glaze_has_cell',
            'weather_glaze.dm must pre-cull clients via coarse air-cell glaze state',
        )
        # Per-client dirty cache fields beyond weather_glaze_shown.
        client_vars = re.findall(r'weather_glaze_\w+', glaze_clean)
        extra_cache_vars = {
            v for v in client_vars
            if v not in {
                'weather_glaze_images', 'weather_glaze_shown', 'weather_glaze_about',
                'weather_glaze_image', 'weather_glaze_view_step',
            }
        }
        self.assertTrue(
            len(extra_cache_vars) >= 1,
            'weather_glaze.dm must maintain per-client move/epoch dirty cache or pool state',
        )

    def test_weather_air_budgeted_and_ice_warm_water_gate(self):
        air_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_air.dm'))
        wind_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_wind.dm'))
        precip_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_precip.dm'))
        fog_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_fog.dm'))
        combined_air = '\n'.join((air_clean, wind_clean, precip_clean, fog_clean))
        self.assertIn('CHECK_TICK', combined_air, 'weather_air_grid stepping must yield with CHECK_TICK')

        ice_clean = strip_comments_and_strings(read_text('code/modules/1713/ice_dynamics.dm'))
        ice_step = extract_proc_body(ice_clean, r'^/proc/ice_front_step\s*\(')
        self.assertIsNotNone(ice_step, 'Missing /proc/ice_front_step in ice_dynamics.dm')
        # Warm-water O(0) gate before iterating water_turf_list.
        while_idx = ice_step.find('while (')
        self.assertGreater(while_idx, 0, 'Expected loop in ice_front_step()')
        pre_loop = ice_step[:while_idx]
        self.assertRegex(
            pre_loop,
            r'ice_front_idle|ice_warm|ice_can_change|ice_active|ice_freeze|temp|freezing',
            'ice_front_step() must gate warm-water / zero-ice maps before looping water_turf_list',
        )

    def test_life_dm_no_view7_rain_scan_and_pins_intact(self):
        life_raw = read_text('code/game/mob/living/life.dm')
        life_clean = strip_comments_and_strings(life_raw)
        life_body = extract_proc_body(life_clean, r'^/mob/living/Life\s*\(')
        self.assertIsNotNone(life_body, 'Missing /mob/living/Life() in life.dm')
        self.assertNotRegex(
            life_body,
            r'\bview\s*\(\s*7\b',
            'life.dm Life() must not run a view(7) rain-audio turf scan',
        )
        self.assertNotIn('next_weather_sound', life_raw, 'next_weather_sound is forbidden in life.dm')
        self.assertIn(
            'handle_hud_icons()\n\thandle_vision()\n\tupdate_lighting_plane()',
            life_raw,
            'life.dm must preserve the handle_hud_icons / handle_vision / update_lighting_plane pin',
        )
        mobs_defines = read_text('code/__defines/mobs.dm')
        self.assertIn('#define SOUND_CHANNEL_RAIN 778', mobs_defines)

    def test_flood_image_pooled_and_storm_surge_wired(self):
        flood_raw = read_text('code/modules/1713/flood_effects.dm')
        flood_clean = strip_comments_and_strings(flood_raw)
        img_body = extract_proc_body(flood_clean, r'^/proc/flood_image\s*\(')
        self.assertIsNotNone(img_body, 'Missing /proc/flood_image in flood_effects.dm')
        self.assertRegex(
            img_body,
            r'pool|cache|flyweight|flood_images|flood_image_pool',
            'flood_image() must reuse pooled flyweight images instead of allocating fresh images each refresh',
        )
        # Pin: flood_items_done[T] = TRUE precedes fish_flood_stranding(T, band).
        items_body = extract_proc_body(flood_raw, r'^/proc/flood_items_at\s*\(')
        self.assertIsNotNone(items_body, 'Missing /proc/flood_items_at in flood_effects.dm')
        pos_done = items_body.find('flood_items_done[T] = TRUE')
        pos_fish = items_body.find('fish_flood_stranding(T, band)')
        self.assertGreater(pos_done, -1, 'Missing flood_items_done[T] = TRUE in flood_items_at()')
        self.assertGreater(pos_fish, pos_done, 'flood_items_done[T] = TRUE must precede fish_flood_stranding(T, band)')

        tides_clean = strip_comments_and_strings(read_text('code/modules/1713/flood_tides.dm'))
        tide_body = extract_proc_body(tides_clean, r'^/proc/sea_tide_level_now\s*\(')
        self.assertIsNotNone(tide_body, 'Missing /proc/sea_tide_level_now in flood_tides.dm')
        self.assertRegex(
            tide_body,
            r'surge|weather_air|pressure',
            'sea_tide_level_now() must incorporate coastal storm surge',
        )
        self.assertIn('weather_air', tides_clean, 'flood_tides.dm must read pressure/wind from weather_air for surge')

    def test_oil_fires_wet_only_and_downwind_fire_smoke_chemsmoke(self):
        oil_clean = strip_comments_and_strings(read_text('code/modules/1713/oil_fires.dm'))
        burn_body = extract_proc_body(oil_clean, r'^/obj/effect/fire/proc/burningproc_work\s*\(')
        self.assertIsNotNone(burn_body, 'Missing /obj/effect/fire/proc/burningproc_work in oil_fires.dm')
        # Must NOT unconditionally qdel(src) on any WEATHER_EXTREME (such as dry sandstorm).
        self.assertNotRegex(
            burn_body,
            r'if\s*\(\s*falling\s*==\s*WEATHER_EXTREME\s*\)\s*\n\t\tqdel\s*\(\s*src\s*\)',
            'oil_fires.dm must not unconditionally extinguish fire in dry WEATHER_EXTREME sandstorms',
        )
        self.assertIn(
            'weather_wind_vector_at(',
            oil_clean,
            'oil_fires.dm must bias fire spread downwind using weather_wind_vector_at()',
        )

        smoke_raw = read_text('code/modules/1713/fire_smoke.dm')
        smoke_clean = strip_comments_and_strings(smoke_raw)
        self.assertIn(
            'weather_wind_vector_at(',
            smoke_clean,
            'fire_smoke.dm must bias smoke spread downwind using weather_wind_vector_at()',
        )
        pinned_breathe = (
            '\tif (!(thickness < 2))\n'
            '\t\tfor (var/mob/living/human/H in here) // any storey: the smoke fills the whole tile\n'
            '\t\t\tfire_smoke_breathe(H, thickness)'
        )
        self.assertIn(pinned_breathe, smoke_raw, 'fire_smoke.dm must preserve pinned breathing loop')

        chem_raw = read_text('code/game/objects/effects/chem/chemsmoke.dm')
        chem_clean = strip_comments_and_strings(chem_raw)
        self.assertIn(
            'weather_wind_vector_at(',
            chem_clean,
            'chemsmoke.dm must drift /obj/effect/effect/smoke/chem downwind via weather_wind_vector_at()',
        )
        self.assertEqual(
            chem_raw.count('istype(AM, /obj/effect/effect/smoke/chem)'),
            3,
            'chemsmoke.dm must preserve all 3 istype(AM, /obj/effect/effect/smoke/chem) guards (4th in chemsmoke_types.dm)',
        )

    def test_snowwall_and_sink_lazy_registries_and_synced_wind(self):
        snow_clean = strip_comments_and_strings(read_text('code/modules/1713/barriers/snow_walls.dm'))
        self.assertIn('LAZYADD(', snow_clean, 'snow_walls.dm must register live snowwalls with LAZYADD()')
        self.assertIn('LAZYREMOVE(', snow_clean, 'snow_walls.dm must unregister snowwalls in Destroy() with LAZYREMOVE()')

        sink_clean = strip_comments_and_strings(read_text('code/game/objects/structures/watercloset.dm'))
        self.assertIn('LAZYADD(', sink_clean, 'watercloset.dm must register live sinks with LAZYADD()')
        self.assertIn('LAZYREMOVE(', sink_clean, 'watercloset.dm must unregister sinks in Destroy() with LAZYREMOVE()')

        durable_clean = strip_comments_and_strings(read_text('code/modules/persistence/durable_environment.dm'))
        self.assertNotRegex(
            durable_clean,
            r'\bfor\s*\(\s*var/obj/structure/sink/\w+\s*\)',
            'durable_environment.dm must iterate the live sink registry instead of scanning the world',
        )

        meta_raw = read_text('code/game/objects/map_metadata/_map_metadata.dm')
        meta_clean = strip_comments_and_strings(meta_raw)
        candidates_body = extract_proc_body(meta_clean, r'^/obj/map_metadata/proc/season_world_candidates\s*\(')
        self.assertIsNotNone(candidates_body, 'Missing season_world_candidates() in _map_metadata.dm')
        self.assertIn('/obj/structure/sink', candidates_body,
                      'season_world_candidates() must dispatch /obj/structure/sink to its live registry')
        self.assertIn('snowwall', candidates_body,
                      'season_world_candidates() must dispatch snowwalls to their live registry')

        wind_body = extract_proc_body(meta_clean, r'^/obj/map_metadata/proc/wind\s*\(')
        self.assertIsNotNone(wind_body, 'Missing /obj/map_metadata/proc/wind() in _map_metadata.dm')
        resched_body = extract_proc_body(meta_clean, r'^/obj/map_metadata/proc/wind_reschedule\s*\(') or ''
        self.assertIn(
            'durable_schedule(',
            wind_body + '\n' + resched_body,
            'map.wind() / wind_reschedule() must preserve durable "wind" callback scheduling',
        )
        self.assertRegex(
            wind_body,
            r'weather_air|weather_shared|synced|world_links|world_calendar',
            'map.wind() must gate random global wind mutation/broadcasts on weather_air / synced shards',
        )
        # Pin: raw season == "..." literals <= 4.
        raw_season_eq = re.findall(r'\bseason\s*==\s*"[^"]+"', meta_raw)
        self.assertLessEqual(len(raw_season_eq), 4, f'Too many raw season == "..." literals: {raw_season_eq}')

    def test_universal_current_coupling_and_flotsam_wired(self):
        anchors_clean = strip_comments_and_strings(read_text('code/modules/naval/hull_anchors.dm'))
        drift_body = extract_proc_body(anchors_clean, r'^/datum/hull_ledger/proc/drift_dir\s*\(')
        self.assertIsNotNone(drift_body, 'Missing /datum/hull_ledger/proc/drift_dir()')
        self.assertIn('sea_current_at(', drift_body, 'hull_anchors.dm drift_dir() must query sea_current_at()')

        swim_clean = strip_comments_and_strings(read_text('code/modules/1713/swimming.dm'))
        self.assertIn('sea_current_at(', swim_clean, 'swimming.dm must couple swimmers to sea_current_at()')
        self.assertNotRegex(
            swim_clean,
            r'#define\s+SWIM_WASH_RANGE\s+60\b',
            'swimming.dm must replace synchronous range(60) disconnect scan with a bounded lookup',
        )

        boat_clean = strip_comments_and_strings(read_text('code/modules/naval/small_boat_upkeep.dm'))
        delay_body = extract_proc_body(boat_clean, r'^/obj/structure/vehicle/raft/proc/step_delay\s*\(')
        self.assertIsNotNone(delay_body, 'Missing /obj/structure/vehicle/raft/proc/step_delay()')
        self.assertIn('sea_step_delay(', delay_body, 'small_boat_upkeep.dm step_delay() must scale via sea_step_delay()')
        sea_delay_body = extract_proc_body(boat_clean, r'^/obj/structure/vehicle/raft/proc/sea_step_delay\s*\(')
        self.assertIsNotNone(sea_delay_body, 'Missing /obj/structure/vehicle/raft/proc/sea_step_delay()')
        self.assertIn('water_medium_speed_factor(', sea_delay_body, 'sea_step_delay() must scale via water_medium_speed_factor()')
        currents_clean = strip_comments_and_strings(read_text('code/modules/naval/sea_currents.dm'))
        medium_body = extract_proc_body(currents_clean, r'^/proc/water_medium_speed_factor\s*\(')
        self.assertIsNotNone(medium_body, 'Missing /proc/water_medium_speed_factor()')
        self.assertIn('sea_speed_factor(', medium_body, 'water_medium_speed_factor() must scale via sea_speed_factor()')

        river_clean = strip_comments_and_strings(read_text('code/modules/1713/river_flow.dm'))
        self.assertIn('sea_current_at(', river_clean, 'river_flow.dm must add salty sea_current_at() drift fallback')
        self.assertIn('sea_motion_on(', river_clean, 'river_flow.dm must gate sea drift on sea_motion_on()')

        hazards_clean = strip_comments_and_strings(read_text('code/modules/naval/sea_hazards.dm'))
        self.assertRegex(
            hazards_clean,
            r'(?m)^/proc/sea_flotsam_drift_step\s*\(',
            'sea_hazards.dm must define /proc/sea_flotsam_drift_step()',
        )
        proc_clean = strip_comments_and_strings(read_text('code/processes/river_current.dm'))
        self.assertIn(
            'sea_flotsam_drift_step(',
            proc_clean,
            'code/processes/river_current.dm must call sea_flotsam_drift_step()',
        )

    def test_probe_uses_probe_guard_and_ci_baseline_registered(self):
        probe_path = ROOT / 'tests/weather_phase_a/probe_weather_phase_a.dm'
        self.assertTrue(probe_path.is_file(), 'Missing tests/weather_phase_a/probe_weather_phase_a.dm')
        probe_text = probe_path.read_text(encoding='utf-8')
        self.assertIn('#include "../probe_support/probe_guard.dm"', probe_text)
        for symbol in ('probe_guard_check(', 'probe_guard_fail(', 'probe_guard_finish()', 'probe_guard_verdict('):
            self.assertIn(symbol, probe_text, f'probe_weather_phase_a.dm must use {symbol}')
        clean = strip_comments_and_strings(probe_text)
        self.assertNotRegex(clean, r'(?<![\w.])spawn\s*\(', 'probe_weather_phase_a.dm must not use spawn()')

        spec = importlib.util.spec_from_file_location('phase_a_ci_baseline', ROOT / 'scripts/ci_baseline.py')
        ci = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ci)
        self.assertIn('weather_phase_a', ci.SUITES)
        entry = ci.SUITES['weather_phase_a']
        self.assertIn('tests/weather_phase_a/test_weather_phase_a.py', entry['files'])
        self.assertIn('tests/weather_phase_a/', entry['paths'])
        for forbidden in ('code/modules/reagents/Chemistry-Holder.dm', 'code/game/objects/items/stacks/stack.dm'):
            self.assertNotIn(forbidden, entry['paths'])


if __name__ == '__main__':
    unittest.main()
