"""Source-projected hunger branch and workload/climate checks; this is not a native BYOND test."""
import importlib.util
import itertools
import re
from pathlib import Path
from types import SimpleNamespace
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('hunger_adapter', ROOT / 'tests/save_movement/source_adapter.py')
ADAPTER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ADAPTER)
LIFE = ROOT / 'code/game/mob/living/carbon/human/human_life.dm'
# Heat waves are local weather systems now: weather_heat_at(src) answers for the mob's tile.
HEAT = [False]
# Dry lands on the continents (survival_dry_land_water_m): the multiplier the land gives.
DRY_LAND = [1]
BASE = 0.27 * 0.32
CALORIES = (ROOT / 'code/__defines/calories.dm').read_text(encoding='utf-8')


def ratio_define(name):
    numerator, denominator = re.search(
        rf'^#define {name}\s+\((\d+) / (\d+)\)', CALORIES, re.M).groups()
    return int(numerator) / int(denominator)


DIGEST = ratio_define('STOMACH_DIGEST_RATE')
ASLEEP_SHARE = ratio_define('STOMACH_ASLEEP_SHARE')
STUFFED_MULT = int(re.search(r'^#define STOMACH_STUFFED_DIGEST_MULT (\d+)', CALORIES, re.M)[1])
FOOD = {0: 0.6, 1: 0.8, 2: 1, 3: 1.75}
WATER = {0: 0.6, 1: 0.8, 2: 1, 3: 2}


def helper(name, args, env):
    source = LIFE.read_text(encoding='utf-8')
    return ADAPTER.project(source, '/mob/living/human/proc/' + name, args, env)


def helpers(body_temperature=310.15):
    """Project the production workload and climate helpers with one body temperature."""
    species = SimpleNamespace(body_temperature=310.15)
    env = {'MAP_NOMADS_DESERT': 2, 'src': None, 'weather_heat_at': lambda who: HEAT[0],
           'survival_dry_land_water_m': lambda: DRY_LAND[0],
           'species': species, 'bodytemperature': body_temperature}
    food = helper('survival_work_food_m', 'workload', dict(env))
    env['survival_work_food_m'] = food
    water = helper('survival_work_water_m', 'workload', env)
    climate_food = helper('survival_climate_food_m', '', dict(env))
    climate_env = dict(env)
    climate_water = lambda location: (climate_env.__setitem__('map', location), helper('survival_climate_water_m', '', climate_env)())[1]
    return food, water, climate_food, climate_water


def projected(workload, climate_food, climate_water):
    source = LIFE.read_text(encoding='utf-8')
    start = source.index('\t\tif (inducedSSD) //if sleeping in SSD mode')
    end = source.index('\n\t\thandle_playstyle_traits()', start)
    wrapped = '/check()\n' + textwrap.indent(textwrap.dedent(source[start:end]), '\t') + '\n\treturn (nutrition, water, burned())\n'
    food, water, _, _ = helpers()
    spent = [0]
    def burn_food(points):
        spent[0] += points
    def burned():
        value, spent[0] = spent[0], 0
        return value
    env = {'CONSCIOUS': 0, 'UNCONSCIOUS': 1, 'HUNGER_THIRST_MULTIPLIER': 0.32,
           'STOMACH_DIGEST_RATE': DIGEST, 'STOMACH_ASLEEP_SHARE': ASLEEP_SHARE, 'burn_food': burn_food, 'burned': burned,
           'survival_current_workload': lambda: workload, 'survival_work_food_m': food, 'survival_work_water_m': water,
           'survival_food_workload': lambda load: load,  # no stamina-paid mining or chopping running
           'survival_climate_food_m': lambda: climate_food, 'survival_climate_water_m': lambda: climate_water,
           'stomach_digest_drop': helper('stomach_digest_drop', 'current, full, rate',
                                         {'min': min, 'STOMACH_STUFFED_DIGEST_MULT': STUFFED_MULT})}
    return ADAPTER.project(wrapped, '/check', 'inducedSSD, stat, nutrition, water, food_m, water_m, activity_m, max_nutrition=600', env)


