"""Temperature-driven food keeping: source contracts. Behaviour is in probe.dm:

    python3 tests/food_temperature/test_source.py
    python3 tests/ecology_spawning/run_linux.py . tests/food_temperature/probe.dm
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/1713/food_temperature.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class FoodTemperatureSource(unittest.TestCase):
    def test_included_once(self):
        self.assertEqual(read('civ13.dme').count('#include "code\\modules\\1713\\food_temperature.dm"'), 1)

    def test_food_hook_is_last(self):
        food = read('code/modules/reagents/reagent_containers/food.dm')
        self.assertIn('return food_temperature_step(src, step, own_cold) //', food)
        # Only places that make their own cold skip the air.
        self.assertEqual(food.count('own_cold = TRUE'), 2)
        self.assertIn('own_cold = IH.is_cold()', food)

    def test_reads_get_temp(self):
        source = read(SOURCE)
        self.assertIn('decay_temp = get_temp(src)', source)
        self.assertIn('var/tmp/decay_temp', source)

    def test_defines_undefined(self):
        source = read(SOURCE)
        for define in re.findall(r'(?m)^#define (\w+)', source):
            self.assertIn('#undef %s' % define, source)

    def test_frozen_examine(self):
        snacks = read('code/modules/reagents/reagent_containers/food/snacks.dm')
        self.assertIn('if (decay > 0 && food_frozen()) // food_temperature.dm', snacks)


if __name__ == '__main__':
    unittest.main()
