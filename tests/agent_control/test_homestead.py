"""Her house and well (tools/agent-control/homestead.py): doors, bars, locks, stores, shelter and digging, played out on a small stand-in for the game."""
import sys
import time
import unittest
from pathlib import Path
from unittest.mock import patch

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


ALLIGATOR = {"ref": "[0xall]", "name": "alligator", "type": "/mob/living/simple_animal/hostile/alligator", "mob": True, "stat": 0}


class Lookout:
    """The house behind the autopilot's client, with a beast outside: from within she sees only what is straight before the open door."""

    def __init__(self, house, at):
        self.house, self.beast = house, at

    def request(self, action, args):
        assert action == "character_observe"
        seen, here = self.house.observation(), self.house.at
        if not self.house.inside or self.house.door["open"] and self.beast[0] == here[0]:
            seen["nearby"].append(dict(ALLIGATOR, dx=self.beast[0] - here[0], dy=self.beast[1] - here[1]))
        return {"ok": True, "result": seen}


class LookOutTests(unittest.TestCase):
    def walks_out(self, at, weapon=None, start=WITHIN):
        """(where she ends, whether the door is open, what the walk said, whether it is off) for a walk out with an alligator at a tile."""
        box, house = standing_house("cabin", door={"brackets": False, "bar": False, "lock": False}), House(start, None, weapon)

        def run(client, character, steps, since, *_):
            for step in steps:
                house.set_intent(step) if step["do"] == "intent" else house.run([step])
            return "ok", since

        with patch.object(autopilot, "execute", run):
            said, off, _ = autopilot.keep_door(Lookout(house, at), ME, box, {"do": "travel", "x": 40, "y": 40}, 0)
        return house.at, house.door["open"], said, off, box

    def test_she_looks_round_the_door_and_goes_back_in_from_what_waits_there(self):
        for at in ((DX + 2, DY - 1), (DX, DY - 4)):  # beside the doorstep, where she sees it only from the door itself, and straight before it
            here, is_open, said, off, box = self.walks_out(at)
            self.assertEqual((here, is_open, said, off), (WITHIN, False, "stayed in (the alligator is at the door)", True))
            self.assertGreater(box["work"]["shelter"]["until"], time.time())
            self.assertEqual([row["name"] for row in box["beasts"].values()], ["alligator"])
            self.assertFalse(homestead.door_rests(box))

    def test_she_goes_out_when_it_is_far_off_or_she_can_kill_it(self):
        for at, weapon in (((DX + 2, DY - 8), None), ((DX + 2, DY - 1), AXE)):
            here, is_open, said, off, _ = self.walks_out(at, weapon)
            self.assertEqual((here, is_open, said, off), (FRONT, False, "door out ok (the door is shut)", False))

    def test_a_door_is_not_shut_on_whoever_stands_in_it(self):
        house = House(WITHIN, open=True)
        seen = house.observation()
        for row, shuts in ((dict(ALLIGATOR, dx=0, dy=-1), False), (dict(ALLIGATOR, dx=0, dy=-1, stat=2), True), (dict(ALLIGATOR, dx=0, dy=-2), True)):
            steps = homestead.passing(dict(seen, nearby=seen["nearby"] + [row]), SITE, "in")
            self.assertEqual(bool(steps), shuts, row)

    def test_a_walk_out_that_is_off_is_not_taken(self):
        box = standing_house("cabin", door={})
        with patch.object(autopilot, "keep_door", lambda *args: ("stayed in (the bear is at the door)", True, 7)):
            self.assertEqual(autopilot.execute(None, ME, [{"do": "travel", "x": 1, "y": 1}], 0, box), ("stayed in (the bear is at the door); stopped there", 7))


def situation(observation, box):
    kit = autopilot.routine_kit()
    kit.tree = object()
    kit.ways = WAYS
    refs = [ME] + [row["ref"] for row in observation["nearby"] + observation["terrain"]]
    return routines.Situation(observation, refs, kit, box=box)


