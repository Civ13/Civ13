"""Ada's mine under her shop (tools/agent-control/deep_mine.py), without the game."""
import sys
import time
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_maker import SHOP, steps, works  # noqa: E402
from test_progress import item, lay, situation  # noqa: E402

import autopilot  # noqa: E402
import deep_mine  # noqa: E402
import maker  # noqa: E402
import memory  # noqa: E402
import routines  # noqa: E402
import ways  # noqa: E402
import workshop  # noqa: E402

IRON, STONE = ways.ORE + "iron", ways.STONE
BY_PICK = next(way for way in ways.Ways([], {}).by_key[IRON] if way.how == "mine")
QUARRY = next(way for way in ways.Ways([], {}).by_key[STONE] if way.how == "quarry")
PICK = item("stone pickaxe", ways.PICKAXE + "/stone", amount=None, size=4)
STEEL = item("steel pickaxe", ways.PICKAXE, amount=None, size=4)
SPADE = item("wooden spade", ways.SHOVEL + "/spade/wood", amount=None, size=4)
HEAD = [52, 50, 1]  # the steps from there come down at 53,50 on the third storey, under those that end north of it


def floor(dx, dy, kind=deep_mine.FLOOR + "/rock"):
    return {"ref": f"[0xf{dx},{dy}]", "name": "gallery floor", "type": kind, "dx": dx, "dy": dy}


def face(dx, dy, name="limestone", **signs):
    return dict({"ref": f"[0xr{dx},{dy}]", "name": name, "type": deep_mine.FACE, "dx": dx, "dy": dy, "dense": 1}, **signs)


def flight(dx, dy, start, way):
    return {"ref": f"[0xs{dx},{dy}]", "name": "cellar steps", "type": ways.STEPS, "dx": dx, "dy": dy, "from_storey": start, "to_storey": start - 1, "faces": way}


def ore(kind, count, dx=0, dy=0):
    return lay(item(kind + " ore", ways.ORE + kind, count, size=2), dx, dy)


def pit(stairs=((52, 50, 0, "north"), (52, 51, -1, "east"), (53, 51, -2, "south")), key=IRON, goal=40, **kw):
    """What she remembers of a mine whose steps wind down to the third storey at 53,50."""
    order = {"key": key, "goal": goal, "since": time.time(), "faces": 0, "low": []}
    return dict({"head": HEAD, "taken": [HEAD[:2]], "stairs": [list(stair) for stair in stairs], "order": order}, **kw)


def box(notes=None):
    return {"work": {"maker": {"shop": {"at": SHOP, "dir": [0, 1]}, **({"pit": notes} if notes is not None else {})}}}


def under(near, notes=None, storey=-3, at=(53, 50), **kw):
    """Her Works in the mine: she stands on a gallery floor."""
    kw.setdefault("right", PICK)
    here = {"storey": storey, "type": deep_mine.FLOOR + "/rock", "ground": None}
    return works([floor(0, 0), *near], at=at, box=box(notes if notes is not None else pit()), here=here, **kw)


def turn(work, weary=False):
    """What she does next down there: (why, steps in short)."""
    plan = deep_mine.below(work.sit, weary)
    return plan[0]["why"], steps(plan)


