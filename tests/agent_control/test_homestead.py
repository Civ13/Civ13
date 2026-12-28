"""Her house and well (tools/agent-control/homestead.py): doors, bars, locks, stores, shelter and digging, played out on a small stand-in for the game."""
import sys
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "agent-control"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import autopilot  # noqa: E402
import blueprints  # noqa: E402
import goods  # noqa: E402
import homestead  # noqa: E402
import progress  # noqa: E402
import prosperity  # noqa: E402
import routines  # noqa: E402
import ways  # noqa: E402
from test_progress import AXE, ME, STONE_AGE, item, logs, look, me, standing_house  # noqa: E402

DOOR, BAR = "[0xdoor]", "[0xbar]"
KEY = {"ref": "[0xkey]", "name": "wooden key", "type": homestead.KEY + "/wooden", "size": 1}
BAR_ROW = {"ref": BAR, "name": "wooden door bar", "type": homestead.BAR, "size": 4}
MUG = {"ref": "[0xmug]", "name": "wood mug", "type": "/obj/item/weapon/reagent_containers/food/drinks/bottle/tribal/mug", "size": 2}
SITE = {"name": "cabin", "x": 60, "y": 60, "z": 1}
(DX, DY), WITHIN, FRONT = homestead.doorway(SITE)


class House:
    """A cabin with one door, and somebody who walks, clicks and carries by the game's rules (door.dm, door_bars.dm, fitted_locks.dm)."""

    def __init__(self, at, left=None, right=None, bag=(), **door):
        self.at, self.hands, self.active, self.bag, self.ground = at, {"left": left, "right": right}, "right", list(bag), []
        self.door = dict({"open": False, "locked": None, "barred": False, "brackets": False, "blows": 0}, **door)
        self.intent, self.log = "harm", []

    @property
    def inside(self):
        return self.at in blueprints.interior(SITE)

    def passable(self):
        return not self.door["barred"] and not (self.door["locked"] and not self.inside)

    def observation(self):
        here, door = self.at, self.door
        mine = "your side" if self.inside else "far side"
        row = {"kind": "rustic door", "inside": mine}
        if door["open"]:
            row["open"] = 1
        else:
            row["passable"] = int(self.passable())
        if door["locked"] is not None:
            row["lock"] = {"kind": "pin", "locked": int(door["locked"]), "keyhole": "far side" if self.inside else "your side"}
        if door["brackets"]:
            row["bars"] = {mine: "barred" if door["barred"] else "brackets"}
        near = [{"ref": DOOR, "name": "rustic door", "type": "/obj/structure/simple_door/key_door/civ/rustic", "dx": DX - here[0], "dy": DY - here[1], "door": row}] if door["blows"] < 5 else []
        near += [dict(thing, item=True, dx=x - here[0], dy=y - here[1]) for (x, y), thing in self.ground]
        left, right = self.hands["left"], self.hands["right"]
        return look(me(left=left, right=right, items=self.bag, active_hand=self.active, intent=self.intent, x=here[0], y=here[1]), near)

    def run(self, steps):
        for step in steps:
            getattr(self, step["do"])(step)
            self.log.append(step["do"])

    def travel(self, step):
        goal = (step["x"], step["y"])
        if (goal in blueprints.interior(SITE)) != self.inside:
            raise AssertionError("a walk through the door is not left to the way finding")
        self.at = goal

    def move(self, step):
        x, y = blueprints.DIRS[step["dir"]]
        to = (self.at[0] + x, self.at[1] + y)
        assert to != (DX, DY) or self.door["open"], "she walked into a shut door"
        self.at = to

    def click(self, step):
        held = self.hands[self.active]
        thing = next((entry for entry in self.ground if entry[1]["ref"] == step["target"]), None)
        if thing:
            assert held is None, "her hand is full"
            self.ground.remove(thing)
            self.hands[self.active] = thing[1]
            return
        assert step["target"] == DOOR and max(abs(self.at[0] - DX), abs(self.at[1] - DY)) == 1
        assert self.intent == "help", "she kicks the door"
        kind = held["type"] if held else ""
        if kind.startswith(homestead.KEY):
            assert not self.door["open"] and not self.inside
            self.door["locked"] = not self.door["locked"]
        elif kind == homestead.BAR:
            assert self.door["brackets"] and self.inside and not self.door["open"]
            self.door["barred"], self.hands[self.active] = True, None
        elif self.door["barred"]:
            assert held is None and self.inside
            self.door["barred"], self.hands[self.active] = False, dict(BAR_ROW)
        elif kind.startswith("/obj/item/weapon"):
            self.door["blows"] += 1
        elif self.door["open"] or self.passable():
            self.door["open"] = not self.door["open"]

    def swap_hand(self, step):
        self.active = "left" if self.active == "right" else "right"

    def drop(self, step):
        assert self.hands[self.active], "nothing to drop"
        self.ground.append((self.at, self.hands[self.active]))
        self.hands[self.active] = None

    def take(self, step):
        assert self.hands[self.active] is None
        thing = next(row for row in self.bag if step["item"] in (row["type"], row["name"]))
        self.bag.remove(thing)
        self.hands[self.active] = thing

    def equip(self, step):
        self.bag.append(self.hands[self.active])
        self.hands[self.active] = None

    def wait(self, step):
        pass

    def set_intent(self, step):
        self.intent = step["intent"]


