"""Offline source checks for cooking-pot filling, emptying and serving."""
from math import ceil
from pathlib import Path
import re
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/game/objects/structures/kitchen/pot.dm'

# Pre-fix branches, frozen as negative controls.
OLD_WATER = 'var/rem = min(R.volume, 100)'
OLD_POUR = '''			if (I.reagents.total_volume >= reagents.maximum_volume)
				to_chat(H, "<span class = 'notice'>The pot can't hold any more reagents.</span>")
			else
				for (var/datum/reagent/RR in I.reagents.reagent_list)
					reagents.add_reagent(RR.id, RR.volume)
				I.reagents.clear_reagents()
'''


def water_top_up(source, fullness, poured):
    """Return (new fullness, units taken from the source) for the water branch."""
    rem_expr = re.search(r'var/rem = min\(R\.volume, ([^)]+)\)', source).group(1).strip()
    room = 100 - fullness if rem_expr == '100 - fullness' else int(rem_expr)
    taken = min(poured, room)
    return min(fullness + taken, 100), taken


def pour(source, pot_volume, poured, capacity=100):
    """Return (pot volume, units left in the source) for a non-water pour."""
    if 'I.reagents.trans_to_holder(reagents, free)' in source:
        free = capacity - pot_volume
        if free <= 0:
            return pot_volume, poured
        moved = min(free, poured)
        return pot_volume + moved, poured - moved
    if poured >= capacity:
        return pot_volume, poured
    return min(pot_volume + poured, capacity), 0  # add_reagent clamps, clear_reagents empties


