"""Ada's lorry, and the drive with it that Mechanized Warfare is finished with (tools/agent-control/lorry.py), without the game."""
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_maker import steps, works  # noqa: E402
from test_progress import AXE, BOOK, boards, item, lay, logs, recipe  # noqa: E402

import autopilot  # noqa: E402
import engines  # noqa: E402
import lorry  # noqa: E402
import maker  # noqa: E402
import routines  # noqa: E402
import ways  # noqa: E402

CAR = ways.Ways([
    recipe("wood vehicle frame", ways.CAR_FRAME, "automobiles", (ways.PLANK, 2)),
    recipe("rubber wheel", ways.WHEEL, "automobiles", (ways.STEEL, 1)),
    recipe("light axis (800 weight)", ways.AXIS, "automobiles", (ways.STEEL, 10)),
    recipe("driver's seat", ways.SEAT, "automobiles", (ways.STEEL, 8)),
    recipe("120u small fuel tank", ways.TANK, "combustion", (ways.STEEL, 10)),
    recipe("travois", ways.TRAVOIS, "primitive_construction", (ways.PLANK, 8)),
    recipe("engine maker", ways.ENGINE_MAKER, "machined_tools", (ways.IRON, 5)),
], {})
AT = (60, 60)  # the lorry's rear left tile, away from the shop
MAKER = item("engine maker", ways.ENGINE_MAKER, amount=None, size=2)
PAIL = item("bucket", ways.BUCKET, size=4, liquids={ways.PETROLEUM: 20})
PENCIL = item("pencil", ways.PENCIL, size=1)


def steel(count):
    return item("steel sheets", "/obj/item/stack/material/steel", count, size=4)


def stones(count):
    return item("stone blocks", "/obj/item/stack/material/stone", count, size=4)


def machine_part(kind, number=0):
    return item("iron " + kind, "/obj/item/machine_part/" + kind, amount=None, ref=f"[0x{kind}{number}]", size=4 if kind == "shaft" else 2)


FORGED = [machine_part("shaft"), machine_part("gear"), machine_part("bearing"), machine_part("bearing", 1)]


def car(here, left=(), **more):
    """The parts of the lorry on their tiles as she sees them from a place, without those that are left to make. more: fields by the last word of a type."""
    return [dict({"ref": f"[0x{key[-9:]}{tile[0]}{tile[1]}]", "name": key.rsplit("/", 1)[-1], "type": key, "dx": AT[0] + tile[0] - here[0], "dy": AT[1] + tile[1] - here[1]},
                 **more.get(key.rsplit("/", 1)[-1], {})) for tile, key in lorry.PARTS if (tile, key) not in left]


def at_the_lane(here, near=(), left=(), parts=None, box=None, **kw):
    """Her Works beside her lorry, whose lane she has chosen and cleared. lorry: what else she remembers of it."""
    memo = dict({"lane": [*AT, 1], "at": [*AT, 1], "cleared": len(lorry.STOPS)}, **kw.pop("memo", {}))
    box = box if box is not None else {"work": {"maker": {"lorry": memo}}}
    return works(car(here, left, **(parts or {})) + list(near), box=box, at=here, ways_=CAR, **kw)


def memo(work):
    return work.memo["lorry"]


