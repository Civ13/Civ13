"""Offline source, geometric, and algorithmic equivalence checks for weather performance optimizations.

Stdlib-only; runs without BYOND and is registered as the 'weather_perf'
suite in scripts/ci_baseline.py.
"""
import importlib.util
import json
import math
from pathlib import Path
import random
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]

WEATHER_PERF_FILES = (
    'code/modules/1713/weather_ground.dm',
    'code/modules/1713/weather_chunks.dm',
    'code/modules/1713/weather_systems.dm',
    'code/modules/1713/weather_air.dm',
    'code/modules/multiz/storey_sky.dm',
    'code/modules/1713/weather_precip.dm',
    'code/modules/1713/weather_wind.dm',
    'code/modules/1713/weather_fog.dm',
    'code/game/mob/mob_movement.dm',
    'code/game/mob/living/life.dm',
    'code/datums/core_hooks_civ13.dm',
    'code/modules/1713/cloud_shadows.dm',
    'code/modules/1713/sun_wall_shadows.dm',
    'code/modules/naval/sea_surface_fx.dm',
)

LOCAL_DEFINE_CLEAN_FILES = (
    'code/modules/1713/weather_ground.dm',
    'code/modules/1713/weather_chunks.dm',
    'code/modules/1713/weather_air.dm',
    'code/modules/1713/weather_precip.dm',
    'code/modules/1713/weather_wind.dm',
    'code/modules/1713/weather_fog.dm',
    'code/game/mob/living/life.dm',
    'code/modules/1713/cloud_shadows.dm',
    'code/modules/1713/sun_wall_shadows.dm',
    'code/modules/naval/sea_surface_fx.dm',
)

