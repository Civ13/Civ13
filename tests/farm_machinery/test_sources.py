"""Offline wiring checks for farm machinery (code/modules/1713/farm_machinery.dm).

The native probe (probe.dm, run with tests/ecology_spawning/run_linux.py)
checks the swaths, the seed drill, the reaping machine, the scythe sweep, the
gang plough and the combine against real fields and crops.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\farm_machinery.dm"', read('civ13.dme'))

    def test_recipes_and_research(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        nodes = read('code/modules/research_tree/research_node.dm')
        for path, node in (
            ('/obj/item/weapon/material/scythe/old', 'iron_tools'),
            ('/obj/structure/closet/crate/cart/seed_drill', 'advanced_agriculture'),
            ('/obj/structure/closet/crate/cart/reaper', 'advanced_agriculture'),
            ('/obj/structure/closet/crate/rover_trailer/gang_plough', 'automobiles'),
            ('/obj/structure/closet/crate/rover_trailer/combine', 'power_tools'),
        ):
            self.assertIn(',' + path + ',', recipes)
            self.assertIn('"%s" = "%s"' % (path, node), nodes)

    def test_animal_implements_need_a_hitch_and_a_closed_box(self):
        module = read('code/modules/1713/farm_machinery.dm')
        drill = module[module.index('/obj/structure/closet/crate/cart/seed_drill/proc/drill(d)'):]
        drill = drill[:drill.index('\n// ')]
        self.assertIn('if (opened || !hitched_to)', drill)
        self.assertIn('S.planting_error(T)', module)
        self.assertIn('S = seed_for(T)\n\t\tif (!S)\n\t\t\tcontinue', drill)
        reaper = module[module.index('/obj/structure/closet/crate/cart/reaper/follow_leader'):]
        reaper = reaper[:reaper.index('\n// ')]
        self.assertIn('!opened && hitched_to', reaper)

    def test_machines_never_take_trees_or_unripe_crops(self):
        module = read('code/modules/1713/farm_machinery.dm')
        reapable = module[module.index('/proc/farm_reapable'):]
        reapable = reapable[:reapable.index('\n// ')]
        self.assertIn('/obj/structure/farming/plant/tree', reapable)
        self.assertIn('P.readyHarvest()', reapable)

    def test_no_new_prompts_or_spawns(self):
        module = read('code/modules/1713/farm_machinery.dm')
        self.assertNotIn('spawn(', module)
        self.assertNotIn('input(', module)

    def test_sprites_exist(self):
        self.assertTrue((ROOT / 'icons/obj/farm_implements.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_farm_implements.py').exists())


if __name__ == '__main__':
    unittest.main()
