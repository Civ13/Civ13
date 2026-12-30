"""What Ada does about her wounds, and the bandages she keeps (tools/agent-control/care.py, autopilot.py), without the game."""
import sys
import time
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_progress import AXE, BENCH, item, lay, logs, look, me, recipe, situation, standing_house  # noqa: E402

import autopilot  # noqa: E402
import care  # noqa: E402
import gear  # noqa: E402
import goods  # noqa: E402
import homestead  # noqa: E402
import maker  # noqa: E402
import memory  # noqa: E402
import needs  # noqa: E402
import progress  # noqa: E402
import prosperity  # noqa: E402
import routines  # noqa: E402
import scripts  # noqa: E402
import study  # noqa: E402
import water  # noqa: E402
import ways  # noqa: E402

RAGS, ROBE, LOINCLOTH = "/obj/item/stack/material/rags", "/obj/item/clothing/under/customtribalrobe", "/obj/item/clothing/under/loinleather"
WAYS = ways.Ways([
    recipe("cloth bandages", ways.BANDAGE, "herbalism", (ways.CLOTH, 1)),
    recipe("rag bandages", ways.BANDAGE, "herbalism", (gear.RAGS, 2)),
    recipe("wooden splint", ways.SPLINT, "herbalism", (ways.LOG, 2)),
    recipe("campfire", ways.CAMPFIRE, "", (ways.LOG, 4)),
    recipe("tribal robe", ROBE, "weaving", (ways.CLOTH, 3)),
    recipe("loom", ways.LOOM, "weaving", (ways.PLANK, 8)),
    recipe("extraction kit", care.EXTRACTOR, "apothecary", (ways.LOG, 2)),  # logs stand in for its iron
], {})
BANDAGE, SPLINT = item("cloth bandages", ways.BANDAGE, care.KEPT, size=1), item("wooden splint", ways.SPLINT, size=2)
FLINT, DRAFT = item("sharpened flint", "/obj/item/weapon/flint/sharpened", size=1), item("research book", "/obj/item/weapon/book/research", size=4)
SELF = "[0xme]"


def wound(zone="l_leg", damage=45, bleeding=1, **kw):
    return dict({"zone": zone, "name": zone.replace("l_", "left ").replace("r_", "right "), "damage": damage, "bleeding": bleeding}, **kw)


def hurt(*wounds, near=(), box=None, books=True, terrain=(), **kw):
    """Ada with these wounds, as the autopilot shows her to her routines."""
    state = me(wounds=list(wounds), **dict({"health": 60, "feels": "fine", "known": ["herbalism"], "opened": ["weaving"]}, **kw))
    autopilot.favour(state)
    sit = situation(look(state, near, terrain=terrain, light=1), box, tree=books)
    sit.kit.ways = WAYS
    return sit


def said(plan):
    """What a plan does, in short."""
    out = []
    for step in plan or ():
        for one in step.get("steps", [step]):
            out.append(" ".join(str(one[key]) for key in ("do", "skill", "intent", "item", "target", "zone", "recipe") if one.get(key) not in (None, 0)))
    return out


def grown(name, kind, ref, **kw):
    return dict({"ref": ref, "name": name, "type": kind, "dx": 1, "dy": 0}, **kw)


