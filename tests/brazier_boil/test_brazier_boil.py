"""Offline source contracts for boiling a small pot on a brazier. Gameplay is covered
by the native probe: python3 tests/ecology_spawning/run_linux.py . tests/brazier_boil/probe.dm 300
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
FIRE = (ROOT / 'code/modules/1713/siege/fire.dm').read_text(encoding='utf-8')
FURNACE = (ROOT / 'code/modules/1713/machinery/engines/heatsource.dm').read_text(encoding='utf-8')


class BrazierBoilSourceTests(unittest.TestCase):
    def test_pot_is_taken_before_anything_can_burn_or_melt_it(self):
        for source in (FIRE, FURNACE):
            self.assertLess(source.index('set_small_pot('), source.index('if (W.flammable)'))
            self.assertLess(source.index('keep_filled_vessel(W, user)'), source.index('if (W.flammable)'))
            self.assertIn('pot_set = heat_small_pots()', source)

    def test_no_brazier_replaces_the_shared_fire(self):
        # A subtype copy of do_light() would light but never boil the pot.
        self.assertEqual(re.findall(r'^(/obj/structure/brazier\S*?)/(?:proc/)?do_light\(', FIRE, re.M), ['/obj/structure/brazier'])


if __name__ == '__main__':
    unittest.main()
