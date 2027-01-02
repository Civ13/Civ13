"""How Ada makes a thing with all it needs (tools/agent-control/maker.py, workshop.py), without the game."""
import re
import sys
import time
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_progress import AXE, boards, item, lay, logs, look, me, recipe, situation  # noqa: E402

import beasts  # noqa: E402
import blueprints  # noqa: E402
import engines  # noqa: E402
import homestead  # noqa: E402
import maker  # noqa: E402
import settling  # noqa: E402
import ways  # noqa: E402
import workshop  # noqa: E402

ROBE, HARNESS = "/obj/item/clothing/under/customtribalrobe", "/obj/item/clothing/accessory/storage/harness"
WAYS = ways.Ways([
    recipe("tribal robe", ROBE, "weaving", (ways.CLOTH, 3)),
    recipe("loom", ways.LOOM, "weaving", (ways.PLANK, 8)),
    recipe("digging stick", ways.PLOUGH + "/digging_stick", "", (ways.LOG, 2)),
    recipe("wood mug", ways.MUG, "", (ways.LOG, 1)),
    recipe("campfire", ways.CAMPFIRE, "", (ways.LOG, 4)),
    recipe("wooden club", "/obj/item/club", "", (ways.LOG, 3)),
    recipe("wooden club again", "/obj/item/club", "", (ways.PLANK, 5)),
], {})
SHOP = [50, 50, 1]
PLOUGH = item("digging stick", ways.PLOUGH + "/digging_stick", size=4)
AXE = dict(AXE, size=2)
GRASS, EARTH, PLOUGHED, RIVER = "/turf/floor/grass", "/turf/floor/dirt", "/turf/floor/dirt/ploughed", "/turf/floor/beach/water/deep/river"
FARM = next(way for way in WAYS.by_key[ways.COTTON] if way.how == "farm")
HEIGHTS = [[0] * 9 for _ in range(9)]


def tile(kind, dx, dy):
    return {"ref": f"turf:{50 + dx},{50 + dy},1", "name": kind.rsplit("/", 1)[-1], "type": kind, "dx": dx, "dy": dy}


def plant(name, dx, dy, ref="[0xplant]"):
    return {"ref": ref, "name": name, "type": workshop.PLANT + "cotton", "dx": dx, "dy": dy}


def seeds(count=1, **kw):
    return item("cotton seeds", workshop.SEEDS + "cotton", count, size=1, **kw)


def works(near=(), terrain=(), shop=SHOP, box=None, here=None, at=(50, 50), ways_=WAYS, **kw):
    """Her Works, at her shop unless told otherwise."""
    box = box if box is not None else {}
    kw["items"] = [{name: value for name, value in row.items() if name != "ref"} for row in kw.get("items", ())]  # only what a hand holds has one
    if shop:
        box.setdefault("work", {}).setdefault("maker", {}).setdefault("shop", {"at": list(shop), "dir": [0, 1]})
    state = me(**dict({"known": ["weaving"], "x": at[0], "y": at[1], "worn_slots": {"back": {"name": "pack basket", "type": "/obj/item/weapon/storage/backpack", "room": 18}}}, **kw))
    sit = situation(look(state, near, terrain=terrain, **dict({"light": 1, "type": GRASS, "ground": HEIGHTS, "season": "SPRING"}, **(here or {}))), box)
    sit.kit.ways = ways_
    return maker.works(sit)


def steps(plan):
    """What a plan step does, in short."""
    return [" ".join(str(step[key]) for key in ("do", "target", "item", "text", "modifier", "choose") if key in step) for step in plan[0]["steps"]]


class HandsTests(unittest.TestCase):
    def test_a_thing_comes_from_the_other_hand_the_bag_or_the_ground(self):
        work = works(left=item("wood mug", "/obj/item/mug", size=2), items=[PLOUGH], shop=None)
        hands = maker.Hands(work)
        hands.take(work.hands[1])
        self.assertEqual((hands.steps, hands.active["name"]), ([{"do": "swap_hand"}], "wood mug"))
        hands = maker.Hands(work)
        self.assertTrue(hands.take(work.bag[0]))
        self.assertEqual(hands.steps, [{"do": "take", "item": PLOUGH["type"]}])

    def test_a_part_of_a_pile_is_split_off_once_it_can_be_pointed_at(self):
        heap = lay(logs(20))
        hands = maker.Hands(works([heap]))
        self.assertTrue(hands.take(heap, 3))
        self.assertEqual((hands.steps, hands.active["amount"]), ([dict(maker.click(heap["ref"]), modifier="alt", choose="3")], 3))
        work = works(items=[logs(20)])
        self.assertFalse(maker.Hands(work).take(work.bag[0], 3))  # it is still in the bag: the next look has a ref for it

    def test_a_tool_goes_back_into_the_harness_and_is_in_nobodys_way_there(self):
        class Sheet:
            rows = {HARNESS: {"holds": {"places": 4, "size": 3, "space": 12, "only": ["/obj/item/weapon/material/hatchet"]}}}

        worn = {"uniform": {"name": "tribal robe", "type": ROBE, "accessories": [{"name": "leather harness", "type": HARNESS, "places": 3, "room": 10}]},
                "l_store": item("flint", "/obj/item/weapon/flint"), "r_store": item("flint", "/obj/item/weapon/flint")}
        work = works(right=AXE, items=[dict(PLOUGH, **{"in": "leather harness"})], worn_slots=worn)
        self.assertEqual(work.racks, [])  # before the game has told what a harness takes
        work.sit.kit.sheet = Sheet
        work = maker.Works(work.sit)
        hands = maker.Hands(work).put_away()
        self.assertEqual((hands.steps, hands.racks[0]["places"], work.racks[0]["places"]), ([{"do": "equip"}], 2, 3))
        self.assertNotIn("digging stick", [row["name"] for row in work.needless()])

    def test_small_things_go_into_her_pockets_when_she_has_no_bag(self):
        flint, dressed = item("flint", "/obj/item/weapon/flint", size=2), {"uniform": {"name": "tribal robe", "type": ROBE}}
        for worn, size, free in ((dressed, 2, 1), (dict(dressed, l_store=flint), 2, 0), (dict(dressed, l_store=flint, r_store=flint), 2, None), (dressed, 4, None), ({}, 2, None)):
            with self.subTest(worn=list(worn), size=size):
                hands = maker.Hands(works(right=dict(flint, size=size), worn_slots=worn, at=(60, 50))).put_away()
                self.assertEqual(hands.steps, [{"do": "drop" if free is None else "equip"}])
                self.assertEqual(hands.pockets, sum(pocket not in worn for pocket in ("l_store", "r_store")) if free is None and worn else free or 0)

    def test_with_full_hands_and_no_bag_she_brings_home_what_she_has_before_she_takes_more(self):
        near, both = lay(item("flint", "/obj/item/weapon/flint", ref="[0xflint]", size=2), 1), dict(left=logs(3), right=boards(4), at=(60, 50))
        self.assertEqual(works([near], worn_slots={}, **both).pick_up(near), [{"do": "travel", "x": 50, "y": 50}])
        step = works([near], worn_slots={"uniform": {"name": "tribal robe", "type": ROBE}}, **both).pick_up(near)[0]
        self.assertEqual([one["do"] for one in step["steps"]][-2:], ["click", "equip"])  # it goes into a pocket


    def test_with_a_full_bag_she_carries_one_more_thing_in_each_hand(self):
        """She laid down the gear for the bearing and the bearing for the gear, for ever."""
        gear, bearing = (lay(item(name, "/obj/item/machine_part/" + name, None, size=2)) for name in ("gear", "bearing"))
        worn = {"back": {"name": "pack basket", "type": "/obj/item/weapon/storage/backpack", "room": 2}}
        kw = dict(worn_slots=worn, left=AXE, items=[boards(20), logs(9)])
        needs, keep = [(bearing["type"], 2), (gear["type"], 1)], [ways.PLANK, ways.LOG]
        first = works([gear, bearing], right=dict(bearing, ref="[0xfirst]"), **kw).load(needs, keep)
        self.assertEqual(steps(first), ["equip", "click [0xbearing]", "swap_hand", "drop", "click [0xgear]"])
        full = dict(kw, worn_slots={"back": dict(worn["back"], room=0)}, left=gear)
        self.assertIsNone(works([gear], right=bearing, **full).load([(gear["type"], 2)], keep + [bearing["type"]]))  # the rest is for another trip
        self.assertEqual(steps(works([gear], right=AXE, **dict(full, left=None)).load([(gear["type"], 1)], keep)), ["swap_hand", "click [0xgear]"])

    def test_she_knows_whether_all_of_it_finds_room_on_her(self):
        parts = [lay(item(f"part {n}", "/obj/item/machine_part/gear", None, size=2)) for n in range(5)]
        for room, held, lame, count in ((4, None, False, 4), (4, AXE, False, 4), (4, logs(5), False, 3), (0, None, False, 2), (0, None, True, 1)):
            with self.subTest(room=room, held=held, lame=lame):
                work = works(right=held, worn_slots={"back": {"name": "pack basket", "type": "/obj/item/weapon/storage/backpack", "room": room}}, left={"name": "broken arm"} if lame else None)
                self.assertEqual([work.carries(parts[:many], [ways.LOG]) for many in (count, count + 1)], [True, False])


