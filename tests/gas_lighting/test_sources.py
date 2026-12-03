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

    def test_lit_lamp_restores_without_buying_another_interval(self):
        source = read('code/modules/1713/gas_lighting.dm')
        restore = source.split('/obj/structure/gas_lamp/after_load()\n', 1)[1].split('\n\n', 1)[0]
        self.assertIn('\tif (lit)\n\t\tstart_burning()', restore)
        self.assertNotIn('light_up()', restore)
        self.assertNotIn('draw_gas()', restore)

        ignition = source.split('/obj/structure/gas_lamp/proc/light_up()\n', 1)[1].split('\n\n', 1)[0]
        self.assertIn('\tif (!draw_gas())\n\t\treturn FALSE\n\tstart_burning()', ignition)
        burning = source.split('/obj/structure/gas_lamp/proc/start_burning()\n', 1)[1].split('\n\n', 1)[0]
        self.assertIn('set_light(5, 1, "#FFD890")', burning)
        self.assertIn('update_icon()', burning)
        self.assertIn('PROC_REF(burn_tick)), GAS_LAMP_INTERVAL', burning)
        self.assertNotIn('draw_gas()', burning)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/gas_lamp.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_gas_lamp.py').exists())


if __name__ == '__main__':
    unittest.main()
