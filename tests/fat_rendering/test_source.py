"""Rendering animal fat: source contracts. Behaviour is in probe.dm:

    python3 tests/fat_rendering/test_source.py
    python3 tests/ecology_spawning/run_linux.py . tests/fat_rendering/probe.dm
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class FatRenderingSource(unittest.TestCase):
    def test_kettle_is_built_and_researched(self):
        self.assertIn('#include "code\\modules\\1713\\rendering_kettle.dm"', read('civ13.dme'))
        recipes = read('config/crafting/material_recipes_global.txt')
        for metal in ('iron', 'copper'):
            with self.subTest(metal=metal):
                self.assertRegex(recipes, r'(?m)^RECIPE: /material/' + metal + r'/,rendering kettle,/obj/structure/reagent_dispensers/rendering_kettle,')
        self.assertIn('"/obj/structure/reagent_dispensers/rendering_kettle" = "pottery_storage"', read('code/modules/research_tree/research_node.dm'))

    def test_kettle_yield_matches_a_pot_on_a_fire(self):
        # A pot on a campfire turns 2 lard into 1 fat oil; the kettle must not beat it.
        oven = read('code/game/objects/structures/kitchen/oven.dm')
        self.assertIn('I.reagents.add_reagent("fat_oil", lard_amnt/2)', oven)
        kettle = read('code/modules/1713/rendering_kettle.dm')
        self.assertIn('reagents.add_reagent("fat_oil", rendered / 2)', kettle)
        # Lard goes in by hand, never through trans_id_to, which needs an open container
        # and would destroy the lard on a closed one.
        self.assertNotIn('trans_id_to', kettle)

    def test_kettle_uses_existing_art(self):
        kettle = read('code/modules/1713/rendering_kettle.dm')
        for state in set(re.findall(r'"(oil_pot\d)"', kettle)):
            with self.subTest(state=state):
                self.assertIn(state, read('code/modules/1713/siege/boiling_oil.dm'))

    def test_rendered_fat_dips_tallow_candles_first(self):
        glass = read('code/modules/reagents/reagent_containers/glass.dm')
        rope = glass.split('/proc/dip_candle(', 1)[1].split('/proc/barrel_powder_reagent', 1)[0]
        self.assertLess(rope.index('get_reagent_amount("fat_oil") >= 5'), rope.index('get_reagent_amount("lard") >= 5'))
        self.assertIn('candle_type = /obj/item/weapon/flame/candle/lard/tallow', rope)
        self.assertIn('candle_type = /obj/item/weapon/flame/candle/lard\n', rope)

    def test_tallow_soap_reaction(self):
        recipes = read('code/modules/reagents/Chemistry-Recipes.dm')
        block = recipes.split('/datum/chemical_reaction/tallow_soap\n', 1)[1].split('\n/datum/chemical_reaction/plain_soap', 1)[0]
        self.assertIn('required_reagents = list("fat_oil" = 10, "lye" = 2)', block)
        self.assertIn('new /obj/item/weapon/soap/lard(location)', block)


if __name__ == '__main__':
    unittest.main()