class WoundTests(unittest.TestCase):
    def test_which_wounds_want_a_bandage(self):
        self.assertFalse(needs.unclosed(wound(damage=5)))  # it stops bleeding within seconds and closes by itself
        self.assertTrue(needs.unclosed(wound(damage=5, artery_cut=1)))
        self.assertTrue(needs.unclosed(wound(damage=16, bleeding=0)))
        self.assertFalse(needs.unclosed(wound(damage=15, bleeding=0)))
        self.assertFalse(needs.unclosed(wound(bandaged=1)))
        # Where the game says it, that counts: several small cuts on one limb close by themselves, and a new scratch beside a bandaged bite does too.
        self.assertFalse(needs.unclosed(wound(damage=28, open=0)))
        self.assertTrue(needs.unclosed(wound(damage=28, open=1)))
        self.assertTrue(care.grave(wound(damage=31)))
        self.assertTrue(care.grave(wound(damage=20, artery_cut=1)))
        self.assertFalse(care.grave(wound(damage=30)))
        self.assertFalse(care.grave(wound(damage=50, bandaged=1)))

    def test_a_wound_is_seen_to_before_work_and_a_scratch_is_not(self):
        pull = lambda *rows: needs.urgencies(needs.read(me(wounds=list(rows))))["health"]  # noqa: E731
        self.assertGreaterEqual(pull(wound(damage=16)), 1)  # a deep one that bleeds is critical
        self.assertLess(pull(wound(damage=4)), routines.MIN_NEED)
        self.assertGreater(pull(wound(damage=20, bleeding=0)), routines.WORK_DRIVE)
        self.assertLess(pull(wound(damage=12, bleeding=0)), routines.MIN_NEED)
        self.assertLess(pull(wound(damage=40, bleeding=0, bandaged=1)), routines.MIN_NEED)

    def test_the_bandage_goes_on_what_bleeds_and_the_salve_on_what_does_not(self):
        herbs = item("healing herbs", "/obj/item/stack/medical/advanced/herbs", 3)
        plan = lambda *rows, **kw: autopilot.treat_plan(me(wounds=list(rows), **kw))  # noqa: E731
        click = lambda zone: {"do": "click", "target": SELF, "zone": zone}  # noqa: E731
        both = dict(right=BANDAGE, left=herbs)
        self.assertEqual(plan(wound("chest", 20, 0), wound("l_leg", 12), **both)[0][-1], click("chest"))  # the smaller one bleeds, and closes by itself
        self.assertEqual(plan(wound("l_leg", 12), right=BANDAGE)[0], [])
        self.assertEqual(plan(wound("chest", 34, 0), wound("l_leg", 32), **both)[0][-1], click("chest"))
        self.assertEqual(plan(wound("chest", 34, 0), wound("l_leg", 12, artery_cut=1), wound("r_leg", 38, 0, bandaged=1), **both)[0][-1], click("chest"))
        self.assertEqual(plan(wound("chest", 20, 0, bandaged=1), **both)[0], [{"do": "swap_hand"}, click("chest")])
        self.assertIn("no wound", plan(wound("chest", 20, 0, bandaged=1, salved=1), **both)[1])
        self.assertEqual(plan(wound("chest", 20, 0, bandaged=1), right=BANDAGE)[0], [])  # one bandage is enough for it
        self.assertEqual(plan(wound("chest", 20), left=herbs)[0], [])  # a salve stops no blood

    def test_a_splint_waits_for_the_bandages(self):
        broken = wound("l_arm", 25, 0, broken=1, bandaged=1, salved=1)
        first = lambda *rows, **kw: autopilot.treat_plan(me(wounds=[broken, *rows], right=SPLINT, **kw))[0][-1:]  # noqa: E731
        self.assertEqual(first()[0]["zone"], "l_arm")
        self.assertEqual(first(wound("r_leg", 18, 0), left=BANDAGE)[0]["zone"], "r_leg")
        self.assertEqual(first(wound("r_leg", 8), left=BANDAGE)[0]["zone"], "l_arm")  # a scratch
        self.assertEqual(first(wound("r_leg", 18, 0))[0]["zone"], "l_arm")  # no bandage for it
        self.assertEqual(first(wound("r_leg", 40)), [])  # that one kills her first: a hand on it, and a bandage

    def test_the_deepest_bites_are_bandaged_first_and_a_small_cut_never(self):
        """On the live land: her one bandage went on a cut in her hand. Three deep bites kept hurting so much that she never got up again."""
        bites = {"r_arm": 28, "groin": 20.2, "chest": 16.8}
        rows = [wound("l_hand", 6)] + [wound(zone, damage, 0) for zone, damage in bites.items()]
        state = me(wounds=rows, right=BANDAGE, health=30, feels="fine")
        self.assertGreater(needs.pain(state), needs.UNBEARABLE)
        for zone in bites:
            self.assertEqual((needs.health_level(state), autopilot.treat_plan(state)[0][-1]["zone"]), (needs.FELLED, zone))
            next(row for row in rows if row["zone"] == zone)["bandaged"] = 1
        self.assertGreater(needs.health_level(state), needs.FELLED)
        self.assertEqual(autopilot.treat_plan(state)[0], [])

    def test_a_hand_on_a_wound_is_left_there(self):
        state = me(wounds=[wound(pressed="left")], active_hand="left")
        self.assertEqual(autopilot.favour(state), "right")
        self.assertEqual((state["left_hand"]["name"], state["right_hand"]), (scripts.PRESSING, "empty"))
        both = me(wounds=[wound(pressed="left"), wound("chest", pressed="right")])
        self.assertEqual((autopilot.favour(both), both["left_hand"]), ("", "empty"))  # she needs one of them to work with
        lame = me(wounds=[wound(pressed="left"), wound("r_arm", 20, 0, broken=1)])
        autopilot.favour(lame)
        self.assertEqual((lame["left_hand"], lame["right_hand"]["name"]), ("empty", scripts.LAME))
        writing = me(wounds=[wound(pressed="left")], right=DRAFT)
        self.assertEqual((autopilot.favour(writing), writing["left_hand"]), ("", "empty"))  # what she makes with the draft wants both hands


