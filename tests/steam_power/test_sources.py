"""Offline wiring checks for boilers and steam lines
(code/modules/1713/machinery/steam_power.dm).

The native cases live in tests/steam_power/steam_probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/steam_power/steam_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\machinery\\steam_power.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, node in (('/obj/structure/steam_boiler', 'steam_power'),
                           ('/obj/structure/steam_boiler/water_tube', 'factories'),
                           ('/obj/structure/steam_condenser', 'steam_power')):
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            self.assertIn(',%s,' % path, recipes)

    def test_art_present(self):
        dmi = (ROOT / 'icons/obj/steam_power.dmi').read_bytes()
        for state in ('firetube_boiler', 'firetube_boiler_on', 'firetube_boiler_cracked',
                      'watertube_boiler', 'watertube_boiler_on', 'watertube_boiler_cracked', 'condenser'):
            self.assertTrue((ROOT / 'tests/sprites/create_steam_power.py').exists())
            self.assertIn(state, read('tests/sprites/create_steam_power.py'))
        self.assertTrue(dmi.startswith(b'\x89PNG'))

    def test_stations_wired(self):
        self.assertIn('#include "code\\modules\\1713\\machinery\\steam_stations.dm"', read('civ13.dme'))
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, node in (('/obj/structure/civ_generator/steam_turbine', 'electricity'),
                           ('/obj/structure/workshop_machine/mover/steam_turbine', 'electricity'),
                           ('/obj/structure/steam_condenser/cooling_tower', 'electricity'),
                           ('/obj/structure/heatsource/boiler_firebox', 'factories'),
                           ('/obj/structure/geothermal_well', 'electricity'),
                           ('/obj/structure/steam_boiler/supercritical', 'automation')):
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            self.assertIn(',%s,' % path, recipes)
        heat = read('code/modules/1713/machinery/engines/heatsource.dm')
        self.assertIn('fuel -= burn_rate', heat)
        stations = read('code/modules/1713/machinery/steam_stations.dm')
        self.assertIn('min_age = 5', stations)
        script = read('tests/sprites/create_steam_power.py')
        for state in ('turbo_alternator', 'steam_turbine', 'cooling_tower', 'furnace_open_on',
                      'geothermal_well', 'supercritical_boiler'):
            self.assertIn(state, script)

    def test_early_steam_wired(self):
        self.assertIn('#include "code\\modules\\1713\\machinery\\early_steam.dm"', read('civ13.dme'))
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path in ('/obj/structure/cellar_pump/steam/atmospheric', '/obj/structure/workshop_machine/mover/steam_engine/beam'):
            self.assertIn('"%s" = "blast_furnaces"' % path, nodes)
            self.assertIn(',%s,' % path, recipes)
        script = read('tests/sprites/create_steam_power.py')
        for state in ('atmospheric_engine', 'beam_engine'):
            self.assertIn(state, script)

    def test_engine_hooks(self):
        external = read('code/modules/1713/machinery/engines/external_combustion.dm')
        self.assertIn('external_heat_power(FALSE) > 0', external)
        self.assertIn('var/heat_power = external_heat_power()', external)
        contraptions = read('code/modules/1713/contraptions.dm')
        self.assertIn('if (fuel <= 0 && !boiler_feed())', contraptions)
        self.assertIn('key == "last_steam_draw"', contraptions)

    def test_no_offline_catch_up(self):
        source = read('code/modules/1713/machinery/steam_power.dm')
        self.assertIn('min(BOILER_MAX_STEP, (world.time - last_settle) / 10)', source)
        self.assertIn('last_settle = world.time\n\tprocessing_objects |= src', source)


if __name__ == '__main__':
    unittest.main()
