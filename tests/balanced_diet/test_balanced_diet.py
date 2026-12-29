"""Offline contracts for the balanced diet (issue #3313). No compiler or world is started.

Native behaviour is covered by run.py and probe.dm; these checks keep the taste
taxonomy tied to reachable foods and keep existing hunger/digestion untouched.
"""
from pathlib import Path
import importlib.util
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
DIET = ROOT / 'code/modules/diet/diet.dm'
FOODS = ROOT / 'code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Food-Drinks.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def dm_list_block(source, name):
    start = source.index('return list(', source.index('/proc/' + name + '_table()'))
    depth = 0
    for index in range(source.index('(', start), len(source)):
        if source[index] == '(':
            depth += 1
        elif source[index] == ')':
            depth -= 1
            if not depth:
                return source[start:index + 1]
    raise AssertionError(name + ' is not closed')


def taste_categories():
    block = dm_list_block(DIET.read_text(encoding='utf-8'), 'diet_taste_categories')
    return {name: re.findall(r'"([^"]+)"', items)
            for name, items in re.findall(r'"([^"]+)" = list\(([^)]*)\)', block)}


# Where each taste flavour enters ordinary play, as a food constructor's flavour
# descriptor or a nutritional reagent with a fixed taste identity.
SOURCES = {
    'code/modules/reagents/reagent_containers/food/grown.dm': (
        'fruit', 'rice', 'wheat', 'oats', 'barley', 'tomato', 'potato', 'beans',
        'cabbage', 'carrot', 'corn', 'turnip', 'mushroom'),
    'code/game/objects/structures/berries.dm': ('sweetness',),
    'code/modules/reagents/reagent_containers/food/snacks.dm': ('egg',),
}
REAGENT_SOURCES = {
    'meat': ('protein', 'code/modules/reagents/reagent_containers/food/snacks/meat.dm'),
    'honey': ('honey', 'code/modules/reagents/reagent_containers/food/grown.dm'),
}


class TasteTaxonomy(unittest.TestCase):
    def test_every_category_has_two_distinct_unshared_flavours(self):
        categories = taste_categories()
        self.assertGreaterEqual(len(categories), 4)
        seen = set()
        for name, flavours in categories.items():
            self.assertEqual(len(flavours), len(set(flavours)), name)
            self.assertGreaterEqual(len(flavours), 2, name)
            self.assertFalse(seen & set(flavours), name)
            seen |= set(flavours)

    def test_every_flavour_is_carried_by_a_reachable_food(self):
        reachable = {}
        for path, flavours in SOURCES.items():
            source = read(path)
            for flavour in flavours:
                if re.search(r'nutriment_desc = list\("' + re.escape(flavour) + r'" = ', source):
                    reachable[flavour] = path
        for flavour, (reagent, path) in REAGENT_SOURCES.items():
            if 'add_reagent("' + reagent + '"' in read(path) and '"' + reagent + '" = "' + flavour + '"' in DIET.read_text(encoding='utf-8'):
                reachable[flavour] = path
        for name, flavours in taste_categories().items():
            for flavour in flavours:
                self.assertIn(flavour, reachable, f'{name}: {flavour} has no reachable food source')

    def test_wild_greens_and_mushrooms_count_as_vitamins(self):
        # A flavour missing from the table counts as carbohydrate, which leaves a forager with scurvy.
        profiles = dict(re.findall(r'"([^"]+)" = list\(([^)]*)\)',
                                   dm_list_block(DIET.read_text(encoding='utf-8'), 'diet_descriptor_profiles')))
        wild = set(re.findall(r'nutriment_desc = list\("([^"]+)" = ', read('code/modules/ecology/wild_forage.dm')))
        self.assertGreaterEqual(len(wild), 7)
        for flavour in wild - {'bitter nut', 'starchy root'}:
            self.assertIn('"vitamins"', profiles.get(flavour, ''), flavour)

    def test_egg_and_honey_have_production_routes(self):
        self.assertIn('snacks/egg/E = new', read('code/game/mob/living/simple_animal/friendly/birds.dm'))
        self.assertRegex(read('code/modules/1713/beekeeping.dm'), r'new /obj/item/weapon/reagent_containers/food/snacks/honeycomb\([^)]+\)')