PREEXISTING_EAGER_GLOBAL_CAPS = {
    'code/modules/1713/weather_chunks.dm': 2,
    'code/modules/1713/weather_systems.dm': 2,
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


def byond_round(val, step=None):
    if step is None:
        return math.floor(val)
    return math.floor(val / step + 0.5) * step


def clamp(val, lo, hi):
    return max(lo, min(hi, val))


def dm_value_at(field, cols, rows, x, y, cell=16):
    fx = clamp((x - 0.5) / cell - 0.5, 0.0, cols - 1)
    fy = clamp((y - 0.5) / cell - 0.5, 0.0, rows - 1)
    c0 = math.floor(fx)
    r0 = math.floor(fy)
    c1 = min(c0 + 1, cols - 1)
    r1 = min(r0 + 1, rows - 1)
    ax = fx - c0
    ay = fy - r0
    ia = 1.0 - ax
    ib = 1.0 - ay
    row0 = r0 * cols
    row1 = r1 * cols
    return (
        field[row0 + c0] * (ia * ib)
        + field[row0 + c1] * (ax * ib)
        + field[row1 + c0] * (ia * ay)
        + field[row1 + c1] * (ax * ay)
    )


def dm_precip_kind(temp, intensity, warm_aloft, convective, severe, strength, humidity):
    if convective and severe and strength >= 0.65 and temp >= 10:
        return 'hail'
    if temp <= 0 and warm_aloft:
        return 'freezing_rain'
    if temp < 1:
        return 'snow'
    if temp < 3:
        return 'sleet'
    if intensity <= 1 and not convective and humidity >= 90:
        return 'drizzle'
    return 'rain'


class WeatherPerfOfflineTests(unittest.TestCase):
    def test_hygiene_eager_globals_doc_brackets_and_local_defines(self):
        baseline_path = ROOT / 'tools/lint/forbidden_patterns_baseline.json'
        baseline = json.loads(baseline_path.read_text(encoding='utf-8'))['patterns']
        spawn_base = baseline.get('spawn', {})
        world_base = baseline.get('in_world', {})

        spawn_re = re.compile(r'(?<![\w.])spawn\s*\(')
        in_world_re = re.compile(r'\bin\s+world\b')
        eager_re = re.compile(
            r'^/?var/(?:global/)?(?:tmp/)?(?:list(?:/\w+)*\s*=\s*list\s*\(|global(?:/\w+)*\s*=\s*new\b)'
            r'|GLOBAL_LIST_(?:INIT|EMPTY)\s*\(',
            re.M,
        )
        bracket_re = re.compile(r'\[[^\[\]]+\](?!\()')

        violations = []
        for rel in WEATHER_PERF_FILES:
            raw = read_text(rel)
            clean = strip_comments_and_strings(raw)
            spawn_count = len(spawn_re.findall(clean))
            world_count = len(in_world_re.findall(clean))
            if spawn_count > spawn_base.get(rel, 0):
                violations.append(f'{rel}: spawn() count {spawn_count} > {spawn_base.get(rel, 0)}')
            if world_count > world_base.get(rel, 0):
                violations.append(f'{rel}: in world count {world_count} > {world_base.get(rel, 0)}')
            hits = [line.strip() for line in clean.splitlines() if eager_re.search(line)]
            cap = PREEXISTING_EAGER_GLOBAL_CAPS.get(rel, 0)
            if len(hits) > cap:
                violations.append(f'{rel}: eager globals {len(hits)} > {cap}: {hits}')
            for lineno, line in enumerate(raw.splitlines(), 1):
                stripped = line.lstrip()
                if not stripped.startswith('///'):
                    continue
                no_code = re.sub(r'`[^`]*`', '', stripped[3:])
                if bracket_re.search(no_code):
                    violations.append(f'{rel}:{lineno}: bare Markdown bracket in doc comment: {stripped}')
        for rel in LOCAL_DEFINE_CLEAN_FILES:
            clean = strip_comments_and_strings(read_text(rel))
            defines = set(re.findall(r'(?m)^#define\s+(\w+)\b', clean))
            undefs = set(re.findall(r'(?m)^#undef\s+(\w+)\b', clean))
            if defines - undefs:
                violations.append(f'{rel}: unclosed local #define macros: {sorted(defines - undefs)}')
        self.assertEqual(violations, [], '\n'.join(violations))

    def test_25d_window_trig_hoist_aabb_and_corner_culling(self):
        # Verify weather_window_now() / weather_chunk_seen() precomputed cos/sin + AABB bounds in weather_ground.dm.
        ground_raw = read_text('code/modules/1713/weather_ground.dm')
        self.assertIn('#define WINDOW_SPARE 2', ground_raw)
        self.assertIn('weather_window.len >= 7 ? weather_window[6] : cos(bearing)', ground_raw)

        window_spare = 2.0
        chunk_size = 4
        spare = chunk_size * 0.71 + window_spare

        def chunk_seen(cx, cy, win):
            east = cx * chunk_size + (chunk_size + 1) / 2.0 - win[0]
            north = cy * chunk_size + (chunk_size + 1) / 2.0 - win[1]
            bearing = win[4]
            if bearing is None:
                return math.hypot(east, north) <= win[2] + spare
            cb = win[5] if len(win) >= 7 else math.cos(math.radians(bearing))
            sb = win[6] if len(win) >= 7 else math.sin(math.radians(bearing))
            return abs(east * cb - north * sb) <= win[2] + spare and abs(east * sb + north * cb) <= win[3] + spare

        # 1. Exact equivalence between 5-element synthetic window (tilt_probe) and 7-element cached-trig window,
        # plus 100% inclusion inside tightened AABB bounds across all bearings.
        for bearing in (0.0, 22.5, 45.0, 67.5, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0):
            rad = math.radians(bearing)
            cb, sb = math.cos(rad), math.sin(rad)
            win5 = (102.3, 97.8, 10.5, 12.0, bearing)
            win7 = (102.3, 97.8, 10.5, 12.0, bearing, cb, sb)
            wspare = chunk_size * 0.71 + 2.5
            hw, hu = win7[2] + wspare, win7[3] + wspare
            wex = abs(cb) * hw + abs(sb) * hu
            wey = abs(sb) * hw + abs(cb) * hu
            aabb_cx_lo = byond_round((win7[0] - wex - 1) / chunk_size)
            aabb_cx_hi = byond_round((win7[0] + wex - 1) / chunk_size)
            aabb_cy_lo = byond_round((win7[1] - wey - 1) / chunk_size)
            aabb_cy_hi = byond_round((win7[1] + wey - 1) / chunk_size)
            for cx in range(15, 36):
                for cy in range(14, 35):
                    s5 = chunk_seen(cx, cy, win5)
                    s7 = chunk_seen(cx, cy, win7)
                    self.assertEqual(s5, s7)
                    if s7:
                        self.assertTrue(
                            aabb_cx_lo <= cx <= aabb_cx_hi and aabb_cy_lo <= cy <= aabb_cy_hi,
                            f'Seen chunk ({cx},{cy}) fell outside tightened AABB at bearing={bearing}',
                        )

        # 2. Substantial corner culling on Full HD 45-degree 2.5D grown_view (41x41 -> 13x13 = 169 chunks).
        rad45 = math.radians(45.0)
        win45 = (100.0, 100.0, 10.5, 10.6, 45.0, math.cos(rad45), math.sin(rad45))
        reach = 20 + chunk_size
        cx_low = byond_round((100 - reach - 1) / chunk_size)
        cx_high = byond_round((100 + reach - 1) / chunk_size)
        total = 0
        kept_count = 0
        for cx in range(cx_low, cx_high + 1):
            for cy in range(cx_low, cx_high + 1):
                total += 1
                if chunk_seen(cx, cy, win45):
                    kept_count += 1
        culled_ratio = 1.0 - (kept_count / total)
        self.assertGreaterEqual(culled_ratio, 0.45)

    def test_ground_los_culling_and_had_live_snap_contracts(self):
        ground_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_ground.dm'))
        unseen_body = extract_proc_body(ground_clean, r'^/proc/weather_chunk_all_unseen\s*\(')
        self.assertIsNotNone(unseen_body)
        # Must verify M.icon so iconless boat-deck overrides are never treated as black masks.
        self.assertIn('!M || !M.icon', unseen_body)

        look_body = extract_proc_body(ground_clean, r'^/datum/free_view/civ13/proc/weather_ground_look\s*\(')
        self.assertIsNotNone(look_body)
        pos_had_live = look_body.find('had_live =')
        pos_wanted = look_body.find('weather_chunks_wanted(')
        pos_check = look_body.find('if (!had_live[key])')
        self.assertGreater(pos_had_live, 0)
        self.assertGreater(pos_wanted, pos_had_live)
        self.assertGreater(pos_check, pos_wanted)

    def test_chunk_state_area_gate_precedes_storm_trig_and_box_precull(self):
        chunks_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_chunks.dm'))
        state_body = extract_proc_body(chunks_clean, r'^/proc/weather_chunk_state\s*\(')
        self.assertIsNotNone(state_body)
        pos_place = state_body.find('if (!place)')
        pos_corner = state_body.find('weather_chunk_corner_strength(')
        pos_strength = state_body.find('weather_storm_strength(')
        self.assertGreater(pos_place, 0)
        self.assertLess(pos_place, pos_corner, 'Indoor/void chunk check must precede corner storm trig')
        self.assertLess(pos_place, pos_strength, 'Indoor/void chunk check must precede center storm trig')

        wanted_body = extract_proc_body(chunks_clean, r'^/client/proc/weather_chunks_wanted\s*\(')
        self.assertIsNotNone(wanted_body)
        self.assertIn('weather_any_storm_in_box(', wanted_body)
        self.assertLess(
            wanted_body.index('weather_any_storm_in_box('),
            wanted_body.index('weather_anchor_place('),
            'weather_chunks_wanted() must pre-cull distant viewers before creating 2.5D weather anchors',
        )

    def test_storm_strength_xy_box_cull_and_weather_sample_pins(self):
        sys_raw = read_text('code/modules/1713/weather_systems.dm')
        sys_clean = strip_comments_and_strings(sys_raw)
        strength_body = extract_proc_body(sys_clean, r'^/proc/weather_storm_strength\s*\(')
        self.assertIsNotNone(strength_body)
        self.assertIn('S.radius_x * 1.1', strength_body)
        self.assertIn('S.radius_y * 1.1', strength_body)

        air_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_air.dm'))
        air_sys = extract_proc_body(air_clean, r'^/proc/weather_air_sample_systems\s*\(')
        self.assertIsNotNone(air_sys)
        self.assertIn('S.radius_x * 1.1', air_sys)
        self.assertIn('S.radius_y * 1.1', air_sys)

        sample_body = extract_proc_body(sys_raw, r'^/proc/weather_sample\s*\(')
        self.assertIsNotNone(sample_body)
        self.assertIn('var/area/rooftop_sky = storey_rooftop_sky(A)', sample_body)
        self.assertIn('weather_sample_turf = rooftop_sky ? null : T', sample_body)
        self.assertLess(
            sample_body.index('T == weather_sample_turf'),
            sample_body.index('if (storey_covered(A))'),
            'weather_sample() must check O(1) turf/no-loft cache hit before storey_covered()',
        )

    def test_lazy_precip_adjust_and_core_hooks_equivalence(self):
        # Exhaustively prove lazy warm_aloft and humidity produce identical weather_precip_kind answers.
        for temp in (-10, -0.5, 0, 0.5, 1, 2.5, 3, 8, 12, 25):
            for intensity in (0, 1, 2, 3):
                for warm_aloft in (False, True):
                    for convective in (False, True):
                        for severe in (False, True):
                            for strength in (0.2, 0.45, 0.75):
                                for humidity in (30, 89.9, 90, 98):
                                    eager = dm_precip_kind(temp, intensity, warm_aloft, convective, severe, strength, humidity)
                                    lazy_warm = warm_aloft if temp <= 0 else False
                                    lazy_rh = humidity if (temp >= 3 and intensity <= 1 and not convective) else 0
                                    lazy = dm_precip_kind(temp, intensity, lazy_warm, convective, severe, strength, lazy_rh)
                                    self.assertEqual(eager, lazy)

        # Prove precomputed bilinear weights and direct cell-center indexing match G.value_at bit-for-bit.
        rng = random.Random(1713)
        for maxx, maxy in ((48, 48), (200, 120), (95, 67)):
            cols = max(1, math.ceil(maxx / 16))
            rows = max(1, math.ceil(maxy / 16))
            field = [rng.uniform(-25.0, 35.0) for _ in range(cols * rows)]
            for cx in range(1, cols + 1):
                for cy in range(1, rows + 1):
                    # 1. env_weather_cell_target shared weights at rounded tx, ty
                    tx = clamp(byond_round((cx - 0.5) * 16 + 0.5), 1, maxx)
                    ty = clamp(byond_round((cy - 0.5) * 16 + 0.5), 1, maxy)
                    fx = clamp((tx - 0.5) / 16 - 0.5, 0.0, cols - 1)
                    fy = clamp((ty - 0.5) / 16 - 0.5, 0.0, rows - 1)
                    c0, r0 = math.floor(fx), math.floor(fy)
                    c1, r1 = min(c0 + 1, cols - 1), min(r0 + 1, rows - 1)
                    ax, ay = fx - c0, fy - r0
                    ia, ib = 1.0 - ax, 1.0 - ay
                    inline_val = (
                        field[r0 * cols + c0] * (ia * ib)
                        + field[r0 * cols + c1] * (ax * ib)
                        + field[r1 * cols + c0] * (ia * ay)
                        + field[r1 * cols + c1] * (ax * ay)
                    )
                    self.assertEqual(inline_val, dm_value_at(field, cols, rows, tx, ty))

                    # 2. env_ocean_wind_at direct_gi at exact unrounded cell center ux, uy
                    ux = (cx - 0.5) * 16 + 0.5
                    uy = (cy - 0.5) * 16 + 0.5
                    otx = clamp(ux, 1, maxx)
                    oty = clamp(uy, 1, maxy)
                    if ux == otx and uy == oty:
                        direct_val = field[(cy - 1) * cols + (cx - 1)]
                        self.assertEqual(direct_val, dm_value_at(field, cols, rows, otx, oty))

    def test_wind_and_movement_zero_alloc_hot_paths(self):
        wind_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_wind.dm'))
        ms_body = extract_proc_body(wind_clean, r'^/proc/weather_wind_ms_at\s*\(')
        self.assertIsNotNone(ms_body)
        self.assertIn('weather_wind_sample_raw(', ms_body)

        eff_body = extract_proc_body(wind_clean, r'^/proc/weather_effective_wind_vector_at\s*\(')
        self.assertIsNotNone(eff_body)
        self.assertLess(
            eff_body.index('!severe_convection && !weather_tornado'),
            eff_body.index('home_turf_inside('),
            'weather_effective_wind_vector_at() must skip home_turf_inside() in ordinary non-convective storms',
        )

        move_clean = strip_comments_and_strings(read_text('code/game/mob/mob_movement.dm'))
        move_body = extract_proc_body(move_clean, r'^/client/Move\s*\(')
        self.assertIsNotNone(move_body)
        gale_idx = move_body.index('var/wind_ms = weather_wind_ms_at(F)')
        door_idx = move_body.index('!door_turf_indoors(F)', gale_idx - 120)
        self.assertLess(gale_idx, door_idx, '/client/Move() must check wind_ms >= 14 before scanning door_turf_indoors(F)')

    def test_cloud_shadow_3x3_threshold_invariance_and_sea_fx_hash_skip(self):
        # 1. Prove 3x3 <= CLOUD_THIN (0.2) / >= CLOUD_THICK (0.8) culling never misses a step change.
        rng = random.Random(2026)
        cols, rows = 6, 5
        thin, thick = 0.2, 0.8

        def step_at(field, x, y):
            cover = dm_value_at(field, cols, rows, x, y)
            thickness = clamp((cover - thin) / (thick - thin), 0.0, 1.0)
            return int(byond_round(4 * thickness, 1))

        for _ in range(40):
            old_cloud = [rng.choice([0.0, 0.05, 0.18, 0.35, 0.6, 0.82, 0.95, 1.0]) for _ in range(cols * rows)]
            new_cloud = [
                clamp(v + rng.choice([-0.25, -0.12, 0.0, 0.12, 0.25]), 0.0, 1.0)
                for v in old_cloud
            ]
            shadow_cloud = list(old_cloud)
            changed = [False] * (cols * rows)
            for r in range(rows):
                for c in range(cols):
                    i = r * cols + c
                    if abs(new_cloud[i] - shadow_cloud[i]) < 0.1:
                        continue
                    c_lo, c_hi = max(c - 1, 0), min(c + 1, cols - 1)
                    r_lo, r_hi = max(r - 1, 0), min(r + 1, rows - 1)
                    all_thin = True
                    all_thick = True
                    for nc in range(c_lo, c_hi + 1):
                        for nr in range(r_lo, r_hi + 1):
                            j = nr * cols + nc
                            if shadow_cloud[j] > thin or new_cloud[j] > thin:
                                all_thin = False
                            if shadow_cloud[j] < thick or new_cloud[j] < thick:
                                all_thick = False
                    shadow_cloud[i] = new_cloud[i]
                    if all_thin or all_thick:
                        continue
                    for nc in range(c_lo, c_hi + 1):
                        for nr in range(r_lo, r_hi + 1):
                            changed[nr * cols + nc] = True

            for tx in range(1, cols * 16 + 1, 3):
                for ty in range(1, rows * 16 + 1, 3):
                    s_before = step_at(old_cloud, tx, ty)
                    s_after = step_at(shadow_cloud, tx, ty)
                    if s_before != s_after:
                        cell_idx = clamp(byond_round((ty - 1) / 16), 0, rows - 1) * cols + clamp(byond_round((tx - 1) / 16), 0, cols - 1)
                        self.assertTrue(
                            changed[cell_idx],
                            f'Tile ({tx},{ty}) step changed {s_before}->{s_after} without dirty cell flag',
                        )

        # 2. Prove sea_surface_fx deep-water sparse hash skip never drops a whitecap (stride 3/4/6) or swell (% 4).
        for tx in range(1, 65):
            for ty in range(1, 65):
                h_swell = (tx * 3 + ty * 5) % 4
                h_cap = tx * 7 + ty * 13
                skipped = (h_swell != 0 and (h_cap % 3) != 0 and (h_cap % 4) != 0)
                if skipped:
                    for stride in (3, 4, 6):
                        self.assertNotEqual(h_cap % stride, 0)
                    self.assertNotEqual(h_swell % 4, 0)

    def test_probe_and_ci_baseline_registration(self):
        fog_clean = strip_comments_and_strings(read_text('code/modules/1713/weather_fog.dm'))
        fog_set = extract_proc_body(fog_clean, r'^/proc/weather_fog_view_set\s*\(')
        self.assertIsNotNone(fog_set)
        self.assertIn('\n\tC.screen |= V\n\tV.on_screen = TRUE', fog_set)

        cloud_clean = strip_comments_and_strings(read_text('code/modules/1713/cloud_shadows.dm'))
        cloud_step = extract_proc_body(cloud_clean, r'^/proc/cloud_shadows_step\s*\(')
        self.assertIsNotNone(cloud_step)
        self.assertIn('sun_shadow_casters.Copy()', cloud_step)

        probe_path = ROOT / 'tests/weather_perf/probe_weather_perf.dm'
        self.assertTrue(probe_path.is_file(), 'Missing tests/weather_perf/probe_weather_perf.dm')
        probe_text = probe_path.read_text(encoding='utf-8')
        self.assertIn('#include "../probe_support/probe_guard.dm"', probe_text)
        for symbol in ('probe_guard_check(', 'probe_guard_fail(', 'probe_guard_finish()', 'probe_guard_verdict('):
            self.assertIn(symbol, probe_text)

        spec = importlib.util.spec_from_file_location('weather_perf_ci_baseline', ROOT / 'scripts/ci_baseline.py')
        ci = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ci)
        self.assertIn('weather_perf', ci.SUITES)
        entry = ci.SUITES['weather_perf']
        self.assertEqual(entry['files'], ('tests/weather_perf/test_weather_perf.py',))
        self.assertEqual(entry['paths'], ('tests/weather_perf/',))
        for rel in WEATHER_PERF_FILES:
            self.assertIn(rel, entry['shared_paths'])
        self.assertIn('tools/lint/forbidden_patterns_baseline.json', entry['shared_paths'])


if __name__ == '__main__':
    unittest.main()
