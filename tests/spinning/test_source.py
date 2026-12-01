"""Spinning wheel, spinning jenny and cotton gin: source contract checks.

    python3 tests/spinning/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/spinning/probe.dm
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class SpinningSource(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\spinning.dm"', read('civ13.dme'))

    def test_gates(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('"/obj/structure/spinning" = "tailoring"', nodes)
        self.assertIn('"/obj/structure/spinning/jenny" = "fine_garments"', nodes)
        self.assertIn('"/obj/structure/cotton_gin" = "fine_garments"', nodes)
        recipes = read('config/crafting/material_recipes_global.txt')
        for name in ('spinning wheel,/obj/structure/spinning,', 'spinning jenny,/obj/structure/spinning/jenny,', 'cotton gin,/obj/structure/cotton_gin,'):
            self.assertIn(name, recipes)

    def test_looms_weave_yarn_two_for_one(self):
        production = read('code/modules/1713/production.dm')
        self.assertIn('W.amount * loom_yield(W)', production)
        self.assertIn('istype(W, /obj/item/stack/yarn)', production)
        self.assertIn('produce(W, H, Y.cloth_type)', production)
        spinning = read('code/modules/1713/spinning.dm')
        self.assertIn('#define CLOTH_PER_SKEIN 2\n', spinning)
        self.assertIn('return istype(W, /obj/item/stack/yarn) ? CLOTH_PER_SKEIN : 1', spinning)
        self.assertIn('return list(yarn_type, initial(yarn.cloth_type), CLOTH_PER_SKEIN)', spinning)
        self.assertIn('var/cloth_type = /obj/item/stack/material/cloth\n', spinning)
        for yarn in ('cotton', 'linen', 'wool'):
            declaration = spinning.split(f'/obj/item/stack/yarn/{yarn}\n', 1)[1].split('\n/obj/', 1)[0]
            with self.subTest(yarn=yarn):
                if yarn == 'wool':
                    self.assertIn('cloth_type = /obj/item/stack/material/woolcloth\n', declaration)
                else:
                    self.assertNotIn('cloth_type =', declaration)

    def test_power_loom_keeps_exact_feed_types_and_legacy_feed_names(self):
        hopper = read('code/modules/1713/hopper_machines.dm')
        table = hopper.split('/proc/power_loom_yarns()\n', 1)[1].split('\n/obj/', 1)[0]
        expected = (
            ('cotton', 'list(/obj/item/stack/material/cotton, /obj/item/stack/material/cloth)'),
            ('retted fibre', 'list(/obj/item/stack/material/rettedfabric, /obj/item/stack/material/cloth)'),
            ('silk', 'list(/obj/item/stack/silk_thread, /obj/item/stack/material/silk)'),
            ('cotton yarn', 'spun_yarn_loom_recipe(/obj/item/stack/yarn/cotton)'),
            ('linen yarn', 'spun_yarn_loom_recipe(/obj/item/stack/yarn/linen)'),
            ('wool yarn', 'spun_yarn_loom_recipe(/obj/item/stack/yarn/wool)'),
        )
        self.assertEqual(tuple(re.findall(r'^\s*"([^"]+)" = (.+),$', table, re.MULTILINE)), expected)
        self.assertIn('if (I.type == pair[1])', hopper)
        self.assertIn('var/path = pair[2]', hopper)
        self.assertIn('pair.len >= 3 ? pair[3] : 1', hopper)
        self.assertIn('var/path = pair[1]', hopper)

    def test_raw_fibre_still_weaves(self):
        production = read('code/modules/1713/production.dm')
        self.assertIn('istype(W, /obj/item/stack/material/cotton) || istype(W, /obj/item/stack/material/rettedfabric)', production)

    def test_sprites_have_their_generator(self):
        self.assertTrue((ROOT / 'icons/obj/spinning.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_spinning.py').exists())


if __name__ == '__main__':
    unittest.main()
