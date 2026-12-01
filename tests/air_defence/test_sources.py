"""Offline wiring checks for Cold War air defence
(code/modules/1713/machinery/modular_vehicles/aircraft/air_defence.dm).

The native cases live in tests/aircraft/air_defence.dm, run by tests/aircraft/probe.dm.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
AIR = 'code/modules/1713/machinery/modular_vehicles/aircraft/'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\machinery\\modular_vehicles\\aircraft\\air_defence.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, node in (('/obj/item/weapon/sam_launcher', 'missiles'), ('/obj/structure/sam_site', 'missiles'),
                           ('/obj/item/aircraft_rocket_pod/empty', 'missiles'), ('/obj/item/flare_dispenser', 'missiles'),
                           ('/obj/item/guided_missile', 'missiles'), ('/obj/item/ejection_seat', 'aviation_rocketry')):
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
        for path in ('/obj/item/weapon/sam_launcher', '/obj/structure/sam_site', '/obj/item/aircraft_rocket_pod/empty',
                     '/obj/item/flare_dispenser', '/obj/item/ejection_seat'):
            self.assertIn(',%s,' % path, recipes)
        self.assertIn('FACTORY: anti-aircraft missile|/obj/item/guided_missile|', read('config/crafting/factory_recipes.txt'))

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/air_defence.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_air_defence.py').exists())

    def test_hooks(self):
        self.assertIn('fitting_attackby(W, user)', read(AIR + 'aircraft_damage.dm'))
        self.assertIn('proc/warhead_hit(damage, engine_chance)', read(AIR + 'aircraft_damage.dm'))
        self.assertIn('air_defence_fitting_attackby(W, H)', read(AIR + 'aircraft_arming.dm'))
        bailout = read(AIR + 'aircraft_bailout.dm')
        self.assertIn('ejection_seat_fire(H)', bailout)
        self.assertIn('aircraft_bailout_landing(H, height, seat)', bailout)
        probe = read('tests/aircraft/probe.dm')
        self.assertIn('#include "air_defence.dm"', probe)
        self.assertIn('aircraft_air_defence_checks()', probe)


if __name__ == '__main__':
    unittest.main()