class SecondMaterialTests(unittest.TestCase):
    def setUp(self):
        kind = "/obj/item/clothing/suit/woodarmor"
        self.ways = ways.Ways([recipe("primitive wood armor", kind, "", (ways.PLANK, 15))], {kind: {"tools": [], "inputs": {}, "lacing": 1}})
        self.way = self.ways.by_key[kind][0]

    def make(self, **kw):
        return maker.craft(works(ways_=self.ways, **kw), self.way, 1)

    def test_the_lacing_comes_from_the_rope_in_her_other_hand(self):
        self.assertEqual((self.way.both, self.way.takes), (True, ((ways.PLANK, 15), (ways.ROPE, 4))))

    def test_both_materials_are_in_her_hands_and_nothing_else(self):
        rope, planks = lay(item("rope", "/obj/item/stack/material/rope", 6, size=2), 0, 0), lay(boards(20), 0, 0)
        self.assertEqual(steps(self.make(near=[rope, planks], right=AXE)), ["swap_hand", "click " + rope["ref"], "swap_hand", "equip", "click " + planks["ref"], "craft"])
        self.assertEqual(steps(self.make(near=[rope], right=boards(15))), ["swap_hand", "click " + rope["ref"], "swap_hand", "craft"])  # the hand with the other one keeps it

    def test_two_small_piles_are_put_together_first(self):
        ropes = [lay(item("rope", "/obj/item/stack/material/rope", 2, size=2, ref=f"[0xrope{n}]"), 0, 0) for n in range(2)]
        self.assertEqual(self.make(near=ropes + [lay(boards(20), 0, 0)])[0]["why"], "gather rope in one pile")

    def test_it_cannot_be_done_with_one_arm(self):
        self.assertIsNone(self.make(near=[lay(boards(20), 0, 0)], left={"name": "broken arm"}))

    def test_she_knows_every_recipe_of_the_game_that_wants_one(self):
        """The game tells only in produce_recipe(), so the table is read against it."""
        source = (Path(__file__).resolve().parents[2] / "code/game/objects/items/stacks/stack.dm").read_text(encoding="utf-8")
        source = re.sub(r"/\*.*?\*/", "", source[source.index('if (findtext(recipe.title, "gravestone")'):source.index("var/sewer_stack_piece =")], flags=re.S)
        told = []
        for block in re.split(r"\n\t(?:else )?if \(", source):
            kind = re.search(r"var/obj/item/stack/(\S+?)/NB|select_secondary\(/obj/item/stack/(\S+?),", block)
            count = re.search(r"needed = \(?(\d+) \* quantity\)?(?: / (\d+))?|select_secondary\(\S+ (\d+)|NB\.amount >= (\d+)", block)
            for title in re.findall(r'findtext\(recipe\.title, "([^"]+)"\)', block.split("\n", 1)[0]) if kind else ():
                first, share, *others = count.groups()
                told.append((title, (kind[1] or kind[2]).rsplit("/", 1)[-1], int(first or next(filter(None, others))) / int(share or 1)))
        self.assertGreater(len(told), 30)
        found = 0
        for way in ways.load().by_id.values():
            if way.how == "craft" and (match := next((row for row in told if row[0] in way.recipe.lower()), None)):
                found += 1
                with self.subTest(way.recipe):
                    self.assertTrue(way.both)
                    self.assertEqual(way.takes[1][0].rsplit("/", 1)[-1], match[1])
                    self.assertGreaterEqual(way.takes[1][1], match[2])
        self.assertGreater(found, 20)


