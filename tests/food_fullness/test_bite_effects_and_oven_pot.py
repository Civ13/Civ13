"""Source contracts for negative-fraction satisfaction, oven/pot bite recalculation, and utensil bite effects."""
import math
from pathlib import Path
import re
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
SNACKS = ROOT / 'code/modules/reagents/reagent_containers/food/snacks.dm'
KITCHEN = ROOT / 'code/game/objects/items/weapons/material/kitchen.dm'
OVEN = ROOT / 'code/game/objects/structures/kitchen/oven.dm'
POT = ROOT / 'code/game/objects/structures/kitchen/pot.dm'


def proc_body(text, signature):
    start = text.index(signature)
    rest = text[start + len(signature):]
    end = re.search(r'\n(?=/(?!/))', rest)
    return rest[: end.start() if end else len(rest)]


def simulate_satisfaction_mood(satisfaction, biteamount, orc=False, crab=False, wolfman=False):
    mood = 50
    if orc or crab or wolfman:
        mood += abs(math.ceil(satisfaction / biteamount))
    else:
        mood += math.ceil(satisfaction / biteamount)
    if satisfaction < 0 and biteamount > 0 and not math.ceil(satisfaction / biteamount):
        mood += 1 if (orc or crab or wolfman) else -1
    return mood


class BiteEffectsAndCookingTests(unittest.TestCase):
    def test_negative_fraction_satisfaction_not_lost_on_snacks_and_utensils(self):
        snacks = SNACKS.read_text(encoding='utf-8')
        consume = proc_body(snacks, '/obj/item/weapon/reagent_containers/food/snacks/proc/On_Consume(')
        self.assertIn('H.adjust_mood(abs(ceil(satisfaction/biteamount)), "the food you ate")', consume)
        self.assertIn('H.adjust_mood(ceil(satisfaction/biteamount), "the food you ate")', consume)
        self.assertIn('if (satisfaction < 0 && biteamount > 0 && !ceil(satisfaction / biteamount))', consume)
        self.assertIn('H.adjust_mood((H.orc || H.crab || H.wolfman) ? 1 : -1, "the food you ate")', consume)

        kitchen = KITCHEN.read_text(encoding='utf-8')
        effects = proc_body(kitchen, '/obj/item/weapon/material/kitchen/utensil/proc/utensil_consume_effects(')
        self.assertIn('if (sat < 0 && !ceil(sat / bites))', effects)
        self.assertIn('M.adjust_mood((M.orc || M.crab || M.wolfman) ? 1 : -1, "the food you ate")', effects)

        # Verify math on -1 / 3 (where ceil(-1 / 3) == 0 in DM/Python)
        self.assertEqual(math.ceil(-1 / 3), 0)
        self.assertEqual(simulate_satisfaction_mood(-1, 3), 49)
        self.assertEqual(simulate_satisfaction_mood(-1, 3, orc=True), 51)
        self.assertEqual(simulate_satisfaction_mood(-6, 3), 48)
        self.assertEqual(simulate_satisfaction_mood(1, 3), 51)

    def test_oven_and_pot_clear_biteamount_before_recalculate_bitesize(self):
        snacks = SNACKS.read_text(encoding='utf-8')
        recalc = proc_body(snacks, '/obj/item/weapon/reagent_containers/food/snacks/proc/recalculate_bitesize(')
        self.assertIn('if (!biteamount)', recalc)

        oven = OVEN.read_text(encoding='utf-8')
        self.assertEqual(oven.count('biteamount = null'), 2)
        self.assertEqual(oven.count('recalculate_bitesize()'), 2)
        for match in re.finditer(r'(\w+\.biteamount = null)\s+(\w+\.recalculate_bitesize\(\))', oven):
            self.assertEqual(match.group(1).split('.')[0], match.group(2).split('.')[0])

        pot = POT.read_text(encoding='utf-8')
        self.assertIn('S.biteamount = null\n\t\t\t\t\t\t\tS.recalculate_bitesize()', pot)

    def test_utensil_consume_effects_covers_all_bite_hooks(self):
        kitchen = KITCHEN.read_text(encoding='utf-8')
        effects = proc_body(kitchen, '/obj/item/weapon/material/kitchen/utensil/proc/utensil_consume_effects(')
        for hook in (
            'M.note_meal(',
            'M.credit_prepared_meal(',
            'M.diet_credit_dish(',
            'M.need_note_meal()',
            'M.mood_leisure("a meal at a table", 3, 6000)',
            'M.shellfish_reaction()',
            'utensil_god_conduct_eat(M,',
            'taboo_on_eat(M, src, source_type)',
            'M.reagents.add_reagent("food_poisoning", raw_poison)',
            'M.rad_act(bite["radiation"])',
        ):
            self.assertIn(hook, effects)

        taboo_hooks = (ROOT / 'code/modules/divine/taboo_hooks.dm').read_text(encoding='utf-8')
        on_eat = proc_body(taboo_hooks, '/proc/taboo_on_eat(')
        self.assertIn('ispath(source_type, /obj/item/weapon/reagent_containers/food/snacks/meat/human)', on_eat)
        self.assertIn('taboo_record_act(H, "eat_forbidden")', on_eat)
        self.assertIn('H.taboo_feast(F, source_type)', on_eat)

        taboo_powers = (ROOT / 'code/modules/divine/taboo_powers.dm').read_text(encoding='utf-8')
        feast = proc_body(taboo_powers, '/mob/living/human/proc/taboo_feast(')
        self.assertIn('source_type = null', feast)
        self.assertIn('ispath(source_type, /obj/item/weapon/reagent_containers/food/snacks/meat/human)', feast)


if __name__ == '__main__':
    unittest.main()
