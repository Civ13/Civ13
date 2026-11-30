"""Source contracts for the field kitchen (code/modules/1713/field_kitchen.dm)."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SRC = (ROOT / 'code/modules/1713/field_kitchen.dm').read_text(encoding='utf-8')
POT = (ROOT / 'code/game/objects/structures/kitchen/pot.dm').read_text(encoding='utf-8')
MEALS = (ROOT / 'code/game/objects/structures/kitchen/cooked_meals.dm').read_text(encoding='utf-8')
NODES = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')


class FieldKitchenTest(unittest.TestCase):
    def test_pot_hooks(self):
        self.assertIn('var/ingredient_cap = 15', MEALS)
        self.assertIn('/obj/structure/pot/proc/meal_batch(count)\n\treturn 3', MEALS)
        self.assertIn('meal_portions = meal_batch(ingredients.len)', MEALS)
        self.assertIn('contents.len > ingredient_cap', MEALS)
        self.assertIn('if (contents.len >= ingredient_cap)', POT)
        self.assertNotIn('contents.len >= 15', POT)

    def test_bigger_batches_share_the_food(self):
        self.assertIn('return clamp(round(count / 5) * 3, 3, FIELD_KITCHEN_PORTIONS)', SRC)
        self.assertIn('ingredient_cap = FIELD_KITCHEN_INGREDIENTS', SRC)
        self.assertIn('reagents.maximum_volume = FIELD_KITCHEN_VOLUME', SRC)

    def test_firebox(self):
        self.assertIn('return (burning && fuel > 0) || ..()', SRC)
        self.assertIn('solid_fuel_value(I, hearth_fuel_rates)', SRC)
        self.assertIn('isflamesource(I) && !burning', SRC)
        self.assertIn('fuel -= max(0, world.time - last_burn) / 600', SRC)
        self.assertIn('var/tmp/last_burn', SRC)

    def test_wheeled_and_gated(self):
        self.assertIn('anchored = FALSE', SRC)
        self.assertIn('"/obj/structure/pot/field_kitchen" = "trench_warfare"', NODES)
        self.assertIn(',field kitchen,/obj/structure/pot/field_kitchen,', RECIPES)
        self.assertIn('#include "code\\modules\\1713\\field_kitchen.dm"', DME)

    def test_defines_undefined(self):
        for line in SRC.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], SRC)


if __name__ == '__main__':
    unittest.main()