class LaneTests(unittest.TestCase):
    def ground(self, work, **odd):
        """She has seen level ground all round, but for these tiles."""
        seen = {f"{x},{y}": 0 for x in range(30, 80) for y in range(30, 80)}
        seen.update({name.replace("_", ","): note for name, note in odd.items()})
        return seen

    def toil(self, taken=(), **odd):
        return lorry._toil({name.replace("t", "").replace("_", ","): note for name, note in dict({f"t{x}_{y}": 0 for x in range(8, 14) for y in range(8, 25)}, **odd).items()}, set(taken), 10, 10)

    def test_level_ground_makes_a_lane_and_every_tree_on_it_work(self):
        self.assertEqual(self.toil(), 0)
        self.assertEqual((self.toil(t10_15=lorry.TREE), self.toil(t10_15=lorry.TREE, t11_20=lorry.TREE)), (8, 16))
        self.assertEqual((self.toil(t10_11=lorry.GROWN), self.toil(t10_12=lorry.GROWN)), (3, 0))  # a bush is only in the way where the lorry is built
        self.assertIsNone(self.toil(**{f"t10_{y}": lorry.TREE for y in range(12, 13 + lorry.TREES)}))

    def test_wheels_stop_at_a_step_and_a_lorry_rolls_on_a_slope(self):
        def slope(*rows, side=()):
            return {f"t{x}_{y}": 3 * level for y, level in rows for x in ((10, 11) if not side else side)}

        self.assertEqual(self.toil(**slope(*((y, 2) for y in range(15, 23)))), 0)
        self.assertIsNone(self.toil(**slope(*((y, 3) for y in range(15, 23)))))
        self.assertEqual(self.toil(**slope((15, 1), side=(11,))), 0)
        self.assertIsNone(self.toil(**slope((15, 2), side=(11,))))

    def test_a_lane_needs_ground_she_has_seen_free_and_can_get_at(self):
        self.assertIsNone(self.toil(t11_22=None))  # water, rock or a wall
        self.assertIsNone(self.toil(taken=[(10, 13)]))
        self.assertIsNone(self.toil(t9_10=lorry.TREE))  # she gets in from the west
        self.assertIsNone(self.toil(t12_10=None, t11_9=None))  # and nobody reaches the crate
        self.assertEqual(self.toil(t12_10=None), 0)

    def test_she_takes_the_nearest_lane_that_leaves_her_shop_alone(self):
        work = works(ways_=CAR, box={"work": {"maker": {"lorry": {"seen": {f"{x},{y}": 0 for x in range(30, 80) for y in range(30, 80)}}}}})
        self.assertEqual(lorry.lane(work), maker.DONE)
        x, y, _ = memo(work)["lane"]
        own = {(x + dx, y + dy) for dx in (0, 1) for dy in range(lorry.LANE)}
        self.assertFalse(own & lorry._kept_off(work))
        self.assertLessEqual(max(abs(x - 50), abs(y - 50)), 8)

    def test_she_walks_about_until_she_has_seen_one_and_waits_for_light(self):
        work = works(ways_=CAR, box={"work": {"maker": {"stands": {"kiln": [50, 52, 1]}}}})
        self.assertEqual(lorry.lane(work)[0]["do"], "travel")  # nine tiles round her are no lane
        self.assertEqual(lorry.lane(works(ways_=CAR, here={"light": 0.1})), maker.LATER)
        lit = works(ways_=CAR, box=(box := {"work": {"maker": {"lorry": {"night": 0}}}}))
        self.assertFalse(lorry._night(lit))
        self.assertTrue(lorry._night(works(ways_=CAR, box=box, here={"light": 0.1})))
        self.assertTrue(lorry._night(works(ways_=CAR, box=box)))  # by the light of her own fire


class PartsTests(unittest.TestCase):
    def test_the_game_makes_every_part_of_steel_or_planks(self):
        book = works(ways_=ways.load())
        for _, part in lorry.PARTS:
            with self.subTest(part=part):
                self.assertTrue(lorry._takes(book, part))
        self.assertEqual({part: lorry._takes(book, part) for _, part in lorry.PARTS}, {part: lorry._takes(works(ways_=CAR), part) for _, part in lorry.PARTS})

    def test_all_that_is_wanted_for_it_is_counted_before_she_begins(self):
        self.assertEqual(lorry.needs(works(ways_=CAR)), {ways.PENCIL: 1, ways.PLANK: 16, ways.STEEL: 98, ways.ENGINE_MAKER: 1, "metal shaft": 1, "metal gear": 1,
                                                         "metal bearing": 2, ways.PETROLEUM: 20, ways.STONE: 1})

    def test_what_stands_in_its_place_is_not_made_again(self):
        left = [((0, 1), ways.TANK), ((1, 1), ways.HOT_BULB)]
        work = at_the_lane((60, 59), left=left)
        lorry._watch(work)
        self.assertEqual(lorry.missing(work), left)
        afar = at_the_lane((50, 50), left=[part for part in lorry.PARTS], box=work.sit.box)  # out of sight is as it was
        lorry._watch(afar)
        self.assertEqual(lorry.missing(afar), left)

    def test_a_lorry_whose_parts_are_joined_is_where_its_axis_is(self):
        work = at_the_lane((60, 64), parts={"car": {"joined": 1}, "hotbulb": {"fuel": 7}}, memo={"at": [60, 63, 1], "loaded": True})
        lorry._watch(work)
        self.assertEqual((lorry.missing(work), memo(work)["at"], memo(work)["fuel"]), ([], [*AT, 1], 7))
        self.assertEqual(lorry.needs(work), {ways.PENCIL: 1, ways.PETROLEUM: 20})
        gone = works(box=work.sit.box, at=(60, 59), ways_=CAR)
        lorry._watch(gone)
        self.assertEqual(lorry.missing(gone), list(lorry.PARTS))


