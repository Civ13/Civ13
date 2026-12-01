"""Offline wiring checks for pontoon and Bailey bridges (code/modules/1713/military_bridges.dm).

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
        self.assertIn('#include "code\\modules\\1713\\military_bridges.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('"/obj/item/weapon/bridge_span/pontoon" = "mechanized_war"', nodes)
        self.assertIn(',pontoon section,/obj/item/weapon/bridge_span/pontoon,', recipes)
        self.assertIn('"/obj/item/weapon/bridge_span/bailey" = "mechanized_war"', nodes)
        self.assertIn(',Bailey bridge section,/obj/item/weapon/bridge_span/bailey,', recipes)
        self.assertIn('"/obj/item/weapon/bridge_span/bailey_set" = "mechanized_war"', nodes)
        self.assertIn(',Bailey bridge set,/obj/item/weapon/bridge_span/bailey_set,', recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/military_bridges.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_military_bridges.py').exists())

    def test_hooks(self):
        self.assertIn('var/build_time = src.build_time', read('code/modules/1713/bridges.dm'))


if __name__ == '__main__':
    unittest.main()
