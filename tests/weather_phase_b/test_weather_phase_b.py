"""Offline source and contract checks for PR 3 (Civ13 Weather Phase B).

Stdlib-only; runs without BYOND and is registered as the 'weather_phase_b'
suite in scripts/ci_baseline.py.
"""
import importlib.util
import json
from pathlib import Path
import re
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]

PHASE_B_FILES = (
    'code/datums/core_hooks_civ13.dm',
    'code/modules/naval/sea_currents.dm',
    'code/modules/1713/flood_tides.dm',
    'code/modules/naval/hull_storm.dm',
    'code/modules/naval/hull_roll.dm',
    'code/modules/naval/sea_weather.dm',
    'code/modules/1713/fish_shoals.dm',
    'code/modules/naval/sea_surface_fx.dm',
    'code/processes/weather.dm',
    'code/game/objects/map_metadata/_map_metadata.dm',
    'code/modules/persistence/durable_contract.dm',
    'code/modules/persistence/durable_world.dm',
)

# Pre-existing eager global list counts on origin/master before Phase B.
PREEXISTING_EAGER_GLOBAL_CAPS = {
    'code/game/objects/map_metadata/_map_metadata.dm': 3,
}

REQUIRED_ENV_OCEAN_HOOKS = (
    'env_ocean_enabled',
    'env_ocean_wrap_x',
    'env_ocean_cell_water_frac',
    'env_ocean_base_current',
    'env_ocean_wind_at',
    'env_ocean_tide_stream_at',
)

VERIFIED_FX_DMIS = {
    'icons/turf/water_flow.dmi',
    'icons/effects/hull_awash.dmi',
    'icons/turf/beach.dmi',
}

EXPECTED_FLOW_STATES = {
    'flow_north', 'flow_northeast', 'flow_east', 'flow_southeast',
    'flow_south', 'flow_southwest', 'flow_west', 'flow_northwest',
    'flow_north2', 'flow_northeast2', 'flow_east2', 'flow_southeast2',
    'flow_south2', 'flow_southwest2', 'flow_west2', 'flow_northwest2',
}
EXPECTED_SURF_STATES = {'seashallow_over1', 'seashallow_over2', 'seashallow_over3'}
EXPECTED_WHITECAP_STATES = {'awash'}


def read_text(rel_path):
    return (ROOT / rel_path).read_text(encoding='utf-8', errors='replace')


def read_dmi_states(rel_path):
    """Parse icon_state names from a BYOND .dmi PNG zTXt Description chunk."""
    data = (ROOT / rel_path).read_bytes()
    if not data.startswith(b'\x89PNG\r\n\x1a\n'):
        raise ValueError(f'{rel_path} is not a PNG/DMI file')
    pos = 8
    while pos + 8 <= len(data):
        length, ctype = struct.unpack('>I4s', data[pos:pos + 8])
        chunk = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if ctype == b'zTXt':
            key, rest = chunk.split(b'\x00', 1)
            if key == b'Description':
                desc = zlib.decompress(rest[1:]).decode('latin1')
                return set(re.findall(r'state\s*=\s*"([^"]+)"', desc))
    return set()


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


