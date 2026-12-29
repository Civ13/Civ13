"""How Ada finds a place to live on the map of the land (tools/agent-control/settling.py), without the game."""
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_progress import BENCH, look, me, situation  # noqa: E402

import greens  # noqa: E402
import lands  # noqa: E402
import progress  # noqa: E402
import prosperity  # noqa: E402
import routines  # noqa: E402
import scripts  # noqa: E402
import settling  # noqa: E402


def country(climate=lambda x, y: ("jungle", 400) if x < 100 else ("", 0), pace=lambda x, y: 1, wide=200, high=60, low=lambda x, y: False):
    """A land with a jungle in its west and mild country in its east, a brook down the middle of that and rock beyond it."""
    out = {}
    for x in range(1, wide + 1):
        for y in range(1, high + 1):
            brook, rock = x == 130, x >= 150 and y >= 50
            out[x, y] = (*climate(x, y), None if rock else settling.SHALLOW if brook else pace(x, y), "water" if brook else "rock" if rock else "low" if low(x, y) else "")
    return out


class PlaceTests(unittest.TestCase):
    def choose(self, here, **kw):
        ground = country(**kw)
        with patch.object(settling, "land", return_value=ground):
            return settling.choose("gaia", here), ground

    def test_out_of_the_jungle_to_open_ground_near_a_brook(self):
        way, ground = self.choose((40, 30, 1))
        self.assertEqual(ground[tuple(way[-1])][0], "")
        self.assertTrue(settling.WATER_NEAR <= 130 - way[-1][0] <= settling.WATER_FAR, way)
        self.assertLess(settling.lacks(ground, tuple(way[-1])), 60)
        steps = [max(abs(b[0] - a[0]), abs(b[1] - a[1])) for a, b in zip([[40, 30], *way], way)]
        self.assertLessEqual(max(steps), settling.STRETCH)

    def test_where_it_is_good_already_she_stays(self):
        self.assertEqual(self.choose((126, 30, 1))[0], [])

    def test_ground_that_the_tide_comes_to_is_no_place_to_settle(self):
        way, ground = self.choose((126, 30, 1), low=lambda x, y: 100 <= x < 140)
        self.assertGreater(way[-1][0], 140)
        self.assertEqual(settling.lacks(ground, (126, 30)) - settling.lacks(country(), (126, 30)), settling.FLOODS * 18 / 19)  # all but the brook itself
        self.assertEqual(self.choose((126, 30, 1), low=lambda x, y: x > 133)[0], [])  # a strip of it at the edge of her yard does no harm

    def test_a_river_nobody_can_wade_is_walked_round_and_piranhas_too(self):
        way, _ = self.choose((60, 30, 1), pace=lambda x, y: None if x == 80 and y > 5 else 1)
        self.assertGreater(way[-1][0], 100)
        far, _ = settling._ways(country(pace=lambda x, y: None if x == 80 and y > 5 else 1), (60, 30))
        self.assertEqual(far[81, 30], 21 + 2 * 25)
        far, _ = settling._ways(country(pace=lambda x, y: settling.PIRANHAS if x == 80 and y > 5 else 1), (60, 10))
        self.assertEqual(far[81, 10], 21 + 2 * 5)

    def test_the_other_side_of_deep_water_is_out_of_reach(self):
        way, _ = self.choose((40, 30, 1), pace=lambda x, y: None if x == 60 else 1)
        self.assertLess(max([40] + [x for x, _ in way]), 60)


class WayTests(unittest.TestCase):
    def turn(self, box, x, y=30, near=(), jobs=False, **kw):
        observation = look(me(x=x, y=y, **kw), near)
        observation["memory_identity"] = {"region": "gaia"}
        sit = situation(observation, box)
        sit.box.setdefault("prosperity", {})
        with patch.object(settling, "land", return_value=self.land), patch.object(lands, "file_of", return_value=Path("some.dmm")):
            return [job.name for job in prosperity.jobs(sit)] if jobs else progress.do(sit, "settle")

    def setUp(self):
        self.land = country()

    def test_it_comes_before_all_else_until_she_is_there(self):
        box = {}
        self.assertEqual(self.turn(box, 40, jobs=True)[0], "settle")
        plan = self.turn(box, 40)
        for _ in range(12):
            if plan == scripts.DONE:
                break
            self.assertEqual(plan[0]["do"], "travel")
            x = plan[0]["x"]
            plan = self.turn(box, x, plan[0]["y"])
        self.assertEqual(plan, scripts.DONE)
        self.assertGreater(x, 100)
        self.assertNotIn("settle", self.turn(box, x, jobs=True))

    def test_it_comes_before_her_first_tools(self):
        # A flint, an axe and a campfire where she woke up: that fire counted as a home, and she stayed among the panthers.
        observation = look(me(x=40, y=30), [{"ref": "[0xrock]", "name": "rock", "type": "/obj/structure/wild/rock", "dx": 1, "dy": 0}])
        observation["memory_identity"] = {"region": "gaia"}
        for box, name in (({"prosperity": {}}, "work: walk to a good place to live"), ({"prosperity": {"settle": {"done": True}}}, "work: make flint")):
            with patch.object(settling, "land", return_value=self.land), patch.object(lands, "file_of", return_value=Path("some.dmm")):
                self.assertEqual(routines.Routines()._work(situation(observation, box))[0], name)

    def test_whoever_has_a_home_stays_there(self):
        for box in ({"study": {"bench": [41, 30, 1]}}, {"home": {"x": 41, "y": 30, "z": 1}}, {"prosperity": {"home": [41, 30, 1]}}):
            self.assertNotIn("settle", self.turn(box, 40, jobs=True), box)

    def test_a_fire_lit_on_the_way_is_no_home_but_a_bench_is(self):
        box = {}
        self.turn(box, 40)
        box["home"] = {"x": 45, "y": 30, "z": 1}
        self.assertEqual(self.turn(box, 45, jobs=True)[0], "settle")
        box["study"] = {"bench": [46, 30, 1]}
        self.assertNotIn("settle", self.turn(box, 45, near=[BENCH], jobs=True))

    def test_what_she_cannot_get_to_is_let_be(self):
        box, goals = {}, []
        for _ in range(settling.TRIES * settling.LOST):
            goals.append(self.turn(box, 40)[0]["x"])
        self.assertEqual(len(set(goals)), settling.LOST)  # one mark after another
        self.assertEqual(self.turn(box, 40), scripts.DONE)

    def test_a_land_without_a_map_asks_for_nothing(self):
        observation = look(me(x=40))
        self.assertFalse(settling.due(situation(observation, {})))