class ExistingSystemsUnchanged(unittest.TestCase):
    def test_nutriment_keeps_hunger_digestion_then_records_diet(self):
        source = FOODS.read_text(encoding='utf-8')
        body = source[source.index('/datum/reagent/nutriment/affect_ingest('):source.index('/datum/reagent/nutriment/glucose')]
        self.assertIn('M.nutrition += nutriment_factor * removed', body)
        self.assertIn('M.digest_food(nutriment_factor * removed)', body)  # calories and bowels (diet/calories.dm)
        self.assertLess(body.index('M.nutrition +='), body.index('M.diet_intake(src, removed)'))

    def test_drinks_only_record_real_nutrition(self):
        source = FOODS.read_text(encoding='utf-8')
        body = source[source.index('/datum/reagent/drink/affect_ingest('):]
        body = body[:body.index('\n/datum/')]
        self.assertIn('M.nutrition += nutrition * removed', body)
        self.assertIn('if (nutrition > 0)\n\t\tM.diet_intake(src, removed)', body)

    def test_life_uses_diet_recovery_and_keeps_hunger_rates(self):
        life = read('code/game/mob/living/carbon/human/human_life.dm')
        self.assertEqual(life.count('handle_diet()'), 1)
        self.assertEqual(life.count('diet_recover_stamina()'), 1)
        self.assertNotIn('round(stats["stamina"][2] * 0.02), stats["stamina"][2])', life)
        self.assertIn('#define HUNGER_THIRST_MULTIPLIER 0.32', life)
        diet = DIET.read_text(encoding='utf-8')
        # Never rounded: with scurvy and a narrow diet a low maximum gets back less than a point a tick.
        self.assertIn('stats["stamina"][1] + stats["stamina"][2] * 0.02 * diet_recovery_factor(), diet_stamina_cap())', diet)

    def test_penalties_gated_per_map_and_bonus_bounded(self):
        diet = DIET.read_text(encoding='utf-8')
        self.assertIn('var/global/diet_penalties_enabled = TRUE', diet)
        self.assertIn('return diet_penalties_enabled && map && map.diet_penalties', diet)
        self.assertIn('/obj/map_metadata\n\tvar/diet_penalties = FALSE', diet)
        self.assertIn('/obj/map_metadata/nomads\n\tdiet_penalties = TRUE', diet)
        self.assertNotIn('diet_penalties_enabled &&', diet.replace('return diet_penalties_enabled && map', ''))
        self.assertIn('#define DIET_BONUS_CAP 0.25', diet)
        self.assertIn('return min(DIET_BONUS_CAP,', diet)

    def test_hidden_tastes_never_rendered(self):
        diet = DIET.read_text(encoding='utf-8')
        for proc in ('diet_status_text', 'diet_food_summary'):
            body = diet[diet.index('/mob/living/human/proc/' + proc + '('):]
            end = body.find('\n/', 1)
            body = body if end < 0 else body[:end]
            self.assertNotIn('diet_tastes[', body, proc)
        self.assertNotIn('diet_tastes', read('code/datums/mind.dm'))

    def test_prepared_dish_reads_lineage_before_the_bite(self):
        meals = read('code/game/objects/structures/kitchen/cooked_meals.dm')
        body = meals[meals.index('/proc/take_food_bite('):]
        self.assertLess(body.index('diet_lineage_shares(reagents)'), body.index('reagents.trans_to_mob('))
        self.assertIn('H.diet_credit_dish(M.meal_quality, paid_credit, diet_flavours)', body)

    def test_included_in_build(self):
        self.assertIn('#include "code\\modules\\diet\\diet.dm"', read('civ13.dme'))

    def test_native_mutation_targets_are_unique(self):
        # Each native negative control must change exactly one production line.
        spec = importlib.util.spec_from_file_location('balanced_diet_run', ROOT / 'tests/balanced_diet/run.py')
        runner = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(runner)
        original = runner.source_for(None)
        self.assertEqual(original, DIET.read_text(encoding='utf-8'))
        for control in runner.CONTROLS:
            self.assertNotEqual(runner.source_for(control), original, control)


