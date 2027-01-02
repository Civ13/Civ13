"""How Ada keeps scurvy off: mushrooms, wild plants and pine bark tea (tools/agent-control/greens.py, water.py), without the game."""
import re
import sys
import time
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_progress import ME, item, lay, look, me, recipe, situation  # noqa: E402

import autopilot  # noqa: E402
import care  # noqa: E402
import crops  # noqa: E402
import greens  # noqa: E402
import homestead  # noqa: E402
import memory  # noqa: E402
import progress  # noqa: E402
import prosperity  # noqa: E402
import settling  # noqa: E402
import study  # noqa: E402
import water  # noqa: E402
import ways  # noqa: E402

WAYS = ways.Ways([recipe("campfire", ways.CAMPFIRE, "", (ways.LOG, 4)), recipe("wood mug", ways.MUG, "pottery_storage", (ways.LOG, 1))], {})
GROWN = "/obj/item/weapon/reagent_containers/food/snacks/grown/mushroom"
RAW, ROASTED = item("bunch of mushrooms", GROWN, size=1), item("roasted bunch of mushrooms", GROWN, size=1)
CUP, NEEDLES = item("wood mug", ways.MUG, size=2, volume=40, liquids={}), item("pine bark and needles", greens.NEEDLES, 4, size=1)
PINE = {"ref": "[0xpine]", "name": "pine", "type": greens.PINES, "dense": 1, "dx": 1, "dy": 0, "branches": 2}
WELL = {"ref": "[0xwell]", "name": "timber-lined well", "type": "/obj/structure/sink/well", "dx": -1, "dy": 0, "sickness": 0}
GRASS = {"ref": "turf:53,50,1", "name": "grass", "type": "/turf/floor/grass", "dx": 3, "dy": 0}
STRIP = f"verb {greens.STRIP} [0xpine]"
EAT = f"click {ME}"


def bagged(row):
    """A thing in her bag, which the game shows without a ref."""
    return {name: value for name, value in row.items() if name != "ref"}


def short(word="depleted", near=(), box=None, terrain=(), season="SUMMER", light=1, here=None, **kw):
    """Ada at her shop with so much of her vitamins left."""
    diet = {"carbohydrate": "low", "protein": "plenty", "fat": "plenty", "vitamins": word}
    box = {} if box is None else box
    box.setdefault("work", {}).setdefault("maker", {}).setdefault("shop", {"at": [50, 50, 1], "dir": [0, 1]})
    state = me(**dict({"diet": diet, "known": ["pottery_storage"]}, **kw))
    autopilot.favour(state)
    sit = situation(look(state, near, terrain=terrain, **dict({"light": light, "season": season}, **(here or {}))), box)
    sit.kit.ways = WAYS
    return sit


def said(plan):
    """What a plan does, in short."""
    if not isinstance(plan, list):
        return plan
    return [" ".join(str(one[key]) for key in ("do", "skill", "name", "intent", "item", "target", "zone") if one.get(key) not in (None, 0))
            for step in plan for one in step.get("steps", [step])]


