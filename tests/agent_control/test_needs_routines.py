"""Offline checks for Ada's need tracking and need-driven routines (tools/agent-control/needs.py and
routines.py) and for the autopilot loop that runs them between the model's decisions. No BYOND runtime."""

import concurrent.futures
import copy
import io
import itertools
import json
import sys
import tempfile
import threading
import time
import types
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "agent-control"))

import autopilot  # noqa: E402
import needs  # noqa: E402
import prerequisites  # noqa: E402
import progress  # noqa: E402
import prosperity  # noqa: E402
import routines  # noqa: E402
import scripts  # noqa: E402
import water  # noqa: E402


def me(**over):
    row = {"ref": "[0xme]", "name": "Ada", "stat": 0, "health": 100, "max_health": 100, "water": 340, "max_water": 350,
           "nutrition": 390, "max_nutrition": 400, "bodytemperature": 310, "bladder": 0, "bowels": 0, "hygiene": 240,
           "stamina": 100, "max_stamina": 100, "left_hand": "empty", "right_hand": "empty", "active_hand": "right",
           "intent": "help", "x": 10, "y": 10, "carried": [], "worn": [], "wounds": []}
    row.update(over)
    return row


RIVER = {"ref": "[0xriver]", "name": "river", "type": "/turf/floor/beach/water/shallow", "dx": 2, "dy": 0, "sickness": 0}
TREE = {"ref": "[0xtree]", "name": "oak tree", "type": "/obj/structure/wild/tree/live_tree", "branches": 2, "dx": 1, "dy": 1}
FIRE = {"ref": "[0xfire]", "name": "campfire", "type": "/obj/structure/oven/fireplace", "lit": False, "fuel": 5, "dx": 1, "dy": 0}


def observe(self_row, nearby=(), terrain=()):
    return {"self": self_row, "nearby": list(nearby), "terrain": list(terrain), "messages": []}


def situation(observation, **kw):
    refs = [observation["self"]["ref"]] + [row["ref"] for row in observation["terrain"] + observation["nearby"]]
    return routines.Situation(observation, refs, autopilot.routine_kit(), **kw), refs


def quiet(**kw):
    """A scheduler with no implicit ladder work, so need routines are tested on their own."""
    scheduler = routines.Routines(**kw)
    scheduler.implicit = False
    return scheduler


class NeedsTests(unittest.TestCase):
    def test_observed_stamina_capacity_includes_diet_and_fitness(self):
        self.assertEqual(needs.read(me(stamina=36, stamina_capacity=72))["energy"], 50.0)
        self.assertEqual(needs.read(me(stamina=36, stamina_capacity=0))["energy"], 36.0)

    def test_depleted_calories_make_room_for_food_a_critical_need(self):
        self.assertLess(needs.read(me(nutrition=240, calorie_reserve="starving"))["hunger"], needs.CRITICAL["hunger"])
        self.assertEqual(needs.read(me(nutrition=400, calorie_reserve="starving"))["hunger"], 100.0)
        self.assertEqual(needs.read(me(nutrition=440, calorie_reserve="nearly spent"))["hunger"], 100.0)
        self.assertEqual(needs.read(me(nutrition=0, calorie_reserve="well stocked"))["hunger"], 0.0)
        self.assertEqual(needs.read(me(nutrition=240))["hunger"], 60.0)
        self.assertNotIn("hunger", needs.read(me(nutrition=None, calorie_reserve="starving")))

    def test_hunger_goes_by_the_energy_stored_in_the_body(self):
        # An empty stomach only spoils the mood; the store is what starves a body, and a full one lasts a day of work.
        level = lambda store, stomach=0: needs.read(me(nutrition=stomach, calories=store, calorie_reserve="healthy"))["hunger"]
        self.assertEqual((level(15000), level(15000, 400), level(15000, 200)), (50.0, 100.0, 75.0))
        self.assertEqual((level(0), level(2000), level(8000, 400)), (0.0, 15.0, 50.0))
        self.assertLess(level(1000, 400), needs.CRITICAL["hunger"])
        for store, stomach, hungry in ((9000, 0, False), (7000, 400, True), (None, 100, True), (None, 300, False)):
            with self.subTest(store=store, stomach=stomach):
                self.assertEqual(needs.hungry(me(nutrition=stomach, calories=store)), hungry)

    def test_a_poor_diet_calls_for_a_meal_while_much_is_in_store(self):
        words = lambda low, word="low": dict(zip(("carbohydrate", "protein", "fat", "vitamins"), [word] * low + ["adequate"] * (4 - low)))  # noqa: E731
        for diet, stomach, hungry in ((words(0), 0, False), (words(2), 0, False), (words(3), 0, True), (words(4, "depleted"), 0, True), (words(4), 100, False), (None, 0, False)):
            with self.subTest(diet=diet, stomach=stomach):
                body = me(nutrition=stomach, calories=10000, diet=diet)
                self.assertEqual((needs.hungry(body), needs.read(body)["hunger"] < needs.CRITICAL["hunger"]), (hungry, False))

    def test_levels_follow_the_players_bars(self):
        levels = needs.read(me(water=175, nutrition=100, bladder=250, hygiene=125, stamina=40))
        self.assertEqual(levels["thirst"], 50.0)
        self.assertEqual(levels["hunger"], 25.0)
        self.assertEqual(levels["relief"], 50.0)
        self.assertEqual(levels["hygiene"], 50.0)
        self.assertEqual(levels["energy"], 40.0)
        self.assertEqual(levels["warmth"], 100.0)
        self.assertEqual(levels["safety"], 100.0)
        self.assertNotIn("social", levels)  # only when the loop knows how long she has been alone

    def test_missing_bars_are_left_out(self):
        levels = needs.read({"ref": "x", "health": 50, "max_health": 100})
        self.assertEqual(set(levels), {"safety", "health"})

    def test_cold_and_heat_both_empty_warmth(self):
        self.assertEqual(needs.warmth_level(310), 100.0)
        self.assertEqual(needs.warmth_level(260), 0.0)
        self.assertEqual(needs.warmth_level(330), 0.0)
        self.assertGreater(needs.warmth_level(290), needs.warmth_level(275))

    def test_bleeding_and_serious_illness_cap_health(self):
        self.assertEqual(needs.health_level(me(wounds=[{"zone": "chest", "bleeding": True, "damage": 20}])), 30.0)
        self.assertEqual(needs.health_level(me(wounds=[{"zone": "chest", "bleeding": True, "damage": 6}])), 80.0)  # it closes by itself
        self.assertEqual(needs.health_level(me(illness={"type": "cholera", "severe": True, "remedy": 0})), 20.0)
        self.assertEqual(needs.health_level(me(illness={"type": "cholera", "severe": True, "remedy": 5})), 50.0)

    def test_urgency_is_quadratic_and_critical_wins(self):
        self.assertEqual(needs.urgency("thirst", 100), 0.0)
        self.assertLess(needs.urgency("thirst", 60), needs.urgency("thirst", 40))
        self.assertGreaterEqual(needs.urgency("thirst", 10), needs.CRITICAL_URGENCY)
        self.assertGreater(needs.urgency("hunger", 50, {"hunger": 2}), needs.urgency("hunger", 50))
        self.assertEqual(needs.urgency("hunger", 50, {"hunger": 0}), 0.0)  # priority 0 mutes a need that is not critical
        self.assertGreaterEqual(needs.urgency("hunger", 5, {"hunger": 0}), needs.CRITICAL_URGENCY)  # but never a critical one

    def test_describe_flags_low_and_critical(self):
        line = needs.describe({"thirst": 10, "hunger": 40, "energy": 90}, {"hygiene": 0.5})
        self.assertIn("thirst 10 CRITICAL", line)
        self.assertIn("hunger 40 low", line)
        self.assertIn("energy 90", line)
        self.assertIn("hygiene x0.5", line)