class WayDownTests(unittest.TestCase):
    def on_the_ground(self, near=(), notes=None, at=(50, 50), **kw):
        return works(near, box=box(notes), at=at, **dict({"right": SPADE, "items": [PICK]}, **kw))

    def test_she_digs_beside_her_shop_and_goes_down(self):
        work = self.on_the_ground()
        self.assertTrue(deep_mine.opens(work) and deep_mine.in_earth(work))
        deep_mine.go_down(work, BY_PICK, 40)
        head = work.memo["pit"]["head"]
        self.assertLessEqual(max(abs(head[0] - 50), abs(head[1] - 50)), 8)
        self.assertEqual(work.memo["pit"]["order"]["goal"], 40)
        plan = deep_mine.go_down(self.on_the_ground(notes=pit((), head=head), at=head[:2]), BY_PICK, 40)
        x, y = head[0], head[1] + 1
        self.assertEqual(plan[0]["steps"], [{"do": "face", "dir": "north"}, {"do": "use", "choose": "Cellar Steps"}, {"do": "walk_to", "x": x, "y": y, "storey": -1}])

    def test_the_steps_wind_down_and_the_rock_takes_the_pickaxe(self):
        work = under([flight(0, -1, 0, "north")], pit([(52, 50, 0, "north")]), storey=-1, at=(52, 51), right=SPADE, items=[PICK])
        self.assertEqual(turn(work)[1][:2], ["face", "use Cellar Steps"])
        self.assertEqual(deep_mine.below(work.sit)[0]["steps"][0]["dir"], "east")
        work = under([flight(-1, 0, -1, "east")], pit([(52, 50, 0, "north"), (52, 51, -1, "east")]), storey=-2, at=(53, 51), right=SPADE, items=[PICK])
        plan = deep_mine.below(work.sit)[0]["steps"]
        self.assertEqual(plan[-3:-1], [{"do": "face", "dir": "south"}, {"do": "use", "choose": "Cut"}])
        self.assertIn({"do": "take", "item": PICK["type"]}, plan)
        self.assertEqual(plan[-1], {"do": "walk_to", "x": 53, "y": 50, "storey": -3})
        self.assertFalse(deep_mine.in_earth(under([])))

    def test_she_goes_back_down_the_steps_there_are(self):
        work = self.on_the_ground([flight(2, 0, 0, "north")], pit(), at=(50, 50), right=PICK, items=[])
        self.assertEqual(deep_mine.go_down(work, BY_PICK, 40)[0]["steps"], [{"do": "walk_to", "x": 53, "y": 50, "storey": -3}])

    def test_steps_that_somebody_filled_in_are_dug_elsewhere(self):
        work = self.on_the_ground([], pit(), at=(51, 50))
        deep_mine.go_down(work, BY_PICK, 40)
        notes = work.memo["pit"]
        self.assertEqual((notes["stairs"], len(notes["taken"])), ([], 2))
        self.assertNotEqual(notes["head"], HEAD)

    def test_a_barred_way_down_ends_in_another_mine_and_at_last_in_none(self):
        saved = box(pit())
        look = lambda: works([flight(2, 0, 0, "north")], box=saved, right=PICK)  # noqa: E731
        for _ in range(maker.SAME - 1):
            self.assertEqual(deep_mine.go_down(look(), BY_PICK, 40)[0]["why"], "go down into her mine")
        deep_mine.go_down(look(), BY_PICK, 40)
        notes = saved["work"]["maker"]["pit"]
        self.assertEqual((notes["stairs"], len(notes["taken"])), ([], 2))
        self.assertNotEqual(notes["head"], HEAD)
        work = self.on_the_ground(notes={"taken": [[1, 1]] * deep_mine.SHAFTS})
        self.assertIsNone(deep_mine.go_down(work, BY_PICK, 40))
        self.assertFalse(deep_mine.opens(work))

    def test_where_water_came_in_the_next_mine_is_some_way_off(self):
        flat = {"ground": [[0] * 9 for _ in range(9)]}
        work = self.on_the_ground([flight(2, 0, 0, "north")], pit(wet=-4, spent=[-3]), right=STEEL, items=[SPADE], here=flat)
        self.assertEqual(deep_mine.pickaxe(work, BY_PICK, 40), ways.PICKAXE + "#steel")
        notes = work.memo["pit"]
        self.assertEqual((notes["shun"], notes["stairs"], notes.get("head")), ([HEAD[:2]], [], None))
        plan = deep_mine.go_down(work, BY_PICK, 40)
        self.assertEqual(plan[0]["do"], "travel")
        self.assertGreaterEqual(max(abs(plan[0]["x"] - HEAD[0]), abs(plan[0]["y"] - HEAD[1])), deep_mine.APART - 1)
        work = self.on_the_ground(notes=notes, at=(50, 64), here=flat)
        deep_mine.go_down(work, BY_PICK, 40)
        head = work.memo["pit"]["head"]
        self.assertGreaterEqual(max(abs(head[0] - HEAD[0]), abs(head[1] - HEAD[1])), deep_mine.APART)
        self.assertEqual(work.memo["pit"]["shun"], [HEAD[:2]])

    def test_a_dry_mine_that_is_dug_out_is_followed_by_one_beside_it(self):
        work = self.on_the_ground([flight(2, 0, 0, "north")], pit(spent=list(range(deep_mine.DEEPEST, 0))))
        self.assertTrue(deep_mine.pickaxe(work, BY_PICK, 40))
        self.assertEqual((work.memo["pit"]["shun"], work.memo["pit"]["taken"]), ([], [HEAD[:2]]))
        self.assertTrue(deep_mine.in_earth(work))

    def test_only_a_land_with_rock_below_it_has_a_mine(self):
        self.assertFalse(deep_mine.opens(works(shop=None)))
        work = works(box=box())
        del work.sit.observation["here"]["ground"]
        self.assertFalse(deep_mine.opens(work))

    def test_ore_and_stone_come_from_the_mine_before_any_walk(self):
        for job, way in ((workshop.mine, BY_PICK), (workshop.quarry, QUARRY)):
            work = self.on_the_ground([flight(2, 0, 0, "north")], pit(), right=PICK, items=[])
            self.assertEqual(job(work, way, 30)[0]["why"], "go down into her mine")

    def test_her_steps_block_no_other_plan(self):
        work = works([flight(1, 0, 0, "north")], box=box(pit()))
        self.assertIsNone(work.ground()[51, 50])
        self.assertIn((52, 50), {tuple(place) for place in work.memo["pit"]["taken"]})


