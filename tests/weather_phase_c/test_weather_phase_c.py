"""Offline source and contract checks for PR 4 (Civ13 Weather Phase C).

Stdlib-only; runs without BYOND and is registered as the 'weather_phase_c'
suite in scripts/ci_baseline.py.
"""
import importlib.util
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]

PHASE_C_FILES = (
    'code/datums/core_hooks_civ13.dm',
    'code/modules/1713/weather_air.dm',
    'code/modules/1713/weather_wind.dm',
    'code/modules/1713/weather_precip.dm',
    'code/modules/1713/weather_fog.dm',
    'code/modules/persistence/durable_world.dm',
    'code/game/mob/mob_movement.dm',
    'code/modules/1713/crop_watering.dm',
    'code/processes/soil_recovery.dm',
    'code/modules/1713/weather_lightning.dm',
    'code/modules/1713/oil_fires.dm',
    'code/modules/ecology/land_wildlife.dm',
    'code/game/mob/living/simple_animal/simple_ai.dm',
)

# Pre-existing eager global list counts on origin/master before Phase C.
PREEXISTING_EAGER_GLOBAL_CAPS = {
    'code/modules/1713/oil_fires.dm': 1,
}

REQUIRED_ENV_WEATHER_HOOKS = (
    'env_weather_enabled',
    'env_weather_wrap_x',
    'env_weather_cell_target',
)

REQUIRED_TARGET_KEYS = (
    'temp_c',
    'dew_c',
    'pressure_hpa',
    'cloud',
    'wind_x',
    'wind_y',
    'precip_rate',
    'precip_kind',
    'water_frac',
    'elevation',
)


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