class TendTests(unittest.TestCase):
    def test_what_she_carries_is_used_and_a_world_without_books_ends_there(self):
        self.assertEqual(care.tend(hurt(wound(), right=BANDAGE)), [{"skill": "treat", "target": 0}])
        self.assertIsNone(care.tend(hurt()))
        self.assertEqual(care.tend(hurt(wound(), right=BANDAGE, books=False)), [{"skill": "treat", "target": 0}])
        self.assertIsNone(care.tend(hurt(wound(), books=False)))

    def test_a_grave_wound_is_held_first(self):
        self.assertEqual(said(care.tend(hurt(wound(), right=AXE))), ["swap_hand", "intent grab", f"click {SELF} l_leg", "intent help"])
        self.assertEqual(said(care.tend(hurt(wound(), right=AXE, left=FLINT)))[0], "drop")
        # No hand reaches the arm it is on.
        self.assertEqual(said(care.tend(hurt(wound("r_arm"))))[0], "swap_hand")
        self.assertEqual(said(care.tend(hurt(wound("l_hand"))))[0], "intent grab")
        self.assertNotIn("intent grab", said(care.tend(hurt(wound(damage=20)))))  # that one stops by itself

    def test_on_the_ground_she_can_only_hold_a_hand_on_a_wound(self):
        """On the live land the pain threw her down each second, and she tried a hundred times to tear up her tunic."""
        cloth = item("cloth", ways.CLOTH, 5)
        down = dict(right=BANDAGE, left=cloth, can_move=False)
        self.assertEqual(care.tend(hurt(wound(), **dict(down, can_move=True))), [{"skill": "treat", "target": 0}])
        self.assertEqual(said(care.tend(hurt(wound(), **down)))[-3:], ["intent grab", f"click {SELF} l_leg", "intent help"])
        self.assertIsNone(care.tend(hurt(wound(damage=20), **down)))
        self.assertIsNone(care.tend(hurt(wound(damage=20), can_move=False, items=[cloth])))

    def test_yarrow_close_by_is_picked_once_it_is_ripe(self):
        herb = grown("yarrow", care.PATCH, "[0xherb]", ripe=1)
        held = dict(near=[herb], known=[], opened=["herbalism"])
        self.assertEqual(said(care.tend(hurt(wound(pressed="left"), **held))), ["click [0xherb]"])
        looks_like_it = grown("yarrow", "/obj/structure/wild/flowers/yarrow_scenery", "[0xherb]", ripe=1)
        for other in (dict(herb, ripe=0), looks_like_it, dict(herb, dx=care.CLOSE + 1)):
            with self.subTest(other=other), patch.object(study, "study", return_value=["book"]):
                self.assertEqual(care.tend(hurt(wound(pressed="left"), **dict(held, near=[other]))), ["book"])

    def test_cloth_and_rags_become_bandages_and_an_old_garment_becomes_rags(self):
        held = wound(pressed="left")
        self.assertEqual(said(care.tend(hurt(held, right=item("rags", RAGS, 3))))[-1], "craft rag bandages")
        self.assertEqual(said(care.tend(hurt(held, right=item("cloth", "/obj/item/stack/material/cloth", 1))))[-1], "craft cloth bandages")
        old = gear.Piece(LOINCLOTH, {"name": "leather loincloth", "slots": ["uniform"], "patched": 1}, thing=item("leather loincloth", LOINCLOTH))
        with patch.object(gear, "spare", side_effect=lambda sit, strip=False, wound=False: old if strip else None), patch.object(gear, "tear", return_value=["torn"]) as torn:
            self.assertEqual(care.tend(hurt(held)), ["torn"])  # for a grave wound also the one she wears
            self.assertEqual(torn.call_args.args[1], old)
            self.assertIsNone(care.quick(hurt(held)))

    def test_a_cord_is_tied_above_a_wound_on_a_limb(self):
        held, new = wound(pressed="left"), dict(known=[], opened=["herbalism"])
        twine, cuttings = item("crude twine", ways.TWINE), item("grass cuttings", "/obj/item/stack/material/grass_cuttings", 2)
        self.assertEqual(said(care.tend(hurt(held, right=twine, **new))), [f"click {SELF} l_leg"])
        self.assertEqual(care.tend(hurt(held, right=cuttings, **new)), [{"do": "twist_twine", "target": 0}])
        with patch.object(study, "study", return_value=["book"]):
            self.assertEqual(care.tend(hurt(wound("chest", pressed="left"), right=twine, **new)), ["book"])
            self.assertEqual(care.tend(hurt(wound(pressed="left", tourniquet=1), right=twine, **new)), ["book"])

    def test_bandages_are_learned_when_she_cannot_make_any(self):
        with patch.object(study, "study", return_value=["book"]) as learned:
            self.assertEqual(care.tend(hurt(wound(pressed="left"), known=[], opened=["herbalism"])), ["book"])
        self.assertEqual((learned.call_args.args[1], learned.call_args.kwargs), ("herbalism", {"first": True}))
        with patch.object(study, "study", return_value=study.LATER):
            self.assertEqual(care.tend(hurt(wound(pressed="left"), known=[], opened=["herbalism"]))[0]["do"], "wait")

    def test_with_the_draft_out_she_makes_the_thing_first_and_holds_the_wound_again_after_it(self):
        new, box = dict(known=[], opened=["herbalism"]), {"study": {"proof": {"way": "craft wooden splint > " + ways.SPLINT, "subject": "herbalism", "had": 0}}}
        for draft, first in ((DRAFT, "book"), (AXE, "intent grab")):
            with self.subTest(draft=draft["name"]), patch.object(study, "study", return_value=[{"do": "book"}]):
                self.assertIn(first, said(care.tend(hurt(wound(), right=draft, box=box, **new))))

    def test_the_bench_has_her_make_things_while_a_hand_holds_a_wound_but_not_with_a_broken_arm(self):
        row = {"subject": "herbalism", "inspected": [], "trials_left": 0, "points": 50, "target": 100}
        make = lambda *rows: study._proof((sit := hurt(*rows, known=[], opened=["herbalism"])), study.notes(sit), row)  # noqa: E731
        self.assertEqual(make(wound(pressed="left")).recipe, "wooden splint")
        self.assertIsNone(make(wound("l_arm", 20, 0, broken=1)))

    def test_a_wound_that_only_does_not_close_waits_for_something_cheap(self):
        slow = wound(damage=20, bleeding=0)
        self.assertIsNone(care.tend(hurt(slow, health=80)))
        self.assertIsNone(care.tend(hurt(slow, health=80, known=[])))
        self.assertEqual(said(care.tend(hurt(slow, health=80, right=item("rags", RAGS, 2))))[-1], "craft rag bandages")