class SearchTests(unittest.TestCase):
    def test_a_place_no_way_leads_to_is_left_out_by_every_search(self):
        box = {}
        first = works(box=box).roam("leather")
        second = works(box=box).roam("leather")  # she has not moved a step towards it
        self.assertNotEqual(first, second)
        self.assertEqual(works(box=box).roam("cotton"), second)
        self.assertEqual(len(works(box=box).memo["cut off"]), 1)

    def test_a_place_she_never_gets_to_is_passed_over_after_a_few_tries(self):
        box, goals = {}, []
        for x in range(56, 62):  # a beast in the way turns her back each time, to another place
            goals.append(works(box=box, at=(x, 56)).roam("game")[0])
        self.assertEqual([goals.count(goal) for goal in goals], [maker.VISITS] * 6)
        self.assertEqual(works(box=box).memo["sought"]["game"][0], 2)  # two places, however often she set out

    def test_what_can_wait_is_looked_for_close_to_home(self):
        def search(leash):
            at, seen = (50, 50), []
            while True:
                work = works(box=box, at=at)
                work.leash = leash
                step = work.roam("game")
                if not step:
                    return seen
                at = (step[0]["x"], step[0]["y"])
                seen.append(at)

        box = {}
        far, near = (max(max(abs(x - 50), abs(y - 50)) for x, y in search(leash)) for leash in (maker.ROAMS, 25))
        self.assertEqual((far, near), (36, 24))
        box["work"]["maker"]["roam"] = {"game": [40, None]}  # another job led her far out
        self.assertEqual(search(25)[0], (62, 50))

    def test_she_looks_for_nothing_near_a_strong_beast_she_saw(self):
        first = works(box={}).roam("game")[0]
        beast = {"ref": "[0xcroc]", "name": "alligator", "type": "/mob/living/simple_animal/hostile/alligator", "mob": True, "dx": first["x"] - 50, "dy": first["y"] - 50}
        box = {}
        beasts.note(works([beast], box=box).sit.observation, box, [beast])
        later = works(box=box)  # out of sight, not out of mind
        goal = later.roam("game")[0]
        self.assertGreater(max(abs(goal["x"] - first["x"]), abs(goal["y"] - first["y"])), 4)
        self.assertTrue(later.in_lair((first["x"], first["y"])))
        with patch.object(beasts.time, "time", return_value=time.time() + beasts.STAYS + 60):
            self.assertFalse(works(box=box).in_lair((first["x"], first["y"])))

    def test_what_she_looks_for_in_vain_becomes_dearer_until_she_finds_some(self):
        now = time.time()
        sought = lambda **legs: {"work": {"maker": {"sought": {search: [count, now] for search, count in legs.items()}}}}  # noqa: E731
        plain = works(box=sought(game=3)).price("/material/leather")
        self.assertEqual(works(box=sought(game=9)).price("/material/leather"), plain + 8 * maker.LEG)
        self.assertEqual(works(box=sought(wood=9)).price(ways.LOG), works().price(ways.LOG))  # wood is everywhere
        old = sought(game=9)
        old["work"]["maker"]["sought"]["game"][1] = now - maker.RESTED - 1
        self.assertEqual(works(box=old).price("/material/leather"), plain)
        goat = {"ref": "[0xgoat]", "name": "goat", "type": "/mob/living/simple_animal/goat", "mob": True, "stat": 0, "dx": 2, "dy": 0}
        tan, box = next(way for way in WAYS.by_key["/material/leather"] if way.how == "tan"), sought(game=9)
        with patch.dict(maker.JOBS, {"tan": lambda work, way, runs: [{"do": "attack", "target": goat["ref"]}]}):
            works([goat, lay(item("wood mug", ways.MUG, size=2))], box=box).follow(tan, 1)
        self.assertNotIn("game", box["work"]["maker"]["sought"])

    def test_a_hide_waits_for_something_that_holds_water(self):
        # Water to wash it and tannin to steep it come out of a vessel: without one she used to skin a camel for a harness that never came.
        goat = {"ref": "[0xgoat]", "name": "goat", "type": "/mob/living/simple_animal/goat", "mob": True, "stat": 0, "dx": 2, "dy": 0}
        tan = next(way for way in WAYS.by_key[ways.LEATHER] if way.how == "tan")
        self.assertEqual(works([goat], items=[logs(5)]).follow(tan, 1)[0]["why"], "make wood mug")
        for held in ({"left": item("wood mug", ways.MUG, size=2)}, {"items": [item("clay jug", ways.JUG, size=3)]}):
            with patch.dict(maker.JOBS, {"tan": lambda work, way, runs: "hunting"}):
                self.assertEqual(works([goat], **held).follow(tan, 1), "hunting")

    def test_where_a_hide_and_her_tanning_rack_are_is_not_forgotten_out_of_sight(self):
        """In a trial climb she laid a wet hide down for logs and the logs for the hide some 25 times: her rack stood out of sight."""
        box, tan = {}, next(way for way in WAYS.by_key[ways.LEATHER] if way.how == "tan")
        rack = {"ref": "[0xrack]", "name": "tanning rack", "type": "/obj/structure/tanning_rack", "holds": "nothing", "dx": 3, "dy": 0}
        wet = item("wet hide", "/obj/item/stack/material/wethide", 2)
        turn = lambda *near, **kw: maker.JOBS["tan"](works(near, box=box, **kw), tan, 1)  # noqa: E731
        self.assertEqual(turn(rack, lay(wet, 1)), [{"skill": "pick_up", "target": wet["ref"]}])
        self.assertEqual((box["work"]["maker"]["rack"], box["work"]["maker"]["hide"]), ([53, 50, 1], [51, 50, 1]))
        plan = turn(right=wet, at=(70, 50))
        self.assertEqual((plan[0]["do"], abs(plan[0]["x"] - 53) <= 1), ("travel", True))
        with patch.object(workshop.scripts, "big_game", return_value="hunts"):
            plan = turn(at=(70, 50))  # she looks for the hide where it lay before she hunts for another
            self.assertEqual((plan[0]["do"], abs(plan[0]["x"] - 51) <= 1), ("travel", True))
            self.assertEqual(turn(at=(51, 51)), "hunts")
        turn(right=wet, at=(53, 51))
        self.assertNotIn("rack", box["work"]["maker"])  # somebody took it

    def test_what_she_gathers_for_a_piece_of_furniture_stays_on_her(self):
        work = works(items=[item("wooden dowels", "/obj/item/dowels", size=1)])
        self.assertEqual([row["name"] for row in work.needless()], ["wooden dowels"])
        work.asked = ("wooden dowel",)
        self.assertEqual(work.needless(), [])

    def test_sifting_brings_home_no_more_than_is_wanted(self):
        """A trip for thirty stones by pickaxe went on as thirty goes with a sieve, three minutes each."""
        box = {"work": {"maker": {"trip": [ways.STONE, 30]}}}
        sift = next(way for way in WAYS.by_key[ways.STONE] if way.how == "sift")
        maker.JOBS["sift"](works(box=box), sift, 4)
        self.assertEqual(box["work"]["maker"]["trip"], [ways.STONE, 0])

    def test_the_stone_for_a_pickaxe_is_no_more_than_its_parts_need(self):
        box = {"work": {"maker": {"trip": [ways.STONE, 30]}}}
        work = works(items=[item("stone blocks", "/obj/item/stack/material/stone", 2)], box=box)
        self.assertNotEqual(work.get(ways.STONE, 2), maker.DONE)
        work.equipping = True
        self.assertEqual(work.get(ways.STONE, 2), maker.DONE)

    def test_a_flint_is_made_before_grass_is_cut_for_cord(self):
        grass = {"ref": "[0xgrass]", "name": "tall grass", "type": "/obj/structure/wild/tallgrass", "dx": 1, "dy": 0}
        flint = item("sharpened flint", "/obj/item/weapon/flint/sharpened", size=1)
        way = next(way for way in WAYS.by_key[ways.TWINE])
        self.assertEqual(maker.JOBS[way.how](works([grass], right=flint), way, 1), [{"do": "cut_grass", "target": "[0xgrass]"}])
        self.assertNotIn("cut_grass", str(maker.JOBS[way.how](works([grass]), way, 1)))