class BuildTests(unittest.TestCase):
    def test_each_part_is_made_on_its_own_tile(self):
        left = [((0, 0), ways.SEAT), ((1, 1), ways.HOT_BULB)]
        self.assertEqual(self.build((60, 60), left, right=steel(98)), ["craft"])
        self.assertEqual(self.plan((62, 60), left, right=steel(98))[0], {"do": "travel", "x": 60, "y": 60})

    def plan(self, here, left, **kw):
        work = at_the_lane(here, left=left, **kw)
        lorry._watch(work)
        return lorry.build(work)

    def build(self, here, left, **kw):
        return steps(self.plan(here, left, **kw))

    def test_the_engine_takes_both_her_hands(self):
        left = [((1, 1), ways.HOT_BULB)]
        plan = self.build((61, 61), left, right=steel(66), left_hand=None, items=[MAKER] + FORGED)
        self.assertEqual(plan, ["swap_hand", "take " + ways.ENGINE_MAKER, "use ['Hot Bulb Engine', '2000']"])
        plan = self.build((61, 61), left, right=logs(3), items=[MAKER, steel(66)] + FORGED)
        self.assertEqual(plan[0], "drop")
        self.assertEqual(self.plan((61, 61), left, right=steel(66), items=[MAKER])[0]["do"], "travel")  # the machine parts are still at the shop

    def test_with_little_room_she_lays_down_what_this_part_does_not_take(self):
        """The engine's six things filled her bag beside a bucket and stone, and she swapped the last two for ever."""
        left, there = [((1, 1), ways.HOT_BULB)], [lay(dict(row), 0, 0) for row in FORGED + [MAKER]]
        box = {"work": {"maker": {"lorry": {"lane": [*AT, 1], "at": [*AT, 1], "cleared": 3, "stands": {}}}}}
        for tile, part in lorry.PARTS:
            if (tile, part) not in left:
                box["work"]["maker"]["lorry"]["stands"].setdefault(lorry._name(*tile), []).append(part)
        worn = {"back": {"name": "pack basket", "type": "/obj/item/weapon/storage/backpack", "room": 6}}
        kw = dict(box=box, ways_=CAR, worn_slots=worn)
        first = lorry.build(works(there, right=dict(AXE, size=2), items=[PAIL, stones(45), steel(66)], **kw))
        self.assertEqual(first[0]["why"], "lay down what she needs not carry")
        self.assertEqual([step for step in steps(first) if step.startswith("take")], ["take " + PAIL["type"], "take " + stones(1)["type"]])
        rest = lorry.build(works(there, items=[steel(66)], **dict(kw, worn_slots={"back": dict(worn["back"], room=14)})))
        self.assertTrue(rest[0]["why"].startswith("take "))

    def test_the_parts_are_joined_from_beside_with_an_empty_hand(self):
        self.assertEqual(self.plan((60, 60), [])[0]["do"], "travel")  # not while she stands on it
        self.assertEqual(self.build((59, 61), [], right=PENCIL), ["swap_hand", "click [0x/axis/car01] ['Assemble it', 'North', 'Lorry', 'dark gray']"])

    def test_petroleum_goes_from_the_bucket_into_its_tank(self):
        joined = {"car": {"joined": 1}, "hotbulb": {"fuel": 0}}
        self.assertEqual(self.build((59, 61), [], parts=joined, right=PAIL)[-1][:5], "click")
        self.assertEqual(self.plan((59, 61), [], parts=joined)[0], {"do": "travel", "x": 50, "y": 50})  # the bucket is at the shop
        self.assertIsNone(lorry._fuel(at_the_lane((50, 50), box={"work": {"maker": {"lorry": {"lane": [*AT, 1], "at": [*AT, 1], "joined": True}}}})))

    def test_the_load_goes_into_the_open_crate_and_the_lid_comes_down(self):
        """She asked for another stone once the first lay in the crate, which nobody can look into."""
        joined = {"car": {"joined": 1}, "hotbulb": {"fuel": 20}}
        work = at_the_lane((62, 60), parts=joined, right=stones(3))
        lorry._watch(work)
        crate = "[0xe/travois10]"
        self.assertEqual(steps(lorry.build(work)), ["swap_hand", f"click {crate}", "swap_hand", f"click {crate}", f"click {crate}"])
        shut = at_the_lane((62, 60), parts=joined, box=work.sit.box)
        lorry._watch(shut)
        self.assertEqual((lorry.build(shut), ways.STONE in lorry.needs(shut)), (maker.DONE, False))
        open_ = at_the_lane((62, 60), parts=dict(joined, travois={"open": 1}), right=stones(3))
        lorry._watch(open_)
        self.assertEqual(steps(lorry.build(open_)), [f"click {crate}", f"click {crate}"])


