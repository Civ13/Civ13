"""The prosperity score, the job it picks and when it lets a new era begin (tools/agent-control/prosperity.py), without the game."""
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_progress import AXE, FIRE, item, lay, logs, look, me, situation, standing_house  # noqa: E402

import blueprints  # noqa: E402
import gear  # noqa: E402
import goods  # noqa: E402
import homestead  # noqa: E402
import maker  # noqa: E402
import progress  # noqa: E402
import prosperity  # noqa: E402
import routines  # noqa: E402
import scripts  # noqa: E402
import study  # noqa: E402

LEARNED = sorted({thing.chapter for thing in goods.THINGS if thing.chapter} | {"basic_furniture", "stone_arms"})
SPADE = item("wooden spade", "/obj/item/weapon/material/shovel/spade/wood", condition=100)
BASKET = item("pack basket", "/obj/item/weapon/storage/backpack/pack_basket", condition=100)
SANDALS = item("leaf sandals", "/obj/item/clothing/shoes/sandal", condition=100)
KIT = [dict(AXE, condition=100), SPADE, item("sharpened stick", "/obj/item/weapon/branch/sharpened", condition=100), item("bucket", "/obj/item/weapon/bucket", condition=100),
       item("wood mug", "/obj/item/weapon/mug", condition=100), item("roasted meat", "/obj/item/weapon/reagent_containers/food/snacks/meat")]
ROOM = [thing.use for thing in goods.THINGS if thing.place == "room" and thing.use != "furniture"] + ["clean", "sound"]


WATER = {"clean water": [{"name": "timber-lined well", "x": 54, "y": 50, "z": 1}]}  # beside the place where these tests happen


def settled(items=KIT, study_row=None, near=(), box=None, played=2 * prosperity.YEAR, **kw):
    """Someone who has learned and made all there is in the Stone Age, standing by her fire."""
    state = dict({"known": LEARNED, "opened": ["bronze_working"], "advances": ["bronze_working"], "worn_slots": {"back": BASKET, "shoes": SANDALS}}, **kw)
    if box is None:
        box = standing_house("cabin", door={"brackets": True, "bar": True, "lock": "wooden pin lock"})
        door = box["prosperity"]["home"]
        box["prosperity"].update(played=played, chapters=len(LEARNED), did=[thing.key for thing in goods.THINGS],
                                 things={"campfire": door, "travois": door, "cart": door, "raft": [door[0] + 60, door[1], 1]},
                                 room={"in": "cabin", "have": list(ROOM), "at": played})
        box.update(study={"bench": door}, made={"roasted meat": 1}, places={"clean water": [{"name": "timber-lined well", "x": door[0] + 4, "y": door[1], "z": 1}]})
    return situation(look(me(items=list(items), **state), near, study_row), box)


def value(sit, side, name):
    return next(part.value for part in prosperity.parts(sit) if (part.side, part.name) == (side, name))


