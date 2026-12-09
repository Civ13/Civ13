"""Groundwater basins: offline seam checks.

The native probe (probe.dm) draws, refills and reads a basin. These checks
keep the hooks in place: dug wells and springs draw on the basin, a drawn
basin sinks the water table, the auger reports it, and nothing ticks.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


BASINS = read('code/modules/1713/groundwater_basins.dm')
WELLS = read('code/modules/1713/dug_wells.dm')


class GroundwaterSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\groundwater_basins.dm"', read('civ13.dme'))

    def test_nothing_ticks(self):
        self.assertIsNone(re.search(r'(?<![_\w])spawn\(', BASINS))
        self.assertNotIn('/process()', BASINS)
        self.assertNotIn('in world', BASINS)

    def test_wells_and_springs_draw(self):
        self.assertIn('volume += groundwater_draw(get_turf(src), seeped)', WELLS)
        self.assertIn('. += groundwater_drawdown_at(T)', WELLS)
        self.assertIn('groundwater_spring_examine(user)', WELLS)
        closet = read('code/game/objects/structures/watercloset.dm')
        self.assertIn('volume += ground_spring_flow(10)', closet)

    def test_auger_reports(self):
        self.assertIn('groundwater_text(T)', read('code/modules/1713/prospecting.dm'))

    def test_continents_only(self):
        self.assertIn('return land_oil_enabled()', BASINS)


if __name__ == '__main__':
    unittest.main()
