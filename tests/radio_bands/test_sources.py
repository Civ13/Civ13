"""Offline wiring checks for radio bands (code/modules/1713/radio_bands.dm).

The native probe (probe.dm, run with tests/ecology_spawning/run_linux.py)
checks the behaviour.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\radio_bands.dm"', read('civ13.dme'))

    def test_hearing_asks_the_band(self):
        self.assertIn('radio_band_blocked(origin, destination)', read('code/game/mob/hear_say.dm'))

    def test_relay_and_tuning_use_the_band(self):
        radio = read('code/modules/1713/radio.dm')
        self.assertIn('radio_reaches_surface(R, R:freq)', radio)
        self.assertIn('radio_tune_prompt(R, user)', radio)
        self.assertNotIn('150-300, no decimals', radio)


if __name__ == '__main__':
    unittest.main()