class CitrusJuice(unittest.TestCase):
    """A squeezed lemon, lime or orange feeds vitamins instead of plain carbohydrate."""

    def reagent_block(self, rid):
        source = FOODS.read_text(encoding='utf-8')
        found = source.index('id = "%s"' % rid)
        start = source.rindex('/datum/reagent', 0, found)
        end = source.find('\n/datum/reagent', found)
        return source[start:end if end > 0 else len(source)]

    def test_each_citrus_juice_records_nutrition(self):
        # A drink with no nutrition feeds nothing at all, so the profile would never be read.
        for rid, nutrition in (('lemonjuice', 4), ('limejuice', 4), ('orangejuice', 6)):
            with self.subTest(rid=rid):
                self.assertIn('nutrition = %d' % nutrition, self.reagent_block(rid))

    def test_citrus_juice_is_mostly_vitamins(self):
        # Its only taste word is "sourness", a neutral descriptor, so the identity fixes the profile.
        profiles = dm_list_block(DIET.read_text(encoding='utf-8'), 'diet_reagent_profiles')
        for rid, share in (('lemonjuice', 0.8), ('limejuice', 0.8), ('orangejuice', 0.7)):
            with self.subTest(rid=rid):
                self.assertIn('"%s" = list("vitamins" = %s, "carbohydrate" = %s)'
                              % (rid, share, round(1 - share, 1)), profiles)

    def test_the_fruit_gives_its_juice_to_an_open_container(self):
        # The extraction branches themselves are frozen in glass-extraction-routes.json.
        glass = read('code/modules/reagents/reagent_containers/glass.dm')
        for fruit, rid in (('lemon', 'lemonjuice'), ('lime', 'limejuice'), ('orange', 'orangejuice')):
            with self.subTest(fruit=fruit):
                self.assertIn('snacks/grown/%s))  //liquid transfer?' % fruit, glass)
                self.assertRegex(glass, r'snacks/grown/%s\)\)[\s\S]{0,600}?add_reagent\("%s", 10\)' % (fruit, rid))


def parse_profile_table(source, name):
    block = dm_list_block(source, name)
    rows = {}
    for key, items in re.findall(r'"([^"]+)" = list\(([^)]*)\)', block):
        rows[key] = {group: float(val) for group, val in re.findall(r'"([^"]+)" = ([\d.]+)', items)}
    return rows


