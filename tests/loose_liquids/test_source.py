"""Loose water and lava: source contracts and sprite check. Behaviour is in probe.dm:

    python3 tests/loose_liquids/test_source.py
    python3 tests/ecology_spawning/run_linux.py . tests/loose_liquids/probe.dm 90
    python3 tests/ecology_spawning/run_linux.py . tests/loose_liquids/save_probe.dm
"""
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LIQUIDS = 'code/modules/1713/liquids/'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc_body(text, name):
    return re.split(r'\n(?=[/#])', text.split(name + '(', 1)[1], maxsplit=1)[0]


class LooseLiquidSource(unittest.TestCase):
    def test_every_file_is_in_the_build(self):
        dme = read('civ13.dme')
        for path in ('code/__defines/liquids.dm', LIQUIDS + 'loose_liquid.dm', LIQUIDS + 'liquid_feeds.dm',
                     LIQUIDS + 'crater_eruptions.dm', 'code/processes/liquids.dm'):
            self.assertIn('#include "' + path.replace('/', '\\') + '"', dme)

    def test_globals_are_made_on_first_use(self):
        for name in ('loose_liquid', 'liquid_feeds', 'crater_eruptions'):
            for line in re.findall(r'(?m)^var/global/.*$', read(LIQUIDS + name + '.dm')):
                self.assertNotIn('list(', line)
                self.assertNotIn('new', line)

    def test_an_eruption_is_warned_of_first(self):
        craters = read(LIQUIDS + 'crater_eruptions.dm')
        self.assertIn('#define ERUPTION_WARNING (10 MINUTES)', craters)
        self.assertIn('map.persistence && map.terrain_height_file', craters)
        minute = proc_body(craters, '/proc/crater_minute')
        self.assertIn('crater_rumble()', minute)
        self.assertNotIn('crater_erupt(', minute)
        rumble = proc_body(craters, '/proc/crater_rumble')
        self.assertLess(rumble.index('crater_tell('), rumble.index('crater_erupt), T), ERUPTION_WARNING)'))

    def test_only_river_water_pours_down_steps_and_is_drawn_as_a_flood(self):
        self.assertIn('/proc/river_flood_depth_at(', read('code/modules/1713/river_flood.dm'))
        self.assertIn('river_flood_depth_at(head) >= CELLAR_POUR_DEPTH', read('code/modules/1713/flood_storey_cellars.dm'))
        self.assertIn('flood_band(river_flood_depth_at(locate(', read('code/modules/1713/flood_effects.dm'))

    def test_water_that_already_stood_stays_put(self):
        feeds = read(LIQUIDS + 'liquid_feeds.dm')
        self.assertIn('var/runs_out = FALSE', feeds)
        self.assertIn('var/molten_units = 0', feeds)
        caverns = read('code/modules/multiz/storey_rock_caverns.dm')
        self.assertIn('W.runs_out = TRUE', caverns)
        self.assertIn('L.molten_fill()', caverns)
        self.assertNotIn('liquid_feed_check', read('code/modules/persistence/functions.dm'))

    def test_a_shut_sluice_gate_holds_a_canal(self):
        trench = read('code/modules/1713/trench.dm')
        self.assertIn('if (flooded || !map || sluice_gate_shut(src))', trench)
        self.assertIn('if (sluice_gate_shut(water))', trench)

    def test_sprites_match_their_script(self):
        result = subprocess.run([sys.executable, 'tests/sprites/create_loose_liquid.py', '--check'],
                                cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == '__main__':
    unittest.main()
