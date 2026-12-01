"""Offline wiring checks for the Green Revolution
(code/modules/1713/green_revolution.dm).

The native cases live in tests/green_revolution/probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/green_revolution/probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/1713/green_revolution.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\green_revolution.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        gates = {
            '/obj/item/weapon/reagent_containers/glass/fertilizer_sack': 'soil_science',
            '/obj/item/weapon/reagent_containers/glass/farm_chemical/herbicide': 'soil_science',
            '/obj/item/weapon/reagent_containers/glass/farm_chemical/pesticide': 'crop_breeding',
            '/obj/item/weapon/reagent_containers/glass/farm_chemical/sprayer': 'crop_breeding',
            '/obj/item/crop_duster_hopper': 'crop_breeding',
        }
        for path, node in gates.items():
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            rows = [line for line in recipes.splitlines() if line.startswith('RECIPE: ') and (',%s,' % path) in line]
            self.assertEqual(len(rows), 1, path)
            self.assertEqual(len(rows[0].split(',')), 13, path)

    def test_chemistry(self):
        source = read(SOURCE)
        for reagent in ('pesticide', 'herbicide', 'synthetic_fertilizer'):
            self.assertIn('id = "%s"' % reagent, source)
            self.assertIn('result = "%s"' % reagent, source)
        self.assertIn('required_reagents = list("ammonia" = 1, "nitric_acid" = 1)', source)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/farm_machines.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_farm_machines.py').exists())
        source = read(SOURCE)
        for state in ('pesticide_sprayer', 'pesticide_jug', 'herbicide_jug', 'fertilizer_sack', 'crop_duster_hopper'):
            self.assertIn('icon_state = "%s"' % state, source)

    def test_hooks(self):
        nests = read('code/modules/ecology/mouse_nests.dm')
        self.assertIn('!P.pest_proof && P.readyHarvest()', nests)
        self.assertIn('if (vstatic || pest_proof || !readyHarvest())', nests)
        arming = read('code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_arming.dm')
        self.assertIn('istype(I, /obj/item/crop_duster_hopper)', arming)
        self.assertIn('if (pest_proof)', read('code/game/objects/farming.dm'))

    def test_hopper_is_bounded(self):
        source = read(SOURCE)
        self.assertIn('#define CROP_DUST_PASSES 15', source)
        self.assertIn('if (flight_state != AIRCRAFT_LOW)', source)
        self.assertIn('return "Spray crops from the air, not the ground."', source)
        self.assertIn('verb/spray_crops_verb()', source)
        self.assertIn('var/tmp/spraying = FALSE', source)
        self.assertIn('addtimer(CALLBACK(src, PROC_REF(crop_dust_step)', source)
        self.assertNotIn('spawn(', source)
        self.assertNotIn('sleep(', source)

    def test_book_only_nodes_now_unlock_recipes(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        for node in ('soil_science', 'crop_breeding'):
            self.assertGreaterEqual(nodes.count('" = "%s",' % node), 2, node)


if __name__ == '__main__':
    unittest.main()
