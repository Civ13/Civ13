"""Offline source contracts for lye work. Gameplay behaviour is covered by the
native probe: python3 tests/ecology_spawning/run_linux.py . tests/lye_work/probe.dm 300
"""
from pathlib import Path
import re
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/1713/lye_work.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class LyeWorkSourceTests(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\lye_work.dm"', read('civ13.dme'))

    def test_defines_stay_in_the_file(self):
        source = read(SOURCE)
        self.assertEqual(sorted(re.findall(r'^#define (\w+)', source, re.M)), sorted(re.findall(r'^#undef (\w+)', source, re.M)))

    def test_vessel_hook_runs_before_grinding(self):
        glass = read('code/modules/reagents/reagent_containers/glass.dm')
        self.assertLess(glass.index('lye_work_attackby(W, user)'), glass.index('cornoil'))
        # Without water a vessel still presses corn and olives into oil for soap.
        self.assertIn('reagents.get_reagent_amount("water") <= 0', read(SOURCE))

    def test_pulp_boils_after_ash_becomes_lye(self):
        oven = read('code/game/objects/structures/kitchen/oven.dm')
        self.assertLess(oven.index('add_reagent("lye", ash_amnt/5)'), oven.index('boil_paper_pulp()'))

    def test_rows(self):
        rows = read('code/modules/1713/processing_recipes.dm')
        self.assertEqual(rows.count('processing_recipe("lye water", '), 6)
        self.assertEqual(rows.count('processing_recipe("paper pulp", '), 4)
        self.assertIn('snacks/rawpretzel, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/pretzel)',
                      read('code/game/objects/structures/kitchen/cooked_dishes.dm'))

    def test_cloth_hooks(self):
        self.assertIn('lye_hand_wash(src, cleaner, user)', read('code/modules/1713/laundry.dm'))
        water = read('code/modules/1713/station_water.dm')
        self.assertLess(water.index('load_retting_batch(M, user)'), water.index('quicken_with_lye()'))

    def test_every_food_has_a_sprite(self):
        data = (ROOT / 'icons/obj/food/lye_food.dmi').read_bytes()
        at = data.index(b'zTXtDescription\0\0') + len(b'zTXtDescription\0\0')
        states = re.findall(r'state = "(\w+)"', zlib.decompressobj().decompress(data[at:]).decode())
        used = re.findall(r"icon = 'icons/obj/food/lye_food.dmi'\n\ticon_state = \"(\w+)\"",
                          read(SOURCE) + read('code/game/objects/structures/kitchen/cooked_dishes.dm'))
        self.assertEqual(sorted(states), sorted(used))


if __name__ == '__main__':
    unittest.main()
