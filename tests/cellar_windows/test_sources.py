"""Cellar windows: offline checks.

The native probe (probe.dm, run.py) builds a window in a cellar on the pinned
DreamDaemon and checks the build rules, the window well and what can be seen
through it. These checks keep the sheet, the recipe and the hooks wired.
"""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/multiz/storey_cellar_windows.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class CellarWindowSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\multiz\\storey_cellar_windows.dm"', read('civ13.dme'))

    def test_sheet_has_both_states(self):
        sys.path.insert(0, str(ROOT / 'tools'))
        from dmi import Dmi
        sheet = Dmi.from_file(str(ROOT / 'icons/obj/cellar_window.dmi'))
        dirs = {state.name: state.dirs for state in sheet.states}
        self.assertEqual(dirs.get('cellar_window'), 4)
        self.assertEqual(dirs.get('window_well'), 4)

    def test_recipe(self):
        self.assertIn('RECIPE: /material/glass/,cellar window,/obj/structure/cellar_window,',
                      read('config/crafting/material_recipes_global.txt'))

    def test_build_refusal_hooked(self):
        self.assertIn('cellar_window_build_refusal(T, user)', read('code/game/objects/tile_occupancy.dm'))

    def test_sight_hooked(self):
        text = read('code/modules/multiz/loft_storeys.dm')
        self.assertIn('cellar_window_seen_turfs(here, storey, half_x, half_y)', text)
        self.assertIn('if (through && through[T])', text)

    def test_global_is_lazy(self):
        self.assertIn('var/global/list/cellar_windows = null', read(SOURCE))


if __name__ == '__main__':
    unittest.main()