class ShopTests(unittest.TestCase):
    def test_what_lies_at_the_shop_is_counted_from_beside_it_by_night(self):
        for light, away, seen in ((1, 3, True), (0.1, 1, True), (0.1, 2, False)):
            work = works([lay(boards(8), -away, 0)], at=(50 + away, 50), here={"light": light})
            self.assertEqual(work.have(ways.PLANK), 8 if seen else 0, (light, away))

    def test_what_stands_in_her_yard_stays_in_mind_when_it_is_out_of_sight(self):
        # Fifth trial: for minutes she walked from her loom to her kiln and back, since each seemed a free place as soon as she stood at the other.
        stand = lambda name, kind, dx: {"ref": f"[0x{name}]", "name": name, "type": kind, "dense": 1, "dx": dx, "dy": 0}  # noqa: E731
        loom, tree = stand("loom", ways.LOOM, 1), stand("fern", "/obj/structure/wild/fern", -1)
        plot = lambda *rows, **kw: works(rows, box=box, **kw).plot("/obj/structure/stove")[0]  # noqa: E731
        box = {}
        self.assertEqual(plot(loom, tree), (51, 51))
        self.assertEqual(plot(at=(50, 53), here={"light": 0.1}), (51, 51))
        self.assertEqual(works(box=box, at=(50, 53), here={"light": 0.1}).is_open(49, 50), False)
        cabin = {"x": 48, "y": 55, "z": 1}
        self.assertIn((50, 53), blueprints.interior(dict(cabin, name="cabin")))
        for buildings, gone in (({"cabin": cabin}, False), ({}, True)):  # from indoors her wall hides it, from the open she sees that it has gone
            box["work"]["maker"]["yard"]["49,52"] = None
            self.assertEqual(works(box=dict(box, prosperity={"buildings": buildings}), at=(50, 53)).is_open(49, 52), gone)
        self.assertEqual(plot(loom), (49, 50))  # the fern has been cut

    def test_a_yard_full_of_things_hides_what_stands_two_tiles_off(self):
        # Fifth trial: her clamp fell off the end of the game's full list as soon as she stood two tiles away, and its place seemed free.
        clamp = {"ref": "[0xclamp]", "name": "charcoal clamp", "type": ways.CLAMP, "dense": 1, "dx": 1, "dy": 0}
        litter = [dict(lay(item("branch", "/obj/item/weapon/branch"), 0, 0), ref=f"[0x{number}]") for number in range(blueprints.LISTING_CAP - 1)]
        last = dict(lay(item("branch", "/obj/item/weapon/branch"), 2, 0), ref="[0xlast]")
        for full, gone in ((True, False), (False, True)):
            box = {}
            works([clamp], box=box).yard()
            rows = [*litter, last] if full else [last]
            self.assertEqual(works(rows, box=box, at=(51, 52)).is_open(51, 50), gone, full)
        # A newer game names what stands whatever lies about, and tells how much it left out of either.
        here = {"unlisted": 7, "unlisted_standing": 0}
        self.assertEqual(blueprints.sight_of({"nearby": [*litter, last], "here": here}), blueprints.SIGHT)
        self.assertEqual(blueprints.sight_of({"nearby": [*litter, last], "here": {}}), 1)
        forest = [{"ref": f"[0x{number}]", "name": "tree", "type": "/obj/structure/wild/tree", "dx": dx, "dy": 0} for number, dx in enumerate((0, 1, 1))]
        self.assertEqual(blueprints.sight_of({"nearby": [*forest, last], "here": dict(here, unlisted_standing=3)}), 0)

    def test_what_a_wall_or_a_full_list_hides_is_not_gone(self):
        # Fifth trial: from her cabin she forgot the kiln and the mill three tiles off, and built them a second time.
        def notes(at, rows=(), here=None):
            box = {"work": {"maker": {"shop": {"at": [*SHOP], "dir": [0, -1]}, "stands": {ways.KILN: [50, 47, 1]}, "stock": [[ways.LOG, "wood logs", 9, None, 0]],
                                      "fires": [{"at": [50, 47, 1], "station": ways.KILN, "way": "x", "makes": ways.LOG, "count": 1, "until": time.time() + 99, "had": 0}]}}}
            works(rows, box=box, at=at, here=here)
            return ways.KILN in box["work"]["maker"]["stands"], len(box["work"]["maker"]["fires"]), sum(row[2] for row in box["work"]["maker"]["stock"])
        self.assertEqual(notes((50, 50)), (True, 1, 0))  # nothing lies at the shop any more: that she sees
        self.assertEqual(notes((53, 50)), (True, 1, 9))
        self.assertEqual(notes((50, 48)), (False, 0, 9))
        litter = [dict(lay(item("branch", "/obj/item/weapon/branch"), 1, 0), ref=f"[0x{number}]") for number in range(blueprints.LISTING_CAP - 1)]
        for unlisted, logs_seen in ((None, 9), (5, 9), (0, 4)):  # cut off in the ring where her shop's things lie, it tells her nothing about them
            here = {} if unlisted is None else {"unlisted": unlisted, "unlisted_standing": 0}
            self.assertEqual(notes((52, 50), [*litter, lay(logs(4), -2, 0)], here)[2], logs_seen, unlisted)

    def test_a_heap_too_big_for_one_look_is_counted_whole(self):
        # Fifth trial: 23 piles of stone and 13 of copper ore on her shop's tile filled the list, so nothing else about the shop was named.
        shop = {"shop": {"at": [*SHOP], "dir": [0, -1]}, "stock": [[row["type"], row["name"], row["amount"], None, 0] for row in (logs(9), boards(5))]}
        for unlisted, near, planks in ((0, 0, 0), (3, 0, 0), (3, 2, 5)):  # only what a look had to leave out within her reach lies there still for all she knows
            box = {"work": {"maker": dict(shop)}}
            work = works([dict(lay(logs(50), 0, 0), more={"piles": 20, "amount": 974.5})], box=box,
                         here={"unlisted": unlisted, "unlisted_standing": 0, **({"unlisted_near": near} if near else {})})
            self.assertEqual((work.stock(ways.LOG), work.stock(ways.PLANK)), (1024, planks), (unlisted, near))

    def test_what_bars_her_shop_is_dragged_away(self):
        # Fifth trial: a mine fan she had made only to learn from stood on her shop's tile, and for an hour she set out for it again and again.
        fan = {"name": "mine fan", "ref": "[0xfan]", "type": "/obj/structure/mine_fan", "dense": 1}
        bench = {"name": "research bench", "ref": "[0xbench]", "type": "/obj/structure/research_bench", "dense": 1}
        def shop(here, box, *stands, thing=fan):
            rows = [dict(row, dx=x - here[0], dy=y - here[1]) for row, (x, y) in ((thing, (50, 50)), (bench, (50, 49)), *stands)]
            return works(rows, box=box, at=here)
        box = {"study": {"bench": [50, 49, 1]}}
        for plan in (shop((51, 50), box).settle(), shop((51, 50), box).walk((50, 50, 1))):  # it stands on the tile she has just left: one step more than its new place takes
            self.assertEqual((plan[0]["why"], [step.get("dir") or step.get("intent") or step.get("name") or step.get("modifier") for step in plan[0]["steps"]]),
                             ("drag the mine fan out of the way", ["grab", "ctrl", "east", "north", "Stop Pulling"]))
        work = shop((51, 50), box)
        self.assertEqual((work.settle(), work.shop), (maker.DONE, (51, 49, 1)))  # twice in vain: her shop comes to another side of the bench
        self.assertEqual(shop((49, 51), {"study": {"bench": [50, 49, 1]}}).settle(), [{"do": "travel", "x": 49, "y": 50}])
        # What she works with stays where it is, and what she can't see barred is free.
        kiln = {"name": "stone kiln", "ref": "[0xkiln]", "type": ways.KILN, "dense": 1}
        work = shop((51, 50), {"study": {"bench": [50, 49, 1]}, "work": {"maker": {"stands": {ways.KILN: [50, 50, 1]}}}}, thing=kiln)
        self.assertEqual((work.settle(), work.shop), (maker.DONE, (51, 49, 1)))
        self.assertIsNone(shop((53, 50), {}).free_shop())
        # A tile with no way out for the thing: nothing to be done.
        walls = [(dict(kiln, ref=f"[0x{number}]", type="/obj/structure/wall"), place) for number, place in enumerate(((52, 50), (51, 51), (51, 49), (50, 51), (49, 50)))]
        self.assertIsNone(shop((51, 50), {}, *walls).drag_off(dict(fan, dx=-1, dy=0)))

    def test_what_stands_round_it_goes_first(self):
        fan = {"name": "mine fan", "ref": "[0xfan]", "type": "/obj/structure/mine_fan", "dense": 1}
        kiln = {"name": "stone kiln", "ref": "[0xkiln]", "type": ways.KILN, "dense": 1}
        cart = {"name": "wooden cart", "ref": "[0xcart]", "type": maker.CARTS + "/wooden", "dense": 1}
        here, goes = (49, 51), lambda plan: next(step["target"] for step in plan[0]["steps"] if step["do"] == "click")  # noqa: E731
        for other, waste, first in ((dict(fan, ref="[0xother]"), [fan["type"]], "[0xother]"), (cart, [], "[0xcart]"), (dict(fan, ref="[0xother]"), [], None)):
            with self.subTest(other=other["name"], waste=waste):
                rows = [dict(row, dx=x - here[0], dy=y - here[1]) for row, (x, y) in ((fan, (50, 50)), (other, (49, 50)), (kiln, (51, 50)), (kiln, (50, 51)), (kiln, (50, 49)))]
                plan = works(rows, box={"work": {"maker": {"waste": waste}}}, at=here).drag_off(rows[0])
                self.assertEqual(plan and goes(plan), first)

    def test_melted_metal_goes_with_her_to_the_mold(self):
        """The kiln and the mold stand too far apart to see one from the other: she must not walk between them for ever."""
        jug = {"name": "clay jug", "ref": "[0xjug]", "type": ways.JUG, "item": 1, "dx": 0, "dy": 1, "size": 2, "room": 65, "molten": {"metal": "copper", "units": 5}}
        mold = {"name": "ingot mold", "ref": "[0xmold]", "type": ways.INGOT_MOLD, "item": 1, "dx": -1, "dy": 3, "size": 1}
        way = ways.Way("/material/copper", ((ways.ORE + "copper", 1),), how="cast", recipe="copper", tools=("vessel", ways.INGOT_MOLD), stations=(ways.KILN, "/obj/structure/anvil"))
        plan = workshop._begun(works([jug, mold]), way)
        self.assertEqual((plan[0]["why"], plan[0]["steps"][0]["target"]), ("pick up clay jug", "[0xjug]"))
        filled = dict(mold, dx=0, dy=1, molten={"metal": "copper", "units": 1})
        plan = workshop._begun(works([filled], at=(40, 40)), way)
        self.assertEqual((plan[0]["why"], plan[0]["steps"][0]["target"]), ("pick up ingot mold", "[0xmold]"))

    def test_a_bench_that_a_cart_shuts_in_is_opened_up(self):
        # Fifth trial: her toolsmith's bench stood between two anvils and a kiln, and a cart on its last free side. She set her iron and
        # wood out beside it and took them up again some sixty times, and the tools she had made lay on the bench out of her reach.
        bench = {"name": "toolsmith's bench", "ref": "[0xbench]", "type": ways.TOOLSMITH, "dense": 1}
        cart = {"name": "wooden cart", "ref": "[0xcart]", "type": maker.CARTS + "/wooden", "dense": 1}
        anvil, kiln = ({"name": name, "ref": f"[0x{name}]", "type": kind, "dense": 1} for name, kind in (("anvil", "/obj/structure/anvil"), ("kiln", ways.KILN)))
        axe = lay(dict(AXE, ref="[0xaxe]"))
        def shop(here, west=cart, **memo):
            rows = [(bench, (51, 49)), (axe, (51, 49)), (anvil, (51, 50)), (anvil, (52, 49)), (kiln, (51, 48))] + ([(west, (50, 49))] if west else [])
            near = [dict(row, dx=x - here[0], dy=y - here[1]) for row, (x, y) in rows]
            work = works(near, box={"work": {"maker": dict({"shop": {"at": [*SHOP], "dir": [0, -1]}}, **memo)}}, at=here)
            return work, next(row for row in work.rows if row["ref"] == "[0xaxe]")
        why = lambda plan: plan and plan[0].get("why") or plan  # noqa: E731
        for here in ((50, 50), (50, 48)):  # over both corners a hand meets the cart and what stands beside it
            work, axe_there = shop(here)
            self.assertEqual([why(work.beside((51, 49, 1))), why(work.pick_up(axe_there)), work.walled_in(axe_there)], ["drag the wooden cart out of the way"] * 2 + [True])
        work, axe_there = shop((50, 50), west=None)
        self.assertEqual((work.beside((51, 49, 1)), why(work.pick_up(axe_there)), work.walled_in(axe_there)), (maker.DONE, "pick up flint hatchet", False))
        work, axe_there = shop((50, 48), west=dict(cart, type=ways.KILN), stands={ways.KILN: [50, 49, 1]})
        self.assertEqual((work.beside((51, 49, 1)), work.pick_up(axe_there), work.memo["left"]), (None, None, ["[0xaxe]"]))  # she needs all four of them
        self.assertEqual(shop((58, 50))[0].beside((51, 49, 1))[0]["do"], "travel")  # from afar she can't tell what stands round it

    def test_what_bars_her_own_door_is_dragged_off(self):
        """In the fifth trial a travois she had let go of stood before the door of her house, and she couldn't get in."""
        site = {"x": 60, "y": 60, "z": 1, "door": {"bar": True}}
        _, _, front = homestead.doorway(dict(site, name="cabin"))
        travois = {"name": "travois", "ref": "[0xtra]", "type": ways.TRAVOIS, "dense": 1}
        def step(here, place):
            work = works([dict(travois, dx=place[0] - here[0], dy=place[1] - here[1])], box={"prosperity": {"buildings": {"cabin": site}}}, at=here)
            with patch.object(maker, "works", return_value=work):
                return homestead.free_door(work.sit)
        x, y = front
        self.assertEqual(step((x + 1, y - 1), front)[0].get("do"), "travel")  # to a side from which it comes away
        for side in ((x + 1, y), (x, y - 1)):
            self.assertEqual(step(side, front)[0]["why"], "drag the travois out of the way")
        for here, place in (((x + 1, y - 1), (x + 2, y)), ((x + 9, y), front)):  # beside the way, or too far off to tell
            self.assertEqual(step(here, place), maker.DONE)

    def test_what_nobody_gets_to_is_not_dragged(self):
        cart = {"name": "wooden cart", "ref": "[0xcart]", "type": maker.CARTS + "/wooden", "dense": 1, "dx": 0, "dy": 3}
        work = works([cart], at=(50, 50))
        with patch.object(maker.Works, "travel", return_value=None):
            self.assertIsNone(work.drag_off(cart))
        self.assertEqual((work.memo["dragged"], work.drag_off(cart)), ({"[0xcart]": maker.TRIES}, None))

    def test_a_cart_in_the_lane_goes_before_she_sets_to_work(self):
        cart = {"name": "wooden cart", "ref": "[0xcart]", "type": maker.CARTS + "/wooden", "dense": 1, "dx": 0, "dy": 1}
        box = lambda: {"study": {"bench": [50, 49, 1]}}  # noqa: E731
        self.assertEqual(works([cart], box=box()).settle(), [{"do": "travel", "x": 51, "y": 51}])  # to the side she can take hold of it from
        self.assertEqual(works([dict(cart, dx=-1, dy=0)], box=box(), at=(51, 51)).settle()[0]["why"], "drag the wooden cart out of the way")
        self.assertEqual(works([dict(cart, dx=3, dy=3)], box=box()).settle(), maker.DONE)

    def test_she_reaches_over_a_fire_but_not_over_a_kiln(self):
        tree = {"name": "tree", "ref": "[0xtree]", "type": "/obj/structure/wild/tree/live_tree", "dense": 1, "dx": 0, "dy": 1}
        for kind, dense, reached in ((ways.CAMPFIRE, 0, True), (ways.KILN, 1, False)):
            work = works([tree, {"name": "it", "ref": "[0xit]", "type": kind, "dense": dense, "dx": 1, "dy": 0}])
            self.assertEqual((work.reaches(work.here, (51, 51, 1)), work.is_open(51, 50)), (reached, False), kind)

    def test_a_fire_under_water_is_no_fire(self):
        # Fifth trial: the tide stood over the campfire she worked at, and she went on carrying clay to it with a dry one beside it.
        fire = {"name": "campfire", "ref": "[0xwet]", "type": ways.CAMPFIRE, "dx": 1, "dy": 1, "flooded": 1}
        dry = dict(fire, ref="[0xdry]", dx=-1, flooded=0)
        for near, stands in (([fire, dry], [49, 51, 1]), ([fire], None), ([dict(fire, flooded=0)], [51, 51, 1])):
            work = works(near, box={"work": {"maker": {"shop": {"at": [*SHOP], "dir": [0, -1]}, "stands": {ways.CAMPFIRE: [51, 51, 1]}}}})
            self.assertEqual(work.memo["stands"].get(ways.CAMPFIRE), stands)

    def test_a_long_way_goes_by_the_map(self):
        # The game's own search looks only so far to either side: "there is no way to get there", three times in a row.
        box, marks = {}, [[70, 60], [90, 70], [110, 50]]
        with patch.object(settling, "way_to", return_value=(marks, 80)) as asked:
            self.assertEqual(works(box=box).travel(110, 50), [{"do": "travel", "x": 70, "y": 60}])
            self.assertEqual(works(box=box, at=(69, 60)).travel(110, 50), [{"do": "travel", "x": 90, "y": 70}])
            self.assertEqual(works(box=box, at=(75, 60)).travel(110, 50), [{"do": "travel", "x": 110, "y": 50}])  # near enough for the game's own search
            self.assertEqual(asked.call_count, 1)
        with patch.object(settling, "way_to", return_value=([], None)):  # a land without a map
            self.assertEqual(works().travel(110, 50), [{"do": "travel", "x": 110, "y": 50}])

    def test_what_she_made_to_learn_from_leaves_the_lane(self):
        cart = {"name": "wooden cart", "ref": "[0xcart]", "type": "/obj/structure/cart", "dense": 1, "dx": 0, "dy": 2}
        for waste, moved in ((["/obj/structure/cart"], True), ([], False)):
            plan = works([cart], box={"work": {"maker": {"waste": waste}}}, at=(50, 51)).clear_out()
            self.assertEqual(plan != maker.DONE, moved)
        self.assertEqual(plan, maker.DONE)

    def test_she_picks_up_what_lies_about_before_she_makes_more(self):
        work = works([lay(boards(8), 3, 0)])
        self.assertEqual(work.get(ways.PLANK, 8), [{"do": "travel", "x": 52, "y": 50}])
        self.assertEqual(works([lay(boards(8), 0, 0)]).get(ways.PLANK, 8), maker.DONE)

    def test_several_of_a_thing_are_made_one_at_a_time(self):
        """The game refuses a bigger number of most recipes without a word."""
        club = next(way for way in WAYS.by_key["/obj/item/club"] if way.recipe == "wooden club")
        plan = maker.craft(works(right=logs(40)), club, 3)
        self.assertEqual([step for step in plan[0]["steps"] if step["do"] == "craft"], [{"do": "craft", "recipe": "wooden club"}] * 3)
        plan = maker.craft(works(right=logs(40)), club, 30)
        self.assertEqual(sum(step["do"] == "craft" for step in plan[0]["steps"]), maker.GOES)

    def test_a_way_once_chosen_is_kept_until_another_is_far_cheaper(self):
        club = "/obj/item/club"
        work = works([lay(logs(20))], right=AXE)
        self.assertEqual(work.choose(club, 1).recipe, "wooden club")
        dear = works([lay(logs(3)), lay(boards(4))], right=AXE, box={"work": {"maker": {"chosen": {club: "craft wooden club again > " + club}}}})
        self.assertEqual(dear.choose(club, 1).recipe, "wooden club")  # that one costs nothing now
        dear.spoil(dear.choose(club, 1), "no step")
        self.assertEqual(dear.choose(club, 1).recipe, "wooden club again")

    def test_a_way_that_brings_nothing_twice_is_left_alone_for_a_while(self):
        box = {}
        made = [works([lay(logs(3))], box=box).get("/obj/item/club")[0]["why"] for _ in range(maker.TRIES)]
        self.assertEqual(made, ["make wooden club"] * maker.TRIES)
        work = works([lay(logs(3))], box=box)
        self.assertNotEqual((work.get("/obj/item/club") or [{}])[0].get("why"), "make wooden club")
        self.assertEqual(list(work.memo["bad"]), ["craft wooden club > /obj/item/club"])

    def test_the_same_steps_over_and_over_come_to_an_end(self):
        work = works()
        plans = [work.work([{"do": "use"}], "try") for _ in range(maker.SAME)]
        self.assertTrue(all(plans[:-1]))
        self.assertIsNone(plans[-1])

    def test_she_leaves_the_water_before_she_works(self):
        ground = [[None] * 9 for _ in range(9)]
        ground[4][6] = 0
        river = {"type": RIVER, "ground": ground}
        self.assertEqual(works(here=river).work([{"do": "use"}], "try"), [{"do": "travel", "x": 52, "y": 50}])
        bridge = {"ref": "[0xbridge]", "name": "wood bridge", "type": "/obj/covers/wood", "dx": 0, "dy": 0}
        self.assertEqual(works([bridge], here=river).work([{"do": "use"}], "try")[0]["do"], "work")