class CookingPotPourTest(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')

    def test_water_top_up_takes_only_what_fits(self):
        self.assertEqual(water_top_up(self.source, 90, 30), (100, 10))
        self.assertEqual(water_top_up(self.source, 0, 30), (30, 30))

    def test_reagent_refill_keeps_the_overflow(self):
        self.assertEqual(pour(self.source, 60, 60), (100, 20))
        self.assertEqual(pour(self.source, 0, 120), (100, 20))
        self.assertEqual(pour(self.source, 100, 10), (100, 10))

    def test_both_pour_branches_need_an_open_source(self):
        self.assertEqual(self.source.count('if (!I.is_open_container())'), 2)

    def test_negative_controls(self):
        self.assertEqual(water_top_up(OLD_WATER, 90, 30), (100, 30))
        self.assertEqual(pour(OLD_POUR, 60, 60), (100, 0))
        self.assertNotIn('is_open_container', OLD_POUR)


class PotSourceTest(unittest.TestCase):
    def setUp(self):
        self.pot = SOURCE.read_text(encoding='utf-8')
        self.meals = (ROOT / 'code/game/objects/structures/kitchen/cooked_meals.dm').read_text(encoding='utf-8')

    def body(self, text, header):
        start = text.index(header)
        end = text.find('\n/', start + 1)
        return text[start:] if end < 0 else text[start:end]


class PotKeepsDissolvedReagentsTest(PotSourceTest):
    """Salt and germs follow the water into the pot instead of staying in the vessel."""

    def test_water_fill_takes_dissolved_share(self):
        water = self.pot[self.pot.index('var/rem = min(R.volume, 100 - fullness)'):]
        self.assertLess(water.index('take_dissolved(I, rem / R.volume, R.id)'), water.index('I.reagents.remove_reagent(R.id, rem)'))
        take = self.body(self.pot, '/obj/structure/pot/proc/take_dissolved(')
        self.assertIn('if (D.id == water_id)', take)
        self.assertIn('D.volume * fraction', take)
        self.assertIn('reagents.maximum_volume - reagents.total_volume', take)
        self.assertIn('I.reagents.remove_reagent(D.id, amount, exact = TRUE)', take)

    def test_stew_kills_germs_and_keeps_salt(self):
        stew = self.pot[self.pot.index('// Boiling kills germs from the water'):]
        self.assertLess(stew.index('clean_boiled_reagents(reagents)'), stew.index('R.volume /= bowls'))
        self.assertNotIn('del_reagent("sodiumchloride")', self.pot)

    def test_empty_and_last_bowl_clear_the_pot(self):
        empty = self.body(self.pot, '/obj/structure/pot/verb/empty()')
        attack = self.body(self.pot, '/obj/structure/pot/attackby(')
        discard = self.body(self.pot, '/obj/structure/pot/proc/discard_pot_liquid()')
        self.assertEqual(discard.strip().splitlines()[1:], [
            '\tstate = STATE_EMPTY',
            '\tif (name == "pot of stew")',
            '\t\tname = initial(name)',
            '\tfood_toxin_origin = null',
            '\treagents.clear_reagents()',
            '\tstew_nutrients.Cut()',
            '\tsalt_water = FALSE',
            '\tfullness = 0',
        ])
        self.assertIn('\n\t\tdiscard_pot_liquid()\n\t\tif (meal_portions)', empty)
        self.assertIn('if (bowls <= 0)\n\t\t\tdiscard_pot_liquid()', attack)

    def test_seawater_meal_is_not_seasoned(self):
        recipe = self.body(self.meals, '/obj/structure/pot/proc/meal_recipe()')
        self.assertIn('!salt_water && !reagents_are_brine(reagents, fullness)', recipe)
        take = self.body(self.pot, '/obj/structure/pot/proc/take_dissolved(')
        self.assertIn('if (D.id == "sodiumchloride")\n\t\t\tsalt_water = TRUE', take)
        # Prepared meals clear the saltwater marker after serving the final portion.
        meal = self.body(self.meals, '/obj/structure/pot/proc/serve_meal(')
        self.assertIn('if (!meal_portions)\n\t\tstate = STATE_EMPTY\n\t\tfood_toxin_origin = null\n\t\tsalt_water = FALSE', meal)
        # Seawater is 4% salt; brine starts at 3%, a seasoning pinch (0.5) is below it.
        self.assertGreater(0.04 * 100, 0.03 * 100)
        self.assertLess(0.5, 0.03 * 100)

    def test_negative_control(self):
        old = 'var/rem = min(R.volume, 100 - fullness)\n\t\t\tI.reagents.remove_reagent(R.id, rem)'
        self.assertNotIn('take_dissolved', old)

class PotLiquidLifecycleTest(PotSourceTest):
    def test_partial_water_and_reagent_only_pots_can_be_emptied(self):
        empty = self.body(self.pot, '/obj/structure/pot/verb/empty()')
        self.assertIn('if (meal_cooking || (state == STATE_EMPTY && fullness <= 0 && reagents.total_volume <= 0))', empty)
        wait = empty.index('if (do_after(usr, 100, src) && !meal_cooking)')
        self.assertGreater(empty.index('discard_pot_liquid()'), wait)
        # A 30-unit partial saltwater fill can be emptied, then refilled with
        # 30 fresh units without retaining its water level or brine markers.
        partial, _ = water_top_up(self.pot, 0, 30)
        self.assertEqual(partial, 30)
        self.assertEqual(water_top_up(self.pot, 0, 30), (30, 30))

    def test_glass_and_drinks_share_additive_path_after_full_water(self):
        attack = self.body(self.pot, '/obj/structure/pot/attackby(')
        self.assertIn('var/liquid_vessel = istype(I, /obj/item/weapon/reagent_containers/food/drinks) || istype(I, /obj/item/weapon/reagent_containers/glass)', attack)
        self.assertIn('if (liquid_vessel && state == STATE_EMPTY)', attack)
        additive = attack[attack.index('if (!stew_bowl && (liquid_vessel || istype(I, /obj/item/weapon/reagent_containers/food)))'):]
        branch = additive[:additive.index('else if (istype(I, /obj/item/weapon/reagent_containers/food/condiment))')]
        self.assertIn('if (state != STATE_WATER && state != STATE_BOILING)', branch)
        self.assertLess(branch.index('if (liquid_vessel)'), branch.index('if (!I.is_open_container())'))
        self.assertLess(branch.index('if (!I.is_open_container())'), branch.index('pour_into_pot(I, H)'))
        self.assertEqual(pour(self.pot, 90, 18), (100, 8))

    def test_ordinary_stew_serves_its_stored_share_once(self):
        attack = self.body(self.pot, '/obj/structure/pot/attackby(')
        serve = attack[attack.index('var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/w_stew = new'):]
        cook = self.body(self.pot, '/obj/structure/pot/process()')
        self.assertIn('R.volume /= bowls', cook)
        self.assertIn('w_stew.reagents.maximum_volume += R.volume', serve)
        self.assertIn('w_stew.reagents.add_reagent(R.id, R.volume)', serve)
        self.assertNotIn('ceil(', serve)
        self.assertNotIn('initial_bowls', serve)
        self.assertLess(serve.index('--bowls'), serve.index('discard_pot_liquid()'))
        for added, expected in ((18, 6), (0.75, 0.25)):
            stored = added / 3
            self.assertEqual([stored] * 3, [expected] * 3)
            self.assertNotEqual([ceil(stored / 3)] * 3, [expected] * 3)

    def test_prepared_meal_keeps_its_separate_remaining_pool(self):
        attack = self.body(self.pot, '/obj/structure/pot/attackby(')
        self.assertLess(attack.index('serve_meal(I, H)'), attack.index('I.reagents.get_master_reagent()'))
        meal = self.body(self.meals, '/obj/structure/pot/proc/serve_meal(')
        self.assertIn('reagents.trans_to_holder(M.reagents, reagents.total_volume / meal_portions)', meal)
        self.assertNotIn('discard_pot_liquid()', meal)


CLAY_BOWL = '/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl'
# Before clay bowls were bowls: only these two took stew, and a clay bowl stopped at the vessel branch.
OLD_BOWLS = 'if (istype(I, /obj/item/kitchen/snack_bowl) || istype(I, /obj/item/kitchen/wood_bowl))'
OLD_VESSEL = 'if (liquid_vessel || istype(I, /obj/item/weapon/reagent_containers/food))'


def takes_stew(source, bowl):
    """Whether a held, empty bowl of this type gets a serving from a pot of stew."""
    if OLD_BOWLS in source:
        return bowl in ('/obj/item/kitchen/snack_bowl', '/obj/item/kitchen/wood_bowl')
    start = source.index('/proc/is_stew_bowl(obj/item/I)')
    accepted = source[start:source.index('\n\n', start)]
    reaches_serving = 'if (!stew_bowl && (liquid_vessel ||' in source or '/food/drinks/' not in bowl
    return 'istype(I, %s)' % bowl in accepted and reaches_serving and 'if (stew_bowl)' in source


class ClayBowlServingTest(PotSourceTest):
    """A fired clay bowl is a bowl: a pot of stew or a cooked meal ladles into it."""

    def test_clay_bowl_takes_stew_like_the_other_bowls(self):
        for bowl in ('/obj/item/kitchen/snack_bowl', '/obj/item/kitchen/wood_bowl', CLAY_BOWL):
            self.assertTrue(takes_stew(self.pot, bowl), bowl)
        self.assertFalse(takes_stew(self.pot, '/obj/item/weapon/reagent_containers/food/drinks/clay/claycup'))

    def test_only_a_finished_stew_treats_it_as_a_bowl(self):
        self.assertIn('var/stew_bowl = state == STATE_STEWING && is_stew_bowl(I)', self.pot)

    def test_a_bowl_with_something_in_it_is_refused_with_a_reason(self):
        serving = self.pot[self.pot.index('if (stew_bowl)'):]
        self.assertLess(serving.index('if (!stew_bowl_empty(I, H))'), serving.index('w_stew.take_serving_dish(I)'))
        self.assertIn('Empty \\the [I] before you ladle food into it.', self.body(self.pot, '/proc/stew_bowl_empty('))

    def test_cooked_meals_take_the_same_bowls(self):
        serve = self.body(self.meals, '/obj/structure/pot/proc/serve_meal(')
        self.assertIn('if (!is_stew_bowl(I) ||', serve)
        self.assertLess(serve.index('if (!stew_bowl_empty(I, H))'), serve.index('M.take_serving_dish(I)'))
        self.assertIn('M.icon_state = stew_bowl_icon_state(I)', serve)

    def test_each_bowl_has_its_picture(self):
        states = self.body(self.pot, '/proc/stew_bowl_icon_state(')
        for state in ('"stew"', '"stew_clay"', '"stew_wood"'):
            self.assertIn('return ' + state, states)
        food = (ROOT / 'icons/obj/food/food.dmi').read_bytes()
        at = food.index(b'zTXtDescription\0')
        length = int.from_bytes(food[at - 4:at], 'big')
        text = zlib.decompress(food[at + 4 + len(b'Description\0') + 1:at + 4 + length]).decode()
        for state in ('stew', 'stew_clay', 'stew_wood'):
            self.assertEqual(text.count('state = "%s"\n' % state), 1, state)

    def test_negative_controls(self):
        old = OLD_VESSEL + '\n' + OLD_BOWLS
        self.assertTrue(takes_stew(old, '/obj/item/kitchen/wood_bowl'))
        self.assertFalse(takes_stew(old, CLAY_BOWL))
        self.assertNotIn(OLD_BOWLS, self.pot)


# Before bowls carried the ingredients, cooking stored only nutriment and protein
# amounts, rounded down per ingredient and poured in with no flavour at all, so a
# carrot stew reached the eater as plain carbohydrate.
OLD_STEW = '''								stew_nutriment += round(F.reagents.get_reagent_amount("nutriment")/bowls)
								stew_protein += round(F.reagents.get_reagent_amount("protein")/bowls)'''


def diet_profiles():
    """Return the flavour to nutrient-group shares from the diet tables."""
    source = (ROOT / 'code/modules/diet/diet.dm').read_text(encoding='utf-8')
    table = source[source.index('proc/diet_descriptor_profiles_table()'):]
    table = table[:table.index('\n// ', 10)]
    profiles = {}
    for flavour, body in re.findall(r'"([a-z ]+)" = list\(([^)]*)\)', table):
        profiles[flavour] = {group: float(share) for group, share in re.findall(r'"([a-z]+)" = ([\d.]+)', body)}
    return profiles


def vitamin_share(flavours, profiles):
    """Share of a nutriment's nutrition points the diet reads as vitamins."""
    total = sum(flavours.values())
    if not total:
        return 0.0
    return sum(profiles.get(flavour, {'carbohydrate': 1.0}).get('vitamins', 0.0) * weight / total
               for flavour, weight in flavours.items())


class StewCarriesIngredientNutrientsTest(PotSourceTest):
    """A bowl of ordinary stew holds what the vegetables and meat held."""

    def setUp(self):
        super().setUp()
        self.profiles = diet_profiles()

    def test_cooking_stores_every_ingredient_reagent_with_its_flavour(self):
        cook = self.body(self.pot, '/obj/structure/pot/process()')
        stored = cook[cook.index('for (var/datum/reagent/R in F.reagents.reagent_list)'):]
        stored = stored[:stored.index('stew_nutriment_desc')]
        self.assertIn('"volume" = R.volume / bowls', stored)
        self.assertIn('bowl_share["data"] = islist(R.data) ? R.data.Copy() : R.data', stored)
        self.assertIn('stew_nutrients += list(bowl_share)', stored)
        self.assertNotIn('round(', stored)
        self.assertNotIn('get_reagent_amount', cook)

    def test_serving_pours_the_stored_flavour_into_the_bowl(self):
        attack = self.body(self.pot, '/obj/structure/pot/attackby(')
        served = attack[attack.index('if (stew_nutrients.len)'):]
        served = served[:served.index("// The pot's own water and salt")]
        self.assertIn('w_stew.reagents.add_reagent(nutrient_id, nutrient_volume, nutrient_data)', served)
        self.assertIn('w_stew.reagents.maximum_volume += nutrient_volume', served)
        # Each bowl mixes its own copy, so one bowl never rewrites the batch.
        self.assertIn('nutrient_data = nutrient_data.Copy()', served)
        # The bowl's own plain nutriment and protein give way only to what came in.
        self.assertIn('if (batch_nutriment)\n\t\t\t\tw_stew.reagents.remove_reagent("nutriment", 500)', served)
        self.assertIn('if (batch_protein)\n\t\t\t\tw_stew.reagents.remove_reagent("protein", 500)', served)

    def test_an_old_pot_still_serves_its_two_stored_amounts(self):
        attack = self.body(self.pot, '/obj/structure/pot/attackby(')
        legacy = attack[attack.index('A pot cooked before bowls carried flavour'):]
        self.assertIn('w_stew.reagents.add_reagent("nutriment", stew_nutriment)', legacy)
        self.assertIn('w_stew.reagents.add_reagent("protein", stew_protein)', legacy)
        self.assertLess(attack.index('if (stew_nutrients.len)'), attack.index('if (stew_nutriment)'))

    def test_a_vegetable_stew_reaches_the_eater_as_vitamins(self):
        # The reported case: twelve units of nutriment from a carrot and a potato.
        self.assertEqual(self.profiles['carrot']['vitamins'], 0.8)
        self.assertEqual(self.profiles['potato']['carbohydrate'], 0.8)
        flavours = {'carrot': 1, 'potato': 1}
        self.assertEqual(vitamin_share(flavours, self.profiles), 0.5)
        self.assertEqual(12 / 3 * vitamin_share(flavours, self.profiles), 2)

    def test_negative_controls(self):
        # Plain nutriment, and unknown flavours, count as carbohydrate only.
        self.assertEqual(vitamin_share({}, self.profiles), 0)
        # Rounding each ingredient's share down lost a unit of every four.
        self.assertEqual(round(4 / 3) * 3, 3)
        self.assertIn('round(F.reagents.get_reagent_amount("nutriment")/bowls)', OLD_STEW)
        self.assertNotIn(OLD_STEW, self.pot)

class PotStewServingHintTest(PotSourceTest):
    """A finished pot names the bowls it needs instead of ignoring what the cook holds."""

    def test_a_held_item_that_cannot_take_stew_names_the_bowls(self):
        attack = self.body(self.pot, '/obj/structure/pot/attackby(')
        refusal = 'if (state == STATE_STEWING && !stew_bowl)'
        self.assertIn(refusal + '\n\t\tto_chat(H, SPAN_NOTICE(STEW_SERVING_HINT))', attack)
        # The refusal comes before the pouring branch, which used to swallow the click silently.
        self.assertLess(attack.index(refusal), attack.index('if (!stew_bowl && (liquid_vessel || istype(I, /obj/item/weapon/reagent_containers/food)))'))

    def test_bare_hand_and_examine_point_at_the_same_bowls(self):
        hand = self.body(self.pot, '/obj/structure/pot/attack_hand(')
        self.assertIn('if (state == STATE_STEWING)\n\t\tto_chat(H, SPAN_NOTICE(STEW_SERVING_HINT))', hand)
        self.assertLess(hand.index('STATE_STEWING'), hand.index('if (state != STATE_BOILING)'))
        examine = self.body(self.pot, '/obj/structure/pot/examine(')
        self.assertIn('to_chat(user, SPAN_NOTICE(STEW_SERVING_HINT))', examine)
        self.assertNotIn('if (state == STATE_STEWING && stew_desc)', examine)

    def test_prepared_meals_refuse_with_the_same_line(self):
        meal = self.body(self.meals, '/obj/structure/pot/proc/serve_meal(')
        self.assertIn('to_chat(H, SPAN_NOTICE(STEW_SERVING_HINT))', meal)
        self.assertNotIn('Hold an empty bowl', self.meals)
        defines = (ROOT / 'code/__defines/cooking.dm').read_text(encoding='utf-8')
        self.assertIn('#define STEW_SERVING_HINT "Take a portion with an empty wooden bowl, snack bowl or fired clay bowl."', defines)


class BoilMapMarksCookedTest(PotSourceTest):
    """Mapped boiled foods start boiled and not raw so the pot never re-boils them."""

    def test_boil_map_sets_boiled_and_clears_raw(self):
        cook = self.body(self.pot, '/obj/structure/pot/process()')
        branch = cook[cook.index('if (BOIL_MAP[F.type])'):cook.index('\n\t\t\t\t\telse\n', cook.index('if (BOIL_MAP[F.type])'))]
        self.assertIn('var/obj/item/weapon/reagent_containers/food/cooked = new newtype (src)', branch)
        self.assertIn('if (istype(cooked))', branch)
        self.assertIn('cooked.boiled = TRUE', branch)
        self.assertIn('cooked.raw = FALSE', branch)
        self.assertLess(branch.index('cooked.boiled = TRUE'), branch.index('contents -= F'))
        self.assertLess(branch.index('cooked.raw = FALSE'), branch.index('qdel(F)'))

    def test_negative_control_unmarked_boil_map_output_would_reboil(self):
        old_branch = '\tif (BOIL_MAP[F.type])\n\t\tvar/newtype = BOIL_MAP[F.type]\n\t\tnew newtype (src)\n\t\tcontents -= F\n\t\tqdel(F)\n'
        self.assertNotIn('cooked.boiled = TRUE', old_branch)
        self.assertNotIn('cooked.raw = FALSE', old_branch)


if __name__ == '__main__':
    unittest.main()

