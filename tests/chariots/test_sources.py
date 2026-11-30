"""Offline wiring checks for war chariots (code/modules/1713/chariots.dm).

The native probe (probe.dm, run with tests/ecology_spawning/run_linux.py)
checks harnessing, seats, cargo, weight and the charge.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class Wiring(unittest.TestCase):
    def test_included_and_gated(self):
        self.assertIn('#include "code\\modules\\1713\\chariots.dm"', read('civ13.dme'))
        self.assertIn(',war chariot,/obj/structure/vehicle/carriage/chariot,', read('config/crafting/material_recipes_global.txt'))
        self.assertIn('"/obj/structure/vehicle/carriage/chariot" = "bronze_weapons"', read('code/modules/research_tree/research_node.dm'))

    def test_is_a_carriage_with_its_own_sprite(self):
        module = read('code/modules/1713/chariots.dm')
        self.assertIn('/obj/structure/vehicle/carriage/chariot\n', module)
        self.assertIn("icon = 'icons/obj/vehicles/chariot.dmi'", module)
        self.assertTrue((ROOT / 'icons/obj/vehicles/chariot.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_chariot.py').exists())

    def test_horses_only(self):
        module = read('code/modules/1713/chariots.dm')
        self.assertIn('Only horses draw a chariot.', module)
        self.assertIn('#define CHARIOT_MAX_TEAM 2', module)


if __name__ == '__main__':
    unittest.main()