WAYS = ways.load()
NAMES = {"wall": "log wall", "roof support": "roof support", "chest": "hewn log chest", "door": "rustic door", "bed": "bed"}
BENCH = {"ref": "[0xbench]", "name": "research bench", "type": "/obj/structure/research_bench", "dense": 1}


def raw_cabin():
    """What she remembers of a cabin whose log walls still want their corners notched."""
    box = standing_house("cabin", door={"brackets": False, "bar": False, "lock": False})
    box["structures"] = [dict({"name": NAMES[piece["role"]], "x": piece["x"], "y": piece["y"], "z": 1}, **({"wear": {"unnotched": 1}} if piece["role"] == "wall" else {}))
                         for piece in blueprints.pieces(SITE) if piece["role"] != "roof"]
    return box


def walls(box, here, *tiles):
    """The rows of those of its walls that she sees from a tile."""
    wear = {(row["x"], row["y"]): row.get("wear") or {} for row in box["structures"] if row["name"] == "log wall"}
    return [dict({"ref": f"[0x{x}{y}]", "name": "log wall", "type": "/obj/covers/wood_wall/log", "dense": 1, "dx": x - here[0], "dy": y - here[1]}, **wear[x, y]) for x, y in tiles]


class RepairTests(unittest.TestCase):
    def turn(self, box, here, near=()):
        return homestead.repair(situation(look(me(right=AXE, x=here[0], y=here[1]), near), box), SITE)

    def test_three_walls_are_notched_from_one_place_and_then_the_next(self):
        box, north = raw_cabin(), [(x, 60) for x in range(60, 65)]
        step = self.turn(box, (62, 61), walls(box, (62, 61), *north))
        self.assertEqual({click["target"] for click in step[0]["steps"]}, {"[0x6160]", "[0x6260]", "[0x6360]"})
        for row in box["structures"]:
            if (row["x"], row["y"]) in ((61, 60), (62, 60), (63, 60)):
                row.pop("wear")
        step = self.turn(box, (62, 61), walls(box, (62, 61), *north))
        self.assertEqual((step[0]["do"], (step[0]["x"], step[0]["y"]) in ((60, 61), (64, 61))), ("travel", True))

    def test_a_wall_between_the_bench_and_the_support_is_let_be(self):
        """Nobody can stand beside it: she ran in and out of the house for it without end."""
        box, here = raw_cabin(), (61, 61)
        for row in box["structures"]:
            if row.get("wear") and (row["x"], row["y"]) not in ((62, 60), (61, 60)):
                row.pop("wear")
        near = [dict(BENCH, dx=1, dy=0)] + walls(box, here, (60, 60), (61, 60), (62, 60))
        self.assertEqual([click["target"] for click in self.turn(box, here, near)[0]["steps"]], ["[0x6160]"])
        next(row for row in box["structures"] if (row["x"], row["y"]) == (61, 60)).pop("wear")
        near = [dict(BENCH, dx=1, dy=0)] + walls(box, here, (60, 60), (61, 60), (62, 60))
        self.assertEqual(self.turn(box, here, near), "done")
        box["structures"].append({"name": "research bench", "x": 62, "y": 61, "z": 1})  # inside, where she does not see the bench
        self.assertEqual(self.turn(box, (62, 58), walls(box, (62, 58), (62, 60))), "done")

    def test_what_blows_do_not_change_is_let_be_until_it_looks_different(self):
        box, here = raw_cabin(), (62, 61)
        for row in box["structures"]:
            if (row["x"], row["y"]) != (62, 60):
                row.pop("wear", None)
        turns = lambda: [self.turn(box, here, walls(box, here, (62, 60))) for _ in range(homestead.MEND_TRIES + 1)]  # noqa: E731
        blows = turns()
        self.assertEqual((blows[0][0]["do"], blows[-1]), ("work", "done"))
        box["structures"][[(row["x"], row["y"]) for row in box["structures"]].index((62, 60))]["wear"] = {"unnotched": 1, "cracks": 1}
        self.assertNotEqual(self.turn(box, here, walls(box, here, (62, 60))), "done")