House.intent_step = House.set_intent


def through(house, side, site=SITE):
    for _ in range(autopilot.DOOR_ROUNDS):
        steps = homestead.passing(house.observation(), site, side)
        if steps in (homestead.DONE, None):
            return steps
        for step in steps:
            house.set_intent(step) if step["do"] == "intent" else house.run([step])
    raise AssertionError("she never got through: " + " ".join(house.log))


class DoorTests(unittest.TestCase):
    def test_she_goes_out_and_in_and_shuts_it_behind_her(self):
        for side, start, end in (("out", (61, 59), FRONT), ("in", (70, 50), WITHIN)):
            house = House(start)
            self.assertEqual(through(house, side), "done")
            self.assertEqual((house.at, house.door["open"], house.intent), (end, False, "harm"))

    def test_what_she_carries_stays_in_her_hands(self):
        for left, right in ((None, AXE), (MUG, AXE), (MUG, None), (MUG, logs(4)), (AXE, MUG)):
            house = House((61, 59), left, right)
            self.assertEqual(through(house, "out"), "done")
            self.assertEqual((house.hands, house.active, house.door["open"], house.door["blows"]), ({"left": left, "right": right}, "right", False, 0))

    def test_a_locked_door_opens_with_her_key_and_is_locked_again_when_she_leaves(self):
        for hands in ({}, {"right": AXE}, {"left": MUG, "right": AXE}):
            house = House((70, 50), bag=[KEY], locked=True, **hands)
            self.assertEqual(through(house, "in"), "done")
            self.assertEqual((house.at, house.door["open"], house.door["locked"], house.bag), (WITHIN, False, False, [KEY]))
            self.assertEqual(through(house, "out"), "done")
            self.assertEqual((house.at, house.door["open"], house.door["locked"], house.bag), (FRONT, False, True, [KEY]))
            self.assertEqual(house.hands, dict({"left": None, "right": None}, **hands))

    def test_the_bar_is_lifted_and_laid_down_by_the_door(self):
        house = House((61, 59), None, AXE, brackets=True, barred=True)
        self.assertEqual(through(house, "out"), "done")
        self.assertEqual((house.at, house.door["barred"], house.hands["right"]), (FRONT, False, AXE))
        self.assertEqual([(at, thing["ref"]) for at, thing in house.ground], [(WITHIN, BAR)])

    def test_a_door_that_will_not_open_is_left_alone_and_her_own_is_cut_down_when_the_key_is_lost(self):
        self.assertIsNone(through(House((70, 50), None, AXE, locked=True), "in"))
        self.assertIsNone(through(House((70, 50), brackets=True, barred=True), "in"))
        house = House((70, 50), MUG, AXE, locked=True)
        self.assertEqual(through(house, "in", dict(SITE, door={"lock": True})), "done")
        self.assertEqual(house.door["blows"], 5)

    def test_where_a_walk_leads_through_the_door(self):
        box = standing_house("cabin", door={"brackets": False, "bar": False, "lock": False})
        out, inside = (50, 50, 1), (*WITHIN, 1)
        way = lambda here, goal: (homestead.crossing(box, here, goal) or (None, ""))[1]  # noqa: E731
        self.assertEqual([way(inside, None), way(inside, (50, 50)), way(inside, (61, 59)), way(inside, (60, 60)), way(inside, ())], ["out", "out", "", "", ""])
        self.assertEqual([way(out, None), way(out, (61, 59)), way(out, (60, 60)), way(out, (55, 55))], ["", "in", "", ""])
        self.assertEqual(way((DX, DY, 1), (50, 50)), "out")
        self.assertEqual(way((*WITHIN, 2), (50, 50)), "")
        box["prosperity"]["buildings"]["cabin"].pop("door")
        self.assertEqual(way(inside, (50, 50)), "")  # no door there: nothing to mind
        seen = look(me(), [dict(AXE, item=True, dx=3, dy=-2)])
        self.assertEqual(homestead.goal_of({"do": "go", "target": AXE["ref"]}, seen), (53, 48))
        self.assertEqual(homestead.goal_of({"do": "go", "target": "turf:7,8,1"}, seen), (7, 8))
        self.assertEqual(homestead.goal_of({"do": "go", "target": "[0xgone]"}, seen), ())
        self.assertEqual(homestead.goal_of({"do": "travel", "x": 7, "y": 9}, seen), (7, 9))
        self.assertIsNone(homestead.goal_of({"do": "explore", "dir": "south"}, seen))


def situation(observation, box):
    kit = autopilot.routine_kit()
    kit.tree = object()
    kit.ways = WAYS
    refs = [ME] + [row["ref"] for row in observation["nearby"] + observation["terrain"]]
    return routines.Situation(observation, refs, kit, box=box)


WAYS = ways.load()


if __name__ == "__main__":
    unittest.main()