class FarTests(unittest.TestCase):
    """Long walks by the map, for what is not to be had near her home."""

    def way(self, here, tiles, most=settling.LIMIT, **kw):
        with patch.object(settling, "land", return_value=country(**kw)):
            return settling.way_to("gaia", here, tiles, most)

    def test_the_nearest_of_them_on_foot(self):
        wall = lambda x, y: None if x == 80 and y > 5 else 1  # noqa: E731
        self.assertEqual(self.way((60, 30, 1), [(75, 30), (30, 30)])[1], 15)
        way, far = self.way((60, 30, 1), [(85, 30), (30, 30)], pace=wall)  # nearer as the crow flies, but round the end of the river
        self.assertEqual((way[-1], far), ([30, 30], 30))
        marks = [[60, 30], *way]
        self.assertLessEqual(max(abs(b[0] - a[0]) + abs(b[1] - a[1]) for a, b in zip(marks, marks[1:])), settling.STRETCH)

    def test_none_when_none_can_be_reached(self):
        for here, tiles, kw in (((60, 30, 1), [(85, 30)], {"pace": lambda x, y: None if x == 80 else 1}), ((60, 30, 1), [(85, 30)], {"most": 20}),
                                ((60, 30, 1), [], {}), ((500, 500, 1), [(85, 30)], {})):
            self.assertEqual(self.way(here, tiles, **kw), ([], None))
        with patch.object(settling, "land", return_value={}):
            self.assertEqual(settling.way_to("nowhere", (60, 30, 1), [(85, 30)]), ([], None))

    def test_she_follows_the_marks_and_gives_up_what_no_walk_brings_nearer(self):
        memo = {"way": [[70, 30], [90, 30], [95, 30]]}
        self.assertEqual(settling.follow(memo, (60, 30, 1)), [{"do": "travel", "x": 70, "y": 30}])
        self.assertEqual(settling.follow(memo, (71, 31, 1)), [{"do": "travel", "x": 90, "y": 30}])
        self.assertIsNone(settling.follow(memo, (95, 30, 1)))
        lost = {"way": [[70, 30], [90, 30], [110, 30], [130, 30]]}
        walks = [settling.follow(lost, (60, 30, 1)) for _ in range(settling.TRIES * settling.LOST + 1)]
        self.assertEqual((walks[-1], None in walks[:-1]), (None, False))


class MapTests(unittest.TestCase):
    def test_the_map_of_gaia_is_read(self):
        ground = settling.land("gaia")
        self.assertGreater(len(ground), 100000)
        jungle, mild = (440, 140), (436, 248)
        self.assertEqual((ground[jungle][0], ground[mild][0]), ("jungle", ""))
        self.assertGreater(settling.lacks(ground, jungle), settling.lacks(ground, mild) + 300)

    def test_the_low_ground_of_gaia_is_read_from_its_heights(self):
        """Her fire on the beach at (174, 253) went out with each tide; her house at (163, 243) stayed dry."""
        low = lands.wet(lands.file_of("gaia"))
        self.assertEqual([place in low for place in ((174, 253), (176, 255), (163, 243))], [True, True, False])
        self.assertEqual(settling.land("gaia")[174, 253][3], "low")

    def test_where_mushrooms_and_pines_grow_on_gaia(self):
        """Her home of the 29th, in dry country, had no mushroom within ninety tiles: she walked round it for half an hour in vain."""
        home, forest = (179, 122, 1), (160, 242)
        soil, pines = greens.wild("gaia"), greens.wild("gaia", pines=True)
        self.assertEqual((home[:2] in soil, forest in soil, forest in pines), (False, True, False))
        for tiles in (soil, pines):
            way, far = settling.way_to("gaia", home, tiles, greens.FAR)
            self.assertTrue(80 <= far <= 100 and tuple(way[-1]) in tiles, (way[-1:], far))
        self.assertEqual(greens.wild("a land without a map"), frozenset())

    def test_low_ground_is_what_the_tide_and_the_floods_reach(self):
        """North stands first in both files. The rows of numbers of rivers in the flood file come before its heights."""
        with tempfile.TemporaryDirectory() as folder, patch.object(lands, "HEIGHTS", Path(folder)):
            place = Path(folder) / "isle.dmm"
            self.assertEqual(lands.wet(place), set())
            (Path(folder) / "isle.txt").write_text("heights\nsize 3 2\nz 1\nA12\n220\n")
            self.assertEqual(lands.wet(place), {(1, 2), (3, 1)})
            (Path(folder) / "isle.flood.txt").write_text("floods\nsize 3 2\nz 1\nreaches 1\nbrook\n000101\n000001\n.B3\n..2\n")
            self.assertEqual(lands.wet(place), {(1, 2), (3, 1), (2, 2)})


if __name__ == "__main__":
    unittest.main()
