"""Cellars and the tunnel rules: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the hooks in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


CELLARS = read('code/modules/multiz/storey_cellars.dm')
DUG = read('code/modules/multiz/dug_underground.dm')
LADDERS = read('code/modules/multiz/structures.dm')
TOOLS = read('code/modules/1713/tools.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
SPOIL = read('code/modules/1713/underground_excavation.dm')


class StoreyCellarSources(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\storey_building.dm'), dme.index('multiz\\storey_cellars.dm'))

    def test_tunnel_rules_hooked(self):
        body = DUG.split('/proc/dug_underground_tunnel(mob/living/human/user)\n', 1)[1].split('\n/', 1)[0]
        self.assertLess(body.index('storey_tunnel_refusal(user, here)'), body.index('mine_head_dig_offer(user)'))
        self.assertEqual(DUG.count('storey_tunnel_mouth_settle('), 2)
        self.assertEqual(LADDERS.count('storey_ladder_arrived(climber, get_turf(climber))'), 2)

    def test_no_cellar_through_a_tunnel(self):
        body = CELLARS.split('/proc/storey_cellar_dig_refusal(turf/T, storey)\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (storey_tunnel_at(T))', body)
        self.assertIn('if (!storey_hide_level(storey))', body)
        self.assertNotIn('STOREY_MAX', CELLARS)

    def test_shovel_offers_cellars(self):
        self.assertIn('picker_option("Cellar Steps"', TOOLS)
        self.assertIn('storey_dig_cellar_steps(user)', TOOLS)
        self.assertIn('storey_dig_cellar_wider(user)', TOOLS)

    def test_shovel_choices_run_from_a_storey(self):
        # The storey refusal must not swallow the choices: from a cellar the
        # shovel still widens, digs steps and tunnels from the lowest floor.
        body = TOOLS.split('/obj/item/weapon/material/shovel/attack_self(mob/user)\n', 1)[1].split('\n/', 1)[0]
        guard = body.index('\tif (storey_of(user))\n')
        dispatch = body.index('if (input == "Mine Head")', guard)
        self.assertEqual(body[dispatch - 1], '\t')
        self.assertNotEqual(body[dispatch - 6:dispatch], 'else ')
        self.assertIn('storey_tunnel_refusal(user, get_turf(user))', body[guard:dispatch])

    def test_earth_bound_sight_and_spoil(self):
        self.assertIn('if (loft_floor.earth_bound)', LOFT)
        self.assertIn('/proc/excavation_spoil(turf/T, piles, storey = 0)', SPOIL)
        self.assertIn('excavation_spoil(get_turf(user), EXCAVATION_SHAFT_PILES, storey_of(user))', SPOIL)


if __name__ == '__main__':
    unittest.main()
