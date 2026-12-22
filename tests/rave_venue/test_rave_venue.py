"""Offline checks for the rave venue map and its stage lights. Nothing here runs BYOND.

    python3 -I -B tests/rave_venue/test_rave_venue.py
"""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_map  # noqa: E402

GEAR = ROOT / "code/modules/1713/concert_gear.dm"


class Venue(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.levels = build_map.build()

    def test_levels_match_the_generator(self):
        self.assertEqual(build_map.LEVELS_PATH.read_text(), build_map.render(self.levels), "run tests/rave_venue/build_map.py --fold")

    def test_every_room_is_reached_on_foot(self):
        self.assertEqual(build_map.problems(self.levels), [])

    def test_rooms_are_furnished(self):
        for level in self.levels[:3]:
            self.assertLessEqual(build_map.bare(level), 0.4, level.title)

    def test_each_gallery_stands_back_from_the_one_below(self):
        """A camera on the top gallery must see the floor and the lower gallery's front row."""
        first, second = self.levels[1], self.levels[2]
        for y in range(15, 27):
            for x in range(build_map.BX + 1, build_map.BX + 31):
                if second.char[x, y] != " ":
                    self.assertNotEqual(first.char[x, y], " ", (x, y))
            self.assertGreaterEqual(sum(first.char[x, y] != " " and second.char[x, y] == " " for x in range(build_map.BX + 1, build_map.BX + 31)), 6)

    def test_no_patterned_floor(self):
        """The game's carpets are a woven lattice, and tiles and planks make checks and stripes."""
        text = build_map.LEVELS_PATH.read_text()
        for pattern in ("/turf/floor/carpet", "/turf/floor/wood", "checker", "mgrid", "marble\"", "/covers/sidewalk", "barricade/steel_crowd"):
            self.assertNotIn(pattern, text)


class Lights(unittest.TestCase):
    """Stage lights sweep and fade. A flash can bring on migraines and fits."""

    def setUp(self):
        self.text = GEAR.read_text()

    def define(self, name):
        return float(re.search(rf"#define {name} ([\d.]+)", self.text).group(1))

    def test_a_lit_lamp_never_goes_dark(self):
        self.assertGreaterEqual(self.define("CONCERT_DIMMEST"), 0.5)

    def test_shortest_fade_is_over_two_seconds(self):
        self.assertGreaterEqual(self.define("CONCERT_BEAT_MIN") * self.define("CONCERT_FADE_BEATS"), 20)

    def test_every_animation_is_timed_by_the_beat(self):
        calls = [line for line in self.text.splitlines() if re.search(r"\banimate\(", line)]
        self.assertGreater(len(calls), 8)
        for line in calls:
            self.assertRegex(line, r"time = (slow\(|time\b)", line.strip())
            self.assertIn("SINE_EASING", line)
        for beats in re.findall(r"time = slow\((\d+)\)", self.text):
            self.assertGreaterEqual(int(beats), self.define("CONCERT_FADE_BEATS"))


if __name__ == "__main__":
    unittest.main()
