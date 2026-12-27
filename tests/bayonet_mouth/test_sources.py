"""Mounted bayonets aimed at the mouth (issue #6742).

Only hard masks turn the blade; any other mask leaves the mouth as open as a
bare face. Behaviour of bayonet_mouth_guard() is covered natively by
tests/bayonet_mouth/probe.dm:

    python3 tests/ecology_spawning/run_linux.py . tests/bayonet_mouth/probe.dm
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
GUN = (ROOT / 'code/modules/projectiles/gun.dm').read_text(encoding='utf-8')


def bayonet_thrust():
    start = GUN.index('var/dmg = martial_bayonet_damage(user, src, L, ')
    return GUN[start:GUN.index('//Pistolwhipping', start)]


class BayonetMouth(unittest.TestCase):
    def test_only_a_hard_mask_stops_a_thrust_at_the_mouth(self):
        thrust = bayonet_thrust()
        guard = thrust.index('if (zone == "mouth" && bayonet_mouth_guard(TH))')
        self.assertLess(guard, thrust.index('L.apply_damage(dmg, BRUTE, zone'))
        self.assertRegex(thrust[guard:], r"^[^\n]*\n\t+visible_message\([^\n]*glances off \[TH\]'s mask![^\n]*\n\t+return\n")
        self.assertNotIn('wear_mask', thrust)
        self.assertNotIn('wear_suit', thrust)

    def test_guard_lists_only_hard_masks(self):
        proc = GUN.split('/obj/item/weapon/gun/proc/bayonet_mouth_guard(', 1)[1].split('\n/', 1)[0]
        for path in ('/obj/item/clothing/mask/samurai', '/obj/item/clothing/mask/stone', '/obj/item/clothing/mask/wooden'):
            self.assertIn(path, proc)
        self.assertNotIn('/obj/item/clothing/mask/gas', proc)


if __name__ == '__main__':
    unittest.main()