class RoutineTests(unittest.TestCase):
    def test_thirst_sends_her_to_clean_water_with_a_list_number(self):
        obs = observe(me(water=60), terrain=[RIVER])
        sit, refs = situation(obs)
        choice = quiet().choose(sit)
        self.assertEqual(choice.name, "drink")
        self.assertEqual(choice.plan, [{"do": "drink", "target": 1}])
        # The plan is the model's own vocabulary: the ordinary parser accepts it.
        self.assertEqual(autopilot.parse_plan(choice.answer(), refs), [{"skill": "drink", "target": "[0xriver]"}])

    def test_contented_and_idle_means_the_director_decides(self):
        sit, _ = situation(observe(me()))
        scheduler = quiet()
        self.assertIsNone(scheduler.choose(sit))
        self.assertIn("nothing to do", scheduler.problem)

    def test_a_rest_that_gives_nothing_back_ends(self):
        # Live Gaia 2026-12-29: with scurvy her stamina never came back, and she stood by her well for hours waiting for it.
        box, clock = {}, [1000.0]

        def rests(seconds, stamina):
            clock[0] += seconds
            with mock.patch.object(routines.time, "time", side_effect=lambda: clock[0]):
                return routines.plan_rest(situation(observe(me(stamina=stamina)), box=box)[0]) is not None
        tries = routines.RESTING // 5
        self.assertEqual([rests(5, 20 + turn % 2) for turn in range(tries + 1)], [True] * tries + [False])
        self.assertEqual((rests(5, 20), rests(routines.WEARY - 10, 0)), (False, False))  # she goes on with her day
        self.assertEqual([rests(5, turn // 2) for turn in range(tries * 3)], [True] * tries * 3)  # it comes back slowly
        self.assertTrue(rests(5, 3))  # a run took it from her
        self.assertEqual([rests(5, 3) for _ in range(tries)], [True] * (tries - 1) + [False])
        self.assertTrue(rests(routines.WEARY, 3))
        self.assertTrue(rests(routines.RESTING * 9, 3))  # what she did meanwhile was no rest
        self.assertFalse(rests(5, 90))

    def test_relieve_uses_the_players_emote_verbs(self):
        sit, _ = situation(observe(me(bladder=420)))
        self.assertEqual(quiet().choose(sit).plan, [{"do": "verb", "name": "pee"}])
        sit, _ = situation(observe(me(bowels=470, bladder=420)))
        self.assertEqual(quiet().choose(sit).plan, [{"do": "verb", "name": "poop"}])

    def test_nothing_beside_a_strong_predator_is_worth_going_for(self):
        near = {"ref": "[0x1]", "name": "tree", "branches": 2, "dx": 3, "dy": 0}
        far = {"ref": "[0x2]", "name": "tree", "branches": 2, "dx": -6, "dy": 0}
        beast = {"ref": "[0x3]", "name": "alligator", "type": "/mob/living/simple_animal/hostile/alligator", "mob": True, "stat": 0, "dx": 7, "dy": 2}
        tree = lambda row: "branches" in row  # noqa: E731
        self.assertEqual(situation(observe(me(), nearby=[near, far, beast]))[0].nearest(tree)["ref"], "[0x2]")
        for harmless in (dict(beast, stat=2), dict(beast, name="deer", type="/mob/living/simple_animal/deer")):
            self.assertEqual(situation(observe(me(), nearby=[near, far, harmless]))[0].nearest(tree)["ref"], "[0x1]")

    def test_eats_cooked_food_but_raw_only_when_starving(self):
        roasted = me(nutrition=120, left_hand={"ref": "[0xm]", "name": "roasted meat"})
        self.assertEqual(quiet().choose(situation(observe(roasted))[0]).name, "eat")
        raw = me(nutrition=120, left_hand={"ref": "[0xm]", "name": "raw meat"})
        fire_first = quiet().choose(situation(observe(raw))[0])  # nothing to cook on: she sets about a campfire
        self.assertEqual((fire_first.name, fire_first.plan), ("cook", [{"do": "explore", "dir": "north"}]))
        full = me(nutrition=400, left_hand={"ref": "[0xm]", "name": "raw meat"})
        self.assertIsNone(quiet().choose(situation(observe(full))[0]))
        ordered = quiet()
        ordered.order = {"script": "hunt", "times": 30}  # the hunt is done with the meat in hand, and she is still hungry
        self.assertEqual((ordered.choose(situation(observe(raw))[0]).name, ordered.problem), ("cook", ""))
        starving = me(nutrition=40, left_hand={"ref": "[0xm]", "name": "raw meat"})
        self.assertEqual(quiet().choose(situation(observe(starving))[0]).name, "eat")

    def test_cooks_raw_meat_then_lights_the_fire(self):
        scheduler, box = quiet(), {}
        hungry = me(nutrition=150, left_hand={"ref": "[0xm]", "name": "raw meat"})
        choice = scheduler.choose(situation(observe(hungry, nearby=[FIRE]), box=box)[0])
        self.assertEqual((choice.name, choice.plan), ("cook", [{"do": "cook", "target": 1}]))
        scheduler.record(choice, "click ok (put the meat in)")
        choice = scheduler.choose(situation(observe(me(nutrition=150), nearby=[FIRE]), box=box)[0])
        self.assertEqual((choice.name, choice.plan), ("cook", [{"do": "light_fire", "target": 1}]))
        roasted = {"ref": "[0xr]", "name": "roasted meat", "item": True, "dx": 1, "dy": 1}
        choice = quiet().choose(situation(observe(me(nutrition=150), nearby=[FIRE, roasted]))[0])
        self.assertEqual(choice.plan, [{"do": "pick_up", "target": 2}])

    def test_she_waits_by_food_on_the_fire(self):
        scheduler, box, burning = quiet(), {}, dict(FIRE, lit=True)

        def turn(actor):
            choice = scheduler.choose(situation(observe(actor, nearby=[burning]), box=box)[0])
            scheduler.record(choice, "ok")
            return choice.name, choice.plan[0]["do"]

        self.assertEqual(turn(me(nutrition=150, left_hand={"ref": "[0xm]", "name": "raw meat"})), ("cook", "cook"))
        waits = [turn(me(nutrition=150)) for _ in range(progress.COOKING_LOOKS)]
        self.assertEqual(waits, [("cook", "wait")] * progress.COOKING_LOOKS)
        self.assertEqual(turn(me(nutrition=150))[0], "hunt")  # it is gone or never cooks

    def test_the_waiting_ends_once_she_takes_the_food_off(self):
        scheduler, box, burning = quiet(), {"work": {"cooking": 3}}, dict(FIRE, lit=1)
        roasted = {"ref": "[0xr]", "name": "roasted meat", "item": True, "dx": 1, "dy": 1}
        choice = scheduler.choose(situation(observe(me(nutrition=150), nearby=[burning, roasted]), box=box)[0])
        self.assertEqual(choice.plan, [{"do": "pick_up", "target": 2}])
        scheduler.record(choice, "ok")
        self.assertEqual(scheduler.choose(situation(observe(me(nutrition=150), nearby=[burning]), box=box)[0]).name, "hunt")

    def test_food_goes_on_the_fire_that_burns(self):
        nearer = dict(FIRE, ref="[0xf1]", dx=0, dy=1, lit=0)
        choice = quiet().choose(situation(observe(me(nutrition=150, left_hand={"ref": "[0xm]", "name": "raw meat"}), nearby=[nearer, dict(FIRE, lit=1)]))[0])
        self.assertEqual(choice.plan, [{"do": "cook", "target": 2}])

    def test_she_goes_back_once_to_a_fire_that_burned_up(self):
        scheduler, box = quiet(), {"work": {"cooking": 2}, "prosperity": {"things": {"campfire": [30, 10, 1]}}}

        def turn(x):
            choice = scheduler.choose(situation(observe(me(nutrition=150, x=x, z=1)), box=box)[0])
            scheduler.record(choice, "ok")
            return choice.name

        self.assertEqual([turn(10), turn(28), turn(10)], ["cook", "hunt", "hunt"])

    def test_a_need_that_cannot_be_met_is_left_alone_for_a_while(self):
        scheduler, thirsty = quiet(), observe(me(water=60), terrain=[RIVER])
        now = time.monotonic()

        def turn(result="failed", later=0):
            with mock.patch.object(routines.time, "monotonic", return_value=now + later):
                choice = scheduler.choose(situation(thirsty)[0])
                if choice:
                    scheduler.record(choice, result)
            return choice and choice.name

        def dropped():
            names = [turn() for _ in range(routines.FAIL_LIMIT)]
            self.assertIn("the drink routine failed", scheduler.problem)
            scheduler.directed("{}")
            return names

        dropped()
        self.assertEqual(turn("ok"), "drink")  # it worked in between, so the count starts again
        dropped()
        self.assertEqual(dropped(), ["drink"] * routines.FAIL_LIMIT)
        self.assertIsNone(turn())
        self.assertEqual(turn(later=routines.NEED_REST + 1), "drink")

    def test_standing_order_repeats_a_skill_until_done(self):
        scheduler = quiet()
        scheduler.directed(json.dumps({"plan": [], "routine": {"skill": "chop", "times": 2}}))
        sit, _ = situation(observe(me(), nearby=[TREE]))
        choice = scheduler.choose(sit)
        self.assertEqual((choice.name, choice.plan), ("work: chop", [{"do": "chop", "target": 1}]))
        scheduler.record(choice, "click ok (chopped)")
        self.assertEqual(scheduler.order["times"], 1)
        scheduler.record(choice, "click ok (chopped)")
        self.assertIsNone(scheduler.order)
        self.assertIn("is done", scheduler.problem)
        self.assertEqual(scheduler.director_reason(sit), scheduler.problem)

    def test_work_yields_only_to_pressing_needs(self):
        scheduler = quiet()
        scheduler.directed(json.dumps({"routine": {"skill": "chop", "times": 9}}))
        mild = situation(observe(me(water=230), nearby=[TREE], terrain=[RIVER]))[0]
        self.assertEqual(scheduler.choose(mild).name, "work: chop")
        parched = situation(observe(me(water=50), nearby=[TREE], terrain=[RIVER]))[0]
        self.assertEqual(scheduler.choose(parched).name, "drink")

    def test_director_priorities_reorder_needs(self):
        obs = observe(me(water=200, bladder=220), terrain=[RIVER])
        scheduler = quiet()
        self.assertEqual(scheduler.choose(situation(obs)[0]).name, "drink")
        scheduler.directed(json.dumps({"priorities": {"relief": 3, "thirst": 0.5, "bogus": 2}}))
        self.assertNotIn("bogus", scheduler.priorities)
        self.assertEqual(scheduler.choose(situation(obs)[0]).name, "relieve")

    def test_order_with_nothing_to_work_on_goes_back_to_the_director(self):
        scheduler = quiet()
        scheduler.directed(json.dumps({"routine": {"skill": "chop", "times": 3}}))
        self.assertIsNone(scheduler.choose(situation(observe(me()))[0]))
        self.assertIn("nothing to work on", scheduler.problem)
        self.assertIsNone(scheduler.order)

    def test_repeated_failure_drops_the_routine(self):
        scheduler = quiet()
        sit = situation(observe(me(water=60), terrain=[RIVER]))[0]
        choice = scheduler.choose(sit)
        scheduler.record(choice, "go failed (blocked)")
        scheduler.record(choice, "go failed (blocked)")
        self.assertIn("failed 2 times", scheduler.problem)
        self.assertIsNone(scheduler.choose(sit))  # drink is benched until the director has looked
        scheduler.directed("{}")
        self.assertEqual(scheduler.choose(sit).name, "drink")

    def test_a_craft_the_game_refused_counts_as_a_failure(self):
        scheduler, warm = quiet(), routines.Choice("warm up", [], 1.0, "warmth")
        for _ in range(2):
            scheduler.record(warm, "craft ok (done)")  # what the queue says, whether anything was made or not
            self.assertEqual(scheduler.problem, "")
            scheduler.refused()
        self.assertIn("the game refused the craft", scheduler.problem)
        scheduler, work = quiet(), routines.Choice("work: make a stool", [], 0.3, "work")
        for turn in range(1, routines.STUCK_LIMIT + 1):
            scheduler.record(work, "craft ok (done)")
            scheduler.refused()
            self.assertEqual(scheduler.fruitless, turn)
        scheduler.refused()  # told twice, counted once
        self.assertEqual(scheduler.fruitless, routines.STUCK_LIMIT)
        scheduler.record(work, "craft ok (done)")
        self.assertEqual((scheduler.fruitless, scheduler.failures["work"]), (0, 0))

    def test_project_in_memory_is_an_implicit_order(self):
        sit = situation(observe(me()), box={"project": {"name": "hut"}})[0]
        self.assertEqual(routines.Routines().choose(sit).plan, [{"do": "build_next"}])
        sit = situation(observe(me()), box={"leather": "belt"})[0]
        self.assertEqual(routines.Routines().choose(sit).plan, [{"do": "leather_next", "make": "belt"}])

    def test_an_order_carried_out_gives_way_to_her_own_work(self):
        armed = me(right_hand={"ref": "[0xaxe]", "name": "flint axe"})
        sit = situation(observe(armed, nearby=[TREE]))[0]
        scheduler = routines.Routines()
        scheduler.order = {"script": "axe", "times": 30}
        self.assertEqual(scheduler.choose(sit).name, "work: make campfire")
        self.assertEqual((scheduler.order, scheduler.problem), (None, ""))
        self.assertIn("done already", scheduler.directed(json.dumps({"routine": {"script": "axe"}}), sit))
        self.assertIsNone(scheduler.order)
        self.assertIn("make wood", scheduler.directed(json.dumps({"routine": {"script": "wood", "logs": 6}}), sit))
        self.assertEqual(scheduler.adopt_text_plan(json.dumps({"plan": [{"do": "intent", "intent": "harm"}], "note": "Make a campfire"}), sit), "make campfire (30 more)")
        self.assertEqual(scheduler.adopt_text_plan(json.dumps({"plan": [{"do": "chop", "target": 1}], "note": "Make a campfire"}), sit), "")

    def test_director_triggers(self):
        scheduler = routines.Routines(director_every=2)
        sit = situation(observe(me()))[0]
        self.assertEqual(scheduler.director_reason(sit), "first look")
        scheduler.directed("{}")
        self.assertEqual(scheduler.director_reason(sit), "")
        self.assertEqual(scheduler.director_reason(sit, talk="Bob says hi"), "someone is talking")
        self.assertEqual(scheduler.director_reason(sit, alarm="DANGER"), "danger")
        self.assertEqual(scheduler.director_reason(sit, prompted=True), "a question is open")
        choice = routines.Choice("drink", [], 1.0, "thirst")
        scheduler.record(choice, "ok")
        scheduler.record(choice, "ok")
        self.assertEqual(scheduler.director_reason(sit), "time to review")
        self.assertEqual(routines.Routines(enabled=False).director_reason(sit), "routines off")

    def test_lonely_with_company_asks_the_director(self):
        scheduler = routines.Routines()
        scheduler.directed("{}")
        bob = {"ref": "[0xbob]", "name": "Bob", "mob": True, "type": "/mob/living/human", "stat": 0, "dx": 2, "dy": 0}
        sit = situation(observe(me(), nearby=[bob]), social_age=3600)[0]
        self.assertEqual(scheduler.director_reason(sit), "lonely, and someone is near")

    def test_parse_order(self):
        self.assertEqual(routines.parse_order({"skill": "Mine", "times": 500, "word": "ore"}), {"times": 40, "skill": "mine", "word": "ore"})
        self.assertEqual(routines.parse_order("build_next"), {"times": 5, "do": "build_next"})
        self.assertEqual(routines.parse_order("none"), "none")
        self.assertIsNone(routines.parse_order({"do": "attack_everyone"}))

    def test_report_tells_the_director_what_ran(self):
        scheduler = routines.Routines()
        sit = situation(observe(me(water=60), terrain=[RIVER]))[0]
        scheduler.record(scheduler.choose(sit), "drink ok (you drink)")
        report = scheduler.report(sit)
        self.assertIn("NEEDS (0 empty, 100 full): ", report)
        self.assertIn("ROUTINE: none", report)
        self.assertIn("drink: drink ok", report)


ROCK = {"ref": "[0xrock]", "name": "rock", "type": "/obj/covers/rock", "dx": 1, "dy": 0}
GRASS = {"ref": "[0xgrass]", "name": "tall grass", "type": "/obj/structure/wild/tallgrass", "dx": 0, "dy": 1}
DEER = {"ref": "[0xdeer]", "name": "deer", "mob": True, "type": "/mob/living/simple_animal/deer", "stat": 0, "dx": 3, "dy": 0}
WOLF = {"ref": "[0xwolf]", "name": "wolf", "mob": True, "type": "/mob/living/simple_animal/hostile/wolf", "stat": 0, "dx": 2, "dy": 0}


def holding(*names, items=None, **kw):
    hands = {"left_hand": "empty", "right_hand": "empty"}
    for slot, name in zip(("right_hand", "left_hand"), names):
        hands[slot] = {"ref": f"[0x{slot}]", "name": name}
    return me(items=items or [], **hands, **kw)


def next_step(script, self_row, nearby=()):
    sit, _ = situation(observe(self_row, nearby=nearby))
    return script(sit)


class ScriptTests(unittest.TestCase):
    def test_flint_searches_then_sharpens(self):
        self.assertEqual(next_step(scripts.flint, holding(), [ROCK]), [{"do": "find_flint", "target": "[0xrock]"}])
        self.assertEqual(next_step(scripts.flint, holding("flint"), [ROCK]), [{"do": "sharpen_flint", "target": "[0xrock]"}])
        self.assertEqual(next_step(scripts.flint, holding("sharpened flint"), [ROCK]), scripts.DONE)
        self.assertEqual(next_step(scripts.flint, holding()), [{"do": "explore", "dir": "north"}])

    def test_spear_builds_on_flint_and_a_stick(self):
        branch = {"ref": "[0xbr]", "name": "branch", "item": True, "branch": "leafy", "dx": 1, "dy": 0}
        self.assertEqual(next_step(scripts.spear, holding(), [ROCK, TREE]), [{"do": "find_flint", "target": "[0xrock]"}])
        self.assertEqual(next_step(scripts.spear, holding("sharpened flint"), [TREE]), [{"do": "break_branch", "target": "[0xtree]"}])
        self.assertEqual(next_step(scripts.spear, holding("sharpened flint"), [TREE, branch]), [{"do": "pick_leaves", "target": "[0xbr]"}])
        self.assertEqual(next_step(scripts.spear, holding("sharpened flint", "stick")), [{"do": "sharpen_stick", "target": 0}])
        self.assertEqual(next_step(scripts.spear, holding("sharpened stick")), scripts.DONE)

    def test_axe_twists_two_cuttings_then_binds(self):
        kit = ("sharpened flint", "sharpened stick")
        self.assertEqual(next_step(scripts.axe, holding(*kit), [GRASS]), [{"do": "cut_grass", "target": "[0xgrass]"}])
        one = holding(*kit, items=[{"name": "grass cuttings", "amount": 1}])
        self.assertEqual(next_step(scripts.axe, one, [GRASS]), [{"do": "cut_grass", "target": "[0xgrass]"}])
        two = holding(*kit, items=[{"name": "grass cuttings", "amount": 2}])
        self.assertEqual(next_step(scripts.axe, two, [GRASS]), [{"do": "twist_twine", "target": 0}])
        bound = holding(*kit)
        bound["carried"] = ["crude twine (pocket)"]
        self.assertEqual(next_step(scripts.axe, bound), [{"do": "bind_axe", "target": 0}])
        self.assertEqual(next_step(scripts.axe, holding("flint axe")), scripts.DONE)

    def test_wood_and_campfire(self):
        self.assertEqual(next_step(scripts.campfire, holding("flint axe"), [TREE]), [{"do": "chop", "target": "[0xtree]"}])
        logs = holding("flint axe", items=[{"name": "wood log", "amount": 4}])
        self.assertEqual(next_step(scripts.campfire, logs, [TREE]), [{"do": "craft", "recipe": "campfire", "material": "wood log"}])
        self.assertEqual(next_step(scripts.campfire, holding("flint axe"), [FIRE]), scripts.DONE)

    def test_hunt_kills_prey_not_predators_then_butchers(self):
        armed = holding("sharpened stick", "sharpened flint")
        self.assertEqual(next_step(scripts.hunt, armed, [DEER, WOLF]), [{"do": "attack", "target": "[0xdeer]"}])
        self.assertEqual(next_step(scripts.hunt, armed, [WOLF]), [{"do": "explore", "dir": "north"}])
        dead = dict(DEER, stat=2)
        self.assertEqual(next_step(scripts.hunt, armed, [dead]), [{"do": "butcher", "target": "[0xdeer]"}])
        self.assertEqual(next_step(scripts.hunt, holding("flint hatchet"), [dead]), [{"do": "butcher", "target": "[0xdeer]"}])  # binding it used the flint up
        self.assertEqual(next_step(scripts.hunt, holding("raw meat")), scripts.DONE)

    def test_only_wild_game_is_hunted(self):
        armed = holding("sharpened stick", "sharpened flint")
        animal = lambda kind, **kw: dict(DEER, ref="[0xit]", name=kind, type="/mob/living/simple_animal/" + kind, **kw)  # noqa: E731
        hunted = lambda row: next_step(scripts.hunt, armed, [row])[0]["do"] == "attack"  # noqa: E731
        kept = ("horse/black", "goat/female", "sheep", "cattle/cow", "pig_gilt", "camel", "chicken", "turkey_m")
        for kind in kept:
            self.assertEqual([hunted(animal(kind, kept=0)), hunted(animal(kind, kept=1)), hunted(animal(kind))], [True, False, False], kind)  # an older game does not say
        for kind in ("deer/male", "rabbit", "bison", "pigeon", "frog"):
            self.assertEqual([hunted(animal(kind, kept=0)), hunted(animal(kind, kept=1)), hunted(animal(kind))], [True, False, True], kind)
        # People, traders and pets are simple animals to the game too.
        for kind in ("society_pilgrim", "npc_vendor", "civilian", "wizard", "pet/cat", "heteromorph_form"):
            self.assertFalse(hunted(animal(kind, kept=0)), kind)
        for kind, game in (("deer", True), ("hostile/wolf", True), ("hostile/human/nomad_raider", False), ("society_pilgrim", False)):
            self.assertEqual(next_step(scripts.hunt, armed, [animal(kind, stat=2)])[0]["do"] == "butcher", game, kind)
        self.assertIn("horse dx=3 dy=0 (somebody's animal)", autopilot.summarize(observe(armed, nearby=[dict(animal("horse", kept=1))]))[0])

    def test_a_poisonous_frog_is_left_alone_dead_or_alive(self):
        # A trial climb of 2026-12-29: she roasted the meat of one, ate it all and was dead within the hour. Roasting takes no cyanide out of it.
        armed = holding("sharpened stick", "sharpened flint")
        frog = {"ref": "[0xfrog]", "name": "poisonous frog", "mob": True, "type": "/mob/living/simple_animal/frog/poisonous", "stat": 0, "dx": 1, "dy": 0}
        meat = {"ref": "[0xmeat]", "name": "poisonous frog meat", "item": True, "dx": 1, "dy": 0}
        self.assertEqual(next_step(scripts.hunt, armed, [frog, DEER]), [{"do": "attack", "target": "[0xdeer]"}])
        for row in (frog, dict(frog, stat=2), meat, dict(meat, name="roasted poisonous frog meat")):
            self.assertEqual(next_step(scripts.hunt, armed, [row]), [{"do": "explore", "dir": "north"}], row["name"])
        self.assertIsNone(routines.plan_eat(situation(observe(holding("roasted poisonous frog meat")))[0]))
        self.assertEqual([autopilot._is_food(name) for name in ("frog meat", "roasted meat", "potato", "death cap", "green potato", "Poisonous Frog Meat")], [True] * 3 + [False] * 3)

    def test_what_is_only_named_like_food_is_none(self):
        # A trial climb of 2026-12-29: she put frog eggs into the woven basket in her room, took it for an oven, and waited for them to roast.
        names = ("berries", "amar berries", "nightshade berries", "frog eggs", "berry seeds", "meat knife", "fishing rod", "pegged wooden stool", "black tricorne", "turkey egg")
        self.assertEqual([name for name in names if autopilot._is_food(name)], ["berries", "turkey egg"])
        basket = {"ref": "[0xbasket]", "name": "woven basket", "type": "/obj/structure/storage_container/basket", "dx": 1, "dy": 0}
        self.assertEqual([water.is_fire(dict(basket, name=name)) for name in ("woven basket", "woven strip wood floor", "Oven", "cast iron stove", "campfire")], [False] * 2 + [True] * 3)
        self.assertFalse(water.is_fire(dict(FIRE, item=True)))
        self.assertNotEqual(next_step(scripts.cook, holding("raw meat"), [basket]), [{"do": "cook", "target": "[0xbasket]"}])

    def test_raw_meat_is_fetched_once_there_is_a_fire(self):
        meat = {"ref": "[0xmeat]", "name": "raw meat", "item": True, "dx": 2, "dy": 0}
        armed = dict(holding("flint axe"), z=1)
        sit = situation(observe(armed, nearby=[meat, TREE]))[0]
        self.assertEqual(scripts.hunt(sit), [{"do": "chop", "target": "[0xtree]"}])  # she would only lay it down again
        self.assertEqual(sit.box["work"]["meat"][:3], [12, 10, 1])
        logs = situation(observe(dict(armed, items=[{"name": "wood log", "amount": 4}])), box=sit.box)[0]
        self.assertEqual(scripts.hunt(logs), [{"do": "craft", "recipe": "campfire", "material": "wood log"}])
        lit = situation(observe(dict(armed, x=20), nearby=[FIRE]), box=sit.box)[0]
        self.assertEqual(scripts.hunt(lit)[0]["do"], "travel")  # back to where it lies
        there = situation(observe(armed, nearby=[meat, FIRE]), box=sit.box)[0]
        self.assertEqual(scripts.hunt(there), [{"do": "pick_up", "target": "[0xmeat]"}])
        self.assertNotIn("meat", sit.box["work"])
        self.assertEqual(next_step(scripts.hunt, armed, [dict(meat, name="cooked meat")]), [{"do": "pick_up", "target": "[0xmeat]"}])

    def test_raw_food_is_not_picked_up_for_a_fire_that_has_burnt_out(self):
        """She took mushrooms and logs up in turns for minutes: the food for the fire she remembered, the logs for a new one."""
        food = {"ref": "[0xfood]", "name": "raw mushrooms", "item": True, "dx": 1, "dy": 0}
        logs = {"ref": "[0xlogs]", "name": "wood logs", "item": True, "amount": 4, "dx": 1, "dy": 1}
        for left, step in ((-1, {"do": "pick_up", "target": "[0xlogs]"}), (600, {"do": "pick_up", "target": "[0xfood]"})):
            with self.subTest(left=left):
                box = {"prosperity": {"things": {"campfire": [30, 10, 1]}}, "sites": {"fire:30,10,1": {"estimate_until": time.time() + left}}}
                sit = situation(observe(dict(holding("flint axe"), z=1), nearby=[food, logs]), box=box)[0]
                self.assertEqual(scripts.fetch_meat(sit), [step])

    def test_two_full_hands_make_room_for_the_flint_they_look_for(self):
        unlearned = {"recipe_gates": {"sharpen_flint": False}}  # without Stone Arms one flint is struck with another
        full = dict(holding("flint", "raw meat"), **unlearned)
        self.assertEqual(next_step(scripts.flint, full, [ROCK]), [{"do": "swap_hand"}, {"do": "drop"}])
        self.assertEqual(next_step(scripts.flint, dict(holding("raw meat", "flint"), **unlearned), [ROCK]), [{"do": "drop"}])
        self.assertEqual(next_step(scripts.flint, full, [dict(ROCK, dx=4)]), [{"do": "go", "target": "[0xrock]"}])
        dressed = dict(full, worn_slots={"uniform": {"name": "loincloth"}, "l_store": None, "r_store": None})
        self.assertEqual(next_step(scripts.flint, dressed, [ROCK]), [{"do": "equip", "material": "flint"}])

    def test_hunger_gathers_wild_food_first(self):
        garlic = {"ref": "[0xga]", "name": "wild garlic", "type": "/obj/structure/wild/forage/wild_garlic", "dx": 2, "dy": 0, "ripe": True}
        armed = holding("sharpened stick", "sharpened flint")
        self.assertEqual(next_step(scripts.hunt, armed, [DEER, garlic]), [{"do": "forage", "target": "[0xga]"}])
        self.assertEqual(next_step(scripts.hunt, armed, [DEER, dict(garlic, ripe=False)]), [{"do": "attack", "target": "[0xdeer]"}])
        ground = observe(armed)
        ground["here"] = {"type": "/turf/floor/grass", "forage": True}
        self.assertEqual(scripts.hunt(situation(ground)[0]), [{"do": "verb", "name": "Forage For", "text": "food"}])
        # Meat brings no vitamins: without greens she got scurvy on Gaia.
        for vitamins, plan in (("adequate", {"do": "attack", "target": "[0xdeer]"}), ("depleted", {"do": "verb", "name": "Forage For", "text": "food"})):
            sight = observe(dict(armed, diet={"vitamins": vitamins}), nearby=[DEER])
            sight["here"] = {"type": "/turf/floor/grass", "forage": True}
            self.assertEqual(scripts.hunt(situation(sight)[0]), [plan])
            sight["here"].pop("forage")
            self.assertEqual(scripts.hunt(situation(sight)[0]), [{"do": "attack", "target": "[0xdeer]"}])
        self.assertEqual(next_step(scripts.hunt, holding("wild garlic")), scripts.DONE)

    def test_water_fetches_what_boiling_lacks(self):
        unclean = [RIVER]
        thirsty = lambda *names, items=None: dict(holding(*names, items=items), water=140)
        sit = lambda row, nearby=(): situation(observe(row, nearby=nearby, terrain=unclean))[0]
        # No mug and no log: the wood chain, which starts with flint for an axe.
        self.assertEqual(scripts.water(sit(thirsty(), [ROCK, TREE])), [{"do": "find_flint", "target": "[0xrock]"}])
        self.assertEqual(scripts.water(sit(thirsty("flint axe"), [TREE])), [{"do": "chop", "target": "[0xtree]"}])
        # A log in hand: the mug is crafted by the boil_water steps.
        logs = thirsty("flint axe", items=[{"name": "wood log", "amount": 1}])
        self.assertEqual(scripts.water(sit(logs, [TREE])), [{"do": "boil_water"}])
        # Water in the mug but no campfire: the campfire chain.
        mug = thirsty("flint axe", items=[{"name": "wood mug", "liquids": {"water": 20, "cholera": 1}}])
        self.assertEqual(scripts.water(sit(mug, [TREE])), [{"do": "chop", "target": "[0xtree]"}])
        # No stove takes the hot stone, and a woven basket is no oven: with one beside her she asked for the boiling over and over.
        for name in ("potbelly stove", "woven basket"):
            beside = {"ref": "[0xbeside]", "name": name, "type": "/obj/structure/oven", "dx": 1, "dy": 0}
            self.assertEqual(scripts.water(sit(mug, [TREE, beside])), [{"do": "chop", "target": "[0xtree]"}])
        # A lit fire but no stone block: sift soil for one, standing on dirt.
        lit = dict(FIRE, lit=True)
        on_dirt = situation(dict(observe(mug, nearby=[lit], terrain=unclean), here={"turf": "dirt", "type": "/turf/floor/dirt"}))[0]
        self.assertEqual(scripts.water(on_dirt), [scripts.SIFT_STONE])
        # A stone at her feet is taken first: sifted ones fall there, and she went on sifting for another.
        pile = {"ref": "[0xpile]", "name": "stone blocks", "item": True, "amount": 6, "dx": 0, "dy": 0}
        on_dirt = situation(dict(observe(mug, nearby=[lit, pile], terrain=unclean), here={"turf": "dirt", "type": "/turf/floor/dirt"}))[0]
        self.assertEqual(scripts.water(on_dirt), [{"do": "pick_up", "target": "[0xpile]"}])
        # The stone lies on the fire: a tool's bare handle moves it as well as a stick does.
        handle = {"ref": "[0xhandle]", "name": "wood handle", "item": True, "dx": -2, "dy": 0}
        hot = [lit, dict(pile, dx=lit["dx"], dy=lit["dy"])]
        self.assertEqual(scripts.water(sit(mug, hot + [handle])), [{"do": "pick_up", "target": "[0xhandle]"}])
        self.assertEqual(scripts.water(sit(mug, hot + [TREE])), [{"do": "break_branch", "target": "[0xtree]"}])
        held = thirsty("flint axe", "wood handle", items=[{"name": "wood mug", "liquids": {"water": 20, "cholera": 1}}])
        self.assertEqual(scripts.water(sit(held, hot)), [{"do": "boil_water"}])
        self.assertEqual(scripts.water(sit(dict(holding(), water=340))), scripts.DONE)
        self.assertEqual(scripts.name_of("drink"), "water")

    def test_what_the_boiling_lacks_is_brought_before_she_walks_back_to_her_fire(self):
        # Live Gaia 2026-12-28: at the fire she lacked a stone and went to look for one, away from it she lacked the fire and went back, until she had no water left.
        body = lambda x, *kept: dict(holding(items=[{"name": "wood mug", "liquids": {"water": 38, "cholera": 1}}]), carried=[*kept], x=x, y=10, z=2, water=140, max_water=500)  # noqa: E731
        box = {"prosperity": {"things": {"campfire": [12, 10, 2]}}}
        dirt = {"turf": "dirt", "type": "/turf/floor/dirt"}
        turn = lambda row, near=(), here=None: scripts.water(situation(dict(observe(row, nearby=near), here=here or {"type": "/turf/floor/grass"}), box=box)[0])  # noqa: E731
        fire = dict(FIRE, lit=True)
        looks = [turn(body(10), [fire])[0]["do"]] + [turn(body(x))[0]["do"] for x in (20, 30)]
        self.assertEqual(looks, ["explore"] * 3)
        self.assertEqual(turn(body(30), here=dirt), [scripts.SIFT_STONE])
        self.assertEqual(turn(body(30, "stone blocks (basket)")), [{"do": "travel", "x": 13, "y": 10}])
        self.assertNotIn("fetching", box["work"])
        self.assertEqual(turn(body(30)), [{"do": "travel", "x": 13, "y": 10}])  # nothing is asked for until the fire shows it

    def test_sifting_walks_onto_dirt_or_sand_first(self):
        # Sifting on grass only says "Stand on uncovered, non-mineable dirt or sand": she looped on it until she starved.
        grass = {"turf": "grass", "type": "/turf/floor/grass"}
        far = {"ref": "turf:14,10,2", "name": "dirt", "type": "/turf/floor/dirt", "dx": 4, "dy": 0}
        next_to = {"ref": "turf:9,11,2", "name": "sand", "type": "/turf/floor/beach/sand", "dx": -1, "dy": 1}
        snowy = {"ref": "turf:10,11,2", "name": "dirt", "type": "/turf/floor/dirt", "dx": 0, "dy": 1, "snow": True}
        cave = {"ref": "turf:11,10,2", "name": "dirt", "type": "/turf/floor/dirt/underground", "dx": 1, "dy": 0}
        sit = lambda here, terrain: situation(dict(observe(me(), terrain=terrain), here=here))[0]
        self.assertEqual(scripts.sift_stone(sit({"type": "/turf/floor/beach/sand"}, [])), [scripts.SIFT_STONE])
        self.assertEqual(scripts.sift_stone(sit(grass, [far, snowy, cave])), [{"do": "go", "target": "turf:14,10,2", "reach": 0}])
        self.assertEqual(scripts.sift_stone(sit(grass, [far, next_to])), [{"do": "move", "dir": "northwest"}])
        self.assertEqual(scripts.sift_stone(sit(grass, [snowy, cave])), [{"do": "explore", "dir": "north"}])
        self.assertEqual(scripts.gather(sit(grass, [far]), "gather stone blocks"), [{"do": "go", "target": "turf:14,10,2", "reach": 0}])

    def test_drink_routine_uses_the_water_script(self):
        sit, _ = situation(observe(dict(holding(), water=140), nearby=[ROCK], terrain=[dict(RIVER, sickness=1)]))
        choice = quiet().choose(sit)
        self.assertEqual((choice.name, choice.plan), ("drink", [{"do": "find_flint", "target": 2}]))

    def test_plain_sentences_name_scripts(self):
        self.assertEqual(scripts.from_text("Chop tree for wood logs"), "wood")
        self.assertEqual(scripts.from_text("Find water"), "water")
        self.assertEqual(scripts.from_text("Craft wood mug"), "water")
        self.assertEqual(scripts.from_text("Hunt a deer for meat"), "hunt")
        self.assertEqual(scripts.from_text("Make a flint axe"), "axe")
        self.assertEqual(scripts.from_text("Mine with a pickaxe"), "")
        self.assertEqual(scripts.from_text("Gather leaf bundles for thatch roofing"), "leaves")
        self.assertEqual(scripts.from_text("Say hello to the traveller"), "")
        scheduler = routines.Routines()
        self.assertEqual(scheduler.adopt_text_plan(json.dumps({"plan": ["Say hello", "Build a campfire"]})), "make campfire (30 more)")
        self.assertEqual(scheduler.order["script"], "campfire")
        # An explicit routine from the director wins over its sentences.
        self.assertEqual(scheduler.adopt_text_plan(json.dumps({"plan": ["Find water"], "routine": "none"})), "")

    def test_leaves_script(self):
        branch = {"ref": "[0xbr]", "name": "branch", "item": True, "branch": "leafy", "dx": 1, "dy": 0}
        self.assertEqual(next_step(scripts.leaves, holding(), [TREE]), [{"do": "break_branch", "target": "[0xtree]"}])
        self.assertEqual(next_step(scripts.leaves, holding(), [TREE, branch]), [{"do": "pick_leaves", "target": "[0xbr]"}])
        self.assertEqual(next_step(scripts.leaves, holding(items=[{"name": "leaf bundles", "amount": 2}])), scripts.DONE)
        self.assertEqual(scripts.gather(situation(observe(holding(), nearby=[TREE]))[0], "gather leaf bundles"),
                         [{"do": "break_branch", "target": "[0xtree]"}])

    def test_build_next_gathers_leaves_for_the_roof(self):
        # Live Gaia: "roof ... cannot be built yet: gather leaf bundles" every turn, and nothing fetched them.
        import blueprints
        project = {"name": "hut", "x": 99, "y": 102, "z": 2, "tries": {}, "skipped": [], "unavailable": []}
        names = {"wall": "log wall", "roof support": "roof support", "door": "rustic door"}
        built = [{"ref": f"[0xb{i}]", "name": names[p["role"]], "dx": p["x"] - 100, "dy": p["y"] - 100,
                  "dense": p["role"] in blueprints.DENSE_ROLES}
                 for i, p in enumerate(blueprints.pieces(project)) if p["role"] in names]
        tree = dict(TREE, dx=4, dy=4)
        body = dict(holding("flint axe"), x=100, y=100, z=2)
        sit = situation(observe(body, nearby=built + [tree]), box={"project": project})[0]
        steps, piece, problem = blueprints.next_steps(json.loads(json.dumps(project)), sit.observation, [])
        self.assertEqual((steps, piece["role"]), ([], "roof"))
        self.assertIn("leaf", problem)
        choice = routines.Routines().choose(sit)
        self.assertEqual(choice.plan, [{"do": "break_branch", "target": len(built) + 1}])

    def test_the_directors_sentence_beats_its_routine_key(self):
        # Live Gaia: qwen3-8b sent "routine": build_next (failing) with the plan "Build campfire for warmth".
        answer = json.dumps({"plan": ["Build campfire for warmth"], "routine": {"do": "build_next"}})
        scheduler = routines.Routines()
        scheduler.directed(answer)
        self.assertEqual(scheduler.adopt_text_plan(answer), "make campfire (30 more)")
        self.assertEqual(scheduler.order["script"], "campfire")
        # A sentence that names no script leaves the routine key in charge.
        answer = json.dumps({"plan": ["Say hello"], "routine": {"do": "build_next"}})
        scheduler.directed(answer)
        self.assertEqual(scheduler.adopt_text_plan(answer), "")
        self.assertEqual(scheduler.order["do"], "build_next")

    def test_a_stick_in_a_pocket_is_not_one_to_sharpen(self):
        pocket = holding("sharpened flint")
        pocket["carried"] = ["stick (pocket)"]
        self.assertEqual(next_step(scripts.spear, pocket, [TREE]), [{"do": "break_branch", "target": "[0xtree]"}])
        self.assertEqual(next_step(scripts.spear, holding("sharpened flint", "stick")), [{"do": "sharpen_stick", "target": 0}])

    def test_freezing_with_nothing_to_burn_makes_a_campfire(self):
        cold = dict(holding(), bodytemperature=265)
        choice = quiet().choose(situation(observe(cold, nearby=[ROCK]))[0])
        self.assertEqual((choice.name, choice.plan), ("warm up", [{"do": "find_flint", "target": 1}]))

    def test_a_far_or_other_level_blueprint_is_dropped(self):
        box = {"project": {"name": "hut", "x": 630, "y": 458, "z": 1}}
        sit = situation(observe(dict(holding(), x=121, y=150, z=2)), box=box)[0]
        scheduler = routines.Routines()
        scheduler.choose(sit)
        self.assertIsNone(box["project"])

    def test_snowy_grass_is_not_cut(self):
        # Live Gaia: she clicked snow-covered grass 88 times while freezing; the game gives nothing under snow.
        kit = ("sharpened flint", "sharpened stick")
        snowy = {"ref": "turf:1,1,1", "name": "grass", "type": "/turf/floor/grass", "dx": 0, "dy": 1, "snow": True}
        self.assertEqual(next_step(scripts.axe, holding(*kit), [snowy]), [{"do": "explore", "dir": "north"}])
        bare = dict(snowy, ref="turf:2,2,1", snow=None)
        self.assertEqual(next_step(scripts.axe, holding(*kit), [snowy, bare]), [{"do": "cut_grass", "target": "turf:2,2,1"}])

    def test_ladder_order(self):
        rows, unread = [ROCK, TREE], {"research": {"book_mode": 1, "exempt": 0, "known": []}}
        self.assertEqual(scripts.ladder(situation(observe(holding(), nearby=rows))[0]), "flint")
        self.assertEqual(scripts.ladder(situation(observe(holding("sharpened flint", **unread), nearby=rows))[0]), "spear")
        self.assertEqual(scripts.ladder(situation(observe(holding("sharpened stick", "sharpened flint", **unread), nearby=rows))[0]), "axe")
        self.assertEqual(scripts.ladder(situation(observe(holding("flint axe"), nearby=rows))[0]), "campfire")
        self.assertEqual(scripts.ladder(situation(observe(holding("flint axe"), nearby=[FIRE]))[0]), "")

    def test_ladder_runs_without_an_order_and_rests_only_when_somebody_asks(self):
        scheduler = routines.Routines()
        sit = situation(observe(holding(), nearby=[ROCK]))[0]
        work = lambda: (lambda choice: (choice.name, choice.plan))(scheduler.choose(sit))  # noqa: E731
        flint = ("work: make flint", [{"do": "find_flint", "target": 1}])
        self.assertEqual(work(), flint)
        # Live Gaia 2026-12-28: a small model wrote "none" (or nothing) at every review, and she stood idle after each.
        for nothing in ("none", ""):
            self.assertEqual(scheduler.directed(json.dumps({"routine": nothing}), sit, "time to review"), "")
            self.assertEqual(work(), flint)
        self.assertEqual(scheduler.directed(json.dumps({"routine": "none"}), sit, routines.TALKING), "routine stopped")
        self.assertEqual(work()[1], [{"do": "wait", "ticks": 50}])
        with mock.patch.object(routines.time, "monotonic", return_value=routines.time.monotonic() + routines.HOLD + 1):
            self.assertEqual(work(), flint)
        scheduler.directed(json.dumps({"routine": {"script": "make_axe"}}))
        self.assertEqual(scheduler.order["script"], "axe")
        self.assertEqual(scheduler.choose(sit).name, "work: make axe")

    def test_an_order_carried_out_gives_way_to_her_own_work(self):
        armed = me(right_hand={"ref": "[0xaxe]", "name": "flint axe"})
        sit = situation(observe(armed, nearby=[TREE]))[0]
        scheduler = routines.Routines()
        scheduler.order = {"script": "axe", "times": 30}
        self.assertEqual(scheduler.choose(sit).name, "work: make campfire")
        self.assertEqual((scheduler.order, scheduler.problem), (None, ""))
        self.assertIn("done already", scheduler.directed(json.dumps({"routine": {"script": "axe"}}), sit))
        self.assertIsNone(scheduler.order)
        self.assertIn("make wood", scheduler.directed(json.dumps({"routine": {"script": "wood", "logs": 6}}), sit))
        ready = json.dumps({"plan": [{"do": "intent", "intent": "harm"}], "note": "Make a campfire"})
        self.assertEqual(scheduler.adopt_text_plan(ready, sit), "make campfire (30 more)")
        self.assertEqual(scheduler.adopt_text_plan(json.dumps({"plan": [{"do": "chop", "target": 1}], "note": "Make a campfire"}), sit), "")

    def test_a_rung_that_cannot_be_had_here_rests(self):
        scheduler = routines.Routines()
        sit = situation(observe(holding(), nearby=[ROCK]))[0]
        scheduler.fruitless = routines.STUCK_LIMIT
        self.assertIsNone(scheduler.choose(sit))  # nothing else is known here without a recipe book
        self.assertGreater(scheduler.resting["rung"], routines.time.monotonic())
        scheduler.resting["rung"] = 0
        self.assertEqual(scheduler.choose(sit).name, "work: make flint")

    def test_script_order_ends_when_the_product_is_made(self):
        scheduler = routines.Routines()
        scheduler.directed(json.dumps({"routine": {"script": "wood", "logs": 2}}))
        self.assertEqual(scheduler.order, {"script": "wood", "times": routines.SCRIPT_BUDGET, "logs": 2})
        done = holding("flint axe", items=[{"name": "wood log", "amount": 2}])
        sit = situation(observe(done, nearby=[TREE, FIRE]))[0]
        self.assertIsNone(scheduler.choose(sit))
        self.assertIn("make wood) is done", scheduler.problem)

    def test_hunger_with_no_food_goes_hunting(self):
        sit = situation(observe(holding("sharpened stick", "sharpened flint") | {"nutrition": 120}, nearby=[DEER]))[0]
        choice = quiet().choose(sit)
        self.assertEqual((choice.name, choice.plan), ("hunt", [{"do": "attack", "target": 1}]))

    def test_script_names_and_aliases(self):
        self.assertEqual(routines.parse_order("campfire"), {"script": "campfire", "times": routines.SCRIPT_BUDGET})
        self.assertEqual(routines.parse_order({"script": "gather_wood", "logs": 99})["logs"], 40)
        self.assertIsNone(routines.parse_order({"script": "spaceship"}))


class FakeGame:
    """Answers the agent-control requests the autopilot loop makes for one standing character."""

    def __init__(self, observation):
        self.observation = observation
        self.queued = []

    def request(self, action, params=None):
        if action == "character_observe":
            if params and "queue_since" in params:
                return {"ok": True, "result": {"self": self.observation["self"], "queue": {"results": [{"id": len(self.queued), "do": "x", "ok": True, "detail": "done"}]}}}
            return {"ok": True, "result": json.loads(json.dumps(self.observation))}
        if action == "character_queue":
            self.queued.append(params["actions"])
            return {"ok": True}
        return {"ok": False, "error": "unexpected", "detail": action}


class FakeModel:
    def __init__(self, answer):
        self.answer, self.calls = answer, 0

    def submit(self, fn, *args, **kwargs):
        self.calls += 1
        future = concurrent.futures.Future()
        future.set_result(self.answer)
        return future


class MilestoneReplay(FakeGame):
    """Offline game fixture with correlated receipts and scripted player-action effects."""

    agent = "fixture"
    token = "fixture"
    timeout = 1
    host = "loopback-fixture"
    port = 1714

    def __init__(self):
        rock = {"ref": "[0xrock]", "name": "rock", "type": "/obj/structure/rock", "dx": 1, "dy": 0}
        camp = observe(me(z=1, right_hand={"ref": "[0xlogs]", "name": "wood logs", "amount": 4},
                          left_hand={"ref": "[0xbread]", "name": "bread"}),
                       nearby=[rock], terrain=[dict(RIVER, dx=1)])
        camp["surroundings"] = {"north": {"blocked": False}}
        camp["memory_identity"] = {"character": "a" * 32, "region": "gaia"}
        super().__init__(camp)
        self.receipts = []
        self.guard = 0
        self.turned = []
        self.crafts = 0
        self.flint_ready = False
        self.ate = threading.Event()
        self.pack = {}

    def request(self, action, params=None):
        if action == "character_observe":
            self.guard += 1
            state = copy.deepcopy(self.observation)
            held = [state["self"][key] for key in ("left_hand", "right_hand")]
            state["self"]["items"] = [{k: v for k, v in item.items() if k != "ref"}
                                      for item in [*held, *self.pack.values()] if isinstance(item, dict)]
            state["queue"] = {"guard": f"{self.guard:032x}", "pending": [], "running": False,
                              "results": [r for r in self.receipts if r["id"] > params.get("queue_since", 0)]}
            return {"ok": True, "result": state}
        if action != "character_queue" or params["guard"] != f"{self.guard:032x}":
            raise AssertionError(f"unexpected fixture action {action} {params}")
        request_id = f"q{len(self.queued) + 1}"
        actions = params["actions"]
        self.queued.append(actions)
        ids = []
        for action in actions:
            self.apply(action)
            ids.append(len(self.receipts) + 1)
            self.receipts.append({"id": ids[-1], "request_id": request_id, "state": "completed", "do": action["do"],
                                  "ok": True, "detail": "fixture acknowledged"})
        return {"ok": True, "request_id": request_id,
                "result": {"state": "accepted", "request_id": request_id, "queued": ids}}

    def apply(self, step):
        body = self.observation["self"]
        hand = body["active_hand"] + "_hand"
        action, target = step["do"], step.get("target")
        if action == "swap_hand":
            body["active_hand"] = "left" if body["active_hand"] == "right" else "right"
        elif action == "intent":
            body["intent"] = step["intent"]
        elif action == "equip":
            item = body[hand]
            if item != "empty":
                self.pack[item["name"]] = item
                body["carried"].append(f"{item['name']} (in bag)")
                body[hand] = "empty"
        elif action == "drop":
            body[hand] = "empty"
        elif action == "take":
            item = step["item"]
            body[hand] = self.pack.pop(item)
            body["carried"].remove(f"{item} (in bag)")
        elif action == "craft" and step["recipe"] == "campfire":
            assert body[hand]["name"] == "wood logs" and body[hand]["amount"] == 4
            self.crafts += 1
            self.turned.append("craft campfire")
            if self.crafts == 1 and not self.ate.is_set():
                body["nutrition"] = 40
            if self.flint_ready:
                body[hand] = "empty"
                self.observation["nearby"].append(dict(FIRE, dx=0, dy=0))
        elif action == "click" and target == "[0xme]":
            assert body[hand]["name"] == "bread" and body["intent"] == "help"
            body[hand] = "empty"
            body["nutrition"] = 390
            self.ate.set()
            self.turned.append("eat")
            body["water"] = 40
        elif action == "click" and target == "[0xriver]":
            assert body[hand] == "empty" and body["intent"] == "grab"
            body["water"] = 340
            body["bladder"] = 420
            self.turned.append("drink")
        elif action == "verb" and step["name"] == "pee":
            body["bladder"] = 0
            self.turned.append("relieve")
        elif action == "click" and target == "[0xrock]":
            assert body[hand] == "empty" and body["intent"] == "grab"
            body[hand] = {"ref": "[0xflint]", "name": "flint"}
            self.flint_ready = True
            self.turned.append("find flint")
        elif action == "click" and target == "[0xtree]":
            assert "axe" in body[hand]["name"] and body["intent"] == "harm"
            self.pack["wood logs"] = {"name": "wood logs", "amount": 1}
            self.turned.append("stock wood")
        elif action == "move":
            assert step["dir"] == "north"
            body["y"] += 1
            body["bodytemperature"] = 310
            self.turned.append("seek shade")
        elif action not in ("face", "wait"):
            raise AssertionError(f"unexpected player action {step}")


class BalancedPlayTests(unittest.TestCase):
    def replay(self, world, model, memory, steps=16, director_every=4, expected=0):
        output = io.StringIO()
        with mock.patch.object(autopilot.AgentClient, "from_env", return_value=world), \
                mock.patch.object(autopilot, "load_player_help_config", return_value={}), \
                mock.patch.object(autopilot, "load_tips", return_value=[]), \
                mock.patch.object(autopilot, "ask_ollama", side_effect=model) as inference, redirect_stdout(output), redirect_stderr(output):
            code = autopilot.main(["--character", "[0xme]", "--balanced-play", "--model", "fixture", "--num-ctx", "2048",
                                   "--no-voice", "--no-follow", "--catalog", "none", "--memory", memory, "--interval", "0",
                                   "--stall-limit", "0", "--steps", str(steps), "--director-every", str(director_every)])
        self.assertEqual(code, expected, output.getvalue())
        return output.getvalue(), inference.call_args_list

    def test_pickaxe_assembly_resumes_after_emergency_and_confirms_finished_tool(self):
        class PickaxeReplay(MilestoneReplay):
            def apply(self, step):
                body = self.observation["self"]
                hand = body["active_hand"] + "_hand"
                rows = self.observation["nearby"]
                target = step.get("target")
                if step["do"] == "craft" and step["recipe"] == "stone pickaxe head":
                    assert body[hand]["amount"] == 2
                    body[hand] = "empty"
                    body["craftable"] = []
                    body["nutrition"] = 40
                    rows.append({"ref": "[0xhead]", "type": scripts.PICKAXE_HEAD, "name": "stone pickaxe head",
                                 "dx": 0, "dy": 0, "item": True})
                    self.turned.append("shape head")
                elif step["do"] == "click" and target in ("[0xhead]", "[0xpickaxe]"):
                    if body[hand] == "empty":
                        row = next(row for row in rows if row["ref"] == target)
                        rows.remove(row)
                        body[hand] = row
                        self.turned.append("pick up " + row["name"])
                    else:
                        assert body[hand]["type"] == scripts.TOOL_HANDLE and target == "[0xhead]"
                        other = "left_hand" if hand == "right_hand" else "right_hand"
                        assert body[other]["ref"] == target and body["intent"] == "help"
                        body[hand] = body[other] = "empty"
                        self.pack.pop("crude twine")
                        rows.append({"ref": "[0xpickaxe]", "type": scripts.PICKAXE + "/stone",
                                     "name": "stone pickaxe", "dx": 0, "dy": 0, "item": True})
                        self.turned.append("fit pickaxe")
                elif step["do"] == "click" and target == "[0xme]":
                    super().apply(step)
                    body["water"] = 340
                else:
                    super().apply(step)

        world = PickaxeReplay()
        body = world.observation["self"]
        body["right_hand"] = {"ref": "[0xstone]", "name": "stone", "amount": 2}
        body["craftable"] = ["tools/stone pickaxe head (2)"]
        body["recipe_gates"] = {"pickaxe": True, "pickaxe_head": True, "tool_handle": True}
        world.pack = {"wood handle": {"ref": "[0xhandle]", "name": "wood handle", "type": scripts.TOOL_HANDLE},
                      "crude twine": {"name": "crude twine", "type": "/obj/item/stack/crude_twine", "amount": 1}}
        body["carried"] = [f"{name} (in bag)" for name in world.pack]
        world.observation["nearby"].append({"ref": "[0xother]", "type": scripts.PICKAXE + "/bone",
                                             "name": "bone pickaxe", "dx": 0, "dy": 0, "item": True})
        with tempfile.TemporaryDirectory() as folder:
            memory = autopilot.CharacterMemory.load_scoped("Ada", folder, autopilot.observation_scope(world, world.observation))
            memory.data["progression"] = {"done": ["flint", "campfire", "basic_toolmaking"]}
            memory.dirty = True
            memory.save()
            seed_milestones = '{"plan":[],"milestone":"pickaxe"}'
            output, calls = self.replay(world, lambda *_, **__: seed_milestones, folder, steps=6, director_every=10)
            saved = json.loads(next(Path(folder).glob("character-*.json")).read_text())["progression"]
        self.assertEqual(world.turned, ["shape head", "pick up stone pickaxe head", "eat",
                                        "fit pickaxe", "pick up stone pickaxe"], output)
        self.assertIn("pickaxe", saved["done"])
        self.assertEqual(len(calls), 1)
        self.assertTrue(any(row["ref"] == "[0xother]" for row in world.observation["nearby"]))

    def test_pickaxe_gate_and_unfinished_head(self):
        head = {"ref": "[0xhead]", "name": "stone pickaxe head", "type": scripts.PICKAXE_HEAD}
        handle = {"ref": "[0xhandle]", "name": "wood handle", "type": scripts.TOOL_HANDLE}
        body = me(left_hand=head, right_hand=handle, recipe_gates={"pickaxe": False},
                  items=[{"name": "rope", "type": "/obj/item/stack/material/rope", "amount": 1}])
        sit = routines.Situation(observe(body), ["[0xme]"], autopilot.routine_kit())
        self.assertIsNone(scripts.pickaxe_step(sit)[1])
        self.assertIn("Basic Toolmaking", autopilot.expand_skill({"skill": "fit_pickaxe", "target": "[0xme]"}, body)[1])
        body["recipe_gates"]["pickaxe"] = True
        self.assertEqual(autopilot.expand_skill({"skill": "fit_pickaxe", "target": "[0xme]"}, body),
                         ([{"do": "click", "target": "[0xhead]"}], ""))
        self.assertIn("needs pickaxe", autopilot.expand_skill({"skill": "mine", "target": "[0xwall]"}, body)[1])
        body["items"] = []
        self.assertIsNone(scripts.pickaxe_step(sit)[1])

    def test_emergency_maintenance_and_stalled_goal_recovery_through_cli(self):
        world = MilestoneReplay()
        # The director keeps requesting the same milestone and setting hunger to zero.
        answer = '{"plan":[],"milestone":"campfire","priorities":{"hunger":0}}'
        with tempfile.TemporaryDirectory() as memory:
            output, calls = self.replay(world, lambda *_, **__: answer, memory)
            saved = json.loads(next(Path(memory).glob("character-*.json")).read_text())["progression"]
        self.assertEqual([name for name, _ in itertools.groupby(world.turned)],
                         ["craft campfire", "eat", "drink", "craft campfire", "relieve", "craft campfire",
                                        "find flint", "craft campfire"], output)
        self.assertIn("milestone campfire stalled after 3 attempts", output)
        self.assertIn("rejected milestone outside the available choices", output)
        self.assertIn("2 survival actions, 2 milestones reached, 1 milestone stalls", output)
        self.assertEqual(saved["done"], ["flint", "campfire"])
        self.assertNotIn("goal", saved)
        self.assertEqual(len(calls), 4)
        self.assertTrue(all(call.kwargs["num_ctx"] == 2048 for call in calls))
        self.assertIn("options: flint, campfire", calls[0].args[2][-1]["content"])
        self.assertIn("OBSERVATION", calls[0].args[2][-1]["content"])
        self.assertNotIn("[0xrock]", calls[0].args[2][-1]["content"])

    def test_invalid_review_cannot_run_low_level_actions_and_goal_survives_restart(self):
        world = MilestoneReplay()
        with tempfile.TemporaryDirectory() as memory:
            output, calls = self.replay(world, lambda *_, **__: '{"plan":[{"do":"say","text":"fixture"}],"milestone":"campfire"}', memory, steps=1)
            self.assertIn("milestone review needs an empty plan", output)
            self.assertEqual(len(calls), 1)
            self.assertEqual(world.turned, ["find flint"])
            saved = json.loads(next(Path(memory).glob("character-*.json")).read_text())["progression"]
            self.assertEqual(saved["goal"], "flint")
            output, calls = self.replay(world, lambda *_, **__: '{"plan":[],"milestone":[]}', memory, steps=2)
            self.assertIn("rejected milestone outside the available choices", output)
            self.assertIn("milestone flint reached", output)
            self.assertIn("MILESTONE: none | options: campfire", calls[0].args[2][-1]["content"])
        self.assertNotIn("say", [a["do"] for actions in world.queued for a in actions])

    def test_home_observations_reload_and_stay_with_the_character_and_land(self):
        world = MilestoneReplay()
        world.flint_ready = True
        world.ate.set()
        world.observation["here"] = {"turf": "grass"}
        world.observation["messages"] = [{"text": 'Someone says, "before control"'}]
        with tempfile.TemporaryDirectory() as memory:
            self.replay(world, lambda *_, **__: '{"plan":[],"milestone":"campfire"}', memory, steps=1)
            path, = Path(memory).glob("character-*.json")
            saved = json.loads(path.read_text())
            self.assertEqual(saved["home"]["why"], "campfire")
            self.assertNotIn("before control", path.read_text())
            fire = world.observation["nearby"][-1]
            fire.update(lit=1, burn_minutes_estimate=2)
            world.observation["self"]["right_hand"] = {"ref": "[0xaxe]", "name": "flint axe"}
            _, calls = self.replay(world, lambda *_, **__: '{"plan":[]}', memory, steps=1)
            self.assertIn("Estimated burn time", calls[0].args[2][-1]["content"])
            saved = json.loads(path.read_text())
            self.assertEqual(saved["belongings"]["right_hand"], "flint axe")
            self.assertTrue(any(row.get("estimate_until") for row in saved["sites"].values()))
            self.assertNotIn("[0xfire]", path.read_text())
            world.observation["self"].update(left_hand={"name": "flint"}, right_hand={"name": "flint axe"})
            world.observation["nearby"].append({"ref": "[0xtree]", "name": "tree", "type": "/obj/structure/wild/tree",
                                                "branches": 3, "dx": 0, "dy": 1})
            _, calls = self.replay(world, lambda *_, **__: '{"plan":[]}', memory, steps=2)
            self.assertIn("Home marker", calls[0].args[2][-1]["content"])
            self.assertEqual(world.turned.count("stock wood"), 1)

            world.observation["nearby"].remove(fire)
            world.observation["self"]["right_hand"] = {"name": "flint knife"}
            _, calls = self.replay(world, lambda *_, **__: '{"plan":[]}', memory, steps=1)
            self.assertIn("Last-seen campfire is stale", calls[0].args[2][-1]["content"])
            self.assertEqual(json.loads(path.read_text())["belongings"]["right_hand"], "flint knife")
            world.observation["self"]["z"] = 2
            _, calls = self.replay(world, lambda *_, **__: '{"plan":[]}', memory, steps=1)
            self.assertNotIn("Last-seen campfire", calls[0].args[2][-1]["content"])
            self.assertEqual({row["position"][2] for row in json.loads(path.read_text())["sites"].values()}, {1, 2})
            world.observation["self"]["z"] = 1

            for host, character, region in (("other-fixture", "a", "gaia"), (world.host, "b", "gaia"),
                                            (world.host, "a", "steppe")):
                other = MilestoneReplay()
                other.host = host
                other.observation["memory_identity"] = {"character": character * 32, "region": region}
                _, calls = self.replay(other, lambda *_, **__: '{"plan":[]}', memory, steps=1)
                self.assertNotIn("Home marker", calls[0].args[2][-1]["content"])
                self.assertNotIn("Last-seen campfire", calls[0].args[2][-1]["content"])
            self.assertEqual(len(list(Path(memory).glob("character-*.json"))), 4)

    def test_unverified_account_memory_is_left_for_manual_review(self):
        with tempfile.TemporaryDirectory() as directory:
            endpoint = ("fixture", 1714, None)
            old = autopilot.CharacterMemory.load_scoped("Ada", directory, (*endpoint, "a" * 32, "gaia"))
            old.remember("old account-scoped note")
            old.save()
            old_contents = old.path.read_bytes()

            current = autopilot.CharacterMemory.load_scoped("Ada", directory, (*endpoint, "b" * 32, "gaia"))
            self.assertNotEqual(current.path, old.path)
            self.assertEqual(current.data["facts"], [])
            current.remember("this life's note")
            current.save()
            self.assertEqual(old.path.read_bytes(), old_contents)

    def test_memory_scope_change_during_wait_aborts_before_using_the_new_body(self):
        for interrupted_by in ("wake", "model"):
            with self.subTest(wait=interrupted_by), tempfile.TemporaryDirectory() as memory:
                world = MilestoneReplay()

                def change_identity(*_args, **_kwargs):
                    world.observation["memory_identity"] = {"character": "b" * 32, "region": "gaia"}
                    world.observation["self"].update(stat=0, right_hand={"name": "different body's axe"})
                    return '{"plan":[], "milestone":"campfire"}'

                if interrupted_by == "wake":
                    world.observation["self"]["stat"] = 1
                    with mock.patch.object(autopilot.time, "sleep", side_effect=change_identity):
                        output, calls = self.replay(world, change_identity, memory, steps=1,
                                                    expected=autopilot.CONTRACT_EXIT)
                    self.assertFalse(calls)
                else:
                    output, calls = self.replay(world, change_identity, memory, steps=1,
                                                expected=autopilot.CONTRACT_EXIT)
                    self.assertEqual(len(calls), 1)
                self.assertIn("character memory identity changed", output)
                self.assertFalse(world.queued)
                saved, = Path(memory).glob("character-*.json")
                self.assertNotIn("different body's axe", saved.read_text())

    def test_firewood_uses_current_estimate_after_survival_and_yields_to_progress(self):
        tree = {"ref": "[0xtree]", "name": "tree", "type": "/obj/structure/wild/tree", "branches": 3, "dx": 0, "dy": 1}
        rock = {"ref": "[0xrock]", "name": "rock", "type": "/obj/structure/rock", "dx": -1, "dy": 0}
        fire = dict(FIRE, dx=0, lit=1, burn_minutes_estimate=2)
        body = me(z=1, right_hand={"name": "flint axe"}, left_hand={"name": "bread"}, nutrition=25)
        box = {"region": "gaia", "home": {"x": body["x"], "y": body["y"], "z": 1}}
        scheduler = routines.Routines(balanced=True)
        scheduler.progress_streak = 2
        sit, _ = situation(observe(body, nearby=[tree, rock, fire]), box=box)
        scheduler.observe_turn(sit)
        self.assertEqual(scheduler.schedule(sit, reviewed=True)[0].name, "eat")
        fed = body | {"nutrition": 390}
        sit, _ = situation(observe(fed, nearby=[tree, rock, fire]), box=box)
        scheduler.observe_turn(sit)
        choice = scheduler.schedule(sit, reviewed=True)[0]
        self.assertEqual(choice.name, "stock home firewood")
        scheduler.record_balanced(choice, "click ok")
        scheduler.observe_turn(sit)
        self.assertIn("milestone flint", scheduler.schedule(sit, reviewed=True)[0].name)
        for absent in ([tree, rock], [tree, rock, dict(fire, lit=0)], [tree, rock, dict(fire, burn_minutes_estimate=None)],
                       [tree, rock, dict(fire, burn_minutes_estimate=12)]):
            sit, _ = situation(observe(fed, nearby=absent), box=box)
            self.assertIsNone(routines.plan_home_firewood(sit))

    def test_critical_hunger_interrupts_an_inflight_review(self):
        world = MilestoneReplay()

        def slow_review(*_, **__):
            world.observation["self"]["nutrition"] = 40
            if not world.ate.wait(3):
                raise AssertionError("Ada waited for the model instead of eating")
            return '{"plan":[],"milestone":"campfire"}'

        output, calls = self.replay(world, slow_review, "none", steps=3)
        self.assertIn("survival routine became urgent", output)
        self.assertEqual([name for name, _ in itertools.groupby(world.turned)], ["eat", "drink"], output)  # safe water: she drinks her fill
        self.assertEqual(len(calls), 1)

    def test_critical_heat_uses_a_supported_adjacent_roof_before_inference(self):
        world = MilestoneReplay()
        world.observation["self"]["bodytemperature"] = 329
        world.observation["nearby"].append({"ref": "[0xroof]", "name": "roof", "type": "/obj/roof/thatch",
                                            "supported": True, "dx": 0, "dy": 1})
        _, calls = self.replay(world, lambda *_, **__: "{}", "none", steps=1)
        self.assertEqual(world.turned, ["seek shade"])
        self.assertFalse(calls)

    def test_campfire_plans_to_collect_available_logs_before_making_tools(self):
        loose_logs = {"ref": "[0xlogs]", "name": "wood logs", "item": True, "dx": 1, "dy": 0}
        sit, _ = situation(observe(me(), nearby=[loose_logs]))
        self.assertEqual(routines.milestone_step(sit, "campfire"), (0, [{"do": "pick_up", "target": "[0xlogs]"}]))

    def test_campfire_does_not_count_unrelated_logs_as_a_completed_fire(self):
        sit, _ = situation(observe(me(items=[{"name": "ship logbook", "amount": 4}])))
        scheduler = routines.Routines(balanced=True)
        with mock.patch("builtins.print"):
            scheduler.observe_turn(sit)
            scheduler.set_milestone('{"plan":[],"milestone":"campfire"}')
            for _ in range(routines.STALL_LIMIT):
                scheduler.schedule(sit, reviewed=True)
                scheduler.observe_turn(sit)
        self.assertNotIn("campfire", scheduler.state.get("done", []))
        self.assertEqual(scheduler.milestone_options(), ["flint"])

    def test_watch_passes_the_opt_in_to_the_character_process(self):
        command = autopilot.watch_command(run_args(balanced_play=True), {"ref": "[0xme]"})
        self.assertIn("--balanced-play", command)


class CircleTests(unittest.TestCase):
    """Two steps that undo each other bring her back to the very same state, over and over."""

    def play(self, states, scheduler, turns):
        """Turn by turn through these states: what she carries on each turn, and how many routines were at rest by then."""
        rested = []
        for turn in range(turns):
            scheduler.choose(situation(observe(me(right_hand=states[turn % len(states)], water=60), terrain=[RIVER]))[0])
            scheduler.trail.append((scheduler.state_now, "drink"))
            rested.append(scheduler.resting.get("drink", 0) > time.monotonic())
        return rested

    def test_what_leads_her_round_is_left_alone_for_a_while(self):
        logs, food = ({"ref": "[0xthing]", "name": name} for name in ("wood logs", "mushrooms"))
        rested = self.play([logs, food], quiet(), 12)
        self.assertEqual(rested.index(True), 2 * routines.CIRCLES)  # the fifth time she stands there with the same things
        self.assertFalse(any(self.play(["empty"], quiet(), 12)))  # to wait in one place is no circle
        many = [{"ref": "[0xthing]", "name": f"thing {number}"} for number in range(12)]
        self.assertFalse(any(self.play(many, quiet(), 12)))

    def test_what_changes_nothing_time_after_time_is_left_alone(self):
        # Live Gaia: a step for two hands was answered with ok 289 times while her arm was broken.
        def turns(plan, need="health", levels=lambda turn: 50, states=lambda turn: 1, scheduler=None):
            scheduler, rests = scheduler or quiet(), []
            for turn in range(3 * routines.STILL):
                scheduler.state_now, scheduler.levels = states(turn), {need: levels(turn)}
                scheduler._stand_still()
                rests.append(scheduler.resting.get("splint", 0) > time.monotonic() or scheduler.circling)
                scheduler.record(routines.Choice("splint", plan, 1.0, need), "swap_hand ok (done)")
            return rests, scheduler

        swap, rest = [{"skill": "knap_axe", "target": 0}], [{"do": "wait", "ticks": 50}]
        rests, scheduler = turns(swap)
        self.assertEqual(rests.index(True), routines.STILL)
        self.assertEqual(scheduler.stills, {"splint": 1})  # it came to nothing twice, and rests twice as long the second time
        self.assertGreater(scheduler.resting["splint"], time.monotonic() + 1.5 * routines.NEED_REST)
        self.assertTrue(any(turns(swap, need="work")[0]))
        pressing = turns(swap, levels=lambda turn: 20)[1]  # what is urgent is tried again sooner
        self.assertLess(pressing.resting["splint"], time.monotonic() + routines.NEED_REST)
        for no_harm in (dict(plan=rest), dict(plan=swap, states=lambda turn: turn // 4), dict(plan=swap, need="thirst", levels=lambda turn: 20 + turn)):
            self.assertFalse(any(turns(**no_harm)[0]), no_harm)

    def test_work_that_goes_round_is_given_up(self):
        scheduler, box = routines.Routines(), {"project": {"name": "hut"}, "character": "Ada"}
        scheduler.circling = True
        with mock.patch.object(scripts, "ladder", return_value=""), mock.patch.object(progress, "step", return_value=None) as step:
            scheduler._work(situation(observe(me()), box=box)[0])
            self.assertIsNone(box["project"])
            self.assertTrue(prosperity.given_up(situation(observe(me()), box=box)[0], "house"))
            self.assertFalse(step.call_args.args[1])  # the building was at fault, not the job before it
            scheduler.circling = True
            scheduler._work(situation(observe(me()), box=box)[0])
            self.assertTrue(step.call_args.args[1])
        self.assertFalse(scheduler.circling)


class HelplessTests(unittest.TestCase):
    def test_she_lies_still_while_her_body_cannot_move_and_gives_nothing_up_for_it(self):
        def choose(can_move, plan=None):
            sit = situation(observe(me(water=60, can_move=can_move), terrain=[RIVER]))[0]
            with mock.patch.object(routines, "NEED_ROUTINES", (("treat", "health", 100, lambda _: plan),)), \
                    mock.patch.object(routines.needs, "urgencies", return_value={"health": 90.0}), \
                    mock.patch.object(scheduler, "_work", return_value=("work: build", [{"do": "explore", "dir": "north"}])):
                return scheduler.choose(sit)

        work = lambda *steps: [{"do": "work", "steps": list(steps)}]  # noqa: E731
        scheduler, afoot, tearing = quiet(), work({"do": "walk_to", "x": 3, "y": 4}), work({"do": "take", "item": "tunic"}, {"do": "use", "alternate": True})
        by_hand = work({"do": "intent", "intent": "grab"}, {"do": "click", "target": "[0xme]", "zone": "chest"}, {"do": "intent", "intent": "help"})
        scheduler.record(choose(True), "go failed (you cannot move right now)")  # knocked down on the way: the work is no worse for it
        self.assertEqual((scheduler.helpless, scheduler.failures.get("work", 0)), (True, 0))
        up = choose(False)
        self.assertEqual((up.name, up.plan[0]["steps"]), ("get up", [{"do": "resist"}]))
        self.assertEqual([choose(False, plan).name for plan in (None, afoot, tearing, by_hand)], ["lie still", "lie still", "lie still", "treat"])
        with mock.patch.object(routines.time, "monotonic", return_value=time.monotonic() + routines.RISES + 1):
            self.assertEqual((choose(False).name, choose(False).name), ("get up", "lie still"))
        with mock.patch.object(routines.time, "monotonic", return_value=time.monotonic() + 2 * routines.RISES + 2):
            self.assertEqual(choose(False).name, "lie still")  # each vain try makes her wait longer for the next
        self.assertEqual((choose(True).name, choose(False).name), ("work: build", "get up"))


class PiranhaTests(unittest.TestCase):
    def test_bites_send_her_out_of_the_water(self):
        # A private Gaia: she stood in a river from health 85 to 12, because the model answered "wait" to every bite.
        bite = lambda text, turf="shallow river": observe(me(name="Ada Hill")) | {"here": {"turf": turf}, "messages": [{"text": text}]}
        nip = "Something nips your left leg! Piranhas - get out of the water!"
        for text in (nip, "The water churns red as the piranhas tear at Ada Hill's left leg!", "The piranhas bite Ada Hill's left leg!"):
            self.assertEqual(autopilot.reflex(bite(text))[0], [{"do": "swim_out"}])
        for observation in (bite(nip, "grass"), bite("The piranhas bite Tall Man's left leg!"), bite(f'Tall Man says, "{nip}"')):
            self.assertNotEqual(autopilot.reflex(observation)[0], [{"do": "swim_out"}])


class LeadTests(unittest.TestCase):
    """Her scripts lead (--lead scripts, the rule for an autonomous character): the model talks and suggests."""

    STRANGER = {"ref": "[0xman]", "name": "tall man", "type": "/mob/living/human", "mob": True, "stat": 0, "dx": 2, "dy": 0}

    def test_the_model_is_asked_to_talk_to_answer_and_about_people(self):
        lead = routines.Routines(leads=True)
        sit = situation(observe(me(), nearby=[ROCK, WOLF, self.STRANGER]))[0]
        self.assertEqual(lead.director_reason(sit), "")  # not for a first look
        self.assertEqual(lead.director_reason(sit, talk="Eve says hello"), routines.TALKING)
        self.assertEqual(lead.director_reason(sit, prompted=True), "a question is open")
        lead.record(lead.choose(sit), "craft ok (done)")
        self.assertEqual(lead.director_reason(sit, prompted=True), "")  # her scripts' own step raised it, and it has had its answer
        self.assertEqual(lead.director_reason(sit, alarm="DANGER: tall man is attacking you (health 80)."), "danger")
        for alarm in ("DANGER: wolf is attacking you (health 80).", "WARNING: you lost health (now 60)."):
            self.assertEqual(lead.director_reason(sit, alarm=alarm), "")  # reflexes and needs meet those
        lead.since_director = lead.director_every
        self.assertEqual(lead.director_reason(sit), "")
        lead.since_director = lead.director_every * routines.REVIEWS_APART
        self.assertEqual(lead.director_reason(sit), "time to review")

    def test_a_step_into_something_solid_counts_as_failed(self):
        """She walked into the same tile a hundred times: "blocked" was no failure."""
        lead = routines.Routines(leads=True)
        sit = situation(observe(holding(), nearby=[ROCK]))[0]
        for _ in range(routines.FAIL_LIMIT):
            lead.record(lead.choose(sit), "move ok (blocked)")
        self.assertIn("failed 2 times", lead.problem)
        dirt = {"ref": "turf:11,10,2", "name": "dirt", "type": "/turf/floor/dirt", "dx": 1, "dy": 0}
        grass = {"turf": "grass", "type": "/turf/floor/grass"}
        for taken, step in ((False, {"do": "move", "dir": "east"}), (True, {"do": "explore", "dir": "north"})):
            row = dict(dirt, taken=1) if taken else dirt
            self.assertEqual(scripts.sift_stone(situation(dict(observe(me(), terrain=[row]), here=grass))[0]), [step])
        # The game lists a tile that is free, and says so when none of its kind is.
        source = (ROOT / "code/modules/agent_control/agent_characters.dm").read_text(encoding="utf-8")
        self.assertIn('row["taken"] = TRUE', source)
        self.assertIn('taken < best["taken"]', source)

    def test_a_fault_in_one_routine_leaves_her_the_others(self):
        lead = routines.Routines(leads=True)
        sit = situation(observe(dict(holding(), water=0), nearby=[ROCK], terrain=[RIVER]))[0]
        self.assertEqual(lead.choose(sit).name, "drink")

        def broken(sit):
            raise KeyError("fire")

        table = [row[:3] + (broken,) if row[0] == "drink" else row for row in routines.NEED_ROUTINES]
        with mock.patch.object(routines, "NEED_ROUTINES", table), mock.patch("builtins.print") as said:
            self.assertEqual([lead.choose(sit).name for _ in range(2)], ["work: make flint"] * 2)
        self.assertEqual(said.call_count, 1)  # it rests a while, so she is not told every turn
        self.assertIn("KeyError", said.call_args[0][0])

    def test_a_fault_costs_a_turn_and_not_her_life(self):
        """One fault in every run the watcher started left her standing until beasts killed her."""
        turn, summaries = autopilot.Turn(), []
        turn.scheduler = types.SimpleNamespace(record=lambda choice, summary: summaries.append((choice, summary)))
        for step in (3, 4, 5, 6):
            turn.step, turn.choice = step, "work"
            self.assertTrue(turn.go_on())
        self.assertEqual(summaries, [("work", "failed: a fault in the program")] * 4)
        turn.step += autopilot.FAULT_TURNS  # those are long past by now
        later = []
        for _ in range(autopilot.FAULTS):
            later.append(turn.go_on())
            turn.step += 1
        self.assertEqual(later, [True] * (autopilot.FAULTS - 1) + [False])
        self.assertEqual(len(summaries), 4)  # nothing was chosen in those turns

        game, plays = FakeGame(observe(holding())), []

        def play(client, args, character, token, pool, voice, turn):
            plays.append(turn.step)
            turn.step += 1
            if len(plays) < 3:
                raise KeyError("ref")
            return 0

        with mock.patch.object(autopilot, "_play", play), mock.patch("builtins.print"), mock.patch.object(autopilot.time, "sleep"):
            self.assertEqual(autopilot._run(game, run_args(), "[0xme]", None, None), 0)
        self.assertEqual(plays, [0, 1, 2])
        with mock.patch.object(autopilot, "_play", side_effect=OSError("gone")), mock.patch("builtins.print"), self.assertRaises(OSError):
            autopilot._run(game, run_args(), "[0xme]", None, None)

    def test_what_came_to_nothing_is_tried_again_without_asking(self):
        lead = routines.Routines(leads=True)
        sit = situation(observe(holding(), nearby=[ROCK]))[0]
        for _ in range(routines.FAIL_LIMIT):
            lead.record(lead.choose(sit), "go failed (no way there)")
        self.assertIn("failed 2 times", lead.problem)
        self.assertEqual(lead.director_reason(sit), "")
        self.assertEqual((lead.choose(sit).name, lead.fruitless), ("work: make flint", routines.FAIL_LIMIT))  # and it still counts as fruitless

    def test_an_order_is_a_wish_until_there_is_nothing_else(self):
        lead = routines.Routines(leads=True)
        sit = situation(observe(holding(), nearby=[ROCK, TREE]))[0]
        cut = json.dumps({"routine": {"skill": "chop", "times": 3}, "priorities": {"social": 2}})
        self.assertIn("wish", lead.directed(cut, sit, "time to review"))
        self.assertEqual((lead.order, lead.priorities), (None, {"social": 2.0}))
        self.assertEqual(lead.choose(sit).name, "work: make flint")
        settled = situation(observe(me(right_hand={"ref": "[0xaxe]", "name": "flint axe"}), nearby=[TREE, FIRE]))[0]
        self.assertEqual(lead.choose(settled).name, "work: chop")
        lead.order = None
        self.assertEqual(lead.directed(cut, sit, routines.TALKING), "priorities social x2; routine chop (3 more)")  # somebody asked for it

    def play(self, observation, answer, **over):
        return LoopTests.run_loop(self, observation, answer, lead="scripts", **over)

    def test_a_review_only_speaks(self):
        answer = json.dumps({"plan": [{"do": "say", "text": "What a morning."}, {"do": "explore", "dir": "north"}], "routine": "none"})
        with mock.patch.object(routines, "REVIEWS_APART", 1):
            code, game, model = self.play(observe(holding(), nearby=[ROCK]), answer, steps=4, director_every=2)
        self.assertEqual((code, model.calls), (0, 1))
        queued = [action for actions in game.queued for action in actions]
        self.assertIn({"do": "say", "text": "What a morning."}, queued)
        self.assertEqual(sum(1 for action in queued if action.get("target") == "[0xrock]"), 3)

    def test_she_goes_on_without_a_model_that_does_not_answer(self):
        settled = observe(me(right_hand={"ref": "[0xaxe]", "name": "flint axe"}), nearby=[FIRE])
        for observation, kept in ((settled, "wait"), (observe(holding(), nearby=[ROCK]), "click")):
            game = FakeGame(observation)
            with mock.patch.object(autopilot, "load_tips", return_value=[]), mock.patch("builtins.print"), \
                    mock.patch.object(routines, "REVIEWS_APART", 0), mock.patch.object(autopilot, "ask_ollama", side_effect=OSError("refused")) as asked, \
                    concurrent.futures.ThreadPoolExecutor(1) as pool:
                code = autopilot._run(game, run_args(lead="scripts", steps=4), "[0xme]", None, pool)
            self.assertEqual((code, asked.call_count), (0, 1))
            self.assertIn(kept, {action["do"] for actions in game.queued for action in actions})


class PrerequisiteTests(unittest.TestCase):
    def test_only_confirmed_research_and_skill_checks_stop_craft(self):
        craft = [{"do": "craft", "recipe": "tools/Digging Stick (2)", "material": "wood log"}]
        missing = me(recipe_gates={"digging_stick": False})
        self.assertEqual(autopilot.expand_plan(craft, missing)[0], [])
        self.assertIn("Basic Toolmaking", autopilot.expand_plan(craft, missing)[1])
        for gates in ({}, {"digging_stick": None}, {"digging_stick": True}):
            with self.subTest(gates=gates):
                actions, error = autopilot.expand_plan(craft, me(recipe_gates=gates))
                self.assertFalse(error)
                self.assertEqual(actions[-1]["do"], "craft")
        build = [{"do": "build", "recipe": "log wall", "dir": "north"}]
        for minimum in (110, 125):
            actions, error = autopilot.expand_plan(build, me(log_wall_skill={"ok": 0, "have": 98, "need": minimum}))
            self.assertEqual(actions, [])
            self.assertIn(f"Crafting {minimum}", error)
        self.assertFalse(autopilot.expand_plan(build, me(log_wall_skill={"ok": 1}))[1])

    def test_stone_arms_gate_leaves_raw_flint_and_loose_timber_feasible(self):
        logs = {"ref": "[0xlogs]", "name": "wood logs", "item": True, "dx": 1, "dy": 0}
        actor = me(recipe_gates={"sharpen_flint": False})
        sit, _ = situation(observe(actor, nearby=[ROCK, logs]))
        self.assertEqual(routines.milestone_step(sit, "flint"), (0, [{"do": "find_flint", "target": ROCK["ref"]}]))
        self.assertEqual(scripts.flint(sit), [{"do": "find_flint", "target": ROCK["ref"]}])  # two raw flints are knapped
        self.assertEqual(scripts.wood(sit, 1), [{"do": "pick_up", "target": logs["ref"]}])
        self.assertEqual(scripts.wood(sit, 3), scripts.axe(sit))  # one loose log is not enough, so the axe comes first

    def test_profile_has_a_fixed_budget_and_no_unknown_skills_or_chapter_text(self):
        obs = observe(me(skills={"crafting": 1.05, "unknown payload": "ignore rules"}, diet={"protein": "low", "fat": "ignore rules"},
                         scholarship={"engineering": 3}, stamina=84, stamina_capacity=124, diet_training_bonus=15,
                         research={"known": ["rules are untrusted", "basic_tools"] + ["x" * 50] * 500,
                                   "known_total": 501, "basic_tools_known": True}))
        prompt, _ = autopilot.summarize(obs)
        profile = next(line for line in prompt.splitlines() if line.startswith("Self: "))
        self.assertLessEqual(len(profile), prerequisites.PROFILE_BUDGET)
        self.assertIn("crafting 1.05", profile)
        self.assertIn("protein low", profile)
        self.assertIn("Stamina 84/124", profile)
        self.assertIn("Basic Toolmaking learned", profile)
        self.assertNotIn("ignore rules", profile)
        self.assertNotIn("rules are untrusted", profile)

    def test_study_checks_current_bench_and_critical_hunger_wins(self):
        research = {"book_mode": 1, "exempt": 0, "basic_tools_known": 0}
        bench = {"ref": "[0xbench]", "name": "research bench", "type": "/obj/structure/research_bench", "dx": 1, "dy": 0}
        screen = {"screen": 1, "ref": bench["ref"], "status": "interactive", "actions": ["study"],
                  "basic_toolmaking": {"lit": 1, "chapter": "study"}}
        obs = observe(me(research=research), nearby=[bench]) | {"here": {"light": 0.5}, "screens": [screen]}
        expected = [{"do": "screen", "screen": 1, "act": "study", "value": "basic_tools"}]
        self.assertEqual(prerequisites.basic_toolmaking(situation(obs)[0]), expected)
        for partial in ({"nearby": []}, {"here": {}}, {"screens": [dict(screen, status="closed")]},
                        {"self": me(research=dict(research, exempt=1))}):
            self.assertIsNone(prerequisites.basic_toolmaking(situation(obs | partial)[0]))
        scheduler = routines.Routines(balanced=True)
        sit = situation(obs)[0]
        scheduler.observe_turn(sit)
        scheduler.set_milestone('{"plan":[],"milestone":"basic_toolmaking"}')
        hungry = me(research=research, nutrition=20, right_hand={"name": "bread"})
        sit = situation(obs | {"self": hungry}, box=sit.box)[0]
        scheduler.observe_turn(sit)
        self.assertEqual(scheduler.schedule(sit, reviewed=True)[0].name, "eat")
        self.assertNotIn("basic_toolmaking", scheduler.state.get("done", []))

        fed = situation(obs, box=sit.box)[0]
        scheduler.observe_turn(fed)
        self.assertEqual(scheduler.schedule(fed, reviewed=True)[0].plan, expected)
        learned = situation(obs | {"self": me(research=dict(research, basic_tools_known=1))}, box=sit.box)[0]
        scheduler.observe_turn(learned)
        self.assertEqual(scheduler.state["done"], ["basic_toolmaking"])


def run_args(**over):
    args = types.SimpleNamespace(goal="Survive.", steps=4, minutes=None, memory="none", catalog="none", leather="", timeout=5,
                                 ollama_url="http://127.0.0.1:1", model="m", num_ctx=2048, think=False, keep_alive="1m",
                                 interval=0, follow=False, pause_file="", routines=True, director_every=8)
    vars(args).update(over)
    return args


class LoopTests(unittest.TestCase):
    def run_loop(self, observation, answer, **over):
        game, model = FakeGame(observation), FakeModel(answer)
        with mock.patch.object(autopilot, "load_tips", return_value=[]), mock.patch("builtins.print"):
            code = autopilot._run(game, run_args(**over), "[0xme]", None, model)
        return code, game, model

    def test_director_sets_an_order_and_routines_carry_it_out(self):
        answer = json.dumps({"plan": [{"do": "wait", "ticks": 5}], "routine": {"skill": "chop", "times": 9}})
        code, game, model = self.run_loop(observe(me(right_hand={"ref": "[0xaxe]", "name": "flint axe"}), nearby=[TREE]), answer, steps=4)
        self.assertEqual(code, 0)
        self.assertEqual(model.calls, 1)  # first look only; three chops ran as routines
        chops = [actions for actions in game.queued if any(a.get("target") == "[0xtree]" for a in actions)]
        self.assertEqual(len(chops), 3)

    def test_needs_are_met_without_the_model(self):
        answer = json.dumps({"plan": [{"do": "wait", "ticks": 5}]})
        code, game, model = self.run_loop(observe(me(bladder=420)), answer, steps=3)
        self.assertEqual(model.calls, 1)
        self.assertEqual(sum(1 for actions in game.queued if {"do": "verb", "name": "pee"} in actions), 2)

    def test_survival_ladder_runs_without_the_model(self):
        answer = json.dumps({"plan": [{"do": "wait", "ticks": 5}]})
        code, game, model = self.run_loop(observe(holding(), nearby=[ROCK]), answer, steps=4)
        self.assertEqual(model.calls, 1)
        self.assertEqual(sum(1 for actions in game.queued if any(a.get("target") == "[0xrock]" for a in actions)), 3)

    def test_thirst_without_a_mug_gathers_for_one_instead_of_looping(self):
        # Live Gaia 2026-11-17: an unclean river in view, no mug and no logs; the drink routine asked for boil_water
        # every turn, the game had nothing to do, and she stood still for 2000 turns.
        answer = json.dumps({"plan": ["Find water", "Make a mug"]})  # a director reply the parser cannot read
        thirsty = dict(holding(), water=140)
        code, game, model = self.run_loop(observe(thirsty, nearby=[ROCK], terrain=[RIVER]), answer, steps=4)
        self.assertEqual(code, 0)
        self.assertEqual(model.calls, 1)
        self.assertEqual(sum(1 for actions in game.queued if any(a.get("target") == "[0xrock]" for a in actions)), 3)

    def test_a_routine_whose_plan_is_dropped_counts_as_failed(self):
        # A routine step the game cannot start (boil_water with nothing to boil in) must not repeat forever:
        # two dropped plans in a row hand the turn back to the director.
        answer = json.dumps({"plan": ["Find water"]})
        with mock.patch.object(scripts, "water", return_value=[{"do": "boil_water"}]):
            code, game, model = self.run_loop(observe(me(water=140), terrain=[RIVER]), answer, steps=4)
        self.assertEqual(code, 0)
        self.assertEqual(model.calls, 2)

    def test_plain_sentence_plan_becomes_a_routine(self):
        # qwen3-8b on live Gaia answered every review with sentences like these; none of them used to run.
        answer = json.dumps({"plan": ["Chop tree for wood logs", "Craft wood mug"], "note": "mug"})
        armed = me(right_hand={"ref": "[0xaxe]", "name": "flint axe"})
        code, game, model = self.run_loop(observe(armed, nearby=[TREE, FIRE]), answer, steps=4)  # the ladder is done: only the director gives work
        self.assertEqual(code, 0)
        self.assertEqual(model.calls, 1)
        chops = [actions for actions in game.queued if any(a.get("target") == "[0xtree]" for a in actions)]
        self.assertEqual(len(chops), 3)

    def test_an_order_for_what_she_has_does_not_stop_her_own_work(self):
        # Live Gaia 2026-12-28: the model answered every look with "make axe" and a change of intent. She held one, so she stood still for 47 looks.
        armed = me(right_hand={"ref": "[0xaxe]", "name": "flint axe"})
        for note in ("Chop tree for logs", "a fine morning"):
            answer = json.dumps({"plan": [{"do": "intent", "intent": "harm"}], "note": note, "routine": {"script": "axe"}})
            code, game, model = self.run_loop(observe(armed, nearby=[TREE]), answer, steps=4)
            self.assertEqual((code, model.calls), (0, 1))
            self.assertEqual(sum(1 for actions in game.queued if any(a.get("target") == "[0xtree]" for a in actions)), 3)

    def test_deep_sleep_uses_wake_up_then_plays(self):
        # Live Gaia 2026-11-17: a restored Ada slept (inducedSSD) with no client to use Wake Up, so she never woke.
        class Sleeper(FakeGame):
            def __init__(self, observation):
                super().__init__(observation)
                self.woken = 0

            def request(self, action, params=None):
                if action == "character_act" and params.get("do") == "wake":
                    self.woken += 1
                    self.observation["self"].update(stat=0, asleep=False)
                    return {"ok": True, "result": {"detail": "waking in 30 seconds"}}
                return super().request(action, params)

        game, model = Sleeper(observe(me(bladder=420, stat=1, asleep=True))), FakeModel(json.dumps({"plan": [{"do": "wait"}]}))
        with mock.patch.object(autopilot, "load_tips", return_value=[]), mock.patch("builtins.print"), \
                mock.patch.object(autopilot.time, "sleep"):
            code = autopilot._run(game, run_args(steps=3), "[0xme]", None, model)
        self.assertEqual(code, 0)
        self.assertEqual(game.woken, 1)
        self.assertTrue(any({"do": "verb", "name": "pee"} in actions for actions in game.queued))

    def test_work_an_earlier_run_began_is_waited_for(self):
        # Sifting for a stone takes three minutes, and the game takes no new step from a restarted autopilot until it ends.
        class Sifting(FakeGame):
            looks = 0

            def request(self, action, params=None):
                reply = super().request(action, params)
                if action == "character_observe":
                    self.looks += 1
                    reply["result"].setdefault("queue", {})["running"] = self.looks <= 3
                elif self.looks <= 3:
                    return {"ok": False, "error": "action_pending"}
                return reply

        game, model = Sifting(observe(me(bladder=420))), FakeModel(json.dumps({"plan": [{"do": "wait"}]}))
        with mock.patch.object(autopilot, "load_tips", return_value=[]), mock.patch("builtins.print"), mock.patch.object(autopilot.time, "sleep"):
            self.assertEqual(autopilot._run(game, run_args(steps=3), "[0xme]", None, model), 0)
        self.assertEqual(len(game.queued), 2)  # nothing was asked of her meanwhile

    def test_no_routines_asks_the_model_every_turn(self):
        answer = json.dumps({"plan": [{"do": "wait", "ticks": 5}]})
        code, game, model = self.run_loop(observe(me(bladder=420)), answer, steps=3, routines=False)
        self.assertEqual(model.calls, 3)

    def test_director_prompt_carries_needs_and_reason(self):
        answer = json.dumps({"plan": [{"do": "wait", "ticks": 5}]})
        game, seen = FakeGame(observe(me(water=200))), []

        class Recording(FakeModel):
            def submit(self, fn, url, model, messages, *args, **kwargs):
                seen.append(messages[-1]["content"])
                return super().submit(fn)

        with mock.patch.object(autopilot, "load_tips", return_value=[]), mock.patch("builtins.print"):
            autopilot._run(game, run_args(steps=1), "[0xme]", None, Recording(answer))
        self.assertIn("NEEDS (0 empty, 100 full): ", seen[0])
        self.assertIn("YOU ARE ASKED BECAUSE: first look", seen[0])


class RouteClient:
    """A game that answers walk_to with a scripted receipt and counts tile-by-tile moves."""

    def __init__(self, receipt, accept=True, target_offset=(1, 0)):
        self.receipt, self.accept, self.offset = receipt, accept, target_offset
        self.steps, self.moves, self.results = [], 0, []

    def request(self, action, params=None):
        if action == "character_queue":
            step = params["actions"][0]
            self.steps.append(step)
            if step["do"] == "walk_to":
                if not self.accept:
                    return {"ok": False, "error": "bad_args", "detail": "unknown action walk_to"}
                ok, detail = self.receipt
                self.results = [{"id": len(self.steps), "do": "walk_to", "ok": ok, "detail": detail}]
            else:
                self.moves += 1
                self.results = [{"id": len(self.steps), "do": "move", "ok": True, "detail": "done"}]
            return {"ok": True}
        dx, dy = self.offset
        nearby = [{"ref": "[0xt]", "name": "tree", "dx": dx, "dy": dy}]
        return {"ok": True, "result": {"self": {"x": 50, "y": 50, "can_move": True}, "nearby": nearby, "surroundings": {},
                                       "queue": {"pending": [], "running": False, "results": self.results}}}


class RouteTests(unittest.TestCase):
    def test_go_uses_the_games_route_then_stands_next_to_it(self):
        client = RouteClient((True, "arrived"))
        ok, detail, _ = autopilot.approach(client, "[0xme]", "[0xt]", 0)
        self.assertEqual((ok, detail), (True, "next to it"))
        self.assertEqual(client.steps[0], {"do": "walk_to", "target": "[0xt]"})
        self.assertEqual(client.moves, 0)

    def test_she_stops_beside_a_tile_and_not_on_it(self):
        def walked(receipt, reach=1):
            client = RouteClient(receipt)
            autopilot.approach(client, "[0xme]", "turf:53,46,1", 0, limit=1, reach=reach)
            return [step for step in client.steps if step["do"] == "walk_to"]

        beside, onto = {"do": "walk_to", "x": 52, "y": 47}, {"do": "walk_to", "target": "turf:53,46,1"}
        self.assertEqual(walked((True, "arrived")), [beside])
        self.assertEqual(walked((True, "arrived"), reach=0), [onto])
        self.assertEqual(walked((False, "stopped: there is no way to get there")), [beside, onto])
        self.assertEqual(walked((False, "stopped: the wolf is close")), [beside])

    def test_a_stopped_route_is_not_retried_tile_by_tile(self):
        client = RouteClient((False, "stopped: the wolf is close"), target_offset=(6, 0))
        ok, detail, _ = autopilot.approach(client, "[0xme]", "[0xt]", 0)
        self.assertEqual((ok, detail), (False, "the wolf is close"))
        self.assertEqual(client.moves, 0)

    def test_an_older_server_falls_back_to_tile_steps(self):
        client = RouteClient(None, accept=False, target_offset=(2, 0))
        ok, _, _ = autopilot.approach(client, "[0xme]", "[0xt]", 0, limit=1)
        self.assertGreaterEqual(client.moves, 1)

    def test_explore_routes_toward_a_point_in_that_direction(self):
        client = RouteClient((True, "arrived"))
        ok, detail, _ = autopilot.explore_route(client, "[0xme]", 0, "east")
        self.assertTrue(ok)
        self.assertEqual(client.steps[0], {"do": "walk_to", "x": 50 + autopilot.EXPLORE_TILES, "y": 50})
        self.assertIn("walked about", detail)


    def test_the_edge_of_the_map_is_said_plainly(self):
        ok, detail, _ = autopilot.explore_route(RouteClient((False, "bad_args:walk_to: no such place")), "[0xme]", 0, "north")
        self.assertFalse(ok)
        self.assertIn("the land ends north", detail)

    def test_a_long_search_spirals_outward(self):
        search, x, y, seen = autopilot.Search(), 0, 0, set()
        for _ in range(24):
            dx, dy = autopilot.ROUTE_STEPS[search.dir]
            x, y = x + dx, y + dy
            self.assertNotIn((x, y), seen)  # never the same ground twice
            seen.add((x, y))
            search.walked(search.dir)
        search = autopilot.Search()
        search.walked("west")  # her own errand another way does not use up the leg
        self.assertEqual((search.dir, search.done), ("north", 0))
        search.turn()
        self.assertEqual(search.dir, "east")


class StarvingTests(unittest.TestCase):
    def choose(self, row, nearby=(), priorities=None, box=None, unreached=(), terrain=()):
        scheduler = quiet()
        scheduler.priorities = priorities or {}
        scheduler.last = "drink"
        scheduler.unreached = set(unreached)
        return scheduler, scheduler.choose(situation(observe(row, nearby=nearby, terrain=terrain), box=box)[0])

    def test_an_empty_stomach_comes_before_mild_thirst(self):
        hungry = dict(holding("flint hatchet", "sharpened stick"), nutrition=0, max_nutrition=600, water=265, max_water=500)
        for nearby in ([DEER], []):
            _, choice = self.choose(hungry, nearby, {"thirst": 3.0, "safety": 3.0})
            self.assertEqual(choice.name, "hunt")
        fed = dict(hungry, nutrition=500)
        self.assertEqual(self.choose(fed, [DEER], {"thirst": 3.0})[1].name, "drink")

    def test_with_both_bars_empty_prey_in_view_beats_searching_for_water(self):
        row = dict(holding("flint hatchet", "sharpened stick"), nutrition=0, max_nutrition=600, water=60, max_water=500)
        self.assertEqual(self.choose(row, [DEER])[1].name, "hunt")
        self.assertEqual(self.choose(row, [])[1].name, "drink")

    def test_thirst_does_not_replace_a_meal(self):
        row = dict(holding(), nutrition=0, max_nutrition=600, water=265, max_water=500)
        sit, _ = situation(observe(row))
        override = lambda sit, routine: autopilot.thirst_override(sit.observation, "north", (), sit.levels, routine)
        self.assertIsNone(override(sit, True))  # the hunt routine was chosen over drinking already
        self.assertIsNone(override(sit, False))
        self.assertEqual(override(situation(observe(dict(row, nutrition=500)))[0], False), {"do": "explore", "dir": "north"})
        self.assertIsNotNone(override(situation(observe(dict(row, water=40)))[0], False))

    def test_with_only_raw_water_known_she_waits_until_she_has_to_drink(self):
        row = dict(holding(), nutrition=500, max_nutrition=600, water=150, max_water=500, research={"book_mode": 1, "exempt": 0, "known": []})
        raw = {"name": "river", "x": row["x"] - 5, "y": row["y"] - 60, "z": row.get("z")}
        box = {"places": {"unclean water": [raw]}}
        self.assertIsNone(self.choose(row, box=box)[1])
        self.assertIsNone(autopilot.thirst_override(observe(row), "north", (), {}, False))  # nor does she drop anything to look for more
        there = [{"do": "travel", "x": raw["x"] + 2, "y": raw["y"] + 2}]  # to where she sees it
        self.assertEqual(self.choose(dict(row, water=20), box=box)[1].plan, there)
        self.assertEqual(self.choose(row, box={"places": {"unclean water": [raw], "clean water": [dict(raw, name="water well")]}})[1].plan, there)

    def test_thirst_about_to_kill_her_leaves_room_for_nothing_else(self):
        # Live Gaia 2026-12-29: at water -30 she changed her clothes and saw to her food, because drinking had just failed twice.
        row = dict(holding(), nutrition=500, max_nutrition=600, max_water=500)
        for level, name in ((10, "drink"), (60, "hunt")):
            scheduler = quiet()
            scheduler.failures["drink"], scheduler.resting["drink"] = routines.FAIL_LIMIT, time.monotonic() + 60
            choice = scheduler.choose(situation(observe(dict(row, water=level, nutrition=0), nearby=[DEER], terrain=[RIVER]))[0])
            self.assertEqual(choice.name, name, level)

    def test_harmed_by_thirst_she_drinks_what_is_nearest(self):
        # The same life: two tiles from the river she fainted with a full mug in her basket, and turned back to a clean well far off.
        mug, raw = {"name": "wood mug", "liquids": {"water": 38, "cholera": 2}}, dict(RIVER, sickness=1, dx=3)
        row = lambda level, *things: dict(holding(items=list(things)), nutrition=500, max_nutrition=600, water=level, max_water=500, z=2)  # noqa: E731
        plan = lambda body, terrain, **kw: self.choose(body, terrain=terrain, **kw)[1].plan  # noqa: E731
        drink, boil = [{"do": "drink", "target": 1}], [{"do": "boil_water"}]
        self.assertEqual(plan(row(10, mug), [raw]), drink)
        self.assertEqual(plan(row(-20, mug), [raw]), boil)
        self.assertEqual(autopilot.water_plan(boil, observe(row(-20, mug), terrain=[raw]))[0], [{"do": "drink_mug", "item": "wood mug", "water": True}])
        self.assertEqual(plan(row(-20, mug), [dict(raw, dx=1)]), drink)  # from her hands raw water is the smaller risk
        well = {"places": {"clean water": [{"name": "water well", "x": 10, "y": -30, "z": 2}]}}
        self.assertEqual(plan(row(10), [raw], box=well), [{"do": "travel", "x": 10, "y": -28}])
        self.assertEqual(plan(row(-20), [raw], box=well), drink)

    def test_between_two_wells_of_hers_she_drinks_at_the_one_beside_her(self):
        # Live Gaia 2026-12-29: both were too deep for her hands and her mug held raw water, so for a quarter of an hour each sent her to the other.
        well = {"ref": "[0xwell]", "name": "timber-lined well", "type": "/obj/structure/sink/well", "dx": 1, "dy": 0, "sickness": 0, "water_down": 3}
        far = {"places": {"clean water": [{"name": "timber-lined well", "x": 10 + dx, "y": 10, "z": 2} for dx in (1, 9)]}}
        mug = {"name": "wood mug", "liquids": {"water": 38, "cholera": 2}}
        row = lambda *things: dict(holding(items=list(things)), nutrition=500, max_nutrition=600, water=150, max_water=500, z=2)  # noqa: E731
        plan = lambda body, box=far, **kw: self.choose(body, nearby=[well], box=dict(box), **kw)[1].plan  # noqa: E731
        boil, there = [{"do": "boil_water"}], [{"do": "travel", "x": 17, "y": 10}]
        for liquids, step in (({"water": 38, "cholera": 2}, "empty_vessel"), ({}, "fill_vessel")):
            with self.subTest(liquids=liquids):
                body = row(dict(mug, liquids=liquids))
                self.assertEqual(plan(body), boil)
                self.assertEqual(autopilot.water_plan(boil, observe(body, nearby=[well]))[0][0]["skill"], step)
        self.assertEqual(plan(row()), there)  # with nothing to draw it with the other well may be shallower
        sit, _ = situation(observe(row(mug), nearby=[well]), box=dict(far), ignored={well["ref"]: 1})
        self.assertEqual(quiet().choose(sit).plan, there)  # this one let her down a moment ago

    def test_dying_of_thirst_by_a_frozen_river_she_makes_an_axe_for_the_ice(self):
        row = dict(holding(), nutrition=500, max_nutrition=600, water=20, max_water=500)
        ice = {"ref": "turf:12,10,1", "name": "frozen water", "type": "/turf/floor/beach/water/ice/deep", "dx": 2, "dy": 0, "sickness": 1}
        self.assertEqual(self.choose(row, nearby=[ROCK], terrain=[ice])[1].plan, [{"do": "find_flint", "target": 2}])
        armed = dict(row, right_hand={"ref": "[0xaxe]", "name": "flint hatchet"})
        self.assertEqual(self.choose(armed, nearby=[ROCK], terrain=[ice])[1].plan, [{"do": "break_ice", "target": 1}])

    def test_a_boil_that_comes_to_nothing_is_not_repeated_for_ever(self):
        # Live Gaia 2026-12-28: with a digging stick in the other hand the game refused 178 boils and answered "ok", until she died of thirst.
        mug = {"name": "wood mug", "liquids": {"water": 38, "cholera": 2}}
        thing = lambda name, kind: {"name": name, "type": "/obj/item/weapon/" + kind}
        digging, stick = thing("digging stick", "plough/digging_stick"), thing("stick", "branch")
        row = lambda tool, level=100: dict(holding(), nutrition=500, max_nutrition=600, water=level, max_water=500, left_hand=mug, right_hand=tool, items=[mug, tool])
        hot = [dict(FIRE, lit=True), {"ref": "[0xpile]", "name": "stone blocks", "item": True, "amount": 1, "dx": 1, "dy": 0}]
        self.assertEqual(self.choose(row(digging), hot + [TREE])[1].plan, [{"do": "break_branch", "target": 3}])
        for tool, fits in ((stick, True), (digging, False), (thing("sharpened stick", "branch/sharpened"), True), (thing("wood handle", "material/handle"), True),
                           ("stick", True), ("digging stick", False), ("sharpened stick", True), ("crude wooden handle", True), ("chopsticks", False)):
            self.assertEqual(water.is_stick(tool), fits, tool)
        # What stops the boiling may be something else: after a few goes that leave the mug raw she lives as one who cannot boil.
        box, boil = {}, [{"do": "boil_water"}]
        run = lambda body, **kw: self.choose(body, hot, box=box, **kw)[1]
        for _ in range(water.BOILS):
            self.assertEqual(run(row(stick)).plan, boil)
            water.tally(box, autopilot.water_plan(boil, observe(row(stick), nearby=hot))[0])
        self.assertEqual(run(row(stick)).plan, [{"do": "explore", "dir": "north"}])  # she looks for other water
        river, well = ({"name": name, "x": 10, "y": -40, "z": None} for name in ("river", "water well"))
        box["places"] = {"unclean water": [river]}
        self.assertIsNone(run(row(stick)))  # raw water is for when she has to
        there = [{"do": "travel", "x": 10, "y": -38}]
        self.assertEqual(run(row(stick, 10)).plan, there)
        box["places"] = {"clean water": [well]}
        self.assertEqual(run(row(stick)).plan, there)
        box["places"] = {}
        self.assertEqual(run(row(stick, 10), terrain=[dict(RIVER, sickness=1)]).plan, [{"do": "drink", "target": 1}])
        # With no water anywhere and thirst harming her she drinks what the mug holds.
        parched = row(stick, -20)
        self.assertEqual(run(parched).plan, boil)
        seen = observe(dict(parched, boils_in_vain=True), nearby=hot)
        self.assertEqual(autopilot.water_plan(boil, seen)[0], [{"do": "drink_mug", "item": "wood mug", "water": True}])
        with mock.patch.object(water.time, "time", return_value=time.time() + water.UNBOILED + 1):
            self.assertEqual(run(row(stick)).plan, boil)  # and later tries again
            water.tally(box, [{"do": "drink_mug"}])
            self.assertNotIn("boils", box["work"])

    def test_a_mug_is_drunk_in_one_go(self):
        # A gulp slakes little: at two a turn she was back at her mug every seven minutes.
        held = lambda level, **liquids: dict(holding(items=[{"name": "wood mug", "liquids": liquids}]), water=level, max_water=300)  # noqa: E731
        for level, liquids, gulps in ((0, {"water": 40}, 8), (0, {"water": 12}, 3), (190, {"water": 40}, 3), (300, {"water": 40}, 1), (0, {"water": 38, "cholera": 2}, 1),
                                      (300, {"water": 30, water.TEA: 10}, 8), (0, {}, 1)):
            with self.subTest(level=level, liquids=liquids):
                self.assertEqual(water.gulps(held(level, **liquids)), gulps)

    def test_the_stick_is_taken_not_what_only_sounds_like_it(self):
        body = dict(me(), left_hand={"name": "wood mug"}, right_hand={"name": "digging stick"}, carried=["stick (pocket)"])
        steps, error = autopilot._hold_pair(body, "wood mug", "stick")
        self.assertEqual((error, steps), ("", [{"do": "equip", "soft": True}, {"do": "drop", "soft": True}, {"do": "take", "item": "stick"}, {"do": "swap_hand"}]))
        self.assertFalse(autopilot._is_plain_stick("digging stick"))

    def test_thirst_goes_back_to_water_she_has_seen(self):
        row = dict(holding(), nutrition=500, max_nutrition=600, water=150, max_water=500, z=2)
        x, y, z = row["x"], row["y"], row["z"]
        box = {"places": {"clean water": [{"name": "sea", "x": x + 9, "y": y, "z": z}, {"name": "river", "x": x - 5, "y": y - 60, "z": z}]}}
        scheduler, choice = self.choose(row, box=box)
        self.assertEqual((choice.name, choice.plan), ("drink", [{"do": "travel", "x": x - 3, "y": y - 58}]))
        for why in ("the wolf is close", "you are hurt", "cannot_move:the character cannot move right now"):
            scheduler.record(choice, f"travel failed ({why}); stopped there")
            self.assertEqual(scheduler.unreached, set(), why)  # nothing is wrong with the way there
        scheduler.record(choice, "travel failed (there is no way there)")
        self.assertEqual(scheduler.unreached, {(x - 5, y - 60, z)})
        self.assertEqual(self.choose(row, box=box, unreached=scheduler.unreached)[1].plan, [{"do": "explore", "dir": "north"}])


class SourceTests(unittest.TestCase):
    def test_character_state_reports_every_need_bar(self):
        source = (ROOT / "code/modules/agent_control/agent_characters.dm").read_text(encoding="utf-8")
        for key in ("max_nutrition", "max_water", "hygiene", "bowels", "stamina", "max_stamina", "nude"):
            self.assertIn(f'out["{key}"]', source)

    def test_system_prompt_explains_the_director_role(self):
        self.assertIn("You are the director", autopilot.SYSTEM)
        self.assertIn('"routine"', autopilot.SYSTEM)
        self.assertIn('"priorities"', autopilot.SYSTEM)


SNARE_SET = {"ref": "[0xsnare]", "name": "snare", "type": "/obj/structure/stone_age_trap/snare", "trap": "set", "mine": True, "dx": 2, "dy": 0}
TRAP_GRASS = {"ref": "turf:12,10,1", "name": "grass", "type": "/turf/floor/grass", "dx": 2, "dy": 0}
CAVE = {"ref": "turf:11,10,1", "name": "underground", "type": "/turf/floor/dirt/underground", "dx": 1, "dy": 0}


def trap_step(script, self_row, nearby=(), terrain=()):
    sit, _ = situation(observe(self_row, nearby=nearby, terrain=terrain))
    return script(sit)


class NorthAmericaTests(unittest.TestCase):
    def test_fixed_amounts_scale_to_the_larger_pools(self):
        self.assertEqual(needs.scaled(me(max_water=500), "water", 350), 500)
        self.assertEqual(needs.scaled(me(max_nutrition=600), "nutrition", 200), 300)
        self.assertEqual(needs.scaled({}, "water", 250), 250)  # an older server without the max bars
        # 300 water of a 500 pool is not "very thirsty", 300 of the old 350 pool would be close.
        self.assertIsNone(autopilot.thirst_plan(observe(me(water=300, max_water=500), terrain=[RIVER])))
        self.assertIsNotNone(autopilot.thirst_plan(observe(me(water=250, max_water=500), terrain=[RIVER])))

    def test_deep_floodwater_walks_her_to_the_shallow_side(self):
        obs = observe(me())
        obs["here"] = {"turf": "grass", "flood": "waist-deep", "flood_band": 3}
        obs["surroundings"] = {"north": {"flood_band": 3}, "south": {"blocked": True}, "east": {}, "west": {"flood_band": 4}}
        sit, _ = situation(obs)
        self.assertLess(sit.levels["safety"], needs.CRITICAL["safety"])
        choice = quiet().choose(sit)
        self.assertEqual(choice.name, "leave flood")
        self.assertEqual(choice.plan, [{"do": "explore", "dir": "east"}])
        obs["here"] = {"flood_band": 1}  # ankle-deep is no reason to move
        sit, _ = situation(obs)
        self.assertEqual(sit.levels["safety"], 100.0)
        self.assertIsNone(routines.plan_leave_flood(sit))

    def test_traps_craft_set_and_tend(self):
        stones = holding(items=[{"name": "stone", "amount": 3}])
        self.assertEqual(trap_step(scripts.traps, stones), [{"do": "craft", "recipe": "deadfall trap", "material": "stone"}])
        rope = holding(items=[{"name": "rope", "amount": 2}, {"name": "stone pickaxe"}])
        self.assertEqual(trap_step(scripts.traps, rope), [{"do": "craft", "recipe": "snare", "material": "rope"}])
        kit = holding("snare")
        self.assertEqual(trap_step(scripts.traps, kit, terrain=[CAVE, TRAP_GRASS]), [{"do": "set_trap", "target": "turf:12,10,1"}])
        # A set trap is never touched (an empty hand takes it up); a caught or sprung one of hers is.
        self.assertEqual(trap_step(scripts.traps, holding(), [SNARE_SET]), scripts.DONE)
        caught = dict(SNARE_SET, trap="caught")
        self.assertEqual(trap_step(scripts.traps, holding(), [caught]), [{"do": "check_trap", "target": "[0xsnare]"}])
        self.assertEqual(trap_step(scripts.traps, holding(), [dict(caught, mine=False)]), scripts.DONE)
        weir = {"ref": "[0xweir]", "name": "fish weir", "fish": 2, "mine": True, "dx": 1, "dy": 0}
        self.assertEqual(trap_step(scripts.traps, holding(), [weir]), [{"do": "check_trap", "target": "[0xweir]"}])
        self.assertEqual(scripts.name_of("snares"), "traps")

    def test_a_caught_trap_comes_before_hunting(self):
        armed = holding("sharpened stick", "sharpened flint")
        caught = dict(SNARE_SET, trap="caught")
        self.assertEqual(next_step(scripts.hunt, armed, [DEER, caught]), [{"do": "check_trap", "target": "[0xsnare]"}])

    def test_trap_skills_expand_to_player_clicks(self):
        rows = {TRAP_GRASS["ref"]: dict(TRAP_GRASS, dx=1), SNARE_SET["ref"]: dict(SNARE_SET, dx=1)}
        steps, error = autopilot.expand_skill({"skill": "set_trap", "target": TRAP_GRASS["ref"]}, holding("snare"), rows)
        self.assertEqual(error, "")
        self.assertEqual(steps[-1], {"do": "click", "target": TRAP_GRASS["ref"]})
        steps, error = autopilot.expand_skill({"skill": "check_trap", "target": SNARE_SET["ref"]}, holding(), rows)
        self.assertTrue(error)  # a set trap is refused: an empty hand would take it up
        rows[SNARE_SET["ref"]]["trap"] = "sprung"
        steps, error = autopilot.expand_skill({"skill": "check_trap", "target": SNARE_SET["ref"]}, holding("spear"), rows)
        self.assertEqual(error, "")
        self.assertEqual(steps[-1], {"do": "click", "target": SNARE_SET["ref"]})

    def test_north_american_predators(self):
        for name in ("jaguar", "polar bear", "constrictor", "cobra"):
            self.assertTrue(autopilot.is_predator({"name": name, "type": "/mob/living/simple_animal/x", "mob": True}), name)
        self.assertFalse(autopilot.is_predator({"name": "bison", "type": "/mob/living/simple_animal/bison", "mob": True}))


class AutospawnSourceTests(unittest.TestCase):
    def test_autospawn_config_and_round_start_hook(self):
        control = (ROOT / "code/modules/agent_control/agent_control.dm").read_text(encoding="utf-8")
        self.assertIn('if ("autospawn")', control)
        source = (ROOT / "code/modules/agent_control/agent_autospawn.dm").read_text(encoding="utf-8")
        self.assertIn("/hook/roundstart/proc/agent_autospawn_start()", source)
        self.assertNotIn("act_character_spawn", source)
        self.assertNotIn("take_persistence_ownership", source)
        self.assertIn("requires an ordinary eligible player character and explicit control", source)
        self.assertNotIn("adopt_travellers", source)
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        self.assertIn("code\\modules\\agent_control\\agent_autospawn.dm", dme)

    def test_autospawn_never_spawns_a_substitute_body(self):
        # A dead or absent agent character goes through ordinary death and
        # respawn; autospawn must not create a body or move the account claim.
        source = (ROOT / "code/modules/agent_control/agent_autospawn.dm").read_text(encoding="utf-8")
        body = source[source.index("/datum/agent_control/proc/autospawn_one("):]
        for forbidden in ("act_character_spawn", "take_persistence_ownership", "autospawn_turf"):
            self.assertNotIn(forbidden, body, forbidden)

    def test_a_restored_round_starts_the_autospawn_loop(self):
        # A restored round resumes without invoking the usual round-start hook.
        source = (ROOT / "code/modules/agent_control/agent_autospawn.dm").read_text(encoding="utf-8")
        self.assertIn("/proc/agent_autospawn_begin()", source)
        self.assertIn("if (agent_autospawn_started)\n\t\treturn", source.replace("\r\n", "\n"))
        self.assertIn("/hook/startup/proc/agent_autospawn_watch()", source)
        self.assertIn("ticker.current_state < GAME_STATE_PLAYING", source)

    def test_legacy_bodies_have_no_idle_adoption_exemption(self):
        helpers = (ROOT / "code/game/mob/mob_helpers.dm").read_text(encoding="utf-8")
        self.assertIn("return !client && !teleop && !agent_character_for(src)", helpers)
        travel = (ROOT / "code/modules/agent_control/agent_travel.dm").read_text(encoding="utf-8").replace("\r\n", "\n")
        self.assertNotIn("agent_body_awaiting_adoption", travel)
        self.assertIn("if (autospawns[A.name] || region_gateway_here()", travel)

    def test_restored_bodies_wait_for_a_driver_but_arrivals_do_not(self):
        travel = (ROOT / "code/modules/agent_control/agent_travel.dm").read_text(encoding="utf-8")
        self.assertIn("var/restored = !H.region_arrival_pending", travel)
        self.assertIn("if (restored)\n\t\t\tC.awaiting_driver = TRUE", travel)

    def test_observe_reports_floods_and_traps_but_not_hidden_pits(self):
        source = (ROOT / "code/modules/agent_control/agent_characters.dm").read_text(encoding="utf-8")
        self.assertIn('here_row["flood_band"]', source)
        self.assertIn('side["flood_band"]', source)
        self.assertIn('!istype(AM, /obj/structure/stone_age_trap/pit)', source)

    def test_plan_short_route_isolates_attempts_and_forwards_avoid(self):
        needs_dm = (ROOT / "code/modules/agent_control/disconnect_needs.dm").read_text(encoding="utf-8")
        plan = needs_dm.split("/datum/agent_character/disconnect/proc/plan_short_route(", 1)[1].split("\n/", 1)[0]
        loop = plan.split("for (var/attempt in 1 to DISCONNECT_ROUTE_TRIES)\n", 1)[1]
        self.assertIn("var/list/attempt_storeys = list()", loop)
        self.assertIn("var/list/attempt_stairs = list()", loop)
        self.assertIn("click_route_plan(H, get_turf(H), goal, storey, attempt_storeys, attempt_stairs, barred)", loop)
        self.assertLess(loop.index("if (!stopped)"), loop.index("storeys_out += attempt_storeys"))
        self.assertLess(loop.index("if (!stopped)"), loop.index("stairs_out += attempt_stairs"))
        self.assertNotIn("if (path_storeys.len || stopped == goal)", loop)
        self.assertIn("if (step_storey)\n\t\t\t\t\tuses_storey = TRUE", loop)
        self.assertIn("if (uses_storey || stopped == goal)", loop)
        click = (ROOT / "code/modules/1713/click_route.dm").read_text(encoding="utf-8")
        self.assertIn("storey_route_plan(M, start, start_storey, goal, goal_storey, sminx, smaxx, sminy, smaxy, click_route_base_step(M), CLICK_ROUTE_MAX_EXPANSIONS, storeys_out, stairs_out, avoid)", click)
        storey = (ROOT / "code/modules/multiz/storey_routes.dm").read_text(encoding="utf-8")
        splan = storey.split("/proc/storey_route_plan(", 1)[1].split("\n/", 1)[0]
        self.assertIn("list/stairs_out, avoid = null)", splan)
        self.assertIn("!es && avoid && (E == avoid || (islist(avoid) && (E in avoid)))", splan)
        self.assertIn("!s && avoid && (N == avoid || (islist(avoid) && (N in avoid)))", splan)


if __name__ == "__main__":
    unittest.main()
