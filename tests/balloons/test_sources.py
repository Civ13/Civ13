"""Offline wiring checks for balloons (code/modules/1713/balloons.dm).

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
        self.assertIn('#include "code\\modules\\1713\\balloons.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('"/obj/structure/balloon/hot_air" = "optics_instruments"', nodes)
        self.assertIn(',hot-air balloon,/obj/structure/balloon/hot_air,', recipes)
        self.assertIn('"/obj/structure/balloon/gas/observation" = "lighter_than_air_flight"', nodes)
        self.assertIn(',observation balloon,/obj/structure/balloon/gas/observation,', recipes)
        self.assertIn('"/obj/structure/balloon/gas/barrage" = "selfloading_firearms"', nodes)
        self.assertIn(',barrage balloon,/obj/structure/balloon/gas/barrage,', recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/balloons.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_balloons.py').exists())

    def test_hooks(self):
        self.assertIn('balloon_cable_height(G)', read('code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_altitude.dm'))


if __name__ == '__main__':
    unittest.main()
