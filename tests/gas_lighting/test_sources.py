"""Offline wiring checks for gas street lamps (code/modules/1713/gas_lighting.dm).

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
        self.assertIn('#include "code\\modules\\1713\\gas_lighting.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('"/obj/structure/gas_lamp" = "factories"', nodes)
        self.assertIn(',gas lamp,/obj/structure/gas_lamp,', recipes)
        self.assertIn('"/obj/structure/gas_works/water_gas_retort" = "factories"', nodes)
        self.assertIn('"/obj/structure/gas_holder" = "factories"', nodes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/gas_lamp.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_gas_lamp.py').exists())


if __name__ == '__main__':
    unittest.main()
