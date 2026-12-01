"""Spinning wheel, spinning jenny and cotton gin: source contract checks.

    python3 tests/spinning/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/spinning/probe.dm
"""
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
        hopper = read('code/modules/1713/hopper_machines.dm')
        self.assertIn('"cotton yarn" = list(/obj/item/stack/yarn/cotton, /obj/item/stack/material/cloth, 2)', hopper)
        self.assertIn('pair.len >= 3 ? pair[3] : 1', hopper)

    def test_raw_fibre_still_weaves(self):
        production = read('code/modules/1713/production.dm')
        self.assertIn('istype(W, /obj/item/stack/material/cotton) || istype(W, /obj/item/stack/material/rettedfabric)', production)

    def test_sprites_have_their_generator(self):
        self.assertTrue((ROOT / 'icons/obj/spinning.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_spinning.py').exists())


if __name__ == '__main__':
    unittest.main()
