"""Source contracts for calories, the stomach, malnourishment, waste and toilet grace.

Never launches BYOND; the native probe is tests/calories/probe.dm (README.md).
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(relative):
    return (ROOT / relative).read_text(encoding='utf-8')


def proc_body(text, signature):
    start = text.index(signature)
    rest = text[start + len(signature):]
    end = re.search(r'\n(?=\S)', rest)
    return rest[: end.start() if end else len(rest)]


LIFE = read('code/game/mob/living/carbon/human/human_life.dm')
CALORIES = read('code/modules/diet/calories.dm')
DEFINES = read('code/__defines/calories.dm')
FOODS = read('code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Food-Drinks.dm')
EXCREMENT = read('code/game/mob/living/carbon/human/shit_piss.dm')


def define(name):
    return float(re.search(r'#define ' + name + r'\s+([\d.]+)', DEFINES).group(1))


class CalorieSources(unittest.TestCase):
    def test_built_and_defines_shared(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\__defines\\calories.dm"', dme)
        self.assertIn('#include "code\\modules\\diet\\calories.dm"', dme)
        for name in re.findall(r'^#define (\w+)', CALORIES, re.M):
            self.assertIn('#undef ' + name, CALORIES, name)

    def test_numbers_val_approved(self):
        self.assertEqual(define('CALORIE_MAX'), 20000)
        self.assertEqual(define('CALORIE_START'), 10000)
        self.assertEqual(define('KCAL_PER_FOOD_POINT'), 4)
        self.assertEqual(define('CALORIE_SET_POINT'), 15000)
        self.assertEqual(define('CALORIE_MIN_ABSORB'), 0.25)
        self.assertEqual(define('STOMACH_STUFFED_SHARE'), 1.5)

    def test_sleep_burns_no_calories(self):
        start = LIFE.index('\t\tif (inducedSSD) //if sleeping in SSD mode')
        end = LIFE.index('\n\t\thandle_playstyle_traits()', start)
        asleep = LIFE[LIFE.index('else if (stat == UNCONSCIOUS)', start):LIFE.index('else if (stat == CONSCIOUS)', start)]
        self.assertNotIn('burn_food', asleep)
        self.assertIn('burn_food(', LIFE[start:end])
        # The cold burn is the only one asleep, and much smaller.
        self.assertIn('burn_food(stat == UNCONSCIOUS ? 0.01 : 0.10)', LIFE)

    def test_stomach_never_damages(self):
        self.assertNotIn('STARVATION_', LIFE)
        self.assertIn('nutrition = clamp(nutrition, 0, stomach_capacity())', LIFE)
        starve = proc_body(CALORIES, '/mob/living/human/proc/handle_starvation()')
        damage = starve[:starve.index('if (calories < CALORIE_LOW)')]
        self.assertIn('if (calories <= 0)', damage)
        self.assertNotIn('adjustBrainLoss', starve)
        self.assertEqual(starve.count('adjustToxLoss'), 1)

    def test_food_does_not_heal(self):
        body = FOODS[FOODS.index('/datum/reagent/nutriment/affect_ingest('):FOODS.index('/datum/reagent/nutriment/glucose')]
        self.assertNotIn('heal_organ_damage', body)
        self.assertIn('M.digest_food(nutriment_factor * removed)', body)

    def test_water_past_full_fills_the_bladder(self):
        self.assertIn('if (water > max_water)\n\t\tbladder += water - max_water\n\t\twater = max_water', LIFE)

    def test_salt_loads_the_kidneys(self):
        salt = proc_body(FOODS, '/datum/reagent/sodiumchloride/affect_ingest(var/mob/living/human/M, var/alien, var/removed)')
        self.assertIn('M.kidney_filter(removed * KIDNEY_SALT_LOAD)', salt)

    def test_warnings_never_raise_the_urge(self):
        tick = proc_body(EXCREMENT, '/mob/living/human/proc/excrement_stage_tick(kind, level, need, really, urgent)')
        self.assertNotRegex(tick, r'(bowels|bladder)\s*\+=')
        handle = proc_body(EXCREMENT, '/mob/living/human/proc/handle_excrement()')
        self.assertNotRegex(handle, r'(bowels|bladder)\s*\+=\s*(10|15|25|35)')

    def test_old_hunger_slowdown_gone(self):
        for path in ('code/game/mob/living/carbon/human/human_movement.dm', 'code/modules/1713/movement_check.dm'):
            text = read(path)
            self.assertNotIn('switch (nutrition)', text, path)
            self.assertIn('food_slowdown()', text, path)

    def test_drains_spend_calories(self):
        for path in ('code/game/mob/mob_movement.dm', 'code/modules/agent_control/agent_movement.dm',
                     'code/game/mob/living/carbon/human/intestinal_worms.dm', 'code/modules/1713/active_training.dm',
                     'code/game/objects/structures/fitness.dm'):
            text = read(path)
            self.assertNotRegex(text, r'nutrition\s*-=', path)
            self.assertIn('burn_food(', text, path)

    def test_mead_single_definition_and_parent_ingestion(self):
        self.assertEqual(FOODS.count('\n/datum/reagent/ethanol/mead\n'), 1)
        mead_body = proc_body(FOODS, '/datum/reagent/ethanol/mead/affect_ingest(var/mob/living/human/M, var/alien, var/removed)')
        self.assertTrue(mead_body.lstrip().startswith('..()'))
        compounds = read('code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Compounds.dm')
        ethanol_body = proc_body(compounds, '/datum/reagent/ethanol/affect_ingest(var/mob/living/human/M, var/alien, var/removed)')
        self.assertIn('if (nutriment_factor > 0)', ethanol_body)
        self.assertIn('M.nutrition += nutriment_factor * removed', ethanol_body)
        self.assertIn('M.digest_food(nutriment_factor * removed)', ethanol_body)
        self.assertIn('M.diet_intake(src, removed)', ethanol_body)
        sugar_body = proc_body(compounds, '/datum/reagent/sugar/affect_ingest(var/mob/living/human/M, var/alien, var/removed)')
        self.assertIn('M.nutrition += removed * 2', sugar_body)
        self.assertIn('M.digest_food(removed * 2)', sugar_body)
        self.assertIn('M.diet_intake(src, removed)', sugar_body)

    def test_comfort_drinks_grant_mood_leisure(self):
        tea_body = proc_body(FOODS, '/datum/reagent/drink/tea/affect_ingest(var/mob/living/human/M, var/alien, var/removed)')
        self.assertIn('M.mood_leisure("a soothing cup of tea", 2, 6000)', tea_body)
        icetea_block = FOODS[FOODS.index('\n/datum/reagent/drink/tea/icetea\n'):FOODS.index('\n/datum/reagent/drink/coffee/icecoffee\n')]
        self.assertNotIn('/affect_ingest', icetea_block)
        coco_body = proc_body(FOODS, '/datum/reagent/drink/hot_coco/affect_ingest(var/mob/living/human/M, var/alien, var/removed)')
        self.assertTrue(coco_body.lstrip().startswith('..()'))
        self.assertIn('M.mood_leisure("hot chocolate", 3, 6000)', coco_body)

    def test_doctor_handbook_and_safehouse_rooms_use_calories(self):
        handbook = read('code/modules/1713/doctor_handbook.dm')
        self.assertIn('var/hunger_coeff = clamp(C.calories / CALORIE_HEALTHY, 0, 1)', handbook)
        self.assertIn('var/calorie_sev = C.calorie_severity()', handbook)
        self.assertIn('if (C.calories < CALORIE_LEAN || thirst_coeff < 0.4)', handbook)
        self.assertIn('C.calorie_word()', handbook)

        rooms = read('code/modules/1713/extraction/safehouse_rooms.dm')
        raid_benefits = proc_body(rooms, '/obj/map_metadata/extraction_survival/proc/room_raid_benefits(mob/living/human/H)')
        self.assertIn('H.nutrition = H.max_nutrition', raid_benefits)
        self.assertIn('H.calories = max(H.calories, CALORIE_HEALTHY)', raid_benefits)


if __name__ == '__main__':
    unittest.main()
