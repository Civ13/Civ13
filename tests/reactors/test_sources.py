"""Offline wiring checks for fission reactors and their fuel cycle
(code/modules/1713/machinery/reactors.dm and reactor_fuel.dm).

The native cases live in tests/reactors/reactor_probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/reactors/reactor_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\1713\\machinery\\reactors.dm"', dme)
        self.assertIn('#include "code\\modules\\1713\\machinery\\reactor_fuel.dm"', dme)

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('new /datum/research_node("atomic_piles"', nodes)
        for path in ('/obj/structure/reactor_core/graphite_pile', '/obj/structure/uranium_mill',
                     '/obj/structure/fuel_fabrication_bench', '/obj/structure/spent_fuel_pool',
                     '/obj/structure/closet/crate/lead/dry_cask'):
            self.assertIn('"%s" = "atomic_piles"' % path, nodes)
            self.assertIn(',%s,' % path, recipes)
        self.assertIn('"atomic_piles" = "natural_science"', read('code/modules/research_tree/scholarship.dm'))

    def test_power_station_reactors(self):
        self.assertIn('#include "code\\modules\\1713\\machinery\\reactor_types.dm"', read('civ13.dme'))
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, node in (('/obj/structure/reactor_core/gas_cooled', 'gas_cooled_reactors'),
                           ('/obj/structure/reactor_core/heavy_water', 'heavy_water_reactors'),
                           ('/obj/structure/heavy_water_plant', 'heavy_water_reactors')):
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            self.assertIn(',%s,' % path, recipes)
        script = read('tests/sprites/create_reactors.py')
        for state in ('magnox_reactor_on', 'candu_reactor_entombed', 'heavy_water_plant_on',
                      'magnox_element_spent', 'candu_bundle_spent', 'heavy_water'):
            self.assertIn(state, script)

    def test_light_water_and_enrichment(self):
        self.assertIn('#include "code\\modules\\1713\\machinery\\reactor_lwr.dm"', read('civ13.dme'))
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path in ('/obj/structure/reactor_core/light_water', '/obj/structure/steam_boiler/steam_generator',
                     '/obj/structure/conversion_plant', '/obj/structure/centrifuge_cascade'):
            self.assertIn('"%s" = "nuclear_power"' % path, nodes)
            self.assertIn(',%s,' % path, recipes)
        self.assertIn('list("electricity","alloys","atomic_piles"), 7', nodes)
        lwr = read('code/modules/1713/machinery/reactor_lwr.dm')
        self.assertIn('reactor grade and cannot go higher', lwr)

    def test_old_reactor_retired(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertNotIn(',/obj/structure/civ_generator/nuclear,', recipes)
        self.assertNotIn(',/obj/structure/reactor_fuel_processor,', recipes)
        # Saved worlds may still hold one, so the types stay.
        self.assertIn('/obj/structure/civ_generator/nuclear\n', read('code/modules/1713/machinery/nuclear_generation.dm'))
        demo = read('code/modules/research_tree/demonstrations.dm')
        self.assertIn('typesof_in_range(H, /obj/structure/reactor_core)', demo)

    def test_research_reactor_and_isotopes(self):
        self.assertIn('#include "code\\modules\\1713\\machinery\\reactor_research.dm"', read('civ13.dme'))
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path in ('/obj/structure/reactor_core/research', '/obj/item/irradiation_capsule'):
            self.assertIn('"%s" = "research_reactors"' % path, nodes)
            self.assertIn(',%s,' % path, recipes)
        self.assertIn('/obj/item/isotope_heat_source', read('code/modules/space/orbit_station.dm'))
        self.assertIn('\tirradiate(seconds)', read('code/modules/1713/machinery/reactors.dm'))

    def test_compact_and_naval(self):
        self.assertIn('#include "code\\modules\\1713\\machinery\\reactor_compact.dm"', read('civ13.dme'))
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path in ('/obj/structure/reactor_core/compact', '/obj/structure/engine/external/steam/nuclear'):
            self.assertIn('"%s" = "compact_reactors"' % path, nodes)
            self.assertIn(',%s,' % path, recipes)
        self.assertIn('"EN" = list("name" = "naval reactor plant"', read('code/modules/naval/ship_draught.dm'))
        self.assertIn('"EN"', read('code/modules/naval/draught_part_help.dm'))
        self.assertTrue((ROOT / 'icons/ship_designer/piece_EN.png').exists())

    def test_no_reprocessing(self):
        text = (read('code/modules/1713/machinery/reactors.dm') + read('code/modules/1713/machinery/reactor_fuel.dm') + read('code/modules/1713/machinery/reactor_types.dm') + read('code/modules/1713/machinery/reactor_lwr.dm') + read('code/modules/1713/machinery/reactor_research.dm') + read('code/modules/1713/machinery/reactor_compact.dm')).lower()
        self.assertNotIn('plutonium', text.replace('there is no reprocessing', ''))
        self.assertIn('no reprocessing', text)

    def test_fuel_burns_only_while_running(self):
        core = read('code/modules/1713/machinery/reactors.dm')
        self.assertIn('min(REACTOR_MAX_STEP, (world.time - last_settle) / 10)', core)
        self.assertIn('"last_settle"', core)

    def test_art_present(self):
        dmi = (ROOT / 'icons/obj/reactors.dmi').read_bytes()
        self.assertTrue(dmi.startswith(b'\x89PNG'))
        script = read('tests/sprites/create_reactors.py')
        for state in ('graphite_pile', 'graphite_pile_on', 'graphite_pile_melted', 'graphite_pile_entombed',
                      'uranium_mill', 'fuel_bench', 'fuel_pool', 'fuel_pool_full', 'dry_cask', 'dry_cask_open',
                      'debris', 'fuel_slug', 'fuel_slug_spent', 'yellowcake', 'waste'):
            self.assertIn(state, script)


if __name__ == '__main__':
    unittest.main()