class FaceTests(unittest.TestCase):
    def test_she_breaks_what_she_came_for_first(self):
        near = [face(0, -1, "limestone with a coal seam"), face(1, 0, "limestone with iron ore"), face(-1, 0)]
        self.assertEqual(turn(under(near)), ("break the limestone with iron ore 3 storeys down", ["click [0xr1,0]"]))

    def test_without_it_in_sight_a_useful_vein_and_then_bare_rock(self):
        near = [face(-1, 0), face(0, -1, "limestone with a coal seam")]
        self.assertIn("coal", turn(under(near))[0])
        self.assertIn("break the limestone 3 storeys down", turn(under(near, items=[item("coal", ways.ORE + "coal", 150, size=2)]))[0])

    def test_the_rock_under_her_steps_stays(self):
        self.assertNotIn("break", turn(under([face(0, 1, "limestone with iron ore")]))[0])

    def test_faces_that_hold_water_gas_or_fire_back_stay(self):
        for sign in ("weeps", "hisses", "hot", "bedrock"):
            near = [face(1, 0, "limestone with iron ore", **{sign: 1}), face(-1, 0)]
            self.assertEqual(turn(under(near))[1], ["click [0xr-1,0]"], sign)

    def test_in_soft_stone_a_gallery_stays_narrow(self):
        dug = [floor(dx, dy) for dx, dy in ((0, 1), (1, 1), (2, 1), (2, 0))]
        for stone, target in (("shale", "[0xr0,-1]"), ("granite", "[0xr1,0]")):
            near = [*dug, face(1, 0, stone + " with iron ore"), face(0, -1, "limestone")]
            self.assertEqual(turn(under(near))[1], ["click " + target])

    def test_a_face_that_does_not_give_way_is_left(self):
        notes = pit(tried={"54,50,-3": deep_mine.STUBBORN})
        self.assertEqual(turn(under([face(1, 0, "limestone with iron ore"), face(0, -1)], notes))[1], ["click [0xr0,-1]"])

    def test_a_face_the_game_refuses_is_tried_once(self):
        near = [face(1, 0, "limestone with iron ore"), face(0, -1)]
        work = under(near)
        self.assertEqual(turn(work)[1], ["click [0xr1,0]"])
        saved = work.sit.box
        for said, target in (("You start to break the rock with the stone pickaxe.", "[0xr1,0]"),
                             ("Walls stand over that rock. Dig where the land above is open.", "[0xr0,-1]")):
            work = works([floor(0, 0), *near], at=(53, 50), box=saved, right=PICK, here={"storey": -3, "ground": None})
            work.sit.observation["messages"] = [{"text": said}]
            work.memo["pit"]["tried"].clear()
            self.assertEqual(turn(work)[1], ["click " + target])

    def test_uranium_is_touched_only_when_she_wants_it(self):
        near = [face(1, 0, "limestone with heavy black ore"), face(0, -1)]
        self.assertEqual(turn(under(near, right=STEEL))[1], ["click [0xr0,-1]"])
        self.assertEqual(turn(under(near, pit(key=ways.ORE + "uranium"), right=STEEL))[1], ["click [0xr1,0]"])

    def test_a_gem_may_fall_out_of_any_face(self):
        gems = pit([(53, 51, 1 - deep_mine.TOP, "south"), (53, 51, 1 + deep_mine.THIRD, "south")], key=ways.ORE + "gem", goal=2)
        deep = lambda **kw: turn(under([face(1, 0)], gems, storey=deep_mine.THIRD, right=STEEL, **kw))[0]  # noqa: E731
        self.assertIn("break the limestone", deep())
        self.assertIn("what she came for", deep(items=[item("rough garnet", ways.ORE + "gem/garnet", 2, size=1)]))

    def bad_air(self, near, notes=None, **kw):
        """She has just broken the face at 54,50 and stale air came out."""
        notes = notes or pit(last="54,50,-3")
        work = under(near, notes, **kw)
        work.sit.observation["messages"] = [{"text": "A breath of stale, dead air sighs out of the broken rock."}]
        return work

    def test_she_steps_back_from_bad_air_and_goes_on_elsewhere(self):
        near = [floor(1, 0), floor(-1, 0), floor(-2, 0), face(2, 0, "limestone with iron ore"), face(-3, 0), face(0, -1)]
        work = self.bad_air(near, pit(health=100, last="54,50,-3"), health=92)
        self.assertEqual(deep_mine.below(work.sit)[0]["steps"], [{"do": "walk_to", "x": 52, "y": 50, "storey": -3}])
        self.assertNotIn("rest", work.memo["pit"])  # it is no wound
        work = works([floor(0, 0), floor(-1, 0), floor(1, 0), floor(2, 0), face(3, 0, "limestone with iron ore"), face(-2, 0)], at=(52, 50), box=work.sit.box, right=PICK,
                     here={"storey": -3, "ground": None})
        self.assertEqual(turn(work)[1], ["walk_to", "click [0xr-2,0]"])

    def test_a_storey_with_nothing_left_but_bad_air_is_left_until_that_has_cleared(self):
        work = self.bad_air([floor(-1, 0), floor(-2, 0), face(1, 0, "limestone with iron ore")], at=(51, 50))
        notes = work.memo["pit"]
        notes["last"] = "52,50,-3"
        deep_mine.below(work.sit)
        self.assertNotIn(-3, notes["spent"])

    def test_nearly_choked_she_climbs_out(self):
        self.assertIn("hurts her", turn(self.bad_air([floor(1, 0)], pit(health=60, last="54,50,-3"), health=50))[0])

    def test_she_walks_along_her_gallery_to_the_next_face(self):
        near = [floor(1, 0), floor(2, 0), face(3, 0, "limestone with iron ore"), face(0, -1)]
        plan = deep_mine.below(under(near).sit)[0]["steps"]
        self.assertEqual(plan, [{"do": "walk_to", "x": 55, "y": 50, "storey": -3}, {"do": "click", "target": "[0xr3,0]"}])

    def test_what_broke_out_goes_into_her_bag_first(self):
        near = [ore("iron", 14), lay(item("stone blocks", "/obj/item/stack/material/stone", 8, size=4)), ore("coal", 26, 1, 0), floor(1, 0), face(0, -1, "limestone with iron ore")]
        why, does = turn(under(near))
        self.assertIn("iron ore", why)
        self.assertEqual(sum(step.startswith("equip") for step in does), 3)

    def test_with_a_full_bag_what_she_came_for_goes_into_the_free_hand(self):
        full = {"back": {"name": "pack basket", "type": "/obj/item/weapon/storage/backpack", "room": 0}}
        self.assertEqual(turn(under([ore("coal", 26), ore("iron", 14), face(0, -1)], worn_slots=full))[1],
                         ["swap_hand", "click [0xiron ore]", "swap_hand", "click [0xr0,-1]"])