class SolidTests(unittest.TestCase):
    """Barrels and fuel tanks are loose things, and yet nobody walks over them where they stand."""
    BARREL = "/obj/item/weapon/reagent_containers/glass/barrel/modern"

    def setUp(self):
        self.ways = ways.Ways([recipe("wood barrel", self.BARREL, "", (ways.PLANK, 4)), recipe("wood mug", "/obj/item/mug", "", (ways.PLANK, 4))], {})

    def test_one_is_made_where_it_may_stand_and_not_in_the_shop(self):
        """She laid the fuel tank of her lorry down in the middle of her shop and could not get back in."""
        make = lambda kind: maker.craft(works(right=boards(20), ways_=self.ways), self.ways.by_key[kind][0], 1)[0]  # noqa: E731
        self.assertEqual((make("/obj/item/mug")["do"], make(self.BARREL)["do"]), ("work", "travel"))
        self.assertEqual([way.makes for way in self.ways.lessons], ["/obj/item/mug"])  # nor is one made for practice

    def test_the_tile_of_one_is_no_ground_to_walk_on(self):
        work = works([lay(item("barrel", self.BARREL, None, dense=1), 1, 0), lay(item("bucket", ways.BUCKET, None), 0, 1)])
        self.assertEqual((work.is_open(51, 50), work.is_open(50, 51)), (False, True))


