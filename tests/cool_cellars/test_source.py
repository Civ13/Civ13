"""Cool cellars: source contracts. Behaviour is in probe.dm:

    python3 tests/cool_cellars/test_source.py
    python3 tests/ecology_spawning/run_linux.py . tests/cool_cellars/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class CoolCellarsSource(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\cool_cellars.dm"', read('civ13.dme'))

    def test_temperature_hook(self):
        weather = read('code/modules/1713/weather.dm')
        self.assertIn('if (turf_in_cool_cellar(A))', weather)
        self.assertIn('loc_temp = cool_cellar_temperature(loc_temp, A)', weather)
        self.assertIn('if (cellar_heat > 0 && loc_temp < 22)', weather)
        # The cellar answer is taken before the weather changes it.
        self.assertLess(weather.index('turf_in_cool_cellar(A)'), weather.index('var/local_weather = weather_at(A)'))

    def test_food_reads_temperature(self):
        # Cellars keep food through their temperature (food_temperature.dm),
        # not a flat bonus of their own.
        food = read('code/modules/reagents/reagent_containers/food.dm')
        self.assertIn('return food_temperature_step(src, step, own_cold)', food)
        self.assertNotIn('cool_cellar_decay_step', read('code/modules/1713/cool_cellars.dm'))


if __name__ == '__main__':
    unittest.main()