class NeedTests(unittest.TestCase):
    def test_the_bodys_own_word_tells_when_she_needs_them(self):
        for word, lack in (("plenty", ""), ("adequate", ""), (None, ""), ("low", greens.LOW), ("depleted", greens.DEPLETED)):
            with self.subTest(word=word):
                self.assertEqual(greens.lacks(short(word)), lack)
        self.assertEqual(greens.lacks(situation(look(me()))), "")  # an older game doesn't tell

    def test_once_they_were_used_up_she_goes_on_until_she_has_enough(self):
        box = {}
        self.assertEqual([greens.lacks(short(word, box=box)) for word in ("low", "depleted", "low", "adequate", "low")],
                         [greens.LOW, greens.DEPLETED, greens.DEPLETED, "", greens.LOW])

    def test_the_words_are_the_games_own(self):
        source = (ROOT / "code/modules/diet/diet.dm").read_text(encoding="utf-8", errors="replace")
        for word in (greens.LOW, greens.DEPLETED, greens.ADEQUATE):
            self.assertIn(f'"{word}"', source)
        for path, words in (("code/modules/1713/pine_tea.dm", [greens.STRIP, "/obj/item/stack/pine_needles", '"pine_tea"', '"pine_needles"']),
                            ("code/modules/ecology/wild_forage.dm", [kind[len("/obj/structure/"):] for kind in greens.PATCHES])):
            text = (ROOT / path).read_text(encoding="utf-8", errors="replace")
            for word in words:
                with self.subTest(path=path, word=word):
                    self.assertIn(word.split("/")[-1] if path.endswith("wild_forage.dm") else word, text)

    def test_low_is_work_like_any_other_and_used_up_comes_first(self):
        names = lambda word: [job.name for job in prosperity.jobs(short(word))]  # noqa: E731
        self.assertNotIn("greens", names("adequate"))
        self.assertIn("greens", names("low"))
        self.assertNotEqual(names("low")[0], "greens")
        self.assertEqual(names("depleted")[0], "greens")
        self.assertIn("greens", prosperity.WORDS)
        self.assertIn("greens", prosperity.UPKEEP)  # where none is to be had she tries again later

    def test_it_goes_before_what_she_is_at_and_waits_without_stopping_her(self):
        box = {"work": {"now": "axe"}}
        self.assertEqual(said(progress.step(short(box=box, right=RAW)))[-1], EAT)
        self.assertEqual(box["work"]["now"], "greens")
        box = {"work": {"now": "axe"}}
        progress.step(short(box=box, light=0.1))  # by night nothing is to be found
        self.assertNotEqual(box["work"]["now"], "greens")


class FoodTests(unittest.TestCase):
    def test_what_she_has_is_eaten_raw_too(self):
        self.assertEqual(said(greens.step(short(right=RAW))), [EAT])
        self.assertEqual(said(greens.step(short(left=ROASTED))), ["swap_hand"] + [EAT] * greens.BITES)
        self.assertEqual(said(greens.step(short(items=[bagged(RAW)]))), ["take bunch of mushrooms", EAT])
        both = short(items=[bagged(RAW), bagged(ROASTED)])  # they are of one kind, and only the name tells them apart
        self.assertEqual(said(greens.step(both)), ["take roasted bunch of mushrooms"] + [EAT] * greens.BITES)
        for name in ("death cap mushrooms", "psilocybin mushrooms", "roasted meat", "azul berries"):
            with self.subTest(name=name):
                self.assertFalse(greens.is_green(both, name))

    def test_a_meal_gets_time_to_work(self):
        sit = short(right=RAW)
        greens.step(sit)
        self.assertEqual((greens.lacks(sit), greens.step(sit)), ("", greens.DONE))
        with patch.object(greens.time, "time", return_value=time.time() + greens.EATEN + 1):
            self.assertEqual(greens.lacks(sit), greens.DEPLETED)

    def test_dirty_hands_are_washed_first(self):
        river = {"ref": "turf:51,50,1", "name": "river", "type": "/turf/floor/beach/water/shallow", "dx": 1, "dy": 0, "sickness": 1}
        self.assertEqual(greens.step(short(right=RAW, dirty_hands=1, terrain=[river]))[0]["why"], "wash her hands")
        self.assertEqual(greens.step(short("low", right=RAW, dirty_hands=1)), study.LATER)
        self.assertEqual(said(greens.step(short(right=RAW, dirty_hands=1))), [EAT])  # scurvy is worse than what she may catch

    def test_what_grows_is_picked_and_the_ground_searched(self):
        patch_ = lambda kind, **kw: dict({"ref": "[0xwild]", "name": kind, "type": f"/obj/structure/wild/forage/{kind}", "dx": 4, "dy": 1, "ripe": 1}, **kw)  # noqa: E731
        self.assertEqual(greens.step(short(near=[patch_("wild_garlic")])), [{"do": "forage", "target": "[0xwild]"}])
        search = [{"do": "verb", "name": "Forage For", "text": "food"}]
        for near in ([patch_("wild_garlic", ripe=0)], [patch_("acorns")], []):
            self.assertEqual(greens.step(short(near=near, here={"forage": 1})), search)
        self.assertEqual(greens.step(short(near=[lay(RAW, 2, 0)])), [{"do": "pick_up", "target": RAW["ref"]}])
        self.assertEqual(greens.step(short("low", season="WINTER", here={"forage": 1})), None)  # the game would answer that it is too cold

    def test_on_bare_rock_she_looks_for_grass(self):
        self.assertEqual(greens.step(short(terrain=[GRASS])), [{"do": "travel", "x": 53, "y": 50}])
        far = greens.step(short(terrain=[GRASS], here={"type": "/turf/floor/grass"}))[0]  # nothing left to find in this patch of it
        self.assertEqual((far["do"], max(abs(far["x"] - 50), abs(far["y"] - 50)) > greens.SOIL_NEAR), ("travel", True))
        self.assertEqual(greens.step(short(light=0.1)), study.LATER)


