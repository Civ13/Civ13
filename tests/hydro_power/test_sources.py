"""Offline wiring checks for hydroelectric dams
(code/modules/1713/machinery/hydro_power.dm).

The native cases live in tests/river_flow/hydro_probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/river_flow/hydro_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\machinery\\hydro_power.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path in ('/obj/structure/civ_generator/hydro_turbine', '/obj/structure/hydro_dam', '/obj/structure/hydro_dam/spillway'):
            self.assertIn('"%s" = "electricity"' % path, nodes)
            self.assertIn(',%s,' % path, recipes)
        self.assertIn('RECIPE: /material/steel/,hydroelectric turbine,', recipes)
        self.assertIn('RECIPE: /material/concrete/,concrete dam block,', recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/hydro_power.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_hydro_power.py').exists())

    def test_hooks(self):
        renewable = read('code/modules/1713/machinery/renewable_generation.dm')
        self.assertIn('if (!river_built_path(result_type))', renewable)
        self.assertIn('hydro_dam_at(user.loc)', renewable)
        self.assertIn('if (river_built_path(O.type))', read('code/game/objects/items/stacks/stack.dm'))
        self.assertIn('if (river_built_path(path) ||', read('code/game/objects/items/stacks/craft_guards.dm'))
        self.assertIn('for (var/obj/structure/hydro_dam/HD in src.contents)', read('code/game/turfs/floor_types.dm'))

    def test_turbine_is_a_generator(self):
        source = read('code/modules/1713/machinery/hydro_power.dm')
        self.assertIn('/obj/structure/civ_generator/hydro_turbine\n', source)
        self.assertIn('min_age = 6', source)
        self.assertIn('/obj/structure/civ_generator/hydro_turbine/proc/tripped()', source)


if __name__ == '__main__':
    unittest.main()