class WayUpTests(unittest.TestCase):
    def assert_up(self, work, word, **kw):
        why, does = turn(work, **kw)
        self.assertIn(word, why)
        self.assertEqual(does, ["walk_to"])
        self.assertNotIn("order", work.memo["pit"])
        return work

    def test_she_comes_up_with_what_she_wanted_or_with_a_full_bag(self):
        full = {"back": {"name": "pack basket", "type": "/obj/item/weapon/storage/backpack", "room": 0}}
        rock = [face(0, -1, "limestone with iron ore")]
        self.assert_up(under(rock, items=[item("iron ore", IRON, 40, size=2)]), "what she came for")
        self.assert_up(under(rock, items=[item("coal", ways.ORE + "coal", 40, size=2)], worn_slots=full), "what she has")
        self.assert_up(under(rock, right=None), "no pickaxe")
        late = pit()
        late["order"]["since"] -= deep_mine.SHIFT + 1
        self.assert_up(under(rock, late), "one shift")
        self.assert_up(under(rock), "climb out", weary=True)

    def test_a_need_calls_her_up(self):
        self.assert_up(under([face(0, -1, "limestone with iron ore")], water=5), "thirst")

    def test_hurt_wet_or_beside_a_beast_she_gets_out_and_lets_the_mine_rest(self):
        rock = [face(0, -1, "limestone with iron ore")]
        work = self.assert_up(under(rock, pit(health=100), health=90), "hurts her")
        self.assertGreater(work.memo["pit"]["rest"], time.time())
        up = works(box=work.sit.box, right=PICK)
        self.assertEqual(deep_mine.go_down(up, BY_PICK, 40), maker.LATER)
        work = under(rock)
        work.sit.observation["here"]["water"] = "ankle-deep water"
        self.assert_up(work, "water")
        bear = {"ref": "[0xb]", "name": "brown bear", "type": "/mob/living/simple_animal/hostile/bear", "mob": 1, "dx": 3, "dy": 0}
        work = under([*rock, bear])
        self.assert_up(work, "beast")
        self.assertEqual(work.memo["pit"]["spent"], [-3])

    def test_she_tries_the_ways_up_by_turns(self):
        work = under([])
        goals = []
        for _ in range(8):
            goals.append(deep_mine._up(work, deep_mine._pit(work), "x")[0]["steps"][0])
        self.assertEqual({(goal["x"], goal["y"], goal["storey"]) for goal in goals}, {(50, 50, 0), (52, 50, 0), (53, 51, -2), (53, 50, 0)})

    def test_what_she_remembers_leads_out(self):
        self.assertEqual(deep_mine.way_out(box(pit())), {"do": "walk_to", "x": 52, "y": 50, "storey": 0})
        self.assertIsNone(deep_mine.way_out({}))


