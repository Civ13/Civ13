"""Mounted bayonets: what turns them, how often they miss and what they do.

Only hard masks turn the blade at the mouth (issue #6742); any other mask leaves
the mouth as open as a bare face. Behaviour of bayonet_guard() and
bayonet_miss_chance() is covered natively by tests/bayonet_mouth/probe.dm:

    python3 tests/ecology_spawning/run_linux.py . tests/bayonet_mouth/probe.dm
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
GUN = (ROOT / 'code/modules/projectiles/gun.dm').read_text(encoding='utf-8')


def bayonet_thrust():
    start = GUN.index('var/zone = def_zone ? def_zone : "chest"')
    return GUN[start:GUN.index('//Pistolwhipping', start)]


class BayonetMouth(unittest.TestCase):
    def test_armour_and_a_miss_end_a_thrust_before_it_wounds(self):
        thrust = bayonet_thrust()
        guard = thrust.index('var/obj/item/guard = bayonet_guard(L, zone)')
        miss = thrust.index('if (prob(bayonet_miss_chance(zone)))')
        wound = thrust.index('L.apply_damage(dmg, BRUTE, zone')
        self.assertLess(guard, miss)
        self.assertLess(miss, wound)
        self.assertEqual(thrust[guard:wound].count('return\n'), 2)
        self.assertNotIn('wear_mask', thrust)
        self.assertNotIn('wear_suit', thrust)

    def test_a_thrust_does_the_bayonets_own_damage(self):
        self.assertIn('martial_bayonet_damage(user, src, L, a.mounted_dmg)', bayonet_thrust())

    def test_guard_lists_only_hard_masks(self):
        proc = GUN.split('/obj/item/weapon/gun/proc/bayonet_mouth_guard(', 1)[1].split('\n/', 1)[0]
        for path in ('/obj/item/clothing/mask/samurai', '/obj/item/clothing/mask/stone', '/obj/item/clothing/mask/wooden'):
            self.assertIn(path, proc)
        self.assertNotIn('/obj/item/clothing/mask/gas', proc)


if __name__ == '__main__':
    unittest.main()
