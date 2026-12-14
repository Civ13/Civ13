"""Offline wiring checks for civil defence (code/modules/1713/civil_defence.dm).

The native cases live in tests/civil_defence/probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/civil_defence/probe.dm 300
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/1713/civil_defence.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\civil_defence.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        gates = {
            '/obj/structure/air_raid_siren': 'mechanized_war',
            '/obj/structure/simple_door/key_door/anyone/blast_door': 'mechanized_war',
            '/obj/structure/multiz/ladder/shelter_hatch': 'mechanized_war',
            '/obj/item/civil_defence_rations': 'mechanized_war',
            '/obj/structure/air_filter': 'nuclear_power',
        }
        for path, node in gates.items():
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            self.assertEqual(len(re.findall(r'^RECIPE: [^,]+,[^,]+,%s,' % re.escape(path), recipes, re.M)), 1, path)
        # The stocked box is for maps and admins: it is never crafted.
        self.assertNotIn('civil_defence_rations/stocked', recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/civil_defence.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_civil_defence.py').exists())
        source = read(SOURCE)
        for state in ('air_raid_siren', 'air_raid_siren_on', 'blast_door', 'blast_door_open', 'shelter_hatch',
                      'shelter_hatch_open', 'air_filter', 'air_filter_on', 'ration_box'):
            self.assertIn('"%s"' % state, source)

    def test_hooks(self):
        self.assertIn('if (z == multiz_top_z() && !ground_storey_of(src) && !civil_defence_air_clean(src))',
                      read('code/game/mob/living/carbon/human/human_helpers.dm'))
        self.assertIn('if (ismob(T) && civil_defence_air_clean(T))', read('code/modules/1713/radiation.dm'))
        self.assertIn('if (civil_defence_gas_blocked(src, target))', read('code/modules/reagents/Chemistry-Holder.dm'))
        self.assertIn('istype(R.my_atom, /obj/effect/effect/smoke/chem)', read(SOURCE))
        self.assertIn('if (civil_defence_rations_keep(loc))', read('code/modules/reagents/reagent_containers/food.dm'))

    def test_hatch_on_storeys_hooks(self):
        # A land with no level below keeps its shelter under the hatch as a storey.
        source = read(SOURCE)
        cellars = read('code/modules/multiz/storey_cellars.dm')
        self.assertIn('/obj/structure/multiz/ladder/shelter_hatch/shelter_on_storeys()\n\treturn !multiz_level_below(z)', source)
        self.assertIn('if (!M.shelter_on_storeys())', cellars)
        self.assertIn('shelter_hatch_floor_dug(T, storey)', cellars)
        # The ladder under it is not a second /obj/structure/multiz: two on one tile delete each other.
        self.assertIn('\n/obj/structure/shelter_ladder\n', source)
        self.assertNotIn('/obj/structure/multiz/shelter_ladder', source)

    def test_siren_uses_radar_contacts_and_existing_sound(self):
        source = read(SOURCE)
        self.assertIn('R.radar_contacts()', source)
        self.assertIn("'sound/effects/siren.ogg'", source)
        self.assertTrue((ROOT / 'sound/effects/siren.ogg').exists())

    def test_no_nuclear_weapons_touched(self):
        source = read(SOURCE)
        self.assertNotIn('nuke_map', source)
        self.assertNotIn('nuclear_weapon', source)

    def test_runtime_stamps_are_tmp(self):
        source = read(SOURCE)
        for stamp in ('next_wail', 'next_warning'):
            self.assertIn('var/tmp/%s' % stamp, source)

    def test_defines_undefined(self):
        source = read(SOURCE)
        for name in re.findall(r'^#define (\w+)', source, re.M):
            self.assertIn('#undef %s' % name, source)

    def test_no_spawn_or_world_loops(self):
        source = read(SOURCE)
        self.assertNotRegex(source, r'\bspawn\s*\(')
        self.assertNotRegex(source, r'\bin world\b')


if __name__ == '__main__':
    unittest.main()
