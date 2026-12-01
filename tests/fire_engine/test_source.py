"""Steam fire engine and fire hydrants: source contract checks.

    python3 tests/fire_engine/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/fire_engine/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class FireEngineSource(unittest.TestCase):
    def test_included_after_the_hand_pump(self):
        self.assertIn('firefighting_pump.dm"\n#include "code\\modules\\1713\\fire_engine.dm"', read('civ13.dme'))

    def test_spray_goes_through_the_hooks(self):
        pump = read('code/modules/1713/firefighting_pump.dm')
        spray = pump.split('/obj/item/weapon/fire_nozzle/proc/spray(', 1)[1].split('\n/', 1)[0]
        self.assertIn('pump.jet_refusal()', spray)
        self.assertIn('fire_jet_landing(user, target, pump.jet_reach())', spray)
        self.assertIn('hydrant_water_left()', pump)
        self.assertIn('hydrant_draw(amount)', pump)

    def test_steam_is_runtime_timed_and_gated(self):
        text = read('code/modules/1713/fire_engine.dm')
        self.assertIn('return key == "last_burn" || ..()', text)
        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('"/obj/structure/fire_pump/steam" = "steam_power"', nodes)
        self.assertIn('"/obj/structure/fire_hydrant" = "steam_power"', nodes)
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn(',steam fire engine,/obj/structure/fire_pump/steam,', recipes)
        self.assertIn(',fire hydrant,/obj/structure/fire_hydrant,', recipes)
        self.assertTrue((ROOT / 'icons/obj/fire_engine.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_fire_engine.py').exists())


if __name__ == '__main__':
    unittest.main()
