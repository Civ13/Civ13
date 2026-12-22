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
            if y in build_map.CATWALKS.values():
                continue
            for x in range(build_map.BX + 1, build_map.BX + 31):
                if second.char[x, y] != " ":
                    self.assertNotEqual(first.char[x, y], " ", (x, y))
            self.assertGreaterEqual(sum(first.char[x, y] != " " and second.char[x, y] == " " for x in range(build_map.BX + 1, build_map.BX + 31)), 6)

    def test_every_length_of_truss_has_a_walkway(self):
        """Somebody has to be able to reach the lamps: a catwalk or a gallery runs beside all of the rig."""
        hung = [(level, x, y) for level in self.levels[1:3] for (x, y), things in level.things.items() if any(re.search(r"/concert/truss(?!_leg)", t) for t in things)]
        self.assertGreater(len(hung), 70)
        for level, x, y in hung:
            beside = {level.char.get((x + dx, y + dy), " ") for dx, dy in ((0, 1), (0, -1), (1, 0), (-1, 0))}
            self.assertTrue(beside - set(" #="), (level.title, x, y))

    def test_lamps_face_out_from_their_walkway(self):
        """Nobody hangs a lamp to shine at the catwalk it is reached from."""
        seen = 0
        for storey, y, x, lamp in ((s, y, x, t) for s in (1, 2) for (x, y), things in self.levels[s].things.items() for t in things if "/light/mover" in t or "/light/laser" in t):
            aim = float(re.search(r"rest_angle = (-?[\d.]+)", lamp).group(1))
            side = {build_map.BX + 4: -75, build_map.BX + 27: 75}.get(x) if storey == 2 and y < 27 else None
            out = side or (180 if storey == 1 and y > build_map.CATWALKS[1] else 0)
            self.assertLessEqual(abs((aim - out + 180) % 360 - 180), 30, (storey, x, y))
            seen += 1
        self.assertGreater(seen, 30)

    def test_sofas_have_an_arm_at_each_end(self):
        """The l and r pieces are the left and right arms of whoever sits there, so facing south r is the west end."""
        ends = 0
        for level in self.levels:
            sofas = {at: re.search(r"fancy_sofa(?:/([lr]))?(?:\{dir = (\d)\})?$", thing).groups()
                     for at, things in level.things.items() for thing in things if "/fancy_sofa" in thing}
            for (x, y), (end, facing) in sofas.items():
                west_end = "l" if facing == "1" else "r"
                beside = {side: sofas.get((x + side, y), (None, None))[1] == facing for side in (-1, 1)}
                self.assertEqual(beside, {-1: end != west_end, 1: end is None or end == west_end}, (level.title, x, y))
                ends += end is not None
        self.assertGreater(ends, 40)

    def test_both_pieces_of_a_flight_face_the_way_it_climbs(self):
        """The view draws the steps by the direction of the pieces, so the upper one has to match the lower one."""
        for (storey, x, y), way in build_map.FLIGHTS.items():
            for level, piece in ((storey, "stairsup"), (storey + 1, "stairsdown")):
                self.assertIn(f"/ww2/{piece}{{dir = {way}}}", " ".join(self.levels[level].things[x, y]), (level, x, y))

    def test_the_band_stands_where_it_can_play(self):
        """Whoever plays the drums or the keyboard faces them from the tile behind."""
        stage = self.levels[0]
        for ch in "&$":
            (x, y), = [at for at, c in stage.char.items() if c == ch and at[1] < 27]
            self.assertIn(stage.char[x, y + 1], build_map.WAYS_OUT_OF_FLOOR)


class Lights(unittest.TestCase):
    """No lamp may flash more than three times a second: faster flashes can bring on fits."""

    def setUp(self):
        self.text = GEAR.read_text()

    def define(self, name):
        return float(re.search(rf"#define {name} ([\d.]+)", self.text).group(1))

    def test_flashes_keep_under_three_a_second(self):
        self.assertGreater(self.define("CONCERT_FLASH_GAP"), 10 / 3)
        for look in ("BEAT", "STROBE"):
            self.assertRegex(self.text, rf"CONCERT_LOOK_{look}\b")
        self.assertGreaterEqual(self.text.count("flash_gap() -"), 2)

    def test_shortest_fade_is_over_two_seconds(self):
        self.assertGreaterEqual(self.define("CONCERT_BEAT_MIN") * self.define("CONCERT_FADE_BEATS"), 20)

    def test_every_animation_is_timed_by_the_beat(self):
        calls = [line for line in self.text.splitlines() if re.search(r"\banimate\(", line)]
        self.assertGreater(len(calls), 8)
        for line in calls:
            self.assertRegex(line, r"time = (slow\(|time\b|quarter\b|lead_in\(|step\[2\])", line.strip())
            self.assertIn("SINE_EASING", line)
        for beats in re.findall(r"time = slow\((\d+)\)", self.text):
            self.assertGreaterEqual(int(beats), self.define("CONCERT_FADE_BEATS"))


if __name__ == "__main__":
    unittest.main()