class RestTests(unittest.TestCase):
    def test_weak_and_without_a_house_she_waits_where_she_is_until_she_is_well(self):
        box = {}
        waits = lambda health, **kw: care.rest(hurt(health=health, box=box, **kw)) == [{"do": "wait", "ticks": 50}]  # noqa: E731
        self.assertEqual([waits(health) for health in (40, 70, homestead.WELL, 70)], [True, True, False, False])
        self.assertTrue(waits(40))  # the next wound is a new one
        box["work"]["shelter"]["until"] = time.time() - 1
        self.assertFalse(waits(41))  # waiting did not help
        self.assertTrue(waits(40 + homestead.HELPS))  # as long as it helps she goes on
        box.clear()
        self.assertEqual([waits(90, blood=blood) for blood in (430, 480, 510, 480)], [True, True, False, False])  # too little blood makes her faint

    def test_no_rest_takes_poison_away(self):
        # A trial climb of 2026-12-29: a meal eaten with dirty hands had poisoned her, 43 of her health were gone for good, and she sat in for eight minutes of every twenty-eight.
        rests = lambda health, *wounds, **kw: care.rest(hurt(*wounds, health=health, **kw)) is not None  # noqa: E731
        self.assertEqual([rests(57, feels=feels) for feels in ("fine", "very sick", None)], [True, False, False])  # an older game tells nothing: what no wound explains is poison
        closing = wound(damage=14, bleeding=0)
        self.assertEqual([rests(health, *[closing] * wounds, feels="very sick") for health, wounds in ((29, 2), (43, 1))], [True, False])  # her wounds have the rest they need
        self.assertTrue(rests(57, feels="very sick", blood=430))
        self.assertEqual([round(needs.poison(me(health=health, feels=feels))) for health, feels in ((57, "very sick"), (91, "sick all over"), (57, "fine"))], [43, 0, 0])

    def test_her_wounds_come_first_and_the_house_is_better_than_open_ground(self):
        self.assertEqual(care.rest(hurt(wound(), right=BANDAGE, health=40)), [{"skill": "treat", "target": 0}])
        self.assertEqual(care.rest(hurt(health=40, box=standing_house(x=52, y=50, door={"bar": True})))[0]["do"], "travel")

    def test_a_strong_beast_in_sight_is_run_from(self):
        bear = grown("brown bear", "/mob/living/simple_animal/hostile/bear", "[0xbear]", mob=1, stat=0, dx=9)
        flees = [{"do": "flee", "target": "[0xbear]"}]
        self.assertEqual(care.rest(hurt(health=40, near=[bear])), flees)
        self.assertEqual(care.rest(hurt(wound(), right=BANDAGE, health=40, near=[bear])), flees)  # no bandaging under its eyes
        self.assertEqual(care.rest(hurt(health=40, near=[bear], box=standing_house(x=52, y=50, door={"bar": True}))), flees)  # that leads home too
        self.assertNotEqual(care.rest(hurt(health=40, near=[bear], box=standing_house(x=48, y=52, door={"bar": True}))), flees)  # she is behind her walls

    def test_resting_goes_before_all_work(self):
        sit = hurt(health=40, right=AXE, near=[lay(logs(3)), BENCH], box={"character": "Ada"})
        self.assertEqual(sit.levels["safety"], routines.HIDING_SAFETY)
        self.assertEqual(routines.Routines().choose(sit).name, "stay in")