class ConsciousHungerTests(unittest.TestCase):
    def test_rates_and_precedence(self):
        for workload, climate in itertools.product(range(4), ((1, 1), (1.3, 2.2), (1.6, 3.3))):
            run = projected(workload, *climate)
            for ssd, stat, activity, food, water in itertools.product(
                    (False, True), (0, 1, 2), (0.1, 1), (0, 0.8, 1.4), (0, 0.2, 2.5)):
                actual = run(ssd, stat, 500, 500, food, water, activity)
                # (stomach, water, calories burned in food points)
                if ssd or stat == 2:
                    expected = (500, 500, 0)
                elif stat == 1:
                    expected = (500 - DIGEST * ASLEEP_SHARE * food, 500 - 0.01 * 0.32 * water, 0)
                else:
                    expected = (500 - DIGEST * food,
                                500 - BASE * water * activity * WATER[workload] * climate[1],
                                BASE * food * activity * FOOD[workload] * climate[0])
                for got, want in zip(actual, expected):
                    self.assertAlmostEqual(got, want, msg=(workload, climate, ssd, stat, activity, food, water))

    def test_stamina_paid_heavy_work_burns_through_recovery(self):
        # Mining and chopping pay stamina up front and refilling it burns food,
        # so only their own window drops to the ordinary rate.
        for paid, until, now, workload, want in (
                (12, 500, 400, 3, 2), (12, 500, 600, 3, 3), (0, 500, 400, 3, 3), (12, 500, 400, 2, 2), (12, 500, 400, 1, 1)):
            env = {'resource_stamina_paid': paid, 'resource_stamina_until': until, 'world': SimpleNamespace(time=now)}
            self.assertEqual(helper('survival_food_workload', 'workload', env)(workload), want, (paid, until, now, workload))
        life = LIFE.read_text(encoding='utf-8')
        block = life[life.index('settle_stamina_recovery(stamina_before, TRUE)'):life.index('else if (stamina_conserve_ticks)')]
        self.assertIn('if (recovered > 0 && stat == CONSCIOUS)', block)
        self.assertIn('burn_calories(recovered * KCAL_PER_STAMINA_RECOVERED)', block)
        self.assertIn('#define KCAL_PER_STAMINA_RECOVERED 0.5', CALORIES)

    def test_stomach_empties_at_the_intended_rate(self):
        run = projected(2, 1, 1)
        awake_drop = 600 - run(False, 0, 600, 500, 1, 1, 1)[0]
        asleep_drop = 600 - run(False, 1, 600, 500, 1, 1, 1)[0]
        self.assertAlmostEqual(600 / awake_drop / 60, 20)
        self.assertAlmostEqual(600 / asleep_drop / 3600, 8)

    def test_overfull_empties_four_times_faster_without_extra_calorie_burn(self):
        run = projected(2, 1, 1)
        ordinary = run(False, 0, 600, 500, 1, 1, 1)
        stuffed = run(False, 0, 900, 500, 1, 1, 1)
        self.assertEqual(900 - stuffed[0], 4 * (600 - ordinary[0]))
        self.assertEqual(stuffed[1:], ordinary[1:])
        stomach = 900
        for _ in range(150):
            stomach = run(False, 0, stomach, 500, 1, 1, 1)[0]
        self.assertAlmostEqual(stomach, 600)
        self.assertAlmostEqual(run(False, 0, 600.25, 500, 1, 1, 1)[0], 599.5625)
        self.assertAlmostEqual(run(False, 0, 400.25, 500, 1, 1, 1, 400)[0], 399.5625)
        self.assertAlmostEqual(900 - run(False, 1, 900, 500, 1, 1, 1)[0], 4 * DIGEST * ASLEEP_SHARE)
        self.assertEqual(run(True, 1, 900, 500, 1, 1, 1), (900, 500, 0))

    def test_workload_ladder(self):
        food, water, _, _ = helpers()
        self.assertEqual([food(w) for w in range(4)], [FOOD[w] for w in range(4)])
        self.assertEqual([water(w) for w in range(4)], [WATER[w] for w in range(4)])
        # Heavy labour must cost more than ordinary work, which costs more than resting.
        self.assertLess(food(0), food(1))
        self.assertLess(food(2), food(3))
        self.assertGreater(water(3), food(3))

    def test_pools_last_by_workload(self):
        defines = (ROOT / 'code/game/mob/living/carbon/carbon_defines.dm').read_text(encoding='utf-8')
        self.assertIn('var/max_nutrition = 600.0', defines)
        self.assertIn('var/max_water = 500.0', defines)
        food, water, _, _ = helpers()
        calories = (ROOT / 'code/__defines/calories.dm').read_text(encoding='utf-8')
        define = lambda name: float(re.search(r'#define ' + name + r'\s+(\d+)', calories).group(1))
        store, kcal = define('CALORIE_MAX'), define('KCAL_PER_FOOD_POINT')
        hours = lambda m: store / (BASE * kcal * m) / 3600
        # A full calorie store with no food at all (code/modules/diet/calories.dm).
        self.assertGreater(hours(food(0)), 25)            # awake and resting: about 27 hours
        self.assertTrue(15 < hours(food(2)) < 17)         # ordinary work: about 16 hours
        self.assertGreater(hours(food(3)), 8)             # heavy labour: about 9 hours
        self.assertLess(hours(food(3)), hours(food(2)))
        # A full stomach (2,400 kcal) still covers about 2 hours of ordinary work.
        self.assertTrue(110 < 600 / (BASE * food(2)) / 60 < 130)
        self.assertGreater(500 / (BASE * water(2)) / 60, 90)

    def test_climate_follows_body_temperature(self):
        normal = SimpleNamespace(ID=0)
        desert = SimpleNamespace(ID=2)
        for body, cold_food, hot_water in ((310.15, 1, 1), (306.15, 1, 1), (305.15, 1.3, 1), (295.15, 1.6, 1),
                                           (312.15, 1, 1), (313.15, 1, 1.5)):
            _, _, climate_food, climate_water = helpers(body)
            HEAT[0] = False
            self.assertEqual(climate_food(), cold_food, body)
            self.assertAlmostEqual(climate_water(normal), hot_water, msg=body)
            self.assertAlmostEqual(climate_water(desert), 2.2 * hot_water, msg=body)
            HEAT[0] = True
            self.assertAlmostEqual(climate_water(normal), 2.2 * hot_water, msg=body)
            # A dry land on a continent makes its own thirst; a desert map or a heat wave still counts once.
            HEAT[0] = False
            DRY_LAND[0] = 1.8
            self.assertAlmostEqual(climate_water(normal), 1.8 * hot_water, msg=body)
            self.assertAlmostEqual(climate_water(desert), 2.2 * hot_water, msg=body)
            HEAT[0] = True
            self.assertAlmostEqual(climate_water(normal), 2.2 * hot_water, msg=body)
            DRY_LAND[0] = 1
        HEAT[0] = False

    def test_dry_lands_on_the_continents_make_thirst(self):
        outside, inside = 1, 0
        def dry(climate, continent=True, season='SUMMER', location=outside, storey=0):
            area = SimpleNamespace(climate=climate, location=location)
            env = {'groundwater_enabled': lambda: continent, 'season': season, 'SEASON_WINTER': 'WINTER', 'src': None,
                   'get_area': lambda who: area, 'AREA_OUTSIDE': outside, 'storey_of': lambda who: storey}
            return helper('survival_dry_land_water_m', '', env)()
        self.assertEqual(dry('desert'), 1.8)
        self.assertEqual(dry('semiarid'), 1.4)
        for climate in ('temperate', 'savanna', 'jungle', 'tundra'):
            self.assertEqual(dry(climate), 1, climate)
        # Round maps and other lands without ground water basins keep their thirst.
        self.assertEqual(dry('desert', continent=False), 1)
        self.assertEqual(dry('desert', season='WINTER'), 1)
        self.assertEqual(dry('desert', location=inside), 1)
        self.assertEqual(dry('desert', storey=-1), 1)
        self.assertEqual(dry('desert', storey=2), 1.8)

    def test_weather_negative_control(self):
        source = LIFE.read_text(encoding='utf-8')
        marker = 'map.ID == MAP_NOMADS_DESERT || weather_heat_at(src)'
        self.assertEqual(source.count(marker), 1)
        _, _, _, climate_water = helpers()
        HEAT[0] = False
        self.assertEqual(climate_water(SimpleNamespace(ID=2)), 2.2)
        self.assertEqual(climate_water(SimpleNamespace(ID=0)), 1)