class FittingTests(unittest.TestCase):
    def test_a_head_in_the_bag_is_laid_out_before_the_handle_goes_on(self):
        head, handle = item("flint hatchet head", ways.HEAD + "axehead/hatchet", size=2), item("wood handle", ways.HANDLE, size=4)
        way = ways.Way(ways.HATCHET, ((head["type"], 1), (ways.HANDLE, 1)), how="fit")
        self.assertEqual(workshop.fit(works(items=[head, handle]), way, 1)[0]["why"], "set out what she needs")
        plan = workshop.fit(works([lay(dict(head, ref="[0xhead]")), lay(dict(handle, ref="[0xhandle]"))]), way, 1)
        self.assertEqual(steps(plan), ["click [0xhead]", "swap_hand", "click [0xhandle]", "click [0xhead]"])

    def test_the_lacing_comes_to_her_own_tile(self):
        # Live Gaia 2026-12-29: twine on the next tile bound nothing, the click said "ok", and four stone heads stayed heads.
        head, handle, twine = (item(name, kind, size=2, ref=f"[0x{name[-4:]}]") for name, kind in
                               (("stone pickaxe head", ways.HEAD + "pickaxe"), ("wood handle", ways.HANDLE), ("crude twine", ways.TWINE)))
        way = ways.Way(ways.PICKAXE, ((head["type"] + "#stone", 1), (ways.HANDLE, 1), ("lacing", 1)), how="fit")
        fit = lambda dx, **kw: steps(workshop.fit(works([lay(head), lay(handle), lay(dict(twine, amount=3), dx, 0)], **kw), way, 1))  # noqa: E731
        bound = ["click [0xhead]", "swap_hand", "click [0xndle]", "click [0xhead]"]
        self.assertEqual(fit(0), bound)
        self.assertEqual(fit(1), ["click [0xwine] alt 1", "drop"] + bound)

    def test_nothing_is_forged_from_what_only_her_memory_knows(self):
        bench = {"ref": "[0xsmith]", "name": "toolsmith's bench", "type": ways.TOOLSMITH, "dense": 1, "dx": 1, "dy": 0}
        way = ways.Way(ways.HATCHET + "#iron", ((ways.IRON, 3), (ways.LOG, 1)), how="toolsmith", recipe="Hatchet", stations=(ways.TOOLSMITH,))
        bars = item("iron bars", "/obj/item/stack/material/iron", 5)
        forge = lambda *near, stock=(): workshop.toolsmith(works([bench, *near], box={"work": {"maker": {"stock": list(stock)}}}), way, 1)  # noqa: E731
        self.assertEqual(steps(forge(lay(bars), lay(logs(2))))[0], "click [0xsmith] ['Select recipe', 'Hatchet']")
        self.assertIsNone(forge(lay(logs(2)), stock=[[bars["type"], bars["name"], 5, None, None]]))