class DriveTests(unittest.TestCase):
    def test_she_sits_down_from_the_seats_own_tile_with_the_book_in_her_other_hand(self):
        box, proof = {"work": {"maker": {"lorry": {"lane": [*AT, 1], "at": [*AT, 1], "joined": True, "fuel": 20, "loaded": True}}}}, {}
        joined = {"car": {"joined": 1}, "hotbulb": {"fuel": 20}}
        kw = dict(parts=joined, box=box, right=BOOK, items=[PENCIL])
        self.assertEqual(lorry.show(at_the_lane((62, 60), **kw), proof), [{"do": "travel", "x": 60, "y": 60}])
        plan = lorry.show(at_the_lane((60, 60), **kw), proof)[0]["steps"]
        self.assertEqual(plan, [{"do": "swap_hand"}, {"do": "drag", "target": "[0xme]", "onto": "[0xr/drivers00]"}, {"do": "convoy", "title": "Mechanized Warfare", "south": 61, "north": 70}])
        self.assertEqual((proof, box["work"]["maker"]["lorry"]["loaded"]), ({"written": True}, False))
        self.assertEqual(lorry.show(at_the_lane((60, 60), **kw), proof), maker.DONE)  # the bench says whether it counted

    def test_engines_hands_this_chapter_to_the_lorry(self):
        with mock.patch.object(lorry, "ready", return_value="ready"), mock.patch.object(lorry, "show", return_value="shown"):
            self.assertEqual((engines.ready(None, "mechanized_war"), engines.show(None, "mechanized_war", {})), ("ready", "shown"))


class Road:
    """The game's side of a drive: the lorry rolls a tile between two looks, up to a tree if there is one."""

    def __init__(self, y=61, tree=99, writes=40, hurt=None, seated=True):
        self.y, self.tree, self.writes, self.hurt, self.seated = y, tree, writes, hurt, seated
        self.gear, self.on, self.back, self.log, self.looks, self.sent, self.rows, self.now = 0, False, False, None, 0, [], [], 0.0

    def request(self, action, args):
        if action == "character_act":
            control = args["control"]
            self.sent.append(control)
            if control == "gear_up":
                self.gear, self.on = int(self.on), True
            elif control == "gear_down":
                self.gear, self.on = 0, False
            else:
                self.back = control == "reverse"
            return {"ok": True}
        if action == "character_queue":
            for step in args.get("actions") or [{"do": "clear"}]:
                self.sent.append(step.get("name") or step.get("target") or step["do"])
                if step["do"] == "verb":
                    self.log = self.looks
            return {"ok": True}
        self.looks += 1
        ahead = self.y + (-1 if self.back else 1)
        if self.gear and ahead < self.tree:
            self.y = ahead
        self.rows.append(self.y)
        writing = self.log is not None and self.looks < self.log + self.writes
        me = {"y": self.y, "health": 100 if self.hurt is None or self.looks < self.hurt else 80, "busy": 1 if writing else 0}
        if self.seated:
            me["driving"] = {"name": lorry.NAME, "moving": self.gear, "reverse": int(self.back)}
        return {"ok": True, "result": {"self": me, "nearby": [{"ref": "[0xseat]", "type": ways.SEAT, "dx": 0, "dy": 0}] if self.seated else []}}

    def drive(self, **step):
        with mock.patch.object(lorry.time, "sleep", side_effect=lambda seconds: setattr(self, "now", self.now + seconds)), mock.patch.object(lorry.time, "time", side_effect=lambda: self.now):
            return lorry.drive(self, "[0xme]", dict({"title": lorry.TITLE, "south": 61, "north": 70, "patience": 400}, **step))