class ExpandedProfilesAndTasteMood(unittest.TestCase):
    """Covers GAP-04, GAP-05, and GAP-08 profile, reagent, and taste-mood contracts."""

    def test_new_reagent_profiles_present_and_normalized(self):
        profiles = parse_profile_table(DIET.read_text(encoding='utf-8'), 'diet_reagent_profiles')
        expected = (
            'sugar', 'milk', 'bmilk', 'cream',
            'carrotjuice', 'tomatojuice', 'berryjuice', 'applejuice', 'grapejuice',
            'watermelonjuice', 'banana', 'sapodillajuice', 'zucchinijuice', 'sapotejuice',
            'ale', 'beer', 'wheatbeer', 'mead', 'cider',
        )
        valid_groups = {'carbohydrate', 'protein', 'fat', 'vitamins'}
        for rid in expected:
            with self.subTest(rid=rid):
                self.assertIn(rid, profiles)
                self.assertTrue(set(profiles[rid]).issubset(valid_groups))
                self.assertAlmostEqual(sum(profiles[rid].values()), 1.0)

    def test_new_descriptor_profiles_and_grown_olives(self):
        profiles = parse_profile_table(DIET.read_text(encoding='utf-8'), 'diet_descriptor_profiles')
        expected = (
            'chicken', 'fried eggs', 'fried egg white and egg yolk',
            'baked potato', 'raw potato', 'pumpkin',
            'orange', 'lemon', 'lime', 'cherry', 'chocolate', 'olives',
        )
        valid_groups = {'carbohydrate', 'protein', 'fat', 'vitamins'}
        for desc in expected:
            with self.subTest(desc=desc):
                self.assertIn(desc, profiles)
                self.assertTrue(set(profiles[desc]).issubset(valid_groups))
                self.assertAlmostEqual(sum(profiles[desc].values()), 1.0)
        grown = read('code/modules/reagents/reagent_containers/food/grown.dm')
        olives = grown[grown.index('/obj/item/weapon/reagent_containers/food/snacks/grown/olives'):]
        olives = olives[:olives.index('\n/obj/')]
        self.assertIn('nutriment_desc = list("olives" = 1)', olives)

    def test_ethanol_nutriment_factor_and_sugar_ingestion(self):
        compounds = read('code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Compounds.dm')
        eth = compounds[compounds.index('/datum/reagent/ethanol/affect_ingest('):]
        eth = eth[:eth.index('\n/datum/')]
        self.assertIn('if (nutriment_factor > 0)', eth)
        self.assertIn('M.nutrition += nutriment_factor * removed', eth)
        self.assertIn('M.digest_food(nutriment_factor * removed)', eth)
        self.assertIn('M.diet_intake(src, removed)', eth)

        sugar = compounds[compounds.index('/datum/reagent/sugar/affect_ingest('):]
        sugar = sugar[:sugar.index('\n/datum/')]
        self.assertIn('if (issmall(M))', sugar)
        self.assertIn('M.nutrition += removed * 2', sugar)
        self.assertIn('M.digest_food(removed * 2)', sugar)
        self.assertIn('M.diet_intake(src, removed)', sugar)

        diet = DIET.read_text(encoding='utf-8')
        pts = diet[diet.index('/proc/diet_reagent_points('):diet.index('\n/*', diet.index('/proc/diet_reagent_points('))]
        self.assertIn('istype(R, /datum/reagent/ethanol)', pts)
        self.assertIn('max(0, E.nutriment_factor * amount)', pts)
        self.assertIn('istype(R, /datum/reagent/sugar)', pts)
        self.assertIn('max(0, 2 * amount)', pts)

    def test_taste_mood_thresholds_cooldown_and_runtime_var(self):
        diet = DIET.read_text(encoding='utf-8')
        self.assertIn('#define DIET_TASTE_MOOD_GAP 6000', diet)
        self.assertIn('#undef DIET_TASTE_MOOD_GAP', diet)
        self.assertIn('var/tmp/diet_taste_mood_at = -DIET_TASTE_MOOD_GAP', diet)
        self.assertIn('key == "diet_taste_mood_at"', diet)
        intake = diet[diet.index('/mob/living/human/proc/diet_intake('):diet.index('\n// The body keeps to equilibrium', diet.index('/mob/living/human/proc/diet_intake('))]
        self.assertIn('var/net = liked - disliked', intake)
        self.assertIn('world.time - diet_taste_mood_at >= DIET_TASTE_MOOD_GAP', intake)
        self.assertIn('if (net >= 0.3)', intake)
        self.assertIn('adjust_mood(2, "a food you enjoy")', intake)
        self.assertIn('else if (net <= -0.3)', intake)
        self.assertIn('adjust_mood(-2, "a food you dislike")', intake)


if __name__ == '__main__':
    unittest.main()