class DressingTests(unittest.TestCase):
    def test_she_keeps_some_on_her_once_she_knows_how(self):
        rags = item("rags", RAGS, 4)
        self.assertEqual([care.due(hurt(**kw)) for kw in (dict(right=rags), dict(right=BANDAGE), dict(right=rags, known=[]))], [True, False, False])
        self.assertEqual([care.short(hurt(**kw)) for kw in ({}, dict(right=dict(BANDAGE, amount=1)), dict(right=BANDAGE))], [3, 2, 0])
        self.assertEqual(said(progress.do(hurt(right=rags), "bandages"))[-1], "craft rag bandages")
        self.assertEqual(care.stock(hurt(right=BANDAGE)), care.DONE)

    def test_yarrow_counts_as_a_bandage(self):
        self.assertEqual(care.short(hurt(right=item("yarrow", ways.YARROW, 3))), 0)

    def test_what_the_next_one_costs(self):
        self.assertIsNone(care.cost(hurt(known=[])))
        self.assertEqual(care.cost(hurt(right=BANDAGE)), 1)
        with patch.object(gear, "spare", return_value=object()):
            self.assertEqual(care.cost(hurt()), 1)


def bagged(name, kind, amount=1, **kw):
    """A thing in her bag, as the game lists it: only what a hand holds has a ref."""
    return {name: value for name, value in item(name, kind, amount, **dict({"size": 1}, **kw)).items() if name != "ref"}


HEAD, COAL = bagged("milk thistle", care.THISTLE), bagged("charcoal", ways.CHARCOAL, 4)
CUP = item("wood mug", ways.MUG, size=2, volume=40, liquids={"water": 40})
KIT = item("extraction kit", care.EXTRACTOR, size=2, liquids={})
CLEAN = grown("timber-lined well", "/obj/structure/sink/well", "[0xwell]", sickness=0)