class WeatherPhaseBOfflineTests(unittest.TestCase):
    def test_zero_new_spawn_or_in_world_in_phase_b_files(self):
        baseline_path = ROOT / 'tools/lint/forbidden_patterns_baseline.json'
        baseline = json.loads(baseline_path.read_text(encoding='utf-8'))['patterns']
        spawn_base = baseline.get('spawn', {})
        world_base = baseline.get('in_world', {})

        spawn_re = re.compile(r'(?<![\w.])spawn\s*\(')
        in_world_re = re.compile(r'\bin\s+world\b')
        violations = []
        for rel in PHASE_B_FILES:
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

    def test_zero_new_eager_globals_in_phase_b_files(self):
        eager_re = re.compile(
            r'^/?var/(?:global/)?(?:tmp/)?(?:list(?:/\w+)*\s*=\s*list\s*\(|global(?:/\w+)*\s*=\s*new\b)'
            r'|GLOBAL_LIST_(?:INIT|EMPTY)\s*\(',
            re.M,
        )
        violations = []
        for rel in PHASE_B_FILES:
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
        for rel in PHASE_B_FILES:
            for lineno, line in enumerate(read_text(rel).splitlines(), 1):
                stripped = line.lstrip()
                if not stripped.startswith('///'):
                    continue
                # Strip inline code spans (`...`) before checking for bare brackets.
                no_code = re.sub(r'`[^`]*`', '', stripped[3:])
                if bracket_re.search(no_code):
                    violations.append(f'{rel}:{lineno}: {stripped}')
        self.assertEqual(violations, [], 'Bare Markdown brackets in /// doc comments:\n' + '\n'.join(violations))

    def test_all_six_env_ocean_hooks_and_map_metadata_helpers(self):
        hooks_clean = strip_comments_and_strings(read_text('code/datums/core_hooks_civ13.dm'))
        missing = []
        for hook in REQUIRED_ENV_OCEAN_HOOKS:
            if not re.search(r'^/datum/core_hooks/civ13/' + re.escape(hook) + r'\s*\(', hooks_clean, re.M):
                missing.append(hook)
        self.assertEqual(missing, [], f'Missing /datum/core_hooks/civ13 ocean hooks: {missing}')

        enabled_body = extract_proc_body(hooks_clean, r'^/datum/core_hooks/civ13/env_ocean_enabled\s*\(')
        self.assertIsNotNone(enabled_body)
        self.assertIn('weather_air', enabled_body, 'env_ocean_enabled() must return FALSE when weather_air is null')

        wrap_body = extract_proc_body(hooks_clean, r'^/datum/core_hooks/civ13/env_ocean_wrap_x\s*\(')
        self.assertIsNotNone(wrap_body)
        self.assertIn('ocean_wraps_x(', wrap_body, 'env_ocean_wrap_x() must delegate to map.ocean_wraps_x()')

        base_raw = read_text('code/datums/core_hooks_civ13.dm')
        base_body = extract_proc_body(base_raw, r'^/datum/core_hooks/civ13/env_ocean_base_current\s*\(')
        self.assertIsNotNone(base_body)
        for basin in ('atlantic', 'pacific', 'indian', 'arctic', 'southern'):
            self.assertIn(f'"{basin}"', base_body, f'env_ocean_base_current() missing named basin "{basin}"')

        meta_raw = read_text('code/game/objects/map_metadata/_map_metadata.dm')
        meta_clean = strip_comments_and_strings(meta_raw)
        for field in ('ocean_state', 'weather_state'):
            self.assertRegex(
                meta_clean,
                r'(?m)^\s*var/list/' + re.escape(field) + r'\s*=\s*list\s*\(\s*\)',
                f'_map_metadata.dm must declare var/list/{field} = list() on /obj/map_metadata',
            )
        for helper in ('ocean_basin_id', 'ocean_wraps_x', 'ocean_hemisphere_sign', 'ocean_surface_z'):
            self.assertRegex(
                meta_clean,
                r'(?m)^/obj/map_metadata/proc/' + re.escape(helper) + r'\s*\(',
                f'_map_metadata.dm must define /obj/map_metadata/proc/{helper}()',
            )
        raw_season_eq = re.findall(r'\bseason\s*==\s*"[^"]+"', meta_raw)
        self.assertLessEqual(len(raw_season_eq), 4, f'Too many raw season == "..." literals: {raw_season_eq}')

    def test_sea_currents_reads_ssenv_ocean_and_exports_wave_procs(self):
        raw = read_text('code/modules/naval/sea_currents.dm')
        clean = strip_comments_and_strings(raw)
        self.assertRegex(
            clean,
            r'\b(SSenv_ocean|env_ocean_grid_for|env_ocean_current_at)\b',
            'sea_currents.dm must read SSenv_ocean when an ocean grid is active',
        )
        for proc_name in (
            'sea_motion_on',
            'sea_current_at',
            'sea_wave_height_at',
            'sea_wave_state_at',
            'sea_swell_from_dir_at',
            'sea_swell_at',
            'sea_yaw_rate',
            'sea_speed_factor',
        ):
            self.assertRegex(
                clean,
                r'(?m)^/proc/' + re.escape(proc_name) + r'\s*\(',
                f'sea_currents.dm must export /proc/{proc_name}()',
            )
        motion_body = extract_proc_body(clean, r'^/proc/sea_motion_on\s*\(')
        self.assertIsNotNone(motion_body)
        self.assertIn('weather_air', motion_body, 'sea_motion_on() must remain gated on weather_air')

        cur_body = extract_proc_body(clean, r'^/proc/sea_current_at\s*\(')
        self.assertIsNotNone(cur_body)
        self.assertIn('env_ocean_current_at(', cur_body, 'sea_current_at() must read env_ocean_current_at(T) when active')

        wave_body = extract_proc_body(clean, r'^/proc/sea_wave_state_at\s*\(')
        self.assertIsNotNone(wave_body)
        self.assertIn('env_ocean_wave_at(', wave_body, 'sea_wave_state_at() must read env_ocean_wave_at(T)')

        swell_dir_body = extract_proc_body(clean, r'^/proc/sea_swell_from_dir_at\s*\(')
        self.assertIsNotNone(swell_dir_body)
        self.assertIn('weather_wind_dir_from_vector(', swell_dir_body)
        self.assertIn('weather_wind_dir_at(', swell_dir_body)

    def test_flood_tides_exports_sea_storm_surge_at(self):
        clean = strip_comments_and_strings(read_text('code/modules/1713/flood_tides.dm'))
        surge_body = extract_proc_body(clean, r'^/proc/sea_storm_surge_at\s*\(')
        self.assertIsNotNone(surge_body, 'flood_tides.dm must export /proc/sea_storm_surge_at()')
        self.assertIn('env_ocean_surge_at(', surge_body, 'sea_storm_surge_at() must read env_ocean_surge_at(T)')
        self.assertIn('sea_storm_surge_now(', surge_body, 'sea_storm_surge_at() must fall back to sea_storm_surge_now()')
        self.assertIn('SEA_SURGE_CAP', surge_body, 'sea_storm_surge_at() must cap surge by SEA_SURGE_CAP')

        tide_body = extract_proc_body(clean, r'^/proc/sea_tide_level_now\s*\(')
        self.assertIsNotNone(tide_body)
        self.assertIn('sea_tide_amplitude(', tide_body)
        self.assertIn('sea_tide_spring_factor(', tide_body)

    def test_sea_surface_fx_verified_dmi_states_lazy_pool_and_dme_order(self):
        fx_path = ROOT / 'code/modules/naval/sea_surface_fx.dm'
        self.assertTrue(fx_path.is_file(), 'Missing code/modules/naval/sea_surface_fx.dm')
        fx_raw = fx_path.read_text(encoding='utf-8', errors='replace')
        fx_clean = strip_comments_and_strings(fx_raw)

        # Must export sea_surface_fx_step() and pure helper sea_surface_fx_state_for_turf().
        self.assertRegex(fx_clean, r'(?m)^/proc/sea_surface_fx_step\s*\(')
        self.assertRegex(fx_clean, r'(?m)^/proc/sea_surface_fx_state_for_turf\s*\(')

        # Verify ONLY verified .dmi files are referenced and all required states exist on disk.
        dmi_refs = set(re.findall(r"'([^']+\.dmi)'", fx_raw))
        self.assertEqual(
            dmi_refs,
            VERIFIED_FX_DMIS,
            f'sea_surface_fx.dm must use ONLY verified DMIs {sorted(VERIFIED_FX_DMIS)}, found {sorted(dmi_refs)}',
        )
        flow_states = read_dmi_states('icons/turf/water_flow.dmi')
        awash_states = read_dmi_states('icons/effects/hull_awash.dmi')
        beach_states = read_dmi_states('icons/turf/beach.dmi')
        self.assertTrue(EXPECTED_FLOW_STATES <= flow_states, 'Missing expected flow_* states in water_flow.dmi')
        self.assertTrue(EXPECTED_WHITECAP_STATES <= awash_states, 'Missing awash state in hull_awash.dmi')
        self.assertTrue(EXPECTED_SURF_STATES <= beach_states, 'Missing seashallow_over1..3 states in beach.dmi')

        # Verify every literal state string in sea_surface_fx.dm for these DMIs is valid.
        self.assertIn('"awash"', fx_raw)
        self.assertIn('seashallow_over', fx_raw)
        self.assertIn('flow_', fx_raw)
        for lit in re.findall(r'"(flow_[a-z0-9_]+|seashallow_[a-z0-9_]+|awash)"', fx_raw):
            valid = flow_states | awash_states | beach_states
            self.assertIn(lit, valid, f'Unverified icon_state literal {lit!r} in sea_surface_fx.dm')

        # Lazy pool, I.loc = null cleanup, client-only C.images, FLOOR_PLANE, CHECK_TICK, no /obj/ or overlays.
        self.assertIn('FLOOR_PLANE', fx_clean)
        self.assertIn('CHECK_TICK', fx_clean)
        self.assertRegex(fx_clean, r'\b\w+\.loc\s*=\s*null\b', 'sea_surface_fx.dm must clear I.loc = null on recycle')
        self.assertRegex(fx_clean, r'\bC\.images\s*[+-]=', 'sea_surface_fx.dm must manage client-only C.images')
        self.assertNotRegex(fx_clean, r'\boverlays\s*[+-]=', 'sea_surface_fx.dm must not mutate turf/atom overlays')
        self.assertNotIn('/obj/', fx_clean, 'sea_surface_fx.dm must not create or reference /obj/ atoms')
        self.assertRegex(fx_clean, r'(?i)\w*pool\w*', 'sea_surface_fx.dm must use a lazy bounded image pool')

        # Wired in /process/weather_chunks/fire().
        proc_clean = strip_comments_and_strings(read_text('code/processes/weather.dm'))
        fire_body = extract_proc_body(proc_clean, r'^/process/weather_chunks/fire\s*\(')
        self.assertIsNotNone(fire_body, 'Missing /process/weather_chunks/fire() in code/processes/weather.dm')
        self.assertIn('sea_surface_fx_step(', fire_body, 'weather_chunks/fire() must invoke sea_surface_fx_step()')

        # Included in civ13.dme once in strict alphabetical order right before sea_surface_life.dm.
        dme = read_text('civ13.dme')
        inc_fx = '#include "code\\modules\\naval\\sea_surface_fx.dm"'
        inc_life = '#include "code\\modules\\naval\\sea_surface_life.dm"'
        self.assertEqual(dme.count(inc_fx), 1, 'civ13.dme must include sea_surface_fx.dm exactly once')
        lines = [line.strip() for line in dme.splitlines() if line.strip().startswith('#include "code\\modules\\naval\\')]
        idx_fx = lines.index(inc_fx)
        idx_life = lines.index(inc_life)
        self.assertEqual(idx_fx + 1, idx_life, 'sea_surface_fx.dm must sit immediately before sea_surface_life.dm in civ13.dme')
        self.assertLess(inc_fx.lower(), inc_life.lower())

    def test_hull_storm_hull_roll_sea_weather_and_fish_shoals_pins(self):
        # hull_storm.dm pins + additive heavy-swell admission.
        storm_raw = read_text('code/modules/naval/hull_storm.dm')
        storm_clean = strip_comments_and_strings(storm_raw)
        beam_body = extract_proc_body(storm_raw, r'^/datum/hull_ledger/proc/storm_beam\s*\(')
        self.assertIsNotNone(beam_body)
        for pin in (
            'is_open_sea(at)',
            'weather_storm_strength(at.x, at.y) < WEATHER_BAND_HEAVY',
            'hull_storm_beam(B.heading(), weather_wind_dir_at(at))',
            'T.voyage || T.crossing_hold',
        ):
            self.assertIn(pin, beam_body, f'hull_storm.dm storm_beam() missing required pin {pin!r}')
        self.assertIn('sea_wave_height_at(', beam_body, 'hull_storm.dm storm_beam() must admit heavy swell waves')
        self.assertIn('sea_swell_from_dir_at(', beam_body, 'hull_storm.dm storm_beam() must use sea_swell_from_dir_at()')

        capsize_body = extract_proc_body(storm_raw, r'^/proc/any_crew_at_capsize_risk\s*\(')
        self.assertIsNotNone(capsize_body)
        for banned in ('storm_beam_seconds', 'hull_ledgers', 'add_water', 'crew_message'):
            self.assertNotIn(banned, capsize_body)
        # All local #defines in hull_storm.dm must be #undef'd.
        defines = set(re.findall(r'(?m)^#define\s+(\w+)\b', storm_clean))
        undefs = set(re.findall(r'(?m)^#undef\s+(\w+)\b', storm_clean))
        self.assertEqual(defines - undefs, set(), f'hull_storm.dm left local macros defined: {defines - undefs}')

        # hull_roll.dm pins + wave-height wash scaling.
        roll_raw = read_text('code/modules/naval/hull_roll.dm')
        self.assertRegex(roll_raw, r'(?m)^#define HULL_ROLL_SLIDE_TILES 4$')
        for guard in (
            'contains(T) && is_open_sea(T) && hull_floor_in(T)',
            'locate(/obj/roof) in T',
            'hull_floor_in(T) || craft_at(T)',
            'hull_gun_port(R)',
            'HULL_ROLL_SLIDE_TILES',
            'L.loc == T && !storey_of_own(L) && !QDELETED(L) && L.stat != DEAD && !L.buckled && !L.travel_held()',
            'L.forceMove(destination)',
            'L.Weaken(3)',
            'C.overlays -= wash',
        ):
            self.assertIn(guard, roll_raw, f'hull_roll.dm missing pinned guard {guard!r}')
        for forbidden in ('B.z =', 'B.dir =', 'L.transform =', 'C.transform ='):
            self.assertNotIn(forbidden, roll_raw, f'hull_roll.dm must not contain {forbidden!r}')
        heel_body = extract_proc_body(roll_raw, r'^/datum/craft_body/built/proc/show_storm_heel\s*\(')
        self.assertIsNotNone(heel_body)
        self.assertIn('sea_wave_height_at(', heel_body, 'hull_roll.dm show_storm_heel() must scale with sea_wave_height_at()')

        # sea_weather.dm sea-spray murk + sea_state_name().
        sw_raw = read_text('code/modules/naval/sea_weather.dm')
        sw_clean = strip_comments_and_strings(sw_raw)
        self.assertIn('sea_wave_height_at(', sw_clean)
        self.assertIn('"heavy sea spray"', sw_raw)
        self.assertRegex(sw_clean, r'(?m)^/proc/sea_state_name\s*\(')

        # fish_shoals.dm remains strictly stateless (no /obj/, /datum/, spawn, addtimer, in world).
        shoals_raw = read_text('code/modules/1713/fish_shoals.dm')
        for banned in ('spawn(', 'addtimer', 'in world', '/obj/', '/datum/'):
            self.assertNotIn(banned, shoals_raw, f'fish_shoals.dm must remain strictly stateless (no {banned!r})')
        self.assertRegex(
            shoals_raw,
            r'env_ocean_current_at\(|env_ocean_grid_for\(',
            'fish_shoals.dm must bias shoals/upwelling from active SSenv_ocean currents',
        )

    def test_durable_schema_v10_has_141_fields_including_ocean_and_weather_state(self):
        contract = read_text('code/modules/persistence/durable_contract.dm')
        body = contract.split('/proc/durable_metadata_map_schema()', 1)[1].split('/proc/durable_metadata_area_schema()', 1)[0]
        actual = {
            key: kind
            for kind, keys in re.findall(r'"([a-z_]+)" = list\(([^\n]+)\)', body)
            for key in re.findall(r'"([a-zA-Z0-9_]+)"', keys)
        }
        self.assertEqual(len(actual), 141, f'Expected 141 durable map schema v10 fields, got {len(actual)}')
        self.assertEqual(actual.get('ocean_state'), 'list')
        self.assertEqual(actual.get('weather_state'), 'list')

        read_schema = extract_proc_body(contract, r'^/proc/durable_metadata_map_read_schema\s*\(')
        self.assertIsNotNone(read_schema)
        self.assertIn('schema.len != 141', read_schema)
        self.assertIn('9', read_schema)
        self.assertIn('schema -= "ocean_state"', read_schema)
        self.assertIn('schema -= "weather_state"', read_schema)

        defaults_body = extract_proc_body(contract, r'^/proc/durable_metadata_default_map_fields\s*\(')
        self.assertIsNotNone(defaults_body)
        self.assertIn('result["ocean_state"] = list()', defaults_body)
        self.assertIn('result["weather_state"] = list()', defaults_body)

        dworld = read_text('code/modules/persistence/durable_world.dm')
        self.assertIn('"schema" = 2, "map_fields_version" = 10', dworld)
        self.assertIn('#ifdef CORE_HAS_ENV_OCEAN', dworld)
        self.assertIn('ocean_state', dworld)

        v10_path = ROOT / 'tests/durable_map_migration/map-schema-v10.json'
        self.assertTrue(v10_path.is_file(), 'Missing tests/durable_map_migration/map-schema-v10.json')
        v10 = json.loads(v10_path.read_text(encoding='utf-8'))
        self.assertEqual(len(v10), 141)
        self.assertEqual(v10, actual)

    def test_probe_uses_probe_guard_and_ci_baseline_registered(self):
        probe_path = ROOT / 'tests/weather_phase_b/probe_weather_phase_b.dm'
        self.assertTrue(probe_path.is_file(), 'Missing tests/weather_phase_b/probe_weather_phase_b.dm')
        probe_text = probe_path.read_text(encoding='utf-8')
        self.assertIn('#include "../probe_support/probe_guard.dm"', probe_text)
        for symbol in ('probe_guard_check(', 'probe_guard_fail(', 'probe_guard_finish()', 'probe_guard_verdict('):
            self.assertIn(symbol, probe_text, f'probe_weather_phase_b.dm must use {symbol}')
        clean = strip_comments_and_strings(probe_text)
        self.assertNotRegex(clean, r'(?<![\w.])spawn\s*\(', 'probe_weather_phase_b.dm must not use spawn()')

        spec = importlib.util.spec_from_file_location('phase_b_ci_baseline', ROOT / 'scripts/ci_baseline.py')
        ci = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ci)
        self.assertIn('weather_phase_b', ci.SUITES)
        entry = ci.SUITES['weather_phase_b']
        self.assertIn('tests/weather_phase_b/test_weather_phase_b.py', entry['files'])
        self.assertIn('tests/weather_phase_b/', entry['paths'])
        for forbidden in ('code/modules/reagents/Chemistry-Holder.dm', 'code/game/objects/items/stacks/stack.dm'):
            self.assertNotIn(forbidden, entry['paths'])


if __name__ == '__main__':
    unittest.main()