KNIFE = item("flint hatchet", ways.HATCHET, size=2)


def crop(kind, dx=1, dy=0, **kw):
    return dict({"ref": f"[0xw_{kind}]", "name": f"wild {kind} plant", "type": crops.PLANT + kind, "dx": dx, "dy": dy}, **kw)


class CropTests(unittest.TestCase):
    """Ripe crops grow wild on every land: one cut and a fruit, and a body has what it lacks."""

    def test_the_table_is_the_games_own(self):
        text = "".join((ROOT / path).read_text(encoding="utf-8", errors="replace") for path in
                       ("code/modules/reagents/reagent_containers/food/grown.dm", "code/modules/reagents/biochemistry.dm", "code/modules/1713/herb_garden.dm"))
        pool = (ROOT / "code/modules/ecology/flora_regrowth.dm").read_text(encoding="utf-8", errors="replace")
        self.assertIn('name = "wild [plant] plant"', pool)
        for kind, (name, bites, _) in crops.GREENS.items():
            with self.subTest(kind=kind):
                self.assertIn(f"{crops.PLANT}{kind} = ", pool)
                body = re.search(rf"^/obj/item/weapon/reagent_containers/food/snacks/grown/{kind}[ \t]*(?://.*)?\n((?:[ \t].*\n|\n)*)", text, re.M).group(1)
                self.assertEqual(re.search(r'\bname = "([^"]+)"', body).group(1).lower(), name)
                self.assertGreaterEqual(bites, 1)

    def test_only_what_grows_wild_and_does_good_counts(self):
        self.assertEqual(crops.kind(crop("orange")), "orange")
        for row in (crop("orange", name="orange plant"), crop("poppy"), crop("mushroompsy"), crop("redpepper"), crop("tree"), {"name": "wild garlic"}, {}):
            with self.subTest(row=row):
                self.assertEqual((crops.kind(row), crops.vitamins(row)), ("", 0))

    def test_she_cuts_the_one_worth_most(self):
        self.assertEqual(said(greens.step(short(right=KNIFE, near=[crop("parsley", 1), crop("orange", 0, 1)]))), ["click [0xw_orange]"])
        self.assertEqual(said(greens.step(short(right=KNIFE, near=[crop("carrot", 1), crop("orange", 8)], season="WINTER")))[0], "travel")
        self.assertNotIn("click [0xw_orange]", str(said(greens.step(short(near=[crop("orange")])))))  # nothing to cut it with

    def test_what_falls_is_picked_up_and_eaten_to_the_last_bite(self):
        orange = item("orange", "/obj/item/weapon/reagent_containers/food/snacks/grown/orange", size=1)
        self.assertEqual(said(greens.step(short(near=[lay(orange, 1, 0), crop("orange", 2)]))), [f"pick_up {orange['ref']}"])
        sit = short(right=orange)
        plan = greens.step(sit)
        self.assertEqual((said(plan), plan[0]["patience"]), ([EAT] * 11, 32))
        with patch.object(greens.time, "time", return_value=time.time() + greens.EATEN + 15):
            self.assertEqual(greens.lacks(sit), "")  # she is at it still
        for name in ("Zucchini gourd", "roasted carrot", "orange"):
            self.assertTrue(greens.is_green(sit, name))
        for name in ("orange seeds", "psilocybin mushrooms", "red pepper"):
            self.assertFalse(greens.is_green(sit, name))

    def test_one_she_has_passed_is_walked_to_and_forgotten_once_it_is_gone(self):
        known = lambda *spots: {"places": {greens.FRUIT: [{"name": "wild orange plant", "x": x, "y": y, "z": 1} for x, y in spots]}}  # noqa: E731
        self.assertEqual(said(greens.step(short(right=KNIFE, box=known((90, 50), (70, 50)))))[0], "travel")
        self.assertEqual(greens.step(short(right=KNIFE, box=known((70, 50)), season="WINTER"))[0]["do"], "travel")
        self.assertIsNone(greens._to_fruit(*self.at(short("low", right=KNIFE, box=known((99, 50)))), greens.LOW))  # too far for what she lacks
        self.assertIsNone(greens._to_fruit(*self.at(short(box=known((70, 50)))), greens.DEPLETED))  # no blade
        self.assertEqual(greens.step(short(right=KNIFE, box=known((70, 50)), light=0.1)), study.LATER)
        box = known((52, 50), (60, 50))
        greens.look(short(box=box, light=0.1))
        self.assertEqual(len(box["places"][greens.FRUIT]), 2)  # by night she may only miss it
        greens.look(short(box=box, near=[crop("orange", 2)]))
        self.assertEqual(len(box["places"][greens.FRUIT]), 2)
        greens.look(short(box=box))
        self.assertEqual([spot["x"] for spot in box["places"][greens.FRUIT]], [60])

    @staticmethod
    def at(sit):
        return sit, greens.maker.works(sit)

    def test_she_looks_out_farther_for_them_while_she_has_none_left(self):
        mind = memory.CharacterMemory(None)
        self.assertEqual((autopilot.wide(None), autopilot.wide(mind)), ({}, {}))
        greens.lacks(short(box=mind.data))
        self.assertEqual(autopilot.wide(mind), {"radius": 7})

    def test_she_remembers_where_they_stand(self):
        mind = memory.CharacterMemory(None)
        mind.observe({"self": {"x": 10, "y": 10, "z": 1}, "nearby": [crop("orange", 3), crop("apple", 8, name="apple plant")]})
        self.assertEqual([(spot["x"], spot["y"]) for spot in mind.data["places"]["wild fruit"]], [(13, 10)])


