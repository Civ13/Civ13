"""Storeys in place of the upper building levels: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build:
roofs lay rooftops, lofts and stairs lift them, building on a rooftop makes it
a floor, roofs coming down drop them, the retired level refuses building, and
ladders and Climb Up reach the storeys. These checks keep the hooks in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


RETIRED = read('code/modules/multiz/storey_levels_retired.dm')
LEVELS = read('code/game/objects/building_levels.dm')
TILES = read('code/game/objects/tile_occupancy.dm')
BUILD = read('code/modules/multiz/storey_building.dm')
ROOFS = read('code/game/objects/roof_stuff.dm')
PIT = read('code/modules/multiz/pit_climbing.dm')
EDGE = read('code/modules/multiz/edge_climbing.dm')
GAIA = read('code/game/objects/map_metadata/nomads/nomads_gaia.dm')


class StoreyLevelsRetiredSources(unittest.TestCase):
    def test_included_after_migration(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\storey_upper_migration.dm'), dme.index('multiz\\storey_levels_retired.dm'))

    def test_gaia_builds_storeys(self):
        self.assertIn('storeys_replace_levels = TRUE', GAIA)
        self.assertIn('/obj/map_metadata/var/storeys_replace_levels = FALSE', RETIRED)

    def test_roofs_lay_rooftops(self):
        self.assertIn('storey_roof_top_lay(T)', LEVELS)
        self.assertIn('if (storeys_replace_levels())\n\t\treturn null', LEVELS)
        self.assertIn('storey_retired_level(T.z)', LEVELS)
        self.assertIn('storey_roof_top_drop(site)', ROOFS)

    def test_build_hooks(self):
        self.assertIn('storey_retired_level_build_refusal(T, new_type)', TILES)
        self.assertEqual(BUILD.count('storey_roof_top_fit(get_turf('), 2)
        self.assertEqual(BUILD.count('storey_loft_under_roof_top(T, up)'), 2)

    def test_ways_up(self):
        self.assertIn('storey_ledge_climb_applies(src)', PIT)
        self.assertIn('storey_ladder_stand(src, T, user)', EDGE)
        self.assertEqual(EDGE.count('storey_placed_ladder_refused(spot, why)'), 2)

    def test_no_spawn(self):
        self.assertNotIn('spawn(', RETIRED)


if __name__ == '__main__':
    unittest.main()
