"""Held recipe browser checks: real client script plus source action contracts.

This does not simulate native Topic delivery, paid crafting, or Dream Seeker.
"""
from pathlib import Path
import hashlib
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/game/objects/items/stacks/stack.dm').read_text()
MENU = SOURCE.split('/obj/item/stack/proc/list_recipes(', 1)[1].split('// Custom qdel', 1)[0]


class HeldCraftingMenu(unittest.TestCase):
    def test_client_behaviors(self):
        result = subprocess.run(['node', 'tests/held_crafting_menu/menu.test.cjs'], cwd=ROOT,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('PASS:', result.stdout)

    def test_category_and_leaf_ids_are_not_filtered_indices(self):
        self.assertIn('for (var/i=1;i<=recipes.len;i++)', MENU)
        self.assertIn('for (var/j=1;j<=srl.recipes.len;j++)', MENU)
        self.assertIn('"sublist" = i, "index" = j', MENU)
        self.assertIn('"sublist" = "", "index" = i', MENU)
        self.assertIn('var/action = "byond://?src=\\ref[src];sublist=[sublist];make=[index]"', MENU)
        self.assertIn("value='[action];multiplier=[n]'", MENU)
        self.assertIn("href='[action];multiplier=1'", MENU)

    def test_lock_and_cost_hints_survive(self):
        self.assertIn('crafting_recipe_manual_hint(user, "[R.result_type]")', MENU)
        self.assertIn('if (manual_hint)', MENU)
        self.assertIn('else if (max_multiplier < 1)', MENU)
        self.assertIn('html_encode(manual_hint)', MENU)
        self.assertIn('html_encode(cost)', MENU)
        self.assertIn('html_encode(details)', MENU)
        self.assertIn('Not enough material', MENU)

    def test_makeable_filter_marks_rows_and_never_crafts(self):
        self.assertIn('var/makeable = recipe_makeable_now(user, R)', MENU)
        self.assertIn("data-makeable='[makeable ? 1 : 0]'", MENU)
        self.assertIn("id='craft-makeable' type='checkbox'", MENU)
        self.assertIn('user.craft_makeable_only()', MENU)
        helper = (ROOT / 'code/game/objects/items/stacks/stack_makeable.dm').read_text()
        check = helper.split('/obj/item/stack/proc/recipe_makeable_now(', 1)[1].split('/mob/proc/', 1)[0]
        # The filter reads state only; produce_recipe still owns admission.
        for action in ('produce_recipe(', '.use(', 'new R.result_type', 'consume', 'to_chat('):
            self.assertNotIn(action, check)
        for gate in ('crafting_recipe_manual_hint(', 'crafting_recipe_allowed(', 'amount < R.req_amount',
                     'carving.valid()', 'joinery.valid()', 'press.valid()', 'payment.valid()'):
            self.assertIn(gate, check)
        self.assertIn('"craft_makeable_only"', (ROOT / 'code/modules/client/preferencesSQLite/preferences_saving&loading&del.dm').read_text())

    def test_read_only_presentation_and_escaped_text(self):
        for action in ('produce_recipe(', 'use(', 'new R.result_type', 'recipes.Cut(', 'recipes.Remove('):
            self.assertNotIn(action, MENU)
        for field in ('srl.title', 'title', 'category', '"[R.title] [category]"'):
            self.assertIn('html_encode(' + field + ')', MENU)
        self.assertIn("browse_rsc('code/js/stack_crafting.js'", MENU)
        self.assertIn("<!DOCTYPE html><html><head><meta http-equiv='X-UA-Compatible' content='IE=edge'>", MENU)

    def test_normal_modern_window_lists_accessible_nearby_stacks(self):
        self.assertIn('if (crafting_window_shown(user, reach = TRUE))', MENU)
        stack_access = SOURCE.split('/obj/item/stack/proc/crafting_stack_accessible(', 1)[1].split('\n/', 1)[0]
        self.assertIn('craft_nearby_loose_item(H, src)', stack_access)
        window = (ROOT / 'code/game/objects/items/stacks/crafting_window.dm').read_text()
        self.assertIn('viewer.crafting_stacks_within_reach()', window)
        self.assertIn('craft_needs_refusal(viewer, R, 1, S)', window)
        makeable = (ROOT / 'code/game/objects/items/stacks/stack_makeable.dm').read_text()
        self.assertIn('if (craft_needs_refusal(H, R, 1, src))', makeable)

    def test_nearby_stack_is_rechecked_before_payment(self):
        craft = SOURCE.split('/obj/item/stack/proc/produce_recipe(', 1)[1].split('\n/obj/item/stack', 1)[0]
        late = craft[craft.index('if (!do_after(user, buildtime, ship_craft = ship_craft)'):]
        first_guard = late.index('if (recheck_source && !crafting_stack_accessible(H))')
        self.assertLess(first_guard, late.index('drill_steel.use(20)'))
        self.assertLess(late.rindex('if (recheck_source && !crafting_stack_accessible(H))'), late.index('if (use(required,'))
        self.assertIn('secondary_refund(H)', late[first_guard:late.index('var/late_refusal')])

    def test_authoritative_topic_body_unchanged(self):
        topic = SOURCE.split('/obj/item/stack/Topic(href, href_list)', 1)[1].split('// The normal menu', 1)[0]
        # Narrow frozen contract, not a whole-file pin: the UI cannot replace
        # held-stack admission, actor busy flag, or production dispatch.
        # Updated for Topic hardening: check ..(), validate sublist/make integer
        # bounds and types, and enforce integer multiplier in [1, max_mult].
        self.assertEqual(hashlib.sha256(topic.encode()).hexdigest(), '967a837c45270d1d3b998b5dae58689eed1c319ee764082e21aedc435784af82')

    def test_topic_validates_indices_types_and_integer_multiplier(self):
        topic = SOURCE.split('/obj/item/stack/Topic(href, href_list)', 1)[1].split('// The normal menu', 1)[0]
        self.assertIn('if (..())\n\t\treturn', topic)
        self.assertIn('if (islist(recipes) && isnum(sublist_idx) && sublist_idx == round(sublist_idx) && sublist_idx >= 1 && sublist_idx <= recipes.len)', topic)
        self.assertIn('if (!islist(recipes) || !recipes.len)\n\t\t\treturn', topic)
        self.assertIn('if (!istype(srl) || !islist(srl.recipes) || !srl.recipes.len)\n\t\t\t\treturn', topic)
        self.assertIn('if (!istype(R))\n\t\t\treturn', topic)
        self.assertIn('var/max_mult = R.max_res_amount > 1 ? max(1, round(R.max_res_amount / max(1, R.res_amount))) : 1', topic)
        self.assertIn('if (!isnum(multiplier) || multiplier != round(multiplier) || !(multiplier >= 1 && multiplier <= max_mult))', topic)

        def accept_mult(raw, max_res, res):
            max_mult = max(1, int(max_res / max(1, res))) if max_res > 1 else 1
            if not isinstance(raw, (int, float)) or isinstance(raw, bool):
                return False
            if raw != raw or raw in (float('inf'), float('-inf')):
                return False
            return raw == int(raw) and 1 <= raw <= max_mult

        for bad in (0, -1, 0.5, 1.25, float('nan'), float('inf'), None, '2', 6):
            self.assertFalse(accept_mult(bad, 10, 2), bad)
        for good in (1, 2, 5):
            self.assertTrue(accept_mult(good, 10, 2), good)
        self.assertFalse(accept_mult(2, 1, 1))
        self.assertTrue(accept_mult(1, 0, 1))


if __name__ == '__main__':
    unittest.main()