class PoolMigrationTests(unittest.TestCase):
    """Saved characters from the 400/350 pools keep the same fraction of a full stomach."""
    def migrate(self, nutrition, max_nutrition, water, max_water):
        source = (ROOT / 'code/game/mob/living/carbon/human/survival_workload.dm').read_text(encoding='utf-8')
        body = source[source.index('/mob/living/human/after_load()'):]
        body = body.replace('\t. = ..()\n', '')
        wrapped = body.replace('/mob/living/human/after_load()', '/check()') + '\treturn (nutrition, max_nutrition, water, max_water)\n'
        initial = {'max_nutrition': 600, 'max_water': 500}
        env = {'initial': lambda name: initial[name], 'species': None, 'body_build': None, 'regenerate_icons': lambda refresh_hud=True: None}
        # initial(max_nutrition) reads the field name, not its current value.
        wrapped = wrapped.replace('initial(max_nutrition)', 'initial("max_nutrition")').replace('initial(max_water)', 'initial("max_water")')
        return ADAPTER.project(wrapped, '/check', 'nutrition, max_nutrition, water, max_water', env)(
            nutrition, max_nutrition, water, max_water)

    def test_old_pools_scale_up(self):
        self.assertEqual(self.migrate(400, 400, 350, 350), (600, 600, 500, 500))
        self.assertEqual(self.migrate(200, 400, 175, 350), (300, 600, 250, 500))
        self.assertEqual(self.migrate(-40, 400, 0, 350), (-60, 600, 0, 500))

    def test_new_pools_untouched(self):
        self.assertEqual(self.migrate(123, 600, 77, 500), (123, 600, 77, 500))


if __name__ == '__main__':
    unittest.main()
