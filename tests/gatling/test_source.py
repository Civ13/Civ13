"""Gatling gun: source contract checks.

    python3 tests/gatling/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/gatling/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GUN = '/obj/item/weapon/gun/projectile/automatic/stationary/gatling'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class GatlingSource(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\weapons\\guns\\mg\\stationary\\gatling.dm"', read('civ13.dme'))

    def test_gates_and_recipes(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('"%s" = "rifling"' % GUN, nodes)
        self.assertIn('"/obj/item/ammo_magazine/gatling" = "rifling"', nodes)
        anvil = read('code/game/objects/structures/blacksmithing/blacksmithing_recipes.dm')
        self.assertIn('"Gatling Gun" = list("Gatling Gun","guns",4,8,45,0,0,0,%s)' % GUN, anvil)
        self.assertIn(',Gatling magazine,/obj/item/ammo_magazine/gatling,', read('config/crafting/material_recipes_global.txt'))

    def test_fires_rifle_cartridges_from_an_empty_magazine(self):
        text = read('code/modules/1713/weapons/guns/mg/stationary/gatling.dm')
        self.assertIn('caliber = "a4570"', text)
        self.assertIn('initial_ammo = 0', text)
        self.assertTrue((ROOT / 'icons/obj/guns/gatling.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_gatling.py').exists())


if __name__ == '__main__':
    unittest.main()
