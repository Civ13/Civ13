"""Offline wiring checks for containerised freight
(code/modules/1713/containers_freight.dm).

The native cases live in tests/containers_freight/probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/containers_freight/probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\containers_freight.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, node in (('/obj/structure/closet/crate/shipping_container', 'automation'),
                           ('/obj/structure/container_crane', 'automation'),
                           ('/obj/structure/vehicle/motorcycle/forklift', 'power_tools')):
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            self.assertIn(',%s,' % path, recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/containers_freight.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_containers_freight.py').exists())

    def test_crane_draws_grid_power(self):
        source = read('code/modules/1713/containers_freight.dm')
        self.assertIn('powersource && draw_cable_power()', source)
        self.assertIn('/obj/structure/vehicle/motorcycle/forklift/proc/forks(mob/user)', source)


if __name__ == '__main__':
    unittest.main()
