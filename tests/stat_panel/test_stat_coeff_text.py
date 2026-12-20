"""Stat panel coefficients read with two decimals (human.dm stat_coeff_text).

The old padding appended "0" to any value on a list of tenths, so a whole
coefficient such as 3 read "30x average". run.py checks the same cases on the
pinned DreamDaemon.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HUMAN = (ROOT / 'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')


def proc_body(name):
    match = re.search(r'^/proc/' + name + r'\(.*?\n((?:\t.*\n|\n)+)', HUMAN, re.M)
    if not match:
        raise AssertionError(name + ' not found')
    return match.group(1)


class StatCoeffText(unittest.TestCase):
    def test_old_tenths_padding_is_gone(self):
        self.assertNotIn('coefflist', HUMAN)
        self.assertNotIn('coeff = "[coeff]0"', HUMAN)

    def test_stat_panel_uses_formatter(self):
        self.assertIn('var/coeff = stat_coeff_text(getStatCoeff(statname))', HUMAN)
        self.assertIn('"[coeff]x average"', HUMAN)

    def test_formatter_rounds_to_cents_and_pads(self):
        body = proc_body('stat_coeff_text')
        self.assertIn('round(max(0, coeff) * 100, 1)', body)
        self.assertIn('frac = cents % 100', body)
        self.assertIn('[(cents - frac) / 100].[frac < 10 ? "0" : ""][frac]', body)


if __name__ == '__main__':
    unittest.main()