class FarmTests(unittest.TestCase):
    def farm(self, work, runs=2):
        return workshop.farm(work, FARM, runs)

    def test_only_seed_that_grows_there_is_looked_for(self):
        away = dict(at=(60, 50), right=PLOUGH, items=[AXE])
        plan = self.farm(works(here={"seeds": ["flax seeds", "cotton seeds"]}, **away))
        self.assertEqual((plan[0]["why"], steps(plan)), ("look for cotton seed", ["verb cotton seeds"]))
        self.assertEqual(self.farm(works(**away))[0]["do"], "explore")  # picked clean, or too close to a house
        box, places = {}, 0
        while (plan := self.farm(works(here={"seeds": ["flax seeds"]}, box=box, **dict(away, at=(60 + places, 50))))) and places < 20:
            self.assertEqual(plan[0]["do"], "explore")
            places += 1
        self.assertEqual((plan, places), (None, 3))  # it does not grow in this land

    def test_turf_is_broken_twice_and_the_seed_goes_in_beside_the_water(self):
        near = dict(right=PLOUGH, items=[AXE, seeds(2)], at=(60, 50))
        ground = lambda *rows: [dict(row, ref=row["ref"].replace("turf:5", "turf:6")) for row in rows]  # noqa: E731
        for kind, breaks in ((GRASS, 2), (EARTH, 1), (PLOUGHED, 0)):
            work = works(terrain=ground(tile(kind, 1, 0), tile(RIVER, 2, 0)), **near)
            plan = self.farm(work)
            self.assertEqual(plan[0]["why"], "sow cotton seeds")
            self.assertEqual(steps(plan).count("click turf:61,50,1"), breaks + 1, kind)
            self.assertEqual((work.memo["farm"]["cotton"]["bank"], work.memo["farm"]["cotton"]["fields"][0]["at"]), ([60, 50, 1], [61, 50, 1]))

    def test_poor_soil_dry_ground_and_the_lanes_of_the_shop_are_no_field(self):
        near = dict(right=PLOUGH, items=[AXE, seeds(2)], at=(60, 50))
        for rows in ([tile("/turf/floor/grass/jungle", 1, 0), tile(RIVER, 2, 0)], [tile(GRASS, 1, 0), tile(RIVER, 5, 0)]):
            self.assertNotEqual((self.farm(works(terrain=rows, **near))[0].get("why") or "")[:3], "sow")
        home = works(terrain=[tile(GRASS, 0, 1), tile(RIVER, 1, 1)], right=PLOUGH, items=[AXE, seeds(2)])
        self.assertNotEqual((self.farm(home)[0].get("why") or "")[:3], "sow")

    def test_the_salt_sea_waters_nothing(self):
        near = dict(right=PLOUGH, items=[AXE, seeds(2)], at=(60, 50))
        sea = dict(tile("/turf/floor/beach/water", 2, 0), salty=1)
        self.assertNotEqual((self.farm(works(terrain=[tile(GRASS, 1, 0), sea], **near))[0].get("why") or "")[:3], "sow")

    def test_she_goes_back_to_the_dry_bank_with_new_seed(self):
        box = {"work": {"maker": {"farm": {"cotton": {"bank": [70, 50, 1]}}}}}
        work = works(right=PLOUGH, items=[AXE, seeds(2)], at=(60, 50), box=box)
        self.assertEqual(self.farm(work), [{"do": "travel", "x": 70, "y": 50}])

    def test_a_crop_is_left_to_grow_and_looked_at_when_it_should_be_ripe(self):
        field = {"at": [70, 50, 1], "until": time.time() + 300, "looks": 0}
        box = lambda field: {"work": {"maker": {"farm": {"cotton": {"fields": [dict(field)]}}}}}  # noqa: E731
        self.assertEqual(self.farm(works(box=box(field)), 1), maker.LATER)
        self.assertEqual(self.farm(works(box=box(dict(field, until=0))), 1), [{"do": "travel", "x": 69, "y": 50}])
        beside = works([plant("young cotton plant", 1, 0)], box=box(dict(field, until=0)), at=(69, 50))
        self.assertEqual(self.farm(beside, 1), maker.LATER)
        self.assertEqual(beside.memo["farm"]["cotton"]["fields"][0]["looks"], 1)
        gone = works(box=box(field), at=(69, 50), right=PLOUGH, items=[AXE])  # something has eaten it
        self.assertNotEqual(self.farm(gone, 1), maker.LATER)

    def test_ripe_and_wild_plants_are_reaped_with_a_blade_all_within_reach_at_once(self):
        ripe = [plant("ready cotton plant", 1, 0, "[0xa]"), plant("wild cotton plant", 0, 1, "[0xb]"), plant("young cotton plant", -1, 0, "[0xc]")]
        plan = self.farm(works(ripe, right=AXE, at=(60, 50)))
        self.assertEqual(steps(plan), ["click [0xa]", "click [0xb]"])
        self.assertEqual(self.farm(works([plant("ready cotton plant", 4, 0)], right=AXE, at=(60, 50))), [{"do": "travel", "x": 63, "y": 50}])

    def test_cotton_counts_only_in_its_season(self):
        self.assertIsNotNone(works().price(ways.CLOTH))
        self.assertIsNone(works(here={"season": "WINTER"}).price(ways.CLOTH))
        self.assertIsNotNone(works(here={"season": "WINTER"}, items=[item("cotton", "/obj/item/stack/material/cotton", 3)]).price(ways.CLOTH))

    def test_the_whole_pile_goes_onto_the_loom(self):
        loom = {"ref": "[0xloom]", "name": "loom", "type": ways.LOOM, "dx": 1, "dy": 0, "dense": 1}
        way = next(way for way in WAYS.by_key[ways.CLOTH] if way.how == "weave" and way.takes[0][0] == ways.COTTON)
        plan = workshop.weave(works([loom], right=item("cotton", "/obj/item/stack/material/cotton", 3)), way, 3)
        self.assertEqual((plan[0]["why"], steps(plan)), ("weave cloth", ["click [0xloom]"]))


    def test_leaves_are_the_cheapest_bandage_of_the_stone_age(self):
        # A wounded woman without cloth or leather used to look for hides: two leaves sewn together and torn up again bind a wound within a minute.
        garment = item("masculine modesty preserving leaf", ways.LEAVES_WORN)
        way = next(way for way in WAYS.by_key[ways.RAGS] if way.how == "tear")
        self.assertEqual((way.takes, way.count), (((ways.LEAVES_WORN, 1),), 3))
        plan = workshop.tear(works(right=garment), way, 1)
        self.assertEqual((plan[0]["why"], steps(plan)), ("tear up leaves for rags", ["use"]))
        self.assertTrue(plan[0]["steps"][-1]["alternate"])
        self.assertEqual(steps(workshop.tear(works(left=garment, right=AXE), way, 1)), ["swap_hand", "use"])
        self.assertEqual(workshop.tear(works(at=(60, 50)), way, 1)[0]["do"], "travel")  # it lies at her shop
        self.assertIsNone(workshop.tear(works(), way, 1))
        book = ways.load()
        self.assertIsNone(book.cheapest(ways.LEATHER, book.prices({"weaving", "herbalism"}, 0, frozenset())))  # a hide takes water and tannin out of a vessel
        prices = book.prices({"weaving", "herbalism", "pottery_storage"}, 0, frozenset())
        dressing, leather = book.cheapest("dressing", prices), book.cheapest(ways.LEATHER, prices)
        self.assertEqual(dressing.way.takes, ((ways.RAGS, 2),))
        self.assertLess(dressing.unit, leather.unit / 3)


class RecipeBookTests(unittest.TestCase):
    """What she reads out of the game's own recipe catalog (ways.py), and what her machines take by it (engines.py)."""

    @classmethod
    def setUpClass(cls):
        cls.book = ways.load()

    def test_what_a_lasting_land_wants_cast_is_not_built_from_bars(self):
        self.assertNotIn("/obj/structure/bell", self.book.by_key)
        self.assertEqual({way.takes[0][0] for way in self.book.by_key["/obj/structure/cannon"]}, {ways.STEEL})

    def test_a_steam_engine_takes_what_its_recipe_says(self):
        recipe_ = self.book.by_key[ways.STEAM_ENGINE][0]
        needs = engines.SHOWS["steam_power"][0](works(ways_=self.book))
        self.assertEqual([need for need in needs if need in recipe_.takes], list(recipe_.takes))
        self.assertIn(ways.FRAME, dict(recipe_.takes))


if __name__ == "__main__":
    unittest.main()
