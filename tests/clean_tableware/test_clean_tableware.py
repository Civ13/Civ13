"""Offline source contracts for clean tableware. Gameplay behaviour is covered by the
native probe: python3 tests/ecology_spawning/run_linux.py . tests/clean_tableware/probe.dm 300
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/1713/clean_tableware.dm'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


class CleanTablewareSourceTests(unittest.TestCase):
    def test_module_is_in_the_dme(self):
        self.assertIn('#include "code\\modules\\1713\\clean_tableware.dm"', read('civ13.dme'))

    def test_hooks_are_called(self):
        snacks = read('code/modules/reagents/reagent_containers/food/snacks.dm')
        for hook in ('serving_dish_path(bowl_type)', 'dirty_returned_dish(B)', 'served_dish_examine(user)',
                     'serve_on_dish(W, user)', 'utensil_scooped(U)'):
            self.assertIn(hook, snacks)
        self.assertEqual(read('code/game/objects/items/weapons/material/kitchen.dm').count('meal_bite_eaten(M)'), 2)
        self.assertIn('dirty_dish_hand_bite(H)', read('code/modules/1713/hygiene_work.dm'))
        self.assertIn('wash_tableware_in_water(C, user, src)', read('code/modules/naval/hull_ledger.dm'))
        self.assertIn('M.take_serving_dish(I)', read('code/game/objects/structures/kitchen/cooked_meals.dm'))
        self.assertIn('w_stew.take_serving_dish(I)', read('code/game/objects/structures/kitchen/pot.dm'))

    def test_washes_clear_the_mark(self):
        source = read('code/modules/1713/clean_tableware.dm')
        for kind in ('/obj/item/kitchen', '/obj/item/trash/tray', '/obj/item/weapon/material/kitchen/utensil',
                     '/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl'):
            self.assertRegex(source, r'(?m)^%s/clean_blood\(\)\n\t\. = \.\.\(\)\n\tdirty_dish = FALSE' % re.escape(kind))

    def test_clay_bowl_is_a_dish(self):
        source = read('code/modules/1713/clean_tableware.dm')
        bowl = '/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl'
        self.assertRegex(source, r'(?m)^/proc/serving_dish_path\(path\)\n\treturn .*ispath\(path, %s\)$' % re.escape(bowl))
        self.assertRegex(source, r'(?m)^%s/is_tableware\(\)\n\treturn TRUE$' % re.escape(bowl))
        self.assertRegex(source, r'(?m)^%s/examine\(mob/user\)\n\t\. = \.\.\(\)\n\ttableware_examine\(user\)$' % re.escape(bowl))
        # A bowl with drink in it is still a vessel, and a sink washes a dirty one before filling it.
        serve = source[source.index('/proc/serve_on_dish('):source.index('/proc/dirty_returned_dish(')]
        self.assertLess(serve.index('if (W.reagents && W.reagents.total_volume)'), serve.index('if (trash)'))
        self.assertIn('RG.is_open_container() && !(RG.dirty_dish && RG.is_tableware()) && do_after(',
                      read('code/game/objects/structures/watercloset.dm'))

    def test_balance_numbers(self):
        source = SOURCE.read_text(encoding='utf-8')
        self.assertIn('#define CLEAN_MEAL_MOOD 3', source)
        self.assertIn('#define CLEAN_MEAL_WAIT 12000', source)
        self.assertIn('#define DIRTY_DISH_POISON_CHANCE 5', source)

    def test_local_defines_are_undefined(self):
        source = SOURCE.read_text(encoding='utf-8')
        for name in re.findall(r'(?m)^#define (\w+)', source):
            self.assertIn('#undef %s' % name, source)

    def test_utensil_scoop_caches_tmp_metadata_clears_and_runs_bite_effects(self):
        snacks = read('code/modules/reagents/reagent_containers/food/snacks.dm')
        scoop = snacks[snacks.index('/obj/item/weapon/reagent_containers/food/snacks/attackby('):]
        scoop = scoop[:scoop.index('\n/obj/')]
        for field in (
            'U.loaded_satisfaction', 'U.loaded_biteamount', 'U.loaded_raw', 'U.loaded_radiation',
            'U.loaded_shellfish', 'U.loaded_source_type', 'U.loaded_value', 'U.loaded_nutrients',
            'U.loaded_diet_flavours', 'U.loaded_is_prepared', 'U.loaded_meal_quality', 'U.loaded_meal_credit',
        ):
            self.assertIn(field, scoop)
        self.assertLess(scoop.index('U.loaded_meal_credit'), scoop.index('if (!reagents.total_volume)'))
        self.assertIn('PM.meal_reward_food = max(0, PM.meal_reward_food - food_scooped)', scoop)

        kitchen = read('code/game/objects/items/weapons/material/kitchen.dm')
        utensil_decl = kitchen[kitchen.index('/obj/item/weapon/material/kitchen/utensil\n'):kitchen.index('/obj/item/weapon/material/kitchen/utensil/on_reagent_change(')]
        for tmp_var in (
            'var/tmp/loaded_satisfaction', 'var/tmp/loaded_biteamount', 'var/tmp/loaded_raw',
            'var/tmp/loaded_radiation', 'var/tmp/loaded_shellfish', 'var/tmp/loaded_source_type',
            'var/tmp/loaded_value', 'var/tmp/loaded_nutrients', 'var/tmp/list/loaded_diet_flavours',
            'var/tmp/loaded_is_prepared', 'var/tmp/loaded_meal_quality', 'var/tmp/loaded_meal_credit',
        ):
            self.assertIn(tmp_var, utensil_decl)

        reset = kitchen[kitchen.index('/obj/item/weapon/material/kitchen/utensil/on_reagent_change('):kitchen.index('/obj/item/weapon/material/kitchen/utensil/proc/utensil_capture_bite(')]
        for cleared in (
            'loaded_satisfaction = 0', 'loaded_biteamount = 0', 'loaded_raw = FALSE',
            'loaded_radiation = 0', 'loaded_shellfish = FALSE', 'loaded_source_type = null',
            'loaded_value = 0', 'loaded_nutrients = null', 'loaded_diet_flavours = null',
            'loaded_is_prepared = FALSE', 'loaded_meal_quality = 0', 'loaded_meal_credit = 0',
        ):
            self.assertIn(cleared, reset)

        attack = kitchen[kitchen.index('/obj/item/weapon/material/kitchen/utensil/attack('):kitchen.index('/obj/item/weapon/material/kitchen/utensil/fork')]
        self.assertEqual(attack.count('utensil_capture_bite(M)'), 2)
        self.assertEqual(attack.count('utensil_consume_effects(M, user, bite, swallowed)'), 2)


if __name__ == '__main__':
    unittest.main()
