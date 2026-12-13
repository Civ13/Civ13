"""Offline contracts for log walls built in steps. Behaviour is covered by the
native probe: python3 tests/ecology_spawning/run_linux.py . tests/log_wall_building/probe.dm 300
"""
from pathlib import Path
import re
import subprocess
import sys
import unittest
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'save_movement'))
import source_adapter

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/game/objects/covers_types/log_wall_building.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
WALLS = (ROOT / 'code/game/objects/covers_types/cover_walltypes.dm').read_text(encoding='utf-8')


def define(name):
    return int(re.search(r'#define ' + name + r' (\d+)', SOURCE)[1])


def recipe(name):
    for line in RECIPES.splitlines():
        cols = line.split(',')
        if line.startswith('RECIPE: ') and cols[1] == name:
            return cols
    return None


class LogWallTests(unittest.TestCase):
    def test_head_high_stage_updates_stationary_light(self):
        update = source_adapter.extract(SOURCE, '/obj/covers/wood_wall/log_build/proc/update_stage')
        opacity_block = update.split('\n\ticon_state = "[stage_state][state_suffix]"\n', 1)[1]
        opacity_block = opacity_block.split('\n\tswitch (stage)', 1)[0]
        turf_source = source_adapter.read('code/modules/lighting/lighting_turf.dm')
        updates = []
        invalidations = []
        shadow_changes = []
        env = {
            'LOG_WALL_LOGS': define('LOG_WALL_LOGS'),
            'istype': lambda atom: atom is turf,
            'typed_iter': lambda objects, _kind: objects,
            'los_invalidate': lambda atom, changed: invalidations.append((atom, changed)),
            'sun_wall_geometry_changed': lambda site: shadow_changes.append(site.has_opaque_atom),
        }
        fields = source_adapter.FIELDS
        try:
            source_adapter.FIELDS += ('stage', 'opacity', 'has_opaque_atom', 'affecting_lights')
            update_opacity = source_adapter.project('/fixture/update()\n' + opacity_block, '/fixture/update',
                                                    'src', env, method=True)
            recalc = source_adapter.project(turf_source, '/turf/proc/recalc_atom_opacity',
                                            'src', env, method=True)
            reconsider = source_adapter.project(turf_source, '/turf/proc/reconsider_lights',
                                                'src', env, method=True)
        finally:
            source_adapter.FIELDS = fields

        turf = SimpleNamespace(opacity=False, has_opaque_atom=False)
        wall = SimpleNamespace(loc=turf, stage=2, opacity=False)
        turf.contents = [wall]
        turf.affecting_lights = [SimpleNamespace(vis_update=lambda: updates.append(turf.has_opaque_atom))]
        turf.recalc_atom_opacity = recalc.__get__(turf)
        turf.reconsider_lights = reconsider.__get__(turf)

        update_opacity(wall)
        self.assertFalse(wall.opacity)
        self.assertFalse(turf.has_opaque_atom)
        self.assertEqual(updates, [])
        wall.stage = 3
        update_opacity(wall)
        update_opacity(wall)
        self.assertTrue(wall.opacity)
        self.assertTrue(turf.has_opaque_atom)
        self.assertEqual(updates, [True])
        self.assertEqual(shadow_changes, [True])
        self.assertEqual(invalidations, [(wall, True)])

    def test_included_after_wall_types(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8').splitlines()
        self.assertLess(dme.index('#include "code\\game\\objects\\covers_types\\cover_walltypes.dm"'),
                        dme.index('#include "code\\game\\objects\\covers_types\\log_wall_building.dm"'))

    def test_menu_lays_only_the_sill(self):
        for name, path in (('log wall', '/obj/covers/wood_wall/log_build'),
                           ('log wall corner', '/obj/covers/wood_wall/log_build/corner')):
            with self.subTest(name=name):
                cols = recipe(name)
                self.assertEqual((cols[2], cols[3]), (path, '1'))

    def test_cabin_totals_land_in_the_asked_ranges(self):
        logs = define('LOG_WALL_LOGS')
        self.assertEqual(logs, 4)
        support = int(recipe('roof support')[3])
        # Walls on the outer ring of tiles, one door, two roof supports.
        def cabin(w, h):
            return (2 * (w + h) - 4 - 1) * logs + 2 * support
        self.assertTrue(60 <= cabin(5, 5) <= 100)
        self.assertTrue(67 <= cabin(6, 7) <= 99)

    def test_carved_styles_need_no_recipe_of_their_own(self):
        self.assertIsNone(recipe('nordic wall'))
        self.assertIsNone(recipe('aztec wall'))
        for style in ('nordic', 'aztec'):
            self.assertIn('/obj/covers/wood_wall/' + style, SOURCE)

    def test_finished_wall_is_the_strongest_timber_wall(self):
        block = WALLS[WALLS.index('/obj/covers/wood_wall/log\n'):]
        self.assertRegex(block[:400], r'health = 450')
        self.assertEqual(define('LOG_WALL_UNFITTED_HEALTH') + define('LOG_WALL_NOTCH_BONUS'), 450)

    def test_map_walls_load_finished(self):
        self.assertIn('var/notched = TRUE', SOURCE)
        self.assertIn('var/chinked = TRUE', SOURCE)

    def test_insulation_reads_chinking(self):
        text = (ROOT / 'code/game/objects/building_insulation.dm').read_text(encoding='utf-8')
        # Chinking, or any plaster over the gaps (wall_layers.dm), seals a log wall.
        self.assertIn('L.chinked || C.wall_plaster ? 0.8 : 0.5', text)

    def test_stage_sprites_are_the_committed_drawing(self):
        done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_log_wall_build.py'), '--check'],
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)

    def test_stages_use_the_stage_sheet(self):
        self.assertNotIn('transform', SOURCE)
        for state in ('sill', 'courses', 'upper', 'unchinked', 'unchinked_corner', '_corner'):
            self.assertIn('"%s"' % state, SOURCE)
        self.assertIn("icon = 'icons/obj/log_wall_build.dmi'", SOURCE)
        # A chinked or mapped wall goes back to its walls.dmi sprite.
        self.assertIn('icon_state = initial(icon_state)', SOURCE)


if __name__ == '__main__':
    unittest.main()