class PoisonTests(unittest.TestCase):
    """In the fifth trial a meal eaten with dirty hands took 43 of her health for good, and a panther killed her for want of them."""

    def ill(self, *wounds, dark=False, **kw):
        sit = hurt(*wounds, **dict({"health": 57, "feels": "very sick", "known": ["herbalism", "pottery_storage"]}, **kw))
        if dark:
            sit.observation["here"]["light"] = 0.1
        return sit

    def patch_of(self, kind=care.THISTLES, **kw):
        return grown("yarrow" if kind == care.PATCH else "milk thistle", kind, "[0xherb]", **dict({"ripe": 1}, **kw))

    def seen(self, x=90, y=50):
        return {"places": {"milk thistle": [{"name": "milk thistle", "x": x, "y": y, "z": 1, "seen": 1}]}}

    def test_only_poison_worth_the_way_wants_a_cure(self):
        self.assertTrue(care.sick(self.ill()))
        self.assertFalse(care.sick(self.ill(feels="fine")))
        self.assertFalse(care.sick(self.ill(health=88, feels="sick all over")))
        self.assertFalse(care.sick(self.ill(wound(damage=43, bandaged=1))))  # what a wound took comes back
        self.assertEqual((care.antidote(self.ill(health=100, feels="fine")), care.antidote(self.ill()), care.remedy(self.ill())), (care.DONE, None, False))

    def test_a_head_of_milk_thistle_goes_into_clean_water_in_her_mug(self):
        steep = [f"click {CUP['ref']}"]
        self.assertEqual(said(care.antidote(self.ill(left=CUP, right=item("milk thistle", care.THISTLE)))), steep)
        self.assertEqual(said(care.antidote(self.ill(left=CUP, items=[HEAD]))), [f"take {care.THISTLE}"] + steep)
        self.assertEqual(said(care.antidote(self.ill(right=CUP, items=[HEAD]))), ["swap_hand", f"take {care.THISTLE}"] + steep)
        self.assertEqual(said(care.antidote(self.ill(near=[dict(CUP, item=True, dx=0, dy=1)], items=[HEAD])))[-3:], ["swap_hand", f"take {care.THISTLE}"] + steep)
        both = said(care.antidote(self.ill(items=[HEAD, {name: value for name, value in CUP.items() if name != "ref"}])))
        self.assertEqual(both, [f"take {ways.MUG}", "swap_hand", f"take {care.THISTLE}"])  # out of the bag first: its ref shows in the next look

    def test_a_cup_of_it_works_for_a_while(self):
        sit = self.ill(left=CUP, items=[HEAD])
        care.antidote(sit)
        self.assertEqual((care.sick(sit), care.antidote(sit), care.remedy(sit)), (False, care.DONE, False))
        with patch.object(care.time, "time", return_value=time.time() + care.TEA_WORKS + 1):
            self.assertTrue(care.sick(sit))

    def test_the_water_is_clean_and_enough(self):
        for held in ({"water": 40, "cholera": 1}, {"water": care.STEEP - 1}, {}):
            with self.subTest(held=held):
                sit = self.ill(left=dict(CUP, liquids=held), items=[HEAD], terrain=[CLEAN], water=300)
                self.assertEqual(care.antidote(sit), [{"do": "boil_water"}])  # not thirsty, she fills and boils it all the same
                self.assertNotIn("cure", goods.memo(sit))
        self.assertIsNone(care.antidote(self.ill(items=[HEAD], known=["herbalism"])))  # nothing to steep it in yet

    def test_the_tea_is_drunk_to_the_last_drop_before_anything_else(self):
        cup = dict(CUP, liquids={"water": 30, water.TEA: 10})
        sit = self.ill(left=cup, health=100, feels="fine", water=300)
        self.assertEqual((care.remedy(sit), care.antidote(sit)), (True, [{"do": "boil_water"}]))
        for held in (cup, dict(cup, liquids={water.TEA: 10})):
            self.assertEqual(water.next_need(self.ill(left=held, terrain=[CLEAN]).observation), ([{"do": "drink_mug", "item": "wood mug"}], "", ""))
        steps, error = autopilot._expand_water({"do": "drink_mug", "item": "wood mug"}, sit.me)
        self.assertEqual((steps, error), ([{"do": "swap_hand"}] + [{"do": "click", "target": SELF, "zone": "mouth"}] * 8, ""))

    def test_she_goes_for_it_where_she_sees_or_remembers_it(self):
        self.assertEqual(said(care.antidote(self.ill(near=[self.patch_of()]))), ["click [0xherb]"])
        self.assertEqual(care.antidote(self.ill(near=[self.patch_of(dx=5)]))[0]["do"], "travel")
        self.assertIsNone(care.antidote(self.ill(near=[self.patch_of(ripe=0)])))
        self.assertEqual(care.antidote(self.ill(box=self.seen())), [{"do": "travel", "x": 90 - scripts.WATER_SEEN, "y": 50}])
        self.assertEqual(care.antidote(self.ill(box=self.seen(), dark=True)), study.LATER)
        self.assertIsNone(care.antidote(self.ill(box=self.seen(x=50 + scripts.WATER_SEEN))))  # picked bare
        self.assertIsNone(care.antidote(self.ill(box=self.seen(x=50 + scripts.KNOWN_WATER + 1))))
        self.assertIsNone(care.antidote(self.ill(box=self.seen(), known=["herbalism"])))  # no vessel to steep it in

    def test_the_places_where_it_grows_are_remembered(self):
        box = memory.CharacterMemory(None)
        box.observe(self.ill(near=[self.patch_of(dx=3, ripe=0), dict(HEAD, ref="[0x1]", item=True, dx=-6, dy=0)]).observation)
        self.assertEqual([(spot["x"], spot["y"]) for spot in box.data["places"]["milk thistle"]], [(53, 50)])

    def test_from_the_middle_ages_on_charcoal_does_it(self):
        learned = dict(known=["herbalism", "apothecary"], era=2)
        self.assertTrue(care.remedy(self.ill(**learned)))
        with patch.object(maker.Works, "get", autospec=True, side_effect=lambda works, key, *rest: care.DONE if works.have(key) else [key]):
            self.assertEqual(care.antidote(self.ill(**learned)), [care.EXTRACTOR])
            self.assertEqual(care.antidote(self.ill(right=KIT, **learned)), [ways.CHARCOAL])
            self.assertEqual(said(care.antidote(self.ill(right=KIT, items=[COAL], **learned))), ["swap_hand", f"take {ways.CHARCOAL}", "swap_hand"])
            coal = dict(COAL, ref="[0xcoal]")
            crumble = care.antidote(self.ill(right=KIT, left=coal, **learned))
            self.assertEqual((said(crumble), crumble[0]["patience"]), (["click [0xcoal]"], care.CRUMBLES))
            sit = self.ill(right=dict(KIT, liquids={"charcoal": 5}), left=coal, **learned)
            self.assertEqual(said(care.antidote(sit)), [f"click {SELF} mouth"])
            self.assertFalse(care.sick(sit))
        self.assertIsNone(care.antidote(self.ill(known=["herbalism"], era=2)))

    def test_a_soiled_kit_is_emptied_first(self):
        # Fifth trial: she had relieved herself where it lay, and it answered "Empty the kit first." some twenty times while the cure stood still.
        learned = dict(known=["herbalism", "apothecary"], era=2, items=[COAL])
        soiled = dict(KIT, liquids={"urine": 5})
        for kit, emptied in ((soiled, True), (dict(KIT, liquids={"charcoal": 2, "urine": 3}), True), (KIT, False), (dict(KIT, liquids={"charcoal": 5}), False)):
            with self.subTest(kit=kit["liquids"]):
                plan = care.antidote(self.ill(right=kit, **learned))
                self.assertEqual(plan[0]["why"] == "empty the extraction kit", emptied)
                self.assertEqual(said(plan)[-3:] == ["intent harm", "use", "intent help"], emptied)

    def test_the_cure_goes_before_her_other_work_and_medicine_is_learned_for_it(self):
        names = lambda sit: [job.name for job in prosperity.jobs(sit)]  # noqa: E731
        self.assertEqual(names(self.ill(left=CUP, items=[HEAD]))[0], "antidote")
        self.assertNotIn("antidote", names(self.ill()))
        with patch.object(study, "chapters", return_value=(["weaving", "apothecary"], [])), patch.object(prosperity, "wells", return_value=[]):
            self.assertEqual(names(self.ill())[0], "chapter:apothecary")
            self.assertNotEqual(names(self.ill(health=100, feels="fine"))[0], "chapter:apothecary")
        box = {"work": {"now": "axe"}}
        self.assertEqual(said(progress.step(self.ill(left=CUP, items=[HEAD], box=box)))[-1], f"click {CUP['ref']}")
        self.assertEqual(box["work"]["now"], "antidote")

    def test_herbs_she_passes_come_along(self):
        well = dict(health=100, feels="fine")
        for kind, plenty in ((care.THISTLES, dict(HEAD, amount=care.HEADS)), (care.PATCH, BANDAGE)):
            with self.subTest(kind=kind):
                near = [self.patch_of(kind)]
                self.assertEqual(said(care.herbs(self.ill(near=near, **well))), ["click [0xherb]"])
                self.assertEqual(prosperity.jobs(self.ill(near=near, **well))[0].name, "herbs")
                self.assertEqual(care.herbs(self.ill(near=near, items=[plenty], **well)), care.DONE)
                for other in (dict(near[0], ripe=0), dict(near[0], dx=care.CLOSE + 1)):
                    self.assertEqual((care.wanted(self.ill(near=[other], **well)), care.herbs(self.ill(near=[other], **well))), ("", care.DONE))