HOLE = {"ref": "[0xhole]", "name": "waterhole", "type": homestead.SINK + "/puddle/dug", "dug": 1, "dug_limit": 2, "earth": "dry"}
WELL = {"ref": "[0xwell]", "name": "timber-lined well", "type": homestead.SINK + "/well/dug", "dug": 5, "dug_limit": 5, "water_depth": "good", "sickness": 1}
MANURE = {"ref": "[0xdung]", "name": "animal manure", "type": homestead.DUNG + "/animal", "item": True}
WOODEN = item("wooden spade", "/obj/item/weapon/material/shovel/spade/wood", size=4)
PAIL = item("wooden bucket", "/obj/item/weapon/reagent_containers/glass/bucket/wood", size=3)
AT = (50, 50, 1)


class WellTests(unittest.TestCase):
    """What she drinks at home: dung within four tiles fouls a well as soon as somebody draws from it, and it stays foul until it is cleaned out."""

    def home(self, *fouled, **well):
        box = {"study": {"bench": [50, 50, 1]}}
        if fouled:
            box["places"] = {"unclean water": [{"name": "timber-lined well", "x": x, "y": y, "z": 1} for x, y in fouled]}
        if well:
            box["work"] = {"well": well}
        return box

    def sight(self, box, *near, at=(50, 50), **kw):
        return situation(look(me(**dict({"known": STONE_AGE + ["pottery_storage"], "x": at[0], "y": at[1]}, **kw)), near, light=1), box)

    def test_a_well_is_dug_where_no_tide_comes(self):
        """The lowest ground has the nearest water, but the sea fouls it."""
        slope = {"ground": [[dx / 2 + 2 for dx in range(-4, 5)] for _ in range(-4, 5)]}  # from sea level in the west to four levels in the east
        sit = situation(look(me(known=STONE_AGE, x=50, y=50), light=1, **slope), {})
        self.assertEqual(homestead._well_site(sit, [])[0][0], 48)  # one level up

    def test_she_steps_away_from_her_cups_before_she_relieves_herself(self):
        """Whatever stands open on the tile takes it up: her extraction kit held it, and took no charcoal any more."""
        cup, sword = (dict(item(name, kind), item=True, dx=0, dy=0) for name, kind in (("wood mug", ways.MUG), ("sword", "/obj/item/weapon/material/sword")))
        flat = {"ground": [[0] * 9 for _ in range(9)]}
        for near, first in (([cup], "move"), ([sword], "verb"), ([dict(cup, dx=1)], "verb"), ([cup, dict(cup, ref="[0x2]", dy=1)], "move")):
            sit = situation(look(me(bladder=150), near, light=1, **flat), self.home())
            plan = routines.plan_relieve(sit)
            self.assertEqual(plan[0]["do"], first, near)
            if first == "move":
                self.assertNotEqual((len(near), plan[0]["dir"]), (2, "north"))  # not onto the next one

    def test_dung_beside_a_well_is_carried_off(self):
        box, dung = self.home(), dict(MANURE, dx=3, dy=0)
        plan = homestead.keep_clean(self.sight(box, dung, right=AXE), AT)[0]
        walk, click, away, drop = plan["steps"][-4:]
        self.assertEqual(plan["why"], "carry the animal manure away from the well")
        self.assertIn({"do": "swap_hand"}, plan["steps"])  # one hand has to be free
        self.assertEqual((walk, click, drop), ({"do": "walk_to", "x": 53, "y": 50}, {"do": "click", "target": MANURE["ref"]}, {"do": "drop"}))
        self.assertEqual(max(abs(away["x"] - 50), abs(away["y"] - 50)), homestead.CARRIED_OFF)
        self.assertGreater(homestead.CARRIED_OFF, homestead.FOULS)
        box["study"]["bench"] = [57, 50, 1]  # not to her bench either
        away = homestead.keep_clean(self.sight(box, dung), AT)[0]["steps"][-2]
        self.assertGreaterEqual(max(abs(away["x"] - 57), abs(away["y"] - 50)), homestead.WELL_CLEAR)

    def test_dung_farther_off_and_what_feeds_the_soil_stay_where_they_are(self):
        for row in (dict(MANURE, dx=5, dy=0), dict(MANURE, type=homestead.DUNG + "/fertilizer", dx=1, dy=0)):
            self.assertEqual(homestead.keep_clean(self.sight(self.home(), row), AT), "done")

    def test_she_does_not_carry_dung_for_ever(self):
        box, dung = self.home(), dict(MANURE, dx=1, dy=0)
        plans = [homestead.keep_clean(self.sight(box, dung), AT) for _ in range(homestead.CARRIES + 1)]
        self.assertEqual([plan == "done" for plan in plans], [False] * homestead.CARRIES + [True])
        box["work"]["dung"][1] -= homestead.CARRY_AGAIN
        self.assertNotEqual(homestead.keep_clean(self.sight(box, dung), AT), "done")

    def test_a_fouled_well_near_home_is_cleaned_before_another_is_dug(self):
        box = self.home((56, 50), (90, 50))
        self.assertEqual(homestead.fouled(self.sight(box)), (56, 50, 1))
        self.assertIsNone(homestead.fouled(self.sight(self.home((90, 50)))))  # too far off
        turn = lambda *near, **kw: homestead.well(self.sight(box, *near, at=(55, 50), **kw))[0]  # noqa: E731
        well = dict(WELL, dx=1, dy=0)
        self.assertEqual((homestead.well(self.sight(box))[0]["do"], turn(well, dict(MANURE, dx=2, dy=0))["why"]), ("travel", "carry the animal manure away from the well"))
        emptied = turn(well, left=WOODEN, right=dict(PAIL, liquids={"water": 40}))
        self.assertEqual(emptied["steps"], [{"do": "face", "dir": "north"}, {"do": "intent", "intent": "harm"}, {"do": "use", "alternate": True}, {"do": "intent", "intent": "help"}])
        self.assertEqual(turn(well, items=[WOODEN, PAIL])["why"], "take the bucket and the spade in hand")
        for _ in range(homestead.CLEANINGS):
            self.assertEqual(turn(well, left=WOODEN, right=PAIL)["steps"], [{"do": "verb", "name": "Clean Out Well", "target": WELL["ref"]}])
        self.assertIsNone(homestead.clean(self.sight(box, well, at=(55, 50), left=WOODEN, right=PAIL), (56, 50, 1)))  # it did not help: another place then
        fresh = self.home((56, 50))
        self.assertEqual(homestead.clean(self.sight(fresh, dict(well, sickness=0), at=(55, 50), left=WOODEN, right=PAIL), (56, 50, 1)), "done")

    def test_without_a_bucket_and_its_chapter_she_digs_another(self):
        box = self.home((56, 50))
        self.assertIsNone(homestead.clean(self.sight(box, known=STONE_AGE), (56, 50, 1)))
        self.assertNotEqual(homestead.clean(self.sight(box, known=STONE_AGE, right=PAIL), (56, 50, 1)), None)

    def test_a_hole_with_wet_earth_is_nearly_a_well(self):
        for earth, near in (("wet", True), ("damp", False), ("dry", False)):
            self.assertEqual(homestead.nearly(self.sight(self.home(at=list(AT)), dict(HOLE, earth=earth, dx=0, dy=0))), near)
        self.assertFalse(homestead.nearly(self.sight(self.home(at=[60, 50, 1]), dict(HOLE, earth="wet", dx=0, dy=0))))
        self.assertFalse(homestead.nearly(self.sight(self.home(), dict(HOLE, earth="wet", dx=0, dy=0))))
        for dug, known, near in ((1, STONE_AGE, True), (2, STONE_AGE, False), (2, STONE_AGE + ["pottery_storage"], True)):  # nobody's hands reach down two spits
            self.assertEqual(homestead.nearly(self.sight(self.home(at=list(AT)), dict(HOLE, earth="wet", dug=dug, dx=0, dy=0), known=known)), near, (dug, known))


if __name__ == "__main__":
    unittest.main()
