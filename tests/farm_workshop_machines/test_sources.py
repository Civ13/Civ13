"""Offline wiring checks for the sewing and threshing machines
(code/modules/1713/farm_workshop_machines.dm).

The native cases live in tests/farm_workshop_machines/probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/farm_workshop_machines/probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE_PATH = 'code/modules/1713/farm_workshop_machines.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\farm_workshop_machines.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, node in (('/obj/structure/workshop_machine/sewing_machine', 'ready_made'),
                           ('/obj/structure/workshop_machine/hopper/threshing_machine', 'advanced_agriculture')):
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            self.assertIn(',%s,' % path, recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/farm_machines.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_farm_machines.py').exists())

    def test_tailoring_hook(self):
        # Every tailoring wait goes through the sewing machine hook, after the trade scaling.
        dress = read('code/modules/1713/dressmaking.dm')
        self.assertIn('return tailoring_machine_wait(user, trade_time(user, delay, "tailor"), src)', dress)
        source = read(SOURCE_PATH)
        self.assertIn('/proc/tailoring_machine_wait(mob/living/human/user, delay, atom/target)', source)
        self.assertIn('return do_after(user, delay, target)', source)

    def test_thresher_is_a_driven_hopper(self):
        source = read(SOURCE_PATH)
        self.assertIn('/obj/structure/workshop_machine/hopper/threshing_machine\n', source)
        self.assertIn('mechanical_drive_factor(src, FALSE) >= 1', source)
        self.assertIn('new /obj/item/stack/material/straw(T, THRESHER_STRAW, FALSE)', source)

    def test_no_new_spawn_or_world_loops(self):
        source = read(SOURCE_PATH)
        self.assertNotIn('spawn(', source)
        self.assertNotIn(' in world', source)
        for define in ('SEWING_MACHINE_FACTOR', 'SEWING_MEND_TIME', 'THRESHER_SEEDS', 'THRESHER_STRAW'):
            self.assertIn('#undef ' + define, source)


if __name__ == '__main__':
    unittest.main()