class RoadTests(unittest.TestCase):
    def test_she_begins_the_log_once_it_rolls_and_goes_up_and_down_until_it_is_written(self):
        road = Road()
        self.assertEqual(road.drive(), (True, "drove up and down the lane with the load"))
        self.assertEqual(road.sent[:3], ["gear_up", "gear_up", lorry.VERB])  # the engine, the first gear, then the log
        self.assertEqual((min(road.rows), max(road.rows)), (61, 70))
        self.assertGreaterEqual(road.sent.count("reverse"), 2)
        self.assertEqual(road.sent[-2:], ["gear_down", "[0xseat]"])  # it stands and its engine is off before she climbs out

    def test_a_tree_in_the_way_shortens_the_lane(self):
        road = Road(tree=68)
        self.assertTrue(road.drive()[0])
        self.assertEqual(max(road.rows), 67)
        road = Road(tree=63)
        self.assertEqual(road.drive(), (False, "something bars the lane"))
        self.assertEqual(road.sent[-3:], ["clear", "gear_down", "[0xseat]"])

    def test_she_stops_when_she_is_hurt_or_time_is_up(self):
        self.assertEqual(Road(hurt=12).drive(), (False, "she was hurt on the way"))
        road = Road(writes=10 ** 6)
        self.assertFalse(road.drive(patience=30)[0])
        self.assertIn("clear", road.sent)
        self.assertEqual(Road(seated=False).drive(), (False, "she does not sit behind the wheel"))


class PlanTests(unittest.TestCase):
    def test_the_drive_is_one_step_of_a_plan(self):
        class Client:
            sent = []

            def request(self, action, args):
                self.sent.append((action, args))
                return {"ok": True, "result": {"self": {}, "queue": {"results": [{"id": 9, "do": "drag", "ok": True, "detail": "done"}]}}}

        plan = [{"do": "drag", "target": "[0xme]", "onto": "[0xseat]", "patience": 400}, {"do": "convoy", "title": "Mechanized Warfare", "south": 1, "north": 9, "patience": 400}, {"do": "drop"}]
        for ok, last in ((True, "drop"), (False, "stopped there")):
            with self.subTest(ok=ok), mock.patch.object(lorry, "drive", return_value=(ok, "drove")) as drive:
                summary, since = autopilot.execute(client := Client(), "[0xme]", plan[:2] + (plan[2:] if ok else []), 0)
                self.assertEqual((drive.call_args.args[2]["north"], since), (9, 9))
                self.assertIn(f"convoy {'ok' if ok else 'failed'} (drove)", summary)
                self.assertEqual("stopped there" in summary, not ok)

    def test_whoever_is_left_behind_the_wheel_climbs_out_first(self):
        seat = {"ref": "[0xseat]", "name": "driver's seat", "type": ways.SEAT, "dx": 0, "dy": 0}
        choice = routines.Routines().choose(works([seat], driving={"name": lorry.NAME}, ways_=CAR).sit)
        self.assertEqual((choice.name, choice.plan[0]["steps"]), ("climb out", [maker.click("[0xseat]")]))
        self.assertIsNone(lorry.leave(works([seat], driving={"name": "somebody's car"}, ways_=CAR).sit))
        self.assertIsNone(lorry.leave(works([seat], ways_=CAR).sit))


if __name__ == "__main__":
    unittest.main()
