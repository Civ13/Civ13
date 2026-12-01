"""Eating refusal follows the stomach size, not a fixed fullness number.

Gaia 2026-11-15: after the food pool grew from 400 to 600, the old fixed limit
of 580 (nutrition + 160 + stomach nutriment) turned people away from food at
about 70 % of the hunger bar, so fresh characters could not eat for most of an
hour. The limit must follow max_nutrition. Since the calorie rework the
stomach can be stuffed to STOMACH_STUFFED_SHARE of max_nutrition to bank
calories (code/modules/diet/calories.dm), and the limit sits above that.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
CARBON = ROOT / 'code/game/mob/living/carbon/carbon.dm'
DEFINES = ROOT / 'code/game/mob/living/carbon/carbon_defines.dm'
CALORIES = ROOT / 'code/__defines/calories.dm'
CALORIE_PROCS = ROOT / 'code/modules/diet/calories.dm'
EATERS = [
    ROOT / 'code/modules/reagents/reagent_containers/food/snacks.dm',
    ROOT / 'code/game/objects/items/weapons/material/kitchen.dm',
]


def proc_body(text, signature):
    start = text.index(signature)
    rest = text[start + len(signature):]
    end = re.search(r'\n(?=\S)', rest)
    return rest[: end.start() if end else len(rest)]


class FullnessLimitTest(unittest.TestCase):
    def setUp(self):
        carbon = CARBON.read_text(encoding='utf-8')
        self.fullness = proc_body(carbon, '/mob/living/human/proc/get_fullness()')
        self.limit = proc_body(carbon, '/mob/living/human/proc/food_fullness_limit()')
        self.max_nutrition = float(re.search(r'var/max_nutrition\s*=\s*([\d.]+)',
                                             DEFINES.read_text(encoding='utf-8')).group(1))
        self.stuffed = float(re.search(r'#define STOMACH_STUFFED_SHARE\s+([\d.]+)',
                                       CALORIES.read_text(encoding='utf-8')).group(1))
        self.capacity = proc_body(CALORIE_PROCS.read_text(encoding='utf-8'), '/mob/living/human/proc/stomach_capacity()')

    def test_limit_follows_max_nutrition(self):
        self.assertRegex(self.limit, r'return\s+stomach_capacity\(\)\s*\+\s*\d+')
        self.assertRegex(self.capacity, r'return\s+max_nutrition\s*\*\s*STOMACH_STUFFED_SHARE')
        self.assertGreater(self.stuffed, 1)

    def test_hungry_character_can_eat(self):
        offset = float(re.search(r'\)\s*\+\s*(\d+)', self.fullness).group(1))
        extra = float(re.search(r'stomach_capacity\(\)\s*\+\s*(\d+)', self.limit).group(1))
        limit = self.max_nutrition * self.stuffed + extra
        # An empty stomach at 95 % of the bar still has room for a bite.
        self.assertLess(self.max_nutrition * 0.95 + offset, limit)
        # A full bar with nothing left to digest is still within the limit,
        # so a player can overeat to bank calories.
        self.assertLess(self.max_nutrition + offset, limit)

    def test_no_fixed_limit_left(self):
        for path in EATERS:
            text = path.read_text(encoding='utf-8')
            self.assertNotRegex(text, r'fullness\(?\)?\s*[<>]=?\s*580', path.name)
            self.assertIn('food_fullness_limit()', text, path.name)


if __name__ == '__main__':
    unittest.main()