class WeatherPhaseCOfflineTests(unittest.TestCase):
    def test_zero_new_spawn_or_in_world_in_phase_c_files(self):
        baseline_path = ROOT / 'tools/lint/forbidden_patterns_baseline.json'
        baseline = json.loads(baseline_path.read_text(encoding='utf-8'))['patterns']
        spawn_base = baseline.get('spawn', {})
        world_base = baseline.get('in_world', {})

        spawn_re = re.compile(r'(?<![\w.])spawn\s*\(')
        in_world_re = re.compile(r'\bin\s+world\b')
        violations = []
        for rel in PHASE_C_FILES:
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

    def test_zero_new_eager_globals_in_phase_c_files(self):
        eager_re = re.compile(
            r'^/?var/(?:global/)?(?:tmp/)?(?:list(?:/\w+)*\s*=\s*list\s*\(|global(?:/\w+)*\s*=\s*new\b)'
            r'|GLOBAL_LIST_(?:INIT|EMPTY)\s*\(',
            re.M,
        )
        violations = []
        for rel in PHASE_C_FILES:
            clean = strip_comments_and_strings(read_text(rel))
            hits = [line.strip() for line in clean.splitlines() if eager_re.search(line)]
            cap = PREEXISTING_EAGER_GLOBAL_CAPS.get(rel, 0)
            if len(hits) > cap:
                violations.append(f'{rel}: {len(hits)} eager globals exceeds cap {cap}: {hits}')
        self.assertEqual(violations, [], 'New eager globals found:\n' + '\n'.join(violations))

    def test_zero_markdown_brackets_in_doc_comments(self):
        # dmdoc treats [a, b] or [0, 1] inside /// doc comments as broken Markdown crosslinks.
        bracket_re = re.compile(r'\[[^\[\]]+\](?!\()')
        violations = []
        for rel in PHASE_C_FILES:
            for lineno, line in enumerate(read_text(rel).splitlines(), 1):
                stripped = line.lstrip()
                if not stripped.startswith('///'):
                    continue
                no_code = re.sub(r'`[^`]*`', '', stripped[3:])
                if bracket_re.search(no_code):
                    violations.append(f'{rel}:{lineno}: {stripped}')
        self.assertEqual(violations, [], 'Bare Markdown brackets in /// doc comments:\n' + '\n'.join(violations))

    def test_all_three_env_weather_hooks_in_core_hooks(self):
        raw = read_text('code/datums/core_hooks_civ13.dm')
        clean = strip_comments_and_strings(raw)
        missing = []
        for hook in REQUIRED_ENV_WEATHER_HOOKS:
            if not re.search(r'^/datum/core_hooks/civ13/' + re.escape(hook) + r'\s*\(', clean, re.M):
                missing.append(hook)
        self.assertEqual(missing, [], f'Missing /datum/core_hooks/civ13 weather hooks: {missing}')

        enabled_body = extract_proc_body(clean, r'^/datum/core_hooks/civ13/env_weather_enabled\s*\(')
        self.assertIsNotNone(enabled_body)
        self.assertIn('weather_air', enabled_body, 'env_weather_enabled() must gate on weather_air')
        self.assertIn('ocean_surface_z(', enabled_body, 'env_weather_enabled() must check map.ocean_surface_z()')

        wrap_body = extract_proc_body(clean, r'^/datum/core_hooks/civ13/env_weather_wrap_x\s*\(')
        self.assertIsNotNone(wrap_body)
        self.assertIn('ocean_wraps_x(', wrap_body, 'env_weather_wrap_x() must delegate to map.ocean_wraps_x()')

        target_body = extract_proc_body(raw, r'^/datum/core_hooks/civ13/env_weather_cell_target\s*\(')
        self.assertIsNotNone(target_body)
        for key in REQUIRED_TARGET_KEYS:
            self.assertIn(f'"{key}"', target_body, f'env_weather_cell_target() missing target key "{key}"')

    def test_weather_air_exports_soil_moisture_and_backs_readers_onto_ssenv_weather(self):
        air_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_air.dm'))
        self.assertRegex(
            air_clean,
            r'(?m)^/proc/weather_soil_moisture_at\s*\(',
            'weather_air.dm must export /proc/weather_soil_moisture_at(atom/A)',
        )
        sm_body = extract_proc_body(air_clean, r'^/proc/weather_soil_moisture_at\s*\(')
        self.assertIsNotNone(sm_body)
        self.assertIn('env_weather_soil_moisture_at(', sm_body)

        step_body = extract_proc_body(air_clean, r'^/proc/weather_air_step\s*\(')
        self.assertIsNotNone(step_body)
        self.assertIn('env_weather_ss().ensure_grid(map.ocean_surface_z(), csize = weather_air.cell)', step_body, "weather_air_step() must ensure a core grid with the air grid's cells")

        for rel in (
            'code/modules/1713/weather_air.dm',
            'code/modules/1713/weather_wind.dm',
            'code/modules/1713/weather_precip.dm',
            'code/modules/1713/weather_fog.dm',
        ):
            clean = strip_comments_and_strings(read_text(rel))
            self.assertRegex(
                clean,
                r'\b(env_weather_grid_for|SSenv_weather|env_weather_)\b',
                f'{rel} must back readers onto SSenv_weather when active',
            )
            self.assertIn('survey_done', clean, f'{rel} must guard SSenv_weather reads on survey_done')

    def test_durable_world_snapshots_and_restores_weather_state(self):
        dworld = read_text('code/modules/persistence/durable_world.dm')
        self.assertIn('#ifdef CORE_HAS_ENV_WEATHER', dworld)
        self.assertIn('SSenv_weather', dworld)
        self.assertIn('weather_state', dworld)
        self.assertIn('to_list()', dworld)
        self.assertIn('from_list(', dworld)

    def test_mob_movement_mud_and_gale_hooks_clear_of_canpass(self):
        raw = read_text('code/game/mob/mob_movement.dm')
        clean = strip_comments_and_strings(raw)
        move_body = extract_proc_body(clean, r'^/client/Move\s*\(')
        self.assertIsNotNone(move_body, 'Missing /client/Move() in mob_movement.dm')
        self.assertIn('weather_soil_moisture_at(', move_body, '/client/Move() must check weather_soil_moisture_at() for persistent mud')
        self.assertIn('weather_wind_ms_at(', move_body, '/client/Move() must check weather_wind_ms_at() for gale delay')

        canpass_body = extract_proc_body(clean, r'^/mob/CanPass\s*\(')
        self.assertIsNotNone(canpass_body)
        self.assertNotIn('weather_soil_moisture_at', canpass_body)
        self.assertNotIn('weather_wind_ms_at', canpass_body)

    def test_crop_watering_preserves_pin_and_scales_by_soil_moisture(self):
        raw = read_text('code/modules/1713/crop_watering.dm')
        clean = strip_comments_and_strings(raw)
        drain_body = extract_proc_body(clean, r'^/obj/structure/farming/plant/proc/crop_water_drain\s*\(')
        self.assertIsNotNone(drain_body)
        self.assertIn(
            'max_water * crop_waterings_per_season(climate) / crop_season_minutes()',
            drain_body,
            'crop_water_drain() must preserve the pinned baseline formula substring',
        )
        self.assertIn('weather_soil_moisture_at(', drain_body, 'crop_water_drain() must scale by weather_soil_moisture_at()')

        defines = set(re.findall(r'(?m)^#define\s+(\w+)\b', clean))
        undefs = set(re.findall(r'(?m)^#undef\s+(\w+)\b', clean))
        self.assertEqual(defines - undefs, set(), f'crop_watering.dm left local macros defined: {defines - undefs}')

        farming = read_text('code/game/objects/farming.dm')
        self.assertNotIn('set_dead("dry")', farming)
        self.assertIn('water = max(0, water - crop_water_drain(A.climate))', farming)

    def test_soil_recovery_moist_boost(self):
        clean = strip_comments_and_strings(read_text('code/processes/soil_recovery.dm'))
        self.assertIn('weather_soil_moisture_at(', clean, 'soil_recovery.dm must boost moist soil recovery via weather_soil_moisture_at()')

    def test_wildfire_moisture_suppression_in_lightning_and_oil_fires(self):
        lightning_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_lightning.dm'))
        lfire_body = extract_proc_body(lightning_clean, r'^/proc/weather_lightning_fire\s*\(')
        self.assertIsNotNone(lfire_body)
        self.assertIn('weather_soil_moisture_at(', lfire_body, 'weather_lightning_fire() must suppress ignition by soil moisture')

        oil_clean = strip_comments_and_strings(read_text('code/modules/1713/oil_fires.dm'))
        burn_body = extract_proc_body(oil_clean, r'^/obj/effect/fire/proc/burningproc_work\s*\(')
        self.assertIsNotNone(burn_body)
        self.assertIn('weather_soil_moisture_at(', burn_body, 'oil_fires.dm burningproc_work() must modulate spread by soil moisture')

    def test_wildlife_storm_sheltering_and_migration(self):
        wild_clean = strip_comments_and_strings(read_text('code/modules/ecology/land_wildlife.dm'))
        kinds_body = extract_proc_body(wild_clean, r'^/datum/on_demand_population/land_wildlife/kinds_near\s*\(')
        self.assertIsNotNone(kinds_body)
        self.assertRegex(
            kinds_body,
            r'\b(env_weather_temp_c_at|weather_air_temp_at)\s*\(',
            'land_wildlife kinds_near() must weight seasonal/thermal migration using weather temperature',
        )
        site_body = extract_proc_body(wild_clean, r'^/datum/on_demand_population/land_wildlife/site_ok\s*\(')
        self.assertIsNotNone(site_body)
        self.assertIn('WEATHER_EXTREME', site_body, 'land_wildlife site_ok() must avoid open turfs during WEATHER_EXTREME')

        ai_clean = strip_comments_and_strings(read_text('code/game/mob/living/simple_animal/simple_ai.dm'))
        self.assertIn('WEATHER_EXTREME', ai_clean, 'simple_ai.dm must check WEATHER_EXTREME for storm sheltering')
        self.assertIn('weather_wind_at(', ai_clean, 'simple_ai.dm must check weather_wind_at() for gale sheltering')

    def test_probe_uses_probe_guard_and_ci_baseline_registered(self):
        probe_path = ROOT / 'tests/weather_phase_c/probe_weather_phase_c.dm'
        self.assertTrue(probe_path.is_file(), 'Missing tests/weather_phase_c/probe_weather_phase_c.dm')
        probe_text = probe_path.read_text(encoding='utf-8')
        self.assertIn('#include "../probe_support/probe_guard.dm"', probe_text)
        for symbol in ('probe_guard_check(', 'probe_guard_fail(', 'probe_guard_finish()', 'probe_guard_verdict('):
            self.assertIn(symbol, probe_text, f'probe_weather_phase_c.dm must use {symbol}')
        clean = strip_comments_and_strings(probe_text)
        self.assertNotRegex(clean, r'(?<![\w.])spawn\s*\(', 'probe_weather_phase_c.dm must not use spawn()')

        spec = importlib.util.spec_from_file_location('phase_c_ci_baseline', ROOT / 'scripts/ci_baseline.py')
        ci = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ci)
        self.assertIn('weather_phase_c', ci.SUITES)
        entry = ci.SUITES['weather_phase_c']
        self.assertIn('tests/weather_phase_c/test_weather_phase_c.py', entry['files'])
        self.assertIn('tests/weather_phase_c/', entry['paths'])
        for forbidden in ('code/modules/reagents/Chemistry-Holder.dm', 'code/game/objects/items/stacks/stack.dm'):
            self.assertNotIn(forbidden, entry['paths'])


if __name__ == '__main__':
    unittest.main()
