"""Offline wiring checks for Greek fire pots and siphons (code/modules/1713/greek_fire.dm).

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
        self.assertIn('#include "code\\modules\\1713\\greek_fire.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('"/obj/item/weapon/greek_fire_pot" = "fortifications"', nodes)
        self.assertIn(',fire pot,/obj/item/weapon/greek_fire_pot,', recipes)
        self.assertIn('"/obj/structure/greek_fire_siphon" = "fortifications"', nodes)
        self.assertIn(',Greek fire siphon,/obj/structure/greek_fire_siphon,', recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/greek_fire.dmi').exists())
        self.assertTrue((ROOT / 'icons/mob/items/lefthand_greek_fire.dmi').exists())
        self.assertTrue((ROOT / 'icons/mob/items/righthand_greek_fire.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_greek_fire.py').exists())


if __name__ == '__main__':
    unittest.main()