class NightTests(unittest.TestCase):
    def test_the_light_of_her_fire_is_no_daylight(self):
        box, fire = {}, {"ref": "[0xfire]", "name": "campfire", "type": ways.CAMPFIRE, "dx": 1, "dy": 0, "lit": 1}
        self.assertFalse(homestead.night(short(box=box)))
        self.assertTrue(homestead.night(short(box=box, light=0.1)))  # she came out to look for something green
        home = short(box=box, near=[fire])
        self.assertTrue(homestead.night(home))
        self.assertEqual(greens.step(home), study.LATER)  # and does not set out again at once
        with patch.object(homestead.time, "time", return_value=time.time() + homestead.NIGHT + 1):
            self.assertFalse(homestead.night(home))
        self.assertFalse(homestead.night(short(box=box)))


class TripTests(unittest.TestCase):
    """In dry country no mushroom grows, however long she looks round her home: she goes by the map of the land."""
    PLAIN = {(x, y): ("", 0, 1, "") for x in range(1, 201) for y in range(1, 101)}

    def turn(self, box, x=50, word="depleted", soil=((130, 50), (131, 50), (133, 50), (140, 50)), pines=(), land=None, **kw):
        sit = short(word, box=box, x=x, **kw)
        sit.observation["memory_identity"] = {"region": "gaia"}
        with patch.object(greens, "wild", side_effect=lambda region, of_pines=False: frozenset(pines if of_pines else soil)), \
                patch.object(settling, "land", return_value=land or self.PLAIN):
            return greens.step(sit)

    def test_she_walks_to_the_nearest_ground_where_they_grow(self):
        box, x = {}, 50
        for _ in range(12):
            if not (step := self.turn(box, x)) or step[0]["do"] != "travel" or x >= 130:
                break
            self.assertTrue(x < step[0]["x"] <= x + settling.STRETCH)
            x = step[0]["x"]
        self.assertEqual(x, 130)
        self.assertEqual(self.turn(box, 130, here={"forage": 1}), [{"do": "verb", "name": "Forage For", "text": "food"}])

    def test_where_nothing_is_left_she_goes_on_to_the_next(self):
        box = {}
        self.turn(box, 128)
        self.assertEqual(self.turn(box, 130), [{"do": "travel", "x": 133, "y": 50}])  # what lies within two tiles belongs to the same bare patch
        self.assertEqual([spot[:2] for spot in box["work"]["greens"]["bare"]], [[130, 50]])
        with patch.object(greens.time, "time", return_value=time.time() + greens.BARE + 1):
            box["work"]["greens"].pop("trip")
            self.assertEqual(self.turn(box, 128), [{"do": "travel", "x": 130, "y": 50}])  # some has grown again

    def test_ground_that_has_been_built_on_counts_as_seen(self):
        box, wall = {}, [[None if (x, y) == (6, 3) else 0 for x in range(7)] for y in range(7)]
        self.turn(box, 125)
        self.assertEqual(self.turn(box, 127, here={"ground": wall}), [{"do": "travel", "x": 133, "y": 50}])

    def test_running_low_is_not_worth_the_long_way_and_the_dark_none(self):
        self.assertEqual(self.turn({}, word="low"), study.LATER)
        self.assertEqual(self.turn({}, 100, word="low")[0]["do"], "travel")
        self.assertEqual(self.turn({}, light=0.1), study.LATER)

    def test_ways_that_lead_nowhere_come_to_an_end(self):
        box, plans = {}, []
        for _ in range(settling.TRIES * settling.LOST * greens.LOST + 3):
            plans.append(self.turn(box))
        self.assertIn(None, plans)
        water_all_round = {tile: (*kind[:2], None if tile[0] == 60 else 1, "") for tile, kind in self.PLAIN.items()}
        self.assertIsNone(self.turn({}, land=water_all_round))
        self.assertEqual(self.turn({}, word="low", land=water_all_round), study.LATER)

    def test_in_winter_she_goes_to_the_country_of_the_pines(self):
        winter = dict(season="WINTER", pines=[(120, 50), (128, 50)], left=CUP)
        box = {}
        step = self.turn(box, **winter)
        self.assertEqual((step[0]["do"], box["work"]["greens"]["trip"]["to"]), ("travel", [120, 50]))
        self.turn(box, 118, **winter)
        self.assertEqual(self.turn(box, 120, **winter), [{"do": "travel", "x": 128, "y": 50}])  # no pine to be seen from there
        self.assertEqual(self.turn({}, 120, **winter)[0]["do"], "travel")  # nor round her home in that country
        for kw in (dict(winter, light=0.1), dict(winter, word="low"), dict(winter, known=[], left=None)):  # by night, not yet, nothing to boil it in
            self.assertIsNone(self.turn({}, **kw))

    def test_where_they_grow_she_eats_her_fill(self):
        box = {"work": {"greens": {"short": True}}}
        for here, items, lack in (({"forage": 1}, [], greens.DEPLETED), ({}, [bagged(RAW)], greens.DEPLETED), ({}, [], "")):
            self.assertEqual(greens.lacks(short("adequate", box=box, here=here, items=items)), lack)
        self.assertEqual(greens.lacks(short("adequate", box=box, here={"forage": 1})), "")  # once she has gone she needs no more until she runs low


