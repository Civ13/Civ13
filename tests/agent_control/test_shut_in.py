"""How Ada gets out of a place with walls on every side (tools/agent-control/shut_in.py), and builds none round herself (blueprints.py)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_maker import works  # noqa: E402
from test_progress import item, lay  # noqa: E402

import blueprints  # noqa: E402
import routines  # noqa: E402
import shut_in  # noqa: E402

HATCHET = item("flint hatchet", "/obj/item/weapon/material/hatchet/tribal/flint", amount=None)
HAMMER = item("stone hammer", shut_in.HAMMER + "/stone", amount=None)
LOGS = item("wood logs", "/obj/item/stack/material/wood", 5)


def wall(dx, dy, name="log wall", kind="/obj/covers/wood_wall/log", **kw):
    return dict({"ref": f"[0xb{dx},{dy}]", "name": name, "type": kind, "dx": dx, "dy": dy, "dense": 1}, **kw)


def heights(*rock):
    """Level ground around her, with rock where the offsets say."""
    return [[None if (dx, dy) in rock else 0 for dx in range(-4, 5)] for dy in range(-4, 5)]


CORNER = heights((0, -1), (1, 0))  # rock to the south and the east
WALLS = [wall(0, 0), wall(-1, 0), wall(0, 1)]  # the live case of 2026-12-28: the last log laid on the corner she stood on


def shut(*near, ground=CORNER, right=None, box=None, **kw):
    return works([*WALLS, *near], here={"ground": ground}, right=right, box=box if box is not None else {}, **kw).sit


def blows(plan):
    """(the steps before the first blow, how many blows, where)."""
    done = plan[0]["steps"]
    hits = [step["target"] for step in done if step["do"] == "click"]
    return [step for step in done if step["do"] != "click"], len(hits), set(hits)


class WayOutTests(unittest.TestCase):
    def test_between_two_walls_and_the_rock_she_hits_a_wall_until_it_gives_way(self):
        plan = shut_in.way_out(shut(right=HATCHET))
        steps, count, where = blows(plan)
        self.assertEqual(([step["intent"] for step in steps], count), (["harm", "help"], shut_in.BLOWS))
        self.assertIn(where, ({"[0xb-1,0]"}, {"[0xb0,1]"}))
        self.assertLessEqual(len(plan[0]["steps"]) + 3, 32)  # what one request takes, with three steps to bring the tool to hand
        self.assertTrue(all(step["soft"] for step in plan[0]["steps"]))  # the wall may be gone before the last blow

    def test_what_lies_at_her_feet_is_picked_up_first(self):
        self.assertEqual(shut_in.way_out(shut(lay(HATCHET, 0, 0))), [{"skill": "pick_up", "target": lay(HATCHET, 0, 0)["ref"]}])

    def test_a_hammer_takes_a_finished_wall_down_and_a_roof_on_it_makes_her_break_it(self):
        sit = shut(right=HAMMER)
        self.assertEqual(blows(shut_in.way_out(sit))[:2], ([{"do": "intent", "intent": "help", "soft": True}], 1))
        self.assertEqual(blows(shut_in.way_out(sit))[1], shut_in.BLOWS)

    def test_with_nothing_but_logs_she_makes_a_stick(self):
        self.assertEqual(shut_in.way_out(shut(right=LOGS)), [{"do": "craft", "recipe": "digging stick", "material": "wood log"}])
        self.assertIsNone(shut_in.way_out(shut()))

    def test_an_open_side_a_door_or_a_wide_place_is_no_trap(self):
        box = {"shut_in": {"[0xb0,1]": 3}}
        self.assertIsNone(shut_in.way_out(shut(right=HATCHET, ground=heights((0, -1)), box=box)))
        self.assertNotIn("shut_in", box)
        room = [wall(dx, dy) for dx in range(-2, 3) for dy in range(-2, 3) if max(abs(dx), abs(dy)) == 2]
        closed = works(room, here={"ground": heights()}, right=HATCHET, box={}).sit
        walk = shut_in.way_out(closed)[0]["steps"][0]  # to a wall she can break
        self.assertEqual((walk["do"], max(abs(walk["x"] - 50), abs(walk["y"] - 50))), ("walk_to", 1))
        room[2] = dict(room[2], name="rustic door", type="/obj/structure/simple_door/key_door/anyone/rustic")
        self.assertIsNone(shut_in.way_out(works(room, here={"ground": heights()}, right=HATCHET, box={}).sit))
        sea = heights(*[(dx, dy) for dx in range(-4, 5) for dy in range(-4, 5) if dx or dy])
        self.assertIsNone(shut_in.way_out(works([], here={"ground": sea}, right=HATCHET, box={}).sit))  # nothing there can be broken

    def test_the_thinnest_side_is_broken_and_a_wall_that_stands_all_blows_is_left(self):
        thick = [*WALLS, wall(-2, 0), wall(-1, 1), wall(-1, -1)]
        sit = works(thick, here={"ground": CORNER}, right=HATCHET, box={}).sit
        self.assertEqual(blows(shut_in.way_out(sit))[2], {"[0xb0,1]"})
        sit = shut(right=HATCHET, box={"shut_in": {"[0xb0,1]": shut_in.TURNS}})
        self.assertEqual(blows(shut_in.way_out(sit))[2], {"[0xb-1,0]"})
        sit = shut(right=HATCHET, box={"shut_in": {"[0xb0,1]": shut_in.TURNS, "[0xb-1,0]": shut_in.TURNS}})
        self.assertIsNone(shut_in.way_out(sit))

    def test_a_tree_across_the_gap_is_felled(self):
        tree = wall(0, 1, "oak tree", "/obj/structure/wild/tree/live_tree", branches=3)
        sit = works([wall(-1, 0, kind="/obj/structure/boulder"), tree], here={"ground": CORNER}, right=HATCHET, box={}).sit
        self.assertEqual(shut_in.way_out(sit), [{"do": "chop", "target": tree["ref"]}])

    def test_it_comes_before_everything_else_she_does(self):
        choice = routines.Routines().choose(shut(right=HATCHET))
        self.assertEqual((choice.name, choice.plan[0]["do"]), ("get out", "work"))

    def test_a_fault_leaves_her_other_routines_to_her(self):
        sit = shut(right=HATCHET, box={"shut_in": 5})
        self.assertNotEqual(getattr(routines.Routines().choose(sit), "name", None), "get out")


class CornerTests(unittest.TestCase):
    """A hut whose south-west corner has rock on both its outer sides."""

    def setUp(self):
        self.project = {"name": "hut", "x": 100, "y": 100, "z": 1, "tries": {}, "skipped": [], "unavailable": []}
        self.corner = (100, 97)

    def seen(self, at, *built, logs=None):
        """What she sees from a tile, with full walls on the tiles built."""
        rock = {(self.corner[0] - 1, self.corner[1]), (self.corner[0], self.corner[1] - 1)}
        near = [wall(x - at[0], y - at[1]) for x, y in built]
        ground = heights(*[(x - at[0], y - at[1]) for x, y in rock])
        held = {"name": "wood logs", "type": "/obj/item/stack/material/wood", "amount": 4}
        me = {"x": at[0], "y": at[1], "z": 1, "ref": "[0x9]", "active_hand": "right", "right_hand": held, "left_hand": None, "carried": [], "items": [held]}
        return {"self": me, "nearby": near, "terrain": [], "here": {"ground": ground}}

    def walls(self):
        return [(piece["x"], piece["y"]) for piece in blueprints.pieces(self.project) if piece["role"] == "wall"]

    def test_that_corner_is_raised_first_while_she_can_still_leave_it(self):
        self.assertEqual(blueprints.next_steps(self.project, self.seen((101, 98)))[1]["key"], "100,97")
        self.project["x"] += 1  # with open ground about it the north row comes first
        self.assertEqual(blueprints.next_steps(self.project, self.seen((101, 98)))[1]["key"], "101,100")

    def test_she_does_not_step_into_it_once_its_neighbours_stand(self):
        built = [tile for tile in self.walls() if tile != self.corner]
        steps, piece, problem = blueprints.next_steps(self.project, self.seen((101, 98), *built))
        self.assertNotEqual((piece["x"], piece["y"]), self.corner)
        self.assertEqual(problem, "")
        self.assertEqual(self.project["skipped"], [])
        # When only the corner is left the house is finished without it.
        rest = [piece for piece in blueprints.pieces(self.project) if piece["role"] != "wall"]
        self.project["skipped"] = [piece["key"] for piece in rest]
        self.assertEqual(blueprints.next_steps(self.project, self.seen((101, 98), *built)), ([], None, ""))
        self.assertIn("100,97", self.project["skipped"])

    def test_she_raises_no_wall_from_a_corner_it_would_shut(self):
        low = wall(0, 0, "log wall sill", "/obj/covers/wood_wall/log_build", logs_missing=3)
        built = [tile for tile in self.walls() if tile not in (self.corner, (101, 97))]
        observation = self.seen((101, 99), *built)
        observation["nearby"].append(dict(low, dx=0, dy=-2))
        steps, piece, _ = blueprints.next_steps(self.project, observation)
        self.assertEqual((piece["x"], piece["y"], steps[0]["target"]), (101, 97, "turf:101,98,1"))
        others = set()
        for turn in range(1, 5):  # when that has not worked out she tries the other sides, never the corner
            self.project["tries"] = {"101,97": turn}
            others.add(blueprints.next_steps(self.project, observation)[0][0]["target"])
        self.assertEqual(others, {"turf:101,98,1", "turf:101,96,1", "turf:102,97,1"})

    def test_the_way_from_a_tile(self):
        ground = blueprints.ground_heights({"here": {"ground": CORNER}}, (50, 50))
        self.assertEqual(blueprints.way_from((50, 50), ground, {}), ())
        shut_up = {(49, 50): {"n": 1}, (50, 51): {"n": 2}}
        self.assertIsNone(blueprints.way_from((50, 50), ground, shut_up))
        self.assertEqual(blueprints.way_from((50, 50), ground, shut_up, lambda row: row["n"] == 2), ((50, 50), {"n": 2}))
        self.assertEqual(blueprints.way_from((50, 50), {}, shut_up), ())  # a look without the ground says nothing


if __name__ == "__main__":
    unittest.main()
