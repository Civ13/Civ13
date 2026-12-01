"""Horse artillery limbers: source contract checks.

    python3 tests/limber/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/limber/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class LimberSource(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\limber.dm"', read('civ13.dme'))

    def test_is_a_hitchable_cart(self):
        text = read('code/modules/1713/limber.dm')
        self.assertIn('/obj/structure/closet/crate/cart/limber\n', text)
        # It never opens, so the gun in its contents is never dumped.
        self.assertIn('/obj/structure/closet/crate/cart/limber/open()\n\treturn FALSE', text)
        # The gun is found in contents, never held in a saved reference.
        self.assertIn('locate(/obj/structure/cannon) in contents', text)
        self.assertNotIn('var/obj/structure/cannon/', text.split('/obj/structure/closet/crate/cart/limber\n', 1)[1].split('\n/', 1)[0])

    def test_gate_recipe_and_sprites(self):
        self.assertIn('"/obj/structure/closet/crate/cart/limber" = "cannon"', read('code/modules/research_tree/research_node.dm'))
        self.assertIn(',gun limber,/obj/structure/closet/crate/cart/limber,', read('config/crafting/material_recipes_global.txt'))
        self.assertTrue((ROOT / 'icons/obj/limber.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_limber.py').exists())


if __name__ == '__main__':
    unittest.main()