class NotesTests(unittest.TestCase):
    def test_another_cellar_in_sight_is_not_hers(self):
        work = under([floor(4, 0), flight(4, -1, -2, "north"), flight(0, 1, -2, "south")], pit([(52, 50, 0, "north"), (52, 51, -1, "east")]))
        deep_mine.below(work.sit)
        self.assertEqual([stair for stair in work.memo["pit"]["stairs"] if stair[2] == -2], [[53, 51, -2, "south"]])
        work = works([flight(3, 0, 0, "north")], box=box(pit(())), right=PICK)
        deep_mine._see_steps(work, deep_mine._pit(work))
        self.assertEqual(work.memo["pit"]["stairs"], [])

    def test_she_does_not_walk_down_the_steps_on_her_way_along_the_gallery(self):
        notes = pit([(52, 50, 0, "north"), (52, 51, -1, "east"), (53, 51, -2, "south"), (53, 50, -3, "west")])
        work = under([floor(-1, 0), floor(-2, 0)], notes)
        deep_mine._see(work, deep_mine._pit(work))
        self.assertEqual(deep_mine._walks(work, deep_mine._pit(work)), {(53, 50): 0})

    def level(self, ore, many=40, notes=None, **kw):
        work = under([], notes, **kw)
        return deep_mine._level(work, deep_mine._pit(work), ways.ORE + ore if ore else STONE, many)

    def test_the_scarcer_an_ore_the_further_down_she_looks_for_it(self):
        self.assertEqual([self.level(ore, right=STEEL) for ore in ("iron", "lead", "gold", "uranium", "gem")],
                         [deep_mine.TOP, deep_mine.SECOND, deep_mine.THIRD, deep_mine.THIRD, deep_mine.THIRD])
        self.assertEqual(self.level("lead", many=3), deep_mine.TOP)  # for so few the way down is too long
        self.assertIsNone(self.level("uranium"))  # her stone pickaxe leaves no mark on it

    def test_where_she_saw_it_comes_first(self):
        seen = {"-4": {"1,1": "limestone:lead"}}
        self.assertEqual(self.level("lead", notes=pit(rock=seen), right=STEEL), -4)
        self.assertEqual(self.level("lead", notes=pit(rock=seen, spent=[-4]), right=STEEL), -5)  # limestone holds much lead, and there is most likely more of it

    def test_stone_that_holds_little_of_an_ore_is_dug_through(self):
        self.assertEqual(self.level("coal", notes=pit(rock={"-3": {"1,1": "limestone:"}})), -3)
        self.assertLess(self.level("coal", notes=pit(rock={"-3": {"1,1": "clay:"}})), -3)
        self.assertEqual(self.level("", notes=pit(rock={"-3": {"1,1": "sandstone:"}})), -5)  # sandstone gives no blocks, and the next storey is most likely the same
        self.assertIsNone(self.level("coal", notes=pit(rock={"-3": {"1,1": "granite:"}})))  # nor does anything below granite

    def test_where_two_kinds_of_stone_meet_the_storey_goes_by_most_faces(self):
        rock = {"54,50": "clay:", "53,49": "limestone:", "52,49": "limestone:iron"}
        notes = pit(rock={"-3": rock})
        self.assertEqual((deep_mine._beds(notes, -3), self.level("coal", notes=notes)), ("limestone", -3))
        rock.update({"54,49": "clay:", "55,49": "clay:"})
        self.assertLess(self.level("coal", notes=notes), -3)

    def test_below_the_water_nothing_is_got_at(self):
        self.assertEqual(self.level("gold", notes=pit(wet=-7), right=STEEL), -3)
        self.assertIsNone(self.level("uranium", notes=pit(wet=-7), right=STEEL))
        self.assertIsNone(self.level("iron", notes=pit(wet=-7, rock={"-8": {"1,1": "limestone:iron"}}, spent=[-3, -4, -5, -6])))

    def test_her_notes_do_not_grow_without_end(self):
        rock = dict({f"{x},{y}": "limestone:" for x in range(100, 130) for y in range(100, 130)}, **{"99,99": "limestone:tin", "98,99": deep_mine.DUG})
        work = under([], pit(rock={"-3": rock}))
        deep_mine._see(work, deep_mine._pit(work))
        self.assertEqual(work.memo["pit"]["rock"]["-3"], {"99,99": "limestone:tin", "98,99": deep_mine.DUG, "53,50": deep_mine.DUG})

    def test_what_she_left_lying_is_fetched(self):
        notes = pit(left={"-3": {"57,50": {IRON: 20}}})
        near = [floor(1, 0), floor(2, 0), floor(3, 0), floor(4, 0), face(0, -1)]
        self.assertEqual(deep_mine.below(under(near, notes).sit)[0]["steps"], [{"do": "walk_to", "x": 57, "y": 50, "storey": -3}])