class ShardTests(unittest.TestCase):
    """A step onto a sharp shard costs five health and a fall, and each knapping that goes wrong leaves one: she walked onto her own some eighteen times."""
    CHIP = item("flint shard", ways.SHARD + "/flint", size=1)

    def sight(self, *near, box=None, light=1, **kw):
        box = {} if box is None else box
        box.setdefault("work", {}).setdefault("maker", {}).setdefault("shop", {"at": [50, 50, 1], "dir": [0, 1]})
        sit = situation(look(me(**kw), near, light=light), box)
        sit.kit.ways = WAYS
        return sit

    def test_by_day_she_throws_them_far_from_her_shop(self):
        for sit in (self.sight(lay(self.CHIP, 1, 0)), self.sight(right=self.CHIP), self.sight(items=[self.CHIP])):
            plan = care.sweep(sit)[0]
            throw = next(step for step in plan["steps"] if step["do"] == "throw")
            x, y = (int(number) for number in throw["target"][5:].split(",")[:2])
            self.assertEqual((min(abs(x - 50), abs(y - 50)), y < 50, throw["soft"]), (care.THROW, True, True))  # her lanes lead north from there
            self.assertEqual(plan["steps"][-1], {"do": "equip", "soft": True})  # what could not fly goes into a pocket

    def test_by_night_and_past_a_creature_it_is_only_picked_up(self):
        cow = {"ref": "[0xcow]", "name": "cow", "type": "/mob/living/simple_animal/cow", "mob": True, "stat": 0, "dx": -3, "dy": -3}
        for sit in (self.sight(lay(self.CHIP, 1, 0), light=0.1), self.sight(lay(self.CHIP, 1, 0), cow)):
            self.assertEqual([step["do"] for step in care.sweep(sit)[0]["steps"]][-2:], ["click", "equip"])
        self.assertEqual(care.sweep(self.sight(cow, right=self.CHIP)), "done")  # it is out of her way already

    def test_what_does_not_cut_her_is_let_be(self):
        shoes = {"worn_slots": {"shoes": {"name": "sandals", "type": "/obj/item/clothing/shoes/sandal"}}}
        for sit in (self.sight(), self.sight(lay(self.CHIP, 2, 0)), self.sight(lay(self.CHIP, 1, 0), **shoes), self.sight(lay(FLINT, 1, 0))):
            self.assertEqual(care.sweep(sit), "done")

    def test_she_stops_when_it_does_not_help(self):
        box = {}
        plans = [care.sweep(self.sight(lay(self.CHIP, 1, 0), box=box)) for _ in range(care.SWEEPS + 1)]
        self.assertEqual([plan == "done" for plan in plans], [False] * care.SWEEPS + [True])
        box["work"]["swept"][1] -= care.SWEPT
        box["work"]["maker"].pop("last")  # other work went between
        self.assertNotEqual(care.sweep(self.sight(lay(self.CHIP, 1, 0), box=box)), "done")

    def test_she_never_lays_one_down_at_her_shop(self):
        sit = self.sight(items=[self.CHIP])
        self.assertTrue(maker.works(sit).is_kit(self.CHIP))
        self.assertNotIn(self.CHIP["name"], [row["name"] for row in maker.works(sit).needless()])


class SplintTests(unittest.TestCase):
    def test_a_loose_limb_is_set_and_splinted(self):
        broken = wound("l_leg", 10, 0, broken=1)
        self.assertIsNone(care.splint(hurt(wound())))
        self.assertEqual(care.splint(hurt(wound("l_arm", 5, 0, dislocated=1))), [{"do": "verb", "name": "Undislocate Joint", "choose": "l_arm"}])
        self.assertEqual(care.splint(hurt(broken, right=SPLINT)), [{"skill": "treat", "target": 0}])
        self.assertEqual(said(care.splint(hurt(broken, right=logs(2))))[-1], "craft wooden splint")
        self.assertIsNone(care.splint(hurt(broken, books=False)))
        with patch.object(study, "study", return_value=["book"]) as learned:
            self.assertEqual(care.splint(hurt(broken, known=[], opened=["herbalism"])), ["book"])
        self.assertEqual(learned.call_args.args[1:], ("herbalism",))


if __name__ == "__main__":
    unittest.main()
