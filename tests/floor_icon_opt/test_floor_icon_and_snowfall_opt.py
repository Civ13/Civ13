"""Regression tests for floor_icon, snowfall_ground, and terrain_height optimizations.

Covers both source-contract checks and faithful behavioral simulations of the
optimized procedures (no BYOND engine execution).
"""
import re
import unittest
from pathlib import Path
from types import SimpleNamespace as NS

ROOT = Path(__file__).resolve().parents[2]
FLOOR_ICON_PATH = ROOT / 'code/game/turfs/floor_icon.dm'
SNOWFALL_PATH = ROOT / 'code/modules/1713/snowfall_ground.dm'
TERRAIN_PATH = ROOT / 'code/modules/1713/terrain_height.dm'

NORTH, SOUTH, EAST, WEST = 1, 2, 4, 8
NORTHEAST, SOUTHEAST, NORTHWEST, SOUTHWEST = 5, 6, 9, 10
REVERSE_DIR = {
    NORTH: SOUTH, SOUTH: NORTH, EAST: WEST, WEST: EAST,
    NORTHEAST: SOUTHWEST, SOUTHEAST: NORTHWEST,
    NORTHWEST: SOUTHEAST, SOUTHWEST: NORTHEAST,
}
NS_FLIP = {
    NORTH: SOUTH, SOUTH: NORTH, EAST: EAST, WEST: WEST,
    NORTHEAST: SOUTHEAST, SOUTHEAST: NORTHEAST,
    NORTHWEST: SOUTHWEST, SOUTHWEST: NORTHWEST,
}


def extract_proc(source, signature):
    match = re.search('^' + re.escape(signature) + r'\n(.*?)(?=^/|\Z)', source, re.M | re.S)
    if not match:
        raise AssertionError(f'Missing proc: {signature}')
    return match.group(1)


class FloorIconOptimizationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.floor_icon = FLOOR_ICON_PATH.read_text(encoding='utf-8')
        cls.snowfall = SNOWFALL_PATH.read_text(encoding='utf-8')
        cls.terrain = TERRAIN_PATH.read_text(encoding='utf-8')

    def test_global_init_limit_respected(self):
        # New global cache must be declared lazily (no '= list()' initializer).
        self.assertRegex(self.floor_icon, r'(?m)^var/global/list/flooring_non_grass_cache$')
        self.assertNotIn('var/global/list/flooring_non_grass_cache =', self.floor_icon)
        # No eagerly initialized global lists introduced in any touched file.
        self.assertNotRegex(self.floor_icon, r'(?m)^var/global/list/\w+\s*=')
        self.assertNotRegex(self.floor_icon, r'var/static/list/ns_flip')
        self.assertNotRegex(self.floor_icon, r'var/static/list/corner_names')

    def test_update_icon_guards_overlay_cut(self):
        body = extract_proc(self.floor_icon, '/turf/floor/update_icon(var/update_neighbors)')
        self.assertIn('\t\tif (overlays.len)\n\t\t\toverlays.Cut()\n', body)
        self.assertNotIn('\n\t\toverlays.Cut()\n\n\t\t// Set initial icon', body)

    def test_natural_edges_defers_allocations_and_removes_string_keys(self):
        body = extract_proc(self.floor_icon, '/turf/floor/update_icon(var/update_neighbors)')
        natural = body.split('else if (flooring.flags & TURF_HAS_EDGES)', 1)[1].split(
            'else // Non-SMOOTH_ONLY', 1
        )[0]
        self.assertIn('var/list/unique_TFs\n', natural)
        self.assertNotIn('unique_TFs = list()', natural)
        self.assertNotIn('cardinal_TFs', natural)
        self.assertNotIn('ns_flip', natural)
        self.assertNotIn('"[step_dir]"', natural)
        self.assertIn('var/decl/flooring/cardinal_tf_n', natural)
        self.assertIn('var/decl/flooring/cardinal_tf_s', natural)
        self.assertIn('var/decl/flooring/cardinal_tf_e', natural)
        self.assertIn('var/decl/flooring/cardinal_tf_w', natural)
        self.assertIn('if (unique_TFs)\n\t\t\t\t\tfor (var/decl/flooring/TF in unique_TFs)', natural)
        self.assertIn('flooring_non_grass_cache?[base]', natural)
        self.assertIn('if (!flooring_non_grass_cache)\n\t\t\t\t\t\t\t\t\t\tflooring_non_grass_cache = list()', natural)
        self.assertIn('non_grass = !findtext(base, "grass")', natural)
        self.assertIn('flooring_non_grass_cache[base] = non_grass', natural)

    def test_natural_edge_direction_equivalence_for_all_8_dirs(self):
        # Verify the hard-coded render_dir expressions in update_icon match
        # use_reverse ? reverse_dir[d] : ns_flip[d] for every direction and mode.
        body = extract_proc(self.floor_icon, '/turf/floor/update_icon(var/update_neighbors)')
        natural = body.split('if (unique_TFs)', 1)[1].split('else // Non-SMOOTH_ONLY', 1)[0]
        expected_pairs = [
            ('cardinal_tf_n == TF', NORTH, 'var/render_dir = SOUTH'),
            ('cardinal_tf_s == TF', SOUTH, 'var/render_dir = NORTH'),
            ('cardinal_tf_e == TF', EAST, 'var/render_dir = use_reverse ? WEST : EAST'),
            ('cardinal_tf_w == TF', WEST, 'var/render_dir = use_reverse ? EAST : WEST'),
            ('(has_border & NORTH) && (has_border & EAST)', NORTHEAST, 'var/render_dir = use_reverse ? SOUTHWEST : SOUTHEAST'),
            ('(has_border & NORTH) && (has_border & WEST)', NORTHWEST, 'var/render_dir = use_reverse ? SOUTHEAST : SOUTHWEST'),
            ('(has_border & SOUTH) && (has_border & EAST)', SOUTHEAST, 'var/render_dir = use_reverse ? NORTHWEST : NORTHEAST'),
            ('(has_border & SOUTH) && (has_border & WEST)', SOUTHWEST, 'var/render_dir = use_reverse ? NORTHEAST : NORTHWEST'),
        ]
        dir_names = {
            NORTH: 'NORTH', SOUTH: 'SOUTH', EAST: 'EAST', WEST: 'WEST',
            NORTHEAST: 'NORTHEAST', NORTHWEST: 'NORTHWEST',
            SOUTHEAST: 'SOUTHEAST', SOUTHWEST: 'SOUTHWEST',
        }
        name_to_dir = {v: k for k, v in dir_names.items()}
        for guard, d, expr in expected_pairs:
            self.assertIn(guard, natural)
            self.assertIn(expr, natural)
            if '?' in expr:
                rev_name, flip_name = re.search(r'use_reverse \? (\w+) : (\w+)', expr).groups()
                self.assertEqual(name_to_dir[rev_name], REVERSE_DIR[d], dir_names[d])
                self.assertEqual(name_to_dir[flip_name], NS_FLIP[d], dir_names[d])
            else:
                const_name = expr.split('= ', 1)[1]
                self.assertEqual(name_to_dir[const_name], REVERSE_DIR[d], dir_names[d])
                self.assertEqual(name_to_dir[const_name], NS_FLIP[d], dir_names[d])

    def test_non_grass_cache_handles_grass_non_grass_empty_and_null(self):
        cache = None

        def is_non_grass(tf_ne_flooring, base):
            nonlocal cache
            if not tf_ne_flooring:
                return False
            if base:
                val = cache.get(base) if cache is not None else None
                if val is None:
                    if cache is None:
                        cache = {}
                    val = ('grass' not in base.lower())
                    cache[base] = val
                return val
            return True

        self.assertFalse(is_non_grass(False, 'sand'))
        self.assertIsNone(cache)  # never allocated for same-flooring edge
        self.assertFalse(is_non_grass(True, 'grass'))
        self.assertFalse(is_non_grass(True, 'winter_grass'))
        self.assertFalse(cache['grass'])  # cached FALSE is distinguishable from cache miss
        self.assertTrue(is_non_grass(True, 'sand'))
        self.assertTrue(is_non_grass(True, ''))
        self.assertTrue(is_non_grass(True, None))
        self.assertEqual(set(cache.keys()), {'grass', 'winter_grass', 'sand'})

    def test_update_icon_guards_snowfall_and_terrain_shade_calls(self):
        body = extract_proc(self.floor_icon, '/turf/floor/update_icon(var/update_neighbors)')
        self.assertIn(
            '\tif (weather_snow > 0 || weather_snow_overlay || snowfall_snowy_index)\n'
            '\t\tsnowfall_ground_icon()\n'
            '\tif (terrain_shade_overlay || terrain_terrace_overlay)\n'
            '\t\tterrain_shade_icon()\n',
            body,
        )

    def test_water_diagonal_joins_uses_static_dirs_and_switch(self):
        body = extract_proc(self.floor_icon, '/turf/floor/proc/water_diagonal_joins()')
        self.assertIn('var/static/list/corner_dirs = list(NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST)', body)
        self.assertEqual(body.count('for (var/d in corner_dirs)'), 2)
        self.assertNotIn('for (var/d in list(', body)
        self.assertNotIn('"[d]"', body)
        self.assertNotIn('corner_names', body)
        for prefix in ('join', 'nub'):
            for suffix in ('ne', 'nw', 'se', 'sw'):
                self.assertIn(f'mask = "{prefix}_{suffix}"', body)

    def test_batch_refresh_never_skips_tier_zero_ground(self):
        # Tier 0 ground (cave floor) draws edges against its own kind, so eight
        # equal neighbours do not mean there is nothing to draw.
        floor = (ROOT / 'code/game/turfs/floor.dm').read_text(encoding='utf-8')
        self.assertIn('if ((FL.tier || (FL.flags & SMOOTH_ONLY_WITH_ITSELF)) && k_w == FL', floor)
        icon = (ROOT / 'code/game/turfs/floor_icon.dm').read_text(encoding='utf-8')
        self.assertIn('else if (FTF.tier == 0)\n\t\t\t\t\t\t\tTF = FL', icon)

    def test_water_join_overlay_checks_cache_before_icon_states(self):
        body = extract_proc(self.floor_icon, '/turf/floor/proc/water_join_overlay(var/turf/floor/W, var/mask)')
        self.assertLess(body.index('flooring_cache[cache_key]'), body.index('icon_states(water_icon)'))
        self.assertIn('if (water_icon)\n\t\tcache_key = "water-join-[water_icon]-[water_state]-[mask]"', body)

        # Simulate cache hit, fallback miss, fallback hit, and null icon paths.
        cache = {}
        icon_states_calls = []
        blend_calls = []

        def water_join_overlay(W, mask, layer=2):
            water_icon = W.icon
            water_state = W.icon_state
            cache_key = None
            img = None
            if water_icon:
                cache_key = f'water-join-{water_icon}-{water_state}-{mask}'
                img = cache.get(cache_key)
                if img:
                    return img
            if not water_icon:
                valid = False
            else:
                icon_states_calls.append(water_icon)
                valid = water_state in W.available_states
            if not valid:
                water_icon = W.flooring.icon
                water_state = W.flooring.icon_base
                cache_key = f'water-join-{water_icon}-{water_state}-{mask}'
                img = cache.get(cache_key)
                if img:
                    return img
            blend_calls.append((water_icon, water_state, mask))
            img = {'icon': water_icon, 'state': water_state, 'mask': mask, 'layer': layer}
            cache[cache_key] = img
            return img

        flooring = NS(icon='water.dmi', icon_base='water_base')
        valid_tile = NS(icon='water.dmi', icon_state='water_anim', available_states={'water_anim'}, flooring=flooring)
        first = water_join_overlay(valid_tile, 'join_ne')
        second = water_join_overlay(valid_tile, 'join_ne')
        self.assertIs(first, second)
        self.assertEqual(len(icon_states_calls), 1)  # skipped on cache hit!
        self.assertEqual(len(blend_calls), 1)

        invalid_tile = NS(icon='other.dmi', icon_state='missing', available_states=set(), flooring=flooring)
        fb1 = water_join_overlay(invalid_tile, 'join_ne')
        fb2 = water_join_overlay(invalid_tile, 'join_ne')
        self.assertIs(fb1, fb2)
        self.assertEqual(fb1['state'], 'water_base')
        self.assertNotIn('water-join-other.dmi-missing-join_ne', cache)
        self.assertEqual(len(blend_calls), 2)

        null_tile = NS(icon=None, icon_state='x', available_states=set(), flooring=flooring)
        nb = water_join_overlay(null_tile, 'join_ne')
        self.assertIs(nb, fb1)
        self.assertEqual(len(blend_calls), 2)

    def test_snowfall_ground_icon_early_returns_when_clear(self):
        body = extract_proc(self.snowfall, '/turf/proc/snowfall_ground_icon()')
        first_line = next(line.strip() for line in body.splitlines() if line.strip())
        self.assertEqual(first_line, 'if (!weather_snow && !weather_snow_overlay && !snowfall_snowy_index)')
        self.assertIn(
            'if (!weather_snow && !weather_snow_overlay && !snowfall_snowy_index)\n\t\treturn\n',
            body,
        )

    def test_snowfall_eligible_keeps_exact_type_equality(self):
        body = extract_proc(self.snowfall, '/turf/proc/snowfall_ground_eligible()')
        self.assertEqual(
            body.strip(),
            'return type == /turf/floor/dirt || type == /turf/floor/dirt/cut_grass || type == /turf/floor/grass',
        )

    def test_snowfall_after_load_evaluates_eligible_once_and_guards_icon(self):
        body = extract_proc(self.snowfall, '/turf/floor/after_load()')
        self.assertEqual(body.count('snowfall_ground_eligible()'), 1)
        self.assertIn('var/eligible = snowfall_ground_eligible()', body)
        self.assertIn(
            'if (eligible)\n'
            '\t\tif (!snowfall_ground_index)\n'
            '\t\t\tsnowfall_ground += src\n'
            '\t\t\tsnowfall_ground_index = snowfall_ground.len\n'
            '\t\tsnowfall_ground_generation = ++next_snowfall_ground_generation',
            body,
        )
        self.assertIn(
            'if (weather_snow > 0 || weather_snow_overlay || snowfall_snowy_index)\n'
            '\t\tsnowfall_ground_icon()',
            body,
        )
        # Simulate eligible/ineligible, snow/no-snow, and already-registered tiles.
        registry = []
        next_gen = 0

        def run_after_load(tile, eligible_val):
            nonlocal next_gen
            calls = {'eligible': 0, 'icon': 0}
            def check_eligible():
                calls['eligible'] += 1
                return eligible_val
            eligible = check_eligible()
            raw = tile.weather_snow
            tile.weather_snow = max(0, min(4, round(raw))) if (eligible and isinstance(raw, (int, float))) else 0
            if eligible:
                if not tile.snowfall_ground_index:
                    registry.append(tile)
                    tile.snowfall_ground_index = len(registry)
                next_gen += 1
                tile.snowfall_ground_generation = next_gen
            if tile.weather_snow > 0 or tile.weather_snow_overlay or tile.snowfall_snowy_index:
                calls['icon'] += 1
            return calls

        ineligible = NS(weather_snow=3, snowfall_ground_index=0, snowfall_ground_generation=0,
                        weather_snow_overlay=None, snowfall_snowy_index=0)
        c = run_after_load(ineligible, False)
        self.assertEqual((c['eligible'], c['icon'], ineligible.weather_snow, ineligible.snowfall_ground_index), (1, 0, 0, 0))

        clear_dirt = NS(weather_snow=0, snowfall_ground_index=0, snowfall_ground_generation=0,
                        weather_snow_overlay=None, snowfall_snowy_index=0)
        c = run_after_load(clear_dirt, True)
        self.assertEqual((c['eligible'], c['icon'], clear_dirt.snowfall_ground_index, clear_dirt.snowfall_ground_generation), (1, 0, 1, 1))

        snowy_dirt = NS(weather_snow=99, snowfall_ground_index=0, snowfall_ground_generation=0,
                        weather_snow_overlay=None, snowfall_snowy_index=0)
        c = run_after_load(snowy_dirt, True)
        self.assertEqual((c['eligible'], c['icon'], snowy_dirt.weather_snow, snowy_dirt.snowfall_ground_index, snowy_dirt.snowfall_ground_generation), (1, 1, 4, 2, 2))

        # Re-loading an already-registered tile must NOT duplicate registry entry,
        # and still bumps generation to invalidate stale waits.
        c = run_after_load(snowy_dirt, True)
        self.assertEqual((c['eligible'], len(registry), snowy_dirt.snowfall_ground_generation), (1, 2, 3))

    def test_terrain_shade_icon_early_returns_when_no_overlays(self):
        body = extract_proc(self.terrain, '/turf/proc/terrain_shade_icon()')
        first_line = next(line.strip() for line in body.splitlines() if line.strip())
        self.assertEqual(first_line, 'if (!terrain_shade_overlay && !terrain_terrace_overlay)')
        self.assertIn(
            'if (!terrain_shade_overlay && !terrain_terrace_overlay)\n\t\treturn\n',
            body,
        )


if __name__ == '__main__':
    unittest.main()
