"""Offline wiring checks for navigation instruments (code/modules/1713/navigation_instruments.dm).

The native probe (probe.dm, run with tests/ecology_spawning/run_linux.py)
checks the behaviour.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\navigation_instruments.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('"/obj/item/navigation_instrument/astrolabe" = "workshops"', nodes)
        self.assertIn(",mariner's astrolabe,/obj/item/navigation_instrument/astrolabe,", recipes)
        self.assertIn('"/obj/item/navigation_instrument/sextant" = "optics_instruments"', nodes)
        self.assertIn(',sextant,/obj/item/navigation_instrument/sextant,', recipes)
        self.assertIn('"/obj/item/navigation_instrument/chronometer" = "optics_instruments"', nodes)
        self.assertIn(',marine chronometer,/obj/item/navigation_instrument/chronometer,', recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/navigation_instruments.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_navigation_instruments.py').exists())

    def test_hooks(self):
        self.assertIn('voyage_navigation_factor()', read('code/modules/naval/voyage_provisions.dm'))


if __name__ == '__main__':
    unittest.main()