class ScoreTests(unittest.TestCase):
    def test_a_full_life_scores_high_and_a_bare_one_low(self):
        sides, whole = prosperity.score(settled())
        self.assertGreater(min(sides.values()), 90)
        self.assertGreater(whole, 95)
        sides, whole = prosperity.score(situation(look(me())))
        self.assertLess(whole, 20)
        self.assertGreater(sides["living"], sides["home"])

    def test_a_strong_side_does_not_make_up_for_a_weak_one(self):
        rich, whole = prosperity.score(settled())
        bare = settled()
        bare.box["prosperity"]["buildings"] = {}
        poor, less = prosperity.score(bare)
        self.assertLess(poor["home"], 20)
        self.assertLess(less, whole - 25)
        self.assertGreater(sum(poor.values()) / 5, less)

    def test_each_kind_counts_once_and_fades_as_it_wears(self):
        dig = lambda *spades: value(settled([*KIT[:1], *KIT[2:], *spades]), "equipment", "dig")  # noqa: E731
        self.assertEqual([dig(), dig(SPADE), dig(SPADE, SPADE), dig(dict(SPADE, condition=70))], [0, 1, 1, 0.7])
        self.assertEqual(dig(dict(SPADE, condition=40)), 0)  # worn out: time for another
        sit = settled()
        sit.box["prosperity"]["things"].pop("cart")
        self.assertEqual(value(sit, "equipment", "haul"), prosperity.BEHIND)  # a travois serves, but she knows how to make better

    def test_what_she_cannot_get_leaves_the_sum_until_a_new_chapter(self):
        sit = settled()
        sit.box["prosperity"]["things"].pop("raft")
        whole = prosperity.score(sit)[1]
        prosperity.give_up(sit, "raft")
        self.assertGreater(prosperity.score(sit)[1], whole)
        self.assertNotIn("travel", [part.name for part in prosperity.parts(sit)])
        sit.me["research"]["known"] = LEARNED + ["hygiene"]
        prosperity.look(sit, now=0)
        self.assertEqual(value(sit, "equipment", "travel"), 0)
        self.assertNotIn("cooperage", " ".join(part.name for part in prosperity.parts(situation(look(me())))))

    def test_what_needs_a_chapter_she_cannot_begin_yet_does_not_count(self):
        names = lambda **kw: {part.name for part in prosperity.parts(situation(look(me(**kw)))) if part.side == "equipment"}  # noqa: E731
        self.assertEqual(names(opened=[]), {"cut", "hunt"})
        self.assertEqual(names(opened=["basic_tools"]), {"cut", "hunt", "dig"})  # what is open counts, or learning it would lower the score

    def test_living_is_judged_over_a_season(self):
        box = {}
        for minute in range(0, 100, 5):
            prosperity.look(situation(look(me(right=AXE)), box), now=60 * minute)
        good = prosperity.score(situation(look(me(right=AXE)), box))[0]["living"]
        starving = dict(right=AXE, calorie_reserve="starving", water=0)
        prosperity.look(situation(look(me(**starving)), box), now=60 * 105)
        one_bad_moment = prosperity.score(situation(look(me(**starving)), box))[0]["living"]
        self.assertGreater(one_bad_moment, 0.9 * good)
        for minute in range(110, 205, 5):
            prosperity.look(situation(look(me(**starving)), box), now=60 * minute)
        self.assertLess(prosperity.score(situation(look(me(**starving)), box))[0]["living"], 0.5 * good)
        self.assertLessEqual(len(box["prosperity"]["living"]), prosperity.SEASON // prosperity.BUCKET)

    def test_time_away_is_not_time_played(self):
        box = {}
        for now in (0, 100, 100000):
            prosperity.look(situation(look(me()), box), now=now)
        self.assertEqual(box["prosperity"]["played"], 100 + prosperity.MAX_GAP)

    def test_a_home_far_away_belongs_to_another_life(self):
        near, far = standing_house(), standing_house(x=400)
        for box in (near, far):
            box["home"] = {"x": box["prosperity"]["home"][0], "y": 60, "z": 1}
            prosperity.look(situation(look(me()), box), now=0)
        self.assertEqual(prosperity.house(situation(look(me()), near)), "hut")
        self.assertEqual((prosperity.house(situation(look(me()), far)), far["home"]), ("", None))


class LookTests(unittest.TestCase):
    """What she keeps in mind of her things and her house."""

    def turn(self, box, actor, near=(), now=0, **here):
        sit = situation(look(actor, near, **here), box)
        prosperity.look(sit, now=now)
        return sit

    def test_what_she_makes_is_hers_until_it_is_gone(self):
        box = {}
        sit = self.turn(box, me(left=logs(8), known=["primitive_construction"]))
        self.assertEqual(goods.craft(sit, "travois", goods.LOG)[0]["do"], "craft")
        travois = {"ref": "[0xtrav]", "name": "travois", "type": "/obj/structure/travois", "dx": 0, "dy": 0}
        sit = self.turn(box, me(known=["primitive_construction"]), [travois])
        self.assertEqual((box["prosperity"]["things"]["travois"], box["work"]["tries"]), ([50, 50, 1], {}))
        self.assertTrue(prosperity.has(sit, goods.BY_KEY["travois"]))
        self.turn(box, me(x=60))
        self.assertIn("travois", box["prosperity"]["things"])  # out of sight
        self.turn(box, me(x=53), light=0.6)
        self.assertIn("travois", box["prosperity"]["things"])  # the light of a fire beside her may end before it
        self.turn(box, me(x=52), light=0.1)
        self.assertNotIn("travois", box["prosperity"]["things"])  # from close by she sees it in any light

    def test_what_the_game_refused_was_not_made(self):
        box = {}
        for _ in range(goods.GIVE_UP):
            sit = self.turn(box, me(left=logs(3), known=["basic_tools"]))
            self.assertTrue(goods.get(sit, goods.SPADE))
        sit = self.turn(box, me(left=logs(3), known=["basic_tools"]))
        self.assertIsNone(goods.get(sit, goods.SPADE))
        self.assertNotIn("spade", box["prosperity"]["did"])

    def test_a_tool_set_down_is_found_again_and_a_worn_one_is_not(self):
        chisel, box = item("chisel", "/obj/item/chisel"), {}
        self.turn(box, me(right=chisel))
        sit = self.turn(box, me(), [lay(chisel)])
        self.assertEqual(box["prosperity"]["things"]["chisel"], [50, 50, 1])
        sit = self.turn(box, me(x=70))
        self.assertEqual(scripts.back_to(sit, "chisel"), [{"do": "travel", "x": 50, "y": 50}])
        old = dict(SPADE, condition=30)
        self.turn(box, me(right=old))
        box["work"]["dropping"] = "spade"
        self.turn(box, me(), [lay(old)])
        self.assertNotIn("spade", box["prosperity"]["things"])
        self.assertEqual(box["work"]["old"], [old["ref"]])

    def test_a_building_counts_from_when_it_can_be_lived_in(self):
        box = {"project": blueprints.start("hut", look(me()))}
        owned = lambda: prosperity.house(situation(look(me()), box))  # noqa: E731
        for seen, share in ((0.4, 0.4), (0.9, 0.9), (0.2, 0.9)):  # its own walls hide pieces she has seen
            with patch.object(prosperity, "_share", return_value=seen):
                self.turn(box, me())
            self.assertEqual((box["prosperity"]["buildings"]["hut"]["share"], owned()), (share, ""))
        box["project"] = None  # she takes it for finished
        self.turn(box, me(x=40, y=40))
        self.assertEqual(owned(), "hut")
        with patch.object(prosperity, "_share", return_value=0.6):  # and sees from inside that a storm took a wall
            x, y = sorted(blueprints.interior(prosperity.site_of(situation(look(me()), box), "hut")))[0]
            self.turn(box, me(x=x, y=y))
        self.assertEqual((owned(), box["prosperity"]["buildings"]["hut"]["share"]), ("hut", 0.6))

    def test_a_house_with_a_wall_gone_is_built_again(self):
        """What she sees of a whole house does not change its share, as its own walls hide the rest, but a gap does."""
        box = standing_house()
        box["project"] = None
        site = prosperity.site_of(situation(look(me()), box), "hut")
        box["structures"] = [{"name": {"wall": "log wall", "roof support": "roof support", "door": "rustic door", "bed": "bed", "roof": "roof"}[piece["role"]],
                              "x": piece["x"], "y": piece["y"], "z": site["z"]} for piece in blueprints.pieces(site)]
        door = next(piece for piece in blueprints.pieces(site) if piece["role"] == "door")
        gap, rows = (door["x"] - 1, door["y"]), []
        for item in box["structures"]:
            if item["name"] != "roof" and (item["x"], item["y"]) != gap:
                rows.append({"ref": f"[0x{len(rows) + 16:x}]", "name": item["name"], "type": "/obj/covers/wood_wall/log" if "wall" in item["name"] else "", "dx": item["x"] - door["x"], "dy": item["y"] - door["y"] + 1})
        self.turn(box, me(x=door["x"], y=door["y"] - 1), rows)
        self.assertNotIn(gap, [(item["x"], item["y"]) for item in box["structures"]])
        self.assertLess(box["prosperity"]["buildings"]["hut"]["share"], 0.999)
        self.assertEqual(prosperity.next_building(situation(look(me()), box)), "hut")

    def test_the_games_judgement_of_the_room_is_taken_inside_only(self):
        box = standing_house()
        x, y = sorted(blueprints.interior(prosperity.site_of(situation(look(me()), box), "hut")))[0]
        judged = {"tier": "bare", "points": 2, "tiles": 4, "have": ["clean", "light"], "missing": ["floor"]}
        self.turn(box, me(), home=judged)
        self.assertNotIn("room", box["prosperity"])
        self.turn(box, me(x=x, y=y), home=judged, light=0.1)
        self.assertEqual(box["prosperity"]["room"]["have"], ["clean", "light"])


class JobTests(unittest.TestCase):
    def names(self, sit):
        return [job.name for job in prosperity.jobs(sit)]

    def test_the_weakest_side_picks_the_job(self):
        sit = settled([row for row in KIT if row["name"] not in ("wooden spade", "roasted meat")])
        self.assertEqual(self.names(sit), ["spade", "larder"])  # food can wait while one meal is all she lacks
        sit.box["prosperity"]["living"] = [[0, 600.0, 600.0 * 30]]  # but not after a season of hunger
        self.assertEqual(self.names(sit), ["larder", "spade"])

    def test_what_keeps_her_alive_is_learned_before_the_weakest_side_has_its_say(self):
        opened = ["basic_furniture", "padded_armor", "herbalism", "primitive_construction", "weaving", "basic_tools"]
        with patch.object(study, "within_her", return_value=True):
            chapters = [name for name in self.names(situation(look(me(right=AXE, opened=opened), [FIRE]), {"places": WATER})) if name.startswith("chapter:")]
        self.assertEqual(chapters[:4], ["chapter:" + chapter for chapter in prosperity.SURVIVAL + prosperity.ARMOR])
        self.assertEqual(set(chapters[4:]), {"chapter:primitive_construction", "chapter:basic_furniture"})

    def test_a_well_at_her_door_comes_before_all_else(self):
        opened = ["weaving", "herbalism", "pottery_storage", "primitive_construction", "basic_tools"]

        def first(known=(), **box):
            still = [chapter for chapter in opened if chapter not in known]
            with patch.object(study, "within_her", return_value=True):
                return self.names(situation(look(me(right=AXE, opened=still, known=list(known)), [FIRE]), dict({"study": {"bench": [51, 50, 1]}}, **box)))[0]
        self.assertEqual(first(), "chapter:basic_tools")  # for the spade
        self.assertEqual(first(["basic_tools"]), "chapter:primitive_construction")  # and for the lining
        self.assertEqual(first(["basic_tools", "primitive_construction"]), "well")  # beside the bench, before there is a house
        self.assertEqual(first(["basic_tools", "primitive_construction"], places=WATER), "chapter:weaving")
        # Where there is no water to be found under the ground she learns to boil what there is.
        dry = {"work": {"out": {"well": 99999}}}
        self.assertEqual(first(["basic_tools", "primitive_construction"], **dry), "chapter:pottery_storage")
        self.assertEqual(first(**dry), "chapter:pottery_storage")

    def test_she_dresses_before_she_learns_about_armor(self):
        robe, chapters = "wear:/obj/item/clothing/under/customtribalrobe", ["chapter:weaving", "chapter:herbalism"]
        for price, order in ((27, chapters + [robe]), (5, [robe] + chapters)):  # what takes little work even before the short chapters
            plan = gear.Plan(gear.Outfit({}), gear.Outfit({}), [], True, {}, robe[5:], price, True, dict.fromkeys(("clothes", "armor", "carry"), 0))
            with self.subTest(price=price), patch.object(study, "within_her", return_value=True), patch.multiple(gear, look=lambda sit: plan, promise=lambda *_: 0):
                names = self.names(situation(look(me(right=AXE, opened=["padded_armor", "herbalism", "weaving"]), [FIRE])))
                self.assertEqual(names[:4], order + ["chapter:padded_armor"])

    def test_bandages_are_made_once_she_knows_how_and_before_a_house_when_they_are_cheap(self):
        cheap = lambda price: patch.object(prosperity.care, "cost", return_value=price)  # noqa: E731
        sit = lambda *items, **kw: situation(look(me(items=list(items), **dict({"known": ["herbalism", "weaving"], "opened": ["basic_tools"]}, **kw))), {"places": WATER})  # noqa: E731
        with cheap(3):
            names = self.names(sit())
            self.assertLess(names.index("bandages"), names.index("chapter:basic_tools"))
            self.assertNotIn("bandages", self.names(sit(known=["weaving"])))
            self.assertNotIn("bandages", self.names(sit(item("cloth bandages", "/obj/item/stack/medical/bruise_pack", 3))))
        with cheap(20):
            names = self.names(sit())
            self.assertEqual(names.index("bandages"), names.index("chapter:basic_tools") + 1)
            self.assertNotIn("bandages", self.names(sit(item("cloth bandages", "/obj/item/stack/medical/bruise_pack", 1))))  # a spare one is worth less trouble
        with cheap(None):
            self.assertNotIn("bandages", self.names(sit()))
        self.assertIn("bandages", prosperity.UPKEEP)
        self.assertEqual(prosperity.describe("bandages"), "make bandages to carry")

    def test_the_chapter_that_helps_the_weakest_side_comes_first(self):
        actor = dict(known=["basic_tools", "weaving"], opened=["basic_furniture", "stone_masonry", "primitive_construction"])
        self.assertEqual([name for name in self.names(situation(look(me(right=AXE, **actor), [FIRE]))) if ":" in name][0], "chapter:primitive_construction")

    def test_she_learns_to_make_a_mug_before_she_is_thirsty(self):
        def first(**box):
            actor = me(known=["basic_tools", "primitive_construction"], opened=["weaving", "basic_furniture", "pottery_storage"])
            return self.names(situation(look(actor, [FIRE]), box))[0]

        self.assertEqual(first(), "chapter:pottery_storage")
        self.assertEqual(first(study={"row": {"book": "book", "subject": "weaving", "points": 20}}), "chapter:weaving")  # a chapter begun is finished first
        well = {"clean water": [{"name": "water well", "x": 60, "y": 50, "z": 1}]}
        self.assertEqual(first(places=well), "chapter:weaving")
        self.assertEqual(first(places=well, depths={"60,50,1": 3}), "chapter:pottery_storage")  # its water stands too far down for her hands

    def test_a_spade_at_her_shop_is_one_she_has(self):
        """In a trial climb she had one in her full bag taken out at every trip, and made another."""
        shop = {"work": {"maker": {"shop": {"at": [50, 50, 1], "dir": [0, 1]}}}}
        has = lambda *near, box=None: prosperity.has(situation(look(me(known=["basic_tools"]), near), box), goods.SPADE)  # noqa: E731
        self.assertEqual((has(lay(SPADE, 1), box=shop), has(box=shop), has(lay(dict(SPADE, condition=70), 1), box=shop)), (1, 0, 0.7))

    def test_a_basket_for_her_tools_comes_before_the_tools(self):
        self.assertEqual(self.names(situation(look(me(known=["weaving", "basic_tools"], opened=[]))))[0], "pack basket")

    def test_no_poorer_tool_is_made_when_a_better_one_is_as_easy(self):
        sit = situation(look(me(known=["primitive_construction", "carts"], opened=[])))
        self.assertIn("travois", self.names(sit))  # a cart takes far more work
        with patch.object(prosperity, "_effort", return_value=3):
            names = self.names(sit)
        self.assertIn("cart", names)
        self.assertNotIn("travois", names)

    def test_a_chapter_begun_is_finished_first(self):
        box = {"study": {"row": {"book": "book", "subject": "weaving", "points": 20}}}
        sit = situation(look(me(known=["basic_tools"], opened=["weaving", "primitive_construction"]), [FIRE]), box)
        self.assertEqual({name for name in self.names(sit) if name.startswith("chapter:")}, {"chapter:weaving"})

    def test_nothing_is_asked_of_a_full_life(self):
        self.assertEqual(self.names(settled()), [])

    def test_a_stool_is_made_once_for_the_craft_of_it_where_no_table_fits(self):
        sit = settled()
        sit.box["prosperity"]["did"].remove("stool")
        self.assertEqual([(job.name, job.side) for job in prosperity.jobs(sit)], [("stool", "craft")])


class OwnWellTests(unittest.TestCase):
    """What she drinks is planned for an hour ahead: a clean well at her door instead of boiling mug by mug."""

    def thirsty(self, known=("basic_tools", "primitive_construction"), water=200, near=(), box=None, **kw):
        box = {"study": {"bench": [50, 50, 1]}} if box is None else box
        return situation(look(me(known=known, water=water, max_water=500, right=AXE, **kw), near), box)

    def test_she_digs_one_before_she_boils_anything(self):
        plan = [{"do": "work", "steps": [], "why": "dig a well"}]
        with patch.object(homestead, "well", return_value=plan) as well:
            self.assertEqual(routines.plan_drink(self.thirsty()), plan)
            self.assertIsNone(routines.plan_drink(self.thirsty(known=())))  # she learns how first, and that is work
            self.assertEqual(well.call_count, 1)
            for other in (self.thirsty(water=15), self.thirsty(box={}), self.thirsty(box={"study": {"bench": [50, 50, 1]}, "places": WATER})):
                self.assertNotEqual(routines.plan_drink(other), plan)  # dying, without a home, or with a well

    def test_a_well_too_deep_for_her_hands_is_no_place_to_drink(self):
        """Live she walked to one again and again, dying of thirst with a river ten tiles off."""
        well, river = {"name": "timber-lined well", "x": 70, "y": 50, "z": 1}, {"name": "river", "x": 90, "y": 50, "z": 1}
        box = {"places": {"clean water": [well], "unclean water": [river]}, "depths": {"70,50,1": 3}}
        place = lambda box, **kw: scripts.known_water(self.thirsty(box=box, **kw))  # noqa: E731
        self.assertEqual(place(box), (90, 50, 1))
        self.assertEqual(place(dict(box, depths={"70,50,1": 2})), (70, 50, 1))
        self.assertEqual(place(box, items=[item("wood mug", "/obj/item/weapon/reagent_containers/food/drinks/bottle/tribal/mug")]), (70, 50, 1))

    def test_with_little_water_left_she_drinks_before_she_digs(self):
        # Digging a well costs her some fifty units: on Gaia she dug three holes on thirty and was laid low by a puddle.
        dig, stone = [{"do": "work", "steps": [], "why": "dig a well"}], item("stone blocks", goods.STONE, 2)
        learned = ("basic_tools", "primitive_construction", "pottery_storage")
        with patch.object(homestead, "well", return_value=dig):
            self.assertEqual(routines.plan_drink(self.thirsty(known=learned, water=routines.TO_DIG, items=[stone])), dig)
            self.assertNotEqual(routines.plan_drink(self.thirsty(known=learned, water=routines.TO_DIG - 1, items=[stone])), dig)
            self.assertEqual(routines.plan_drink(self.thirsty(known=learned, water=routines.TO_DIG - 1)), dig)  # she has no stone to boil with
            self.assertEqual(routines.plan_drink(self.thirsty(water=routines.TO_DIG - 1, items=[stone])), dig)  # nor a mug
            with patch.object(homestead, "nearly", return_value=True):
                for level, plan in ((60, True), (10, True), (-20, False)):  # one more spit and there is water
                    self.assertEqual(routines.plan_drink(self.thirsty(known=learned, water=level, items=[stone])) == dig, plan, level)

    def test_dung_is_carried_off_before_she_draws(self):
        well = {"ref": "[0xwell]", "name": "well", "type": "/obj/structure/sink/well/dug", "dx": 1, "dy": 0, "sickness": 0, "water_down": 1}
        dung = {"ref": "[0xdung]", "name": "animal manure", "type": homestead.DUNG + "/animal", "item": True, "dx": 2, "dy": 0}
        self.assertEqual(routines.plan_drink(self.thirsty(near=[well, dung]))[0]["why"], "carry the animal manure away from the well")
        for sit in (self.thirsty(near=[well]), self.thirsty(near=[well, dung], water=10)):
            self.assertEqual(routines.plan_drink(sit), [{"skill": "drink", "target": well["ref"]}])

    def test_where_no_water_is_found_she_boils_it(self):
        box = {"study": {"bench": [50, 50, 1]}}
        with patch.object(homestead, "well", return_value=None):
            self.assertNotEqual(routines.plan_drink(self.thirsty(box=box)), None)
        self.assertTrue(prosperity.given_up(self.thirsty(box=box), "well"))

    def test_only_what_comes_first_is_planned(self):
        """Planning notes what was tried: a well she only thought of three times would count as a dry one."""
        asked = []
        plans = lambda name, plan: lambda sit: asked.append(name) or plan  # noqa: E731
        rows = (("drink", "thirst", 70, plans("drink", [{"do": "wait", "ticks": 1}])), ("eat", "hunger", 130, plans("eat", [{"do": "wait", "ticks": 2}])))
        sit = self.thirsty(water=280, nutrition=440)
        with patch.object(routines, "NEED_ROUTINES", rows), patch.object(routines.Routines, "_work", side_effect=lambda sit: asked.append("work") or ("work: x", [{"do": "wait", "ticks": 3}])):
            self.assertEqual((routines.Routines().choose(sit).name, asked), ("work: x", ["work"]))
            asked.clear()
            self.assertEqual((routines.Routines().choose(self.thirsty(water=60, nutrition=440)).name, asked), ("drink", ["drink"]))


class NewEraTests(unittest.TestCase):
    def test_a_new_era_begins_only_when_all_is_done_and_life_is_sound(self):
        self.assertEqual(prosperity.ready(settled()), (True, "I have learned and made all I can here"))
        cases = {
            "1 chapter to learn": settled(opened=["weaving", "bronze_working"], known=[name for name in LEARNED if name != "weaving"]),
            "fed and well": settled(health=65, feels="fine"),
        }
        cases["1 chapter to learn"].box["prosperity"]["room"]["have"].remove("tidy")  # Weaving brings the basket back
        hungry = settled()
        hungry.box["prosperity"]["living"] = [[0, 600.0, 600.0 * 40]]
        cases["Living is only 40"] = hungry
        homeless = settled()
        homeless.box["prosperity"]["buildings"]["cabin"]["share"] = 0.1
        cases["Home is only"] = homeless
        moved = settled()
        moved.box["study"]["bench"] = [400, 50, 1]
        cases["a bench near home"] = moved
        for reason, sit in cases.items():
            with self.subTest(reason=reason):
                may, why = prosperity.ready(sit)
                self.assertFalse(may)
                self.assertIn(reason, why)
                self.assertEqual(prosperity.next_era(sit, prosperity.jobs(sit)), "")

    def test_what_she_has_not_made_holds_it_back_until_she_is_well_off(self):
        sit = settled()
        sit.box["prosperity"]["things"].pop("cart")
        sit.box["prosperity"]["did"].remove("cart")
        self.assertGreater(prosperity.score(sit)[1], prosperity.READY)
        self.assertEqual(prosperity.ready(sit), (True, "I am well off, and only small things are left to do here"))
        with patch.object(prosperity, "READY", 101):
            self.assertEqual(prosperity.ready(sit), (False, "there is still 1 thing to make here"))

    def test_poison_that_no_rest_heals_does_not_hold_it_back(self):
        """In a trial 43 points of poison kept her at 57 health for good, and what cures it is learned in a later era only."""
        self.assertTrue(prosperity.ready(settled(health=57, feels="very sick"))[0])
        self.assertFalse(prosperity.ready(settled(health=57, feels="very sick", wounds=[{"zone": "l_leg", "damage": 40}]))[0])  # what heals does
        self.assertFalse(prosperity.ready(settled(health=57, feels="very sick", blood=400))[0])

    def test_a_chapter_that_opens_her_nothing_comes_last_and_holds_nothing_back(self):
        sit = settled(opened=["weaving", "bronze_working"], known=[name for name in LEARNED if name != "weaving"])  # she has all that is woven
        sit.box["prosperity"]["things"].pop("cart")
        with patch.object(prosperity, "SURVIVAL", ()):
            self.assertEqual([job.name for job in prosperity.jobs(sit)][-1], "chapter:weaving")
            self.assertEqual(value(sit, "achievements", "chapters"), 1)
            self.assertTrue(prosperity.ready(sit)[0])
            self.assertEqual(prosperity.next_era(sit, prosperity.jobs(sit)), "bronze_working")

    def test_keeping_things_up_does_not_hold_it_back_but_a_weak_side_does(self):
        self.assertTrue(prosperity.ready(settled(KIT[:-1]))[0])  # only a meal to cook again
        worn = settled([dict(row, condition=52) if "condition" in row else row for row in KIT[:1]] + [KIT[-1]], worn_slots={})
        self.assertLess(prosperity.score(worn)[0]["equipment"], prosperity.WEAK)
        self.assertEqual(prosperity.ready(worn)[0], False)
        while left := prosperity.jobs(worn):  # it all fails for good: then nothing here can help it
            prosperity.give_up(worn, left[0].name)
        self.assertTrue(prosperity.ready(worn)[0])

    def test_a_new_era_begun_goes_on_while_life_holds(self):
        sit = settled()
        self.assertEqual(progress.step(sit)[0]["do"], "travel")
        self.assertEqual((sit.box["work"]["now"], sit.box["prosperity"]["advancing"]), ("advance:bronze_working", "bronze_working"))
        sit.box["prosperity"]["things"].pop("travois")  # something to do turned up: she finishes what she began
        self.assertEqual(prosperity.next_era(sit, prosperity.jobs(sit)), "bronze_working")
        sit.box["prosperity"]["living"] = [[0, 600.0, 600.0 * 40]]
        self.assertEqual(prosperity.next_era(sit, prosperity.jobs(sit)), "")

    def test_one_that_fails_is_let_be(self):
        sit = settled()
        progress.give_up(sit, "advance:bronze_working")
        self.assertEqual((prosperity.next_era(sit, []), study.chapters(sit)), ("", ([], [])))
        progress._again(sit)
        self.assertEqual(study.notes(sit)["set_aside"], ["bronze_working"])
        sit.box["prosperity"]["played"] = sit.box["prosperity"].get("played", 0) + prosperity.REST + 1
        progress._again(sit)  # rested: she takes it up again
        self.assertEqual((study.notes(sit)["set_aside"], prosperity.next_era(sit, [])), ([], "bronze_working"))

    def test_the_director_cannot_begin_one_too_soon(self):
        plan = [{"do": "screen", "screen": 1, "act": "assign", "value": "bronze_working"}]
        early = settled(health=65, feels="fine")
        held, why = prosperity.hold_back(early, plan)
        self.assertEqual(held, [])
        self.assertIn("too soon: I have to be fed and well first", why)
        self.assertEqual(prosperity.hold_back(early, [dict(plan[0], value="weaving")])[1], "")
        self.assertEqual(prosperity.hold_back(settled(), plan), (plan, ""))

    def test_she_can_say_what_she_does_and_what_a_new_era_waits_for(self):
        sit = settled(opened=["weaving", "bronze_working"], known=[name for name in LEARNED if name != "weaving"], worn_slots={})
        line = prosperity.line(sit)
        self.assertRegex(line, r"^PROSPERITY \d+ of 100 \(living \d+, home \d+, craft \d+, equipment \d+, achievements \d+\)\. Weakest: \w+\. Job: learn weaving\.")
        self.assertIn("A new era: not yet, there is still 1 chapter to learn here.", line)
        saying = prosperity.saying(sit)
        self.assertTrue(saying.startswith("Your work now: learn weaving."))
        self.assertNotIn("PROSPERITY", saying)
        self.assertNotIn("new era", prosperity.line(situation(look(me()))))


if __name__ == "__main__":
    unittest.main()