class HaulTests(unittest.TestCase):
    """In a trial climb she sifted soil for an hour for the stone of one stool, while 64 blocks lay in her own mine."""
    BLOCKS = "/obj/item/stack/material/stone"
    LEFT = {"-3": {"57,50": {BLOCKS: 64}}}

    def test_what_lies_down_there_counts_and_is_fetched_without_a_pickaxe(self):
        work = works([flight(2, 0, 0, "north")], box=box(pit(left=self.LEFT)))
        self.assertEqual((deep_mine.lies(work, STONE), work.have(STONE)), (64, 0))
        plan = work.get(STONE, 8)
        self.assertEqual((plan[0]["why"], plan[0]["steps"]), ("go down into her mine", [{"do": "walk_to", "x": 53, "y": 50, "storey": -3}]))
        self.assertTrue(work.memo["pit"]["order"]["haul"])
        self.assertEqual((work._owns(STONE), work._owns(IRON)), (64, 0))  # what she makes of it is reckoned with it
        for notes in (pit(left=self.LEFT, wet=-3), pit(left=self.LEFT, aired={"-3": time.time() + 60}), pit(left=self.LEFT, rest=time.time() + 60), pit()):
            self.assertEqual(deep_mine.lies(works(box=box(notes)), STONE), 0)

    def test_a_block_or_two_are_not_worth_the_way(self):
        work = works([flight(2, 0, 0, "north")], box=box(pit(left=self.LEFT)))
        with mock.patch.object(work, "price", return_value=workshop.HAUL / 4):
            self.assertIsNone(workshop._haul(work, STONE, 3))
            self.assertIsNotNone(workshop._haul(work, STONE, 4))

    def test_she_takes_it_up_and_breaks_no_rock_for_it(self):
        order = {"key": STONE, "goal": 40, "since": time.time(), "faces": 0, "low": [], "haul": True}
        near = [floor(1, 0), floor(2, 0), floor(3, 0), floor(4, 0), face(0, -1)]
        self.assertEqual(turn(under(near, pit(left=self.LEFT, order=order), right=None))[1], ["walk_to"])
        stones, here = lay(item("stone blocks", self.BLOCKS, 64, size=4)), {"-3": {"53,50": {self.BLOCKS: 64}}}
        self.assertIn("click [0xstone blocks]", turn(under([*near, stones], pit(left=dict(here), order=order), right=None))[1])
        notes = pit(left=dict(here), order=order)
        plan = deep_mine.below(under(near, notes, right=None).sit)  # it is gone: she comes up again
        self.assertEqual([(step["do"], step["storey"]) for step in plan[0]["steps"]], [("walk_to", 0)])
        self.assertEqual(notes["left"]["-3"], {})