class TeaTests(unittest.TestCase):
    """Nothing grows in winter, but a pine is green all year."""

    def winter(self, *near, box=None, word="depleted", **kw):
        return short(word, near, box, season="WINTER", **kw)

    def test_a_mug_takes_the_needles_of_two_trees(self):
        box = {}
        self.assertEqual(said(greens.step(self.winter(PINE, box=box, left=CUP))), [STRIP])
        some, other = dict(NEEDLES, amount=2), dict(PINE, ref="[0xother]", dx=0, dy=-1)
        self.assertEqual(said(greens.step(self.winter(PINE, other, box=box, left=CUP, right=some))), [f"verb {greens.STRIP} [0xother]"])
        # With no second tree in sight a weaker tea does.
        self.assertEqual(said(greens.step(self.winter(PINE, box=box, left=CUP, right=some))), [f"click {CUP['ref']}"])
        self.assertEqual(said(greens.step(self.winter(PINE, left=CUP, items=[bagged(NEEDLES)]))), [f"take {greens.NEEDLES}", f"click {CUP['ref']}"])

    def test_the_mug_is_emptied_for_them(self):
        steps = said(greens.step(self.winter(PINE, WELL, left=dict(CUP, liquids={"water": 40}), items=[bagged(NEEDLES)])))
        self.assertEqual((steps[0], steps[-3:]), ("swap_hand", ["intent harm", "use", "intent help"]))

    def test_then_it_is_filled_boiled_and_drunk(self):
        steeped = dict(CUP, liquids={water.NEEDLES: 8})
        fill = self.winter(PINE, WELL, right=steeped, water=300)
        self.assertEqual(greens.step(fill), [{"do": "boil_water"}])
        self.assertEqual(water.next_need(fill.observation)[0], [{"skill": "fill_vessel", "target": "[0xwell]", "item": "wood mug"}])
        raw = dict(CUP, liquids={water.NEEDLES: 8, "water": 32})
        boil = self.winter(WELL, right=raw, water=300)
        with patch.object(water, "_boil", return_value=(["boil"], "", "")):
            self.assertEqual(water.next_need(boil.observation)[0], ["boil"])  # clean water, but not drunk, and not tipped back into the well
        tea = self.winter(WELL, right=dict(CUP, liquids={water.PINE_TEA: 40}), water=300)
        self.assertEqual(greens.step(tea), [{"do": "boil_water"}])
        self.assertEqual(water.next_need(tea.observation)[0], [{"do": "drink_mug", "item": "wood mug"}])
        self.assertEqual(water.gulps(tea.me), water.GULPS)  # to the last drop, thirsty or not
        self.assertEqual(greens.lacks(tea), "")

    def test_it_is_no_cure_for_poison(self):
        cup = dict(CUP, liquids={water.PINE_TEA: 40})
        self.assertFalse(care.remedy(short("adequate", right=cup)))
        self.assertEqual(care.antidote(short("adequate", right=cup)), care.DONE)

    def test_she_goes_back_to_a_pine_she_saw(self):
        box = {}
        greens.look(self.winter(dict(PINE, dx=20, dy=0), box=box))
        self.assertEqual(said(greens.step(self.winter(box=box, left=CUP))), ["travel"])
        self.assertEqual(greens.step(self.winter(box=box, left=CUP, light=0.1)), study.LATER)
        self.assertIsNone(greens.step(self.winter(left=CUP)))  # she knows of none
        self.assertIsNone(greens.step(self.winter(PINE, known=[], left=None)))  # nor has she a mug
        self.assertIsNone(greens.step(self.winter(PINE, word="low", left=CUP)))  # not worth the trouble yet

    def test_with_a_broken_arm_it_waits(self):
        broken = [{"zone": "l_arm", "name": "left arm", "damage": 20, "bleeding": 0, "broken": 1}]
        self.assertEqual(greens.step(self.winter(PINE, right=CUP, wounds=broken)), study.LATER)


if __name__ == "__main__":
    unittest.main()
