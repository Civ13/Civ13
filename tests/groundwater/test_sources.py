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


class SaltGroundSources(unittest.TestCase):
    SALT = read('code/modules/1713/salt_ground.dm')

    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\salt_ground.dm"', read('civ13.dme'))

    def test_brine_replaces_water_not_adds(self):
        closet = read('code/game/objects/structures/watercloset.dm')
        self.assertIn('RG.reagents.add_reagent(watertype, dose - contaminant - brine_salt, accepted_amount = accepted)', closet)
        self.assertIn('var/transferred = contaminant + brine_salt + accepted["amount"]', closet)
        self.assertIn('RG.reagents.add_reagent(watertype, amount - brine_salt)', WELLS)

    def test_signs_and_rock(self):
        self.assertIn('salt_ground_examine(user)', WELLS)
        self.assertIn('salt_ground_at(T)', read('code/modules/1713/prospecting.dm'))
        rock = read('code/modules/multiz/storey_rock.dm')
        self.assertIn('.["rocksalt"] = salt_rock_chance(surface, depth)', rock)
        self.assertIn('if (!ispath(path, /obj/item/stack))', rock)

    def test_nothing_stored(self):
        self.assertNotIn('should_save = TRUE', self.SALT)
        self.assertIsNone(re.search(r'(?<![_\w])spawn\(', self.SALT))



class GeothermalGroundSources(unittest.TestCase):
    GEO = read('code/modules/1713/geothermal_ground.dm')

    def test_included_and_lazy(self):
        self.assertIn('#include "code\\modules\\1713\\geothermal_ground.dm"', read('civ13.dme'))
        self.assertIn('var/global/list/geothermal_heat_cache\n', self.GEO)
        self.assertIn('LAZYINITLIST(geothermal_heat_cache)', self.GEO)
        for define in ('GEOTHERMAL_CELL', 'GEOTHERMAL_SALT', 'GEOTHERMAL_STOREY_WARMTH', 'GEOTHERMAL_DEPTH_WARMTH',
                       'GEOTHERMAL_DEPTH_STOREYS', 'GEOTHERMAL_BATH_WARMTH'):
            self.assertIn('#undef ' + define, self.GEO)

    def test_hooks(self):
        self.assertIn('geothermal_wash(WH) // geothermal_ground.dm', read('code/game/objects/structures/watercloset.dm'))
        self.assertIn('var/hot = T ? geothermal_storey_warmth(T, storey) : 0', read('code/modules/1713/cool_cellars.dm'))
        self.assertIn('if (geothermal_heat_at(T) >= 2)', read('code/modules/1713/machinery/steam_stations.dm'))
        self.assertIn('geothermal_examine(user) // geothermal_ground.dm', WELLS)
        self.assertIn('length(R.turfs) ? R.turfs[1] : null', read('code/modules/1713/ground_heat.dm'))


if __name__ == '__main__':
    unittest.main()