class PickaxeTests(unittest.TestCase):
    """Whether a better pickaxe pays for what she is after."""

    def pick(self, count, near=(), way=BY_PICK, **kw):
        work = works([flight(2, 0, 0, "north"), *near], box=box(pit()), ways_=ways.load(), **dict({"right": PICK, "known": ["basic_tools", "bronze_working", "iron_smithing"], "era": 1}, **kw))
        return deep_mine.pickaxe(work, way, count)

    def test_what_she_has_does_for_a_little(self):
        self.assertEqual(self.pick(40), ways.PICKAXE + "/stone")

    def test_a_better_one_that_lies_there_is_taken(self):
        self.assertEqual(self.pick(40, [lay(STEEL, 0, 0)]), ways.PICKAXE + "#steel")

    def test_only_steel_marks_uranium(self):
        uranium = next(way for way in ways.load().by_key[ways.ORE + "uranium"])
        self.assertIsNone(self.pick(10, way=uranium))
        self.assertEqual(self.pick(10, [lay(STEEL, 0, 0)], way=uranium), ways.PICKAXE + "#steel")

    def test_the_ore_for_a_pickaxe_is_dug_with_the_one_she_has(self):
        work = works([flight(2, 0, 0, "north")], box=box(pit()), ways_=ways.load(), right=PICK)
        work.equipping = True
        with mock.patch.object(deep_mine, "pickaxe", side_effect=AssertionError("asked for a better one")):
            self.assertEqual(workshop.mine(work, BY_PICK, 40)[0]["why"], "go down into her mine")


class DayTests(unittest.TestCase):
    """None of her other plans is thought of under the ground."""

    def test_the_mine_comes_before_every_need_of_the_ground(self):
        work = under([face(0, -1, "limestone with iron ore")], nutrition=60)
        choice = routines.Routines().choose(work.sit)
        self.assertEqual((choice.name, choice.plan[0]["do"]), ("mine", "work"))

    def test_a_fault_down_there_still_brings_her_out(self):
        work = under([face(0, -1)])
        with mock.patch.object(deep_mine, "_see", side_effect=KeyError("ref")), mock.patch("builtins.print"):
            choice = routines.Routines().choose(work.sit)
        self.assertEqual(choice.plan[0]["steps"], [{"do": "walk_to", "x": 52, "y": 50, "storey": 0}])

    def test_the_land_above_is_neither_forgotten_nor_noted(self):
        saved = box(pit())
        stands = saved["work"]["maker"]["stands"] = {ways.CAMPFIRE: [[51, 50, 1]]}
        work = works([floor(0, 0)], at=(50, 50), box=saved, right=PICK, here={"storey": -3, "ground": None})
        self.assertFalse(work.at_shop)
        self.assertEqual(work.memo["stands"], stands)
        notes = memory.CharacterMemory(None)
        tree = {"ref": "[0xt]", "name": "tree", "type": "/obj/structure/wild/tree", "dx": 1, "dy": 0}
        notes.observe(dict(work.sit.observation, nearby=[tree]))
        self.assertEqual(notes.maintenance(work.sit.observation), [])

    def test_no_fire_is_lit_down_there(self):
        work = under([], bodytemperature=280)
        self.assertIsNone(autopilot.cold_plan(work.sit.observation))
        self.assertIn("3 storeys under the ground", autopilot.summarize(work.sit.observation)[0])


if __name__ == "__main__":
    unittest.main()
