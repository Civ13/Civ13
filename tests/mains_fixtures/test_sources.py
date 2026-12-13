"""Household fixtures on the water mains: offline seam checks.

The native probe (probe.dm) checks the behaviour in a real build. These checks
keep the hooks from the fixture, aqueduct and sewer code to mains_fixtures.dm.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


CODE = read('code/modules/1713/mains_fixtures.dm')
CLOSET = read('code/game/objects/structures/watercloset.dm')
SEWERS = read('code/modules/1713/sewers.dm')
AQUEDUCTS = read('code/modules/1713/aqueducts.dm')
STATION = read('code/modules/1713/station_water.dm')
DRAINS = read('code/modules/1713/floor_drains.dm')
BATHING = read('code/modules/1713/bathing.dm')
PISS = read('code/game/mob/living/carbon/human/shit_piss.dm')


class MainsFixtures(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\mains_fixtures.dm"', read('civ13.dme'))

    def test_only_settlement_maps(self):
        self.assertIn('/proc/mains_apply()\n\treturn sewers_apply()', CODE)
        self.assertIn('return mains_apply() && is_mains_fixture()', CODE)

    def test_which_fixtures(self):
        self.assertIn('return type == /obj/structure/sink || type == /obj/structure/sink/kitchen', CODE)
        for path in ('/obj/structure/toilet/pit_latrine\n\twater_capacity = 0', '/obj/structure/toilet/outhouse\n\twater_capacity = 0'):
            self.assertIn(path, CODE)
        self.assertIn('return water_capacity > 0 && is_plumbed()', CODE)

    def test_supply_hooks(self):
        self.assertIn('return S.mains_aqueduct_feed(P.foul)', AQUEDUCTS)
        self.assertIn('if (is_mains_fixture())\n\t\tstation_water_cue(FALSE)\n\t\treturn null', STATION)
        refill = CLOSET.split('/obj/structure/sink/proc/refill()', 1)[1].split('spawn(60)', 1)[0]
        self.assertIn('if (on_mains())', refill)
        self.assertIn('return', refill)

    def test_use_hooks(self):
        self.assertIn('if (!mains_draw(water_per_use))', SEWERS)
        self.assertEqual(CLOSET.count('mains_sink_wash()'), 2)
        self.assertIn('mains_sink_drink()', CLOSET)
        self.assertIn('if (!shower_mains_tick())', CLOSET)
        self.assertIn('!shower_start_water(M)', BATHING)
        self.assertIn('U.urinal_used(urine)', PISS)
        self.assertIn('T.mains_half_flush(urine)', PISS)

    def test_drain_hooks(self):
        self.assertIn('/proc/sewer_carry_waste(atom/entry, foul = TRUE)', SEWERS)
        self.assertIn('if (!sewer_carry_waste(src, FALSE))', CODE)
        self.assertIn('mains_discharge(water_per_use, FALSE)', DRAINS)

    def test_defines_undefined(self):
        for line in CODE.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], CODE)


if __name__ == '__main__':
    unittest.main()
