"""Up a tree when wolves or a bear come (tools/agent-control/trees.py), without the game."""
import sys
import time
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_arms import ada, beast, look  # noqa: E402
from test_needs_routines import me, observe, quiet, situation  # noqa: E402
from test_progress import hunted, standing_house  # noqa: E402

import arms  # noqa: E402
import autopilot  # noqa: E402
import trees  # noqa: E402

OAK = {"ref": "[0xoak]", "name": "oak tree", "type": "/obj/structure/wild/tree/live_tree", "climbable": 1, "dx": 1, "dy": 0}
CLIMB = {"do": "climb_tree", "target": "[0xoak]"}
FLINT = "sharpened flint"


class CostTests(unittest.TestCase):
    def test_what_bites_her_until_she_is_up(self):
        for foes, tree, lost in (([], OAK, 0), ([beast("wolf", 1)], OAK, 18), ([beast("wolf", 1), beast("wolf", 0, 1)], OAK, 36), ([beast("wolf", 1, stat=2)], OAK, 0),
                                 ([beast("brown bear", 1)], OAK, 50), ([beast("brown bear", 7)], OAK, 25), ([beast("wolf", 1)], dict(OAK, dx=4), 27), ([beast("jaguar", 5)], OAK, None)):
            self.assertEqual(trees.cost(look(ada(), OAK, *foes), tree), lost, foes)

    def test_the_tree_she_had_better_climb(self):
        near, far, bush = OAK, dict(OAK, ref="[0xfar]", dx=0, dy=-3), {"ref": "[0xb]", "name": "bush", "type": "/obj/structure/wild/bush", "dx": 0, "dy": 1}
        self.assertEqual(trees.refuge(look(ada(), bush, far, near))["ref"], "[0xoak]")
        self.assertIsNone(trees.refuge(look(ada(), bush, dict(near, dx=5))))
        box, wolf = {}, beast("wolf", 1)
        trees.leave(box, "[0xoak]")
        self.assertEqual(trees.refuge(look(ada(), far, near), box)["ref"], "[0xfar]")  # one that she failed to get up is left alone for a minute
        with patch.object(trees.time, "time", return_value=time.time() + trees.SHUT + 1):
            self.assertEqual(trees.refuge(look(ada(), far, near), box)["ref"], "[0xoak]")
        self.assertIsNone(trees.refuge(look(ada(), near, wolf), spared=18))
        self.assertIsNone(trees.refuge(look(ada(health=18), near, wolf)))  # she would be dead before she is up
        self.assertIsNotNone(trees.refuge(look(ada(health=19), near, wolf)))


class ReflexTests(unittest.TestCase):
    def test_from_a_pack_she_climbs_when_a_fight_would_cost_her_more(self):
        pack = [beast("wolf", 2), beast("wolf", 3)]
        steps, what = autopilot.reflex(look(ada(FLINT, health=70), OAK, *pack), None, hunted("wolf"))
        self.assertEqual((steps, what), ([CLIMB], "climbed a tree out of reach of the wolf"))
        self.assertEqual(autopilot.reflex(look(ada(health=100), OAK, *pack), None, hunted("wolf"))[0], None)  # with a good axe she lets them come
        self.assertNotIn(CLIMB, autopilot.reflex(look(ada(FLINT, health=70), *pack), None, hunted("wolf"))[0] or [])  # no tree, or an older game that names none
        self.assertEqual(autopilot.reflex(look(ada("", health=100), OAK, beast("wolf", 1)))[0], [CLIMB])  # bare hands
        self.assertEqual(autopilot.reflex(look(ada("", health=100, can_move=False), OAK, beast("wolf", 1)))[0], [{"do": "resist"}, CLIMB])
        house = hunted("wolf", **standing_house(x=46, y=52, door={"brackets": False, "bar": False, "lock": False}))
        self.assertIn("ran home", autopilot.reflex(look(ada(FLINT, health=70), OAK, *pack), None, house)[1])

    def test_from_a_bear_she_runs_while_she_is_the_faster_one(self):
        self.assertEqual(autopilot.reflex(look(ada(FLINT), OAK, beast("brown bear", 2)))[0][0]["do"], "flee")
        for slow in ({"health": 60}, {"health": 100, "water": 150}):
            self.assertEqual(autopilot.reflex(look(ada("", **slow), OAK, beast("brown bear", 2)))[0], [CLIMB], slow)
        self.assertEqual(autopilot.reflex(look(ada("", health=60), OAK, beast("brown bear", 4)))[0][0]["do"], "flee")  # it is not yet beside her, and would be before she is up
        self.assertEqual(autopilot.reflex(look(ada("", health=60), OAK, beast("alligator", 2)), None, hunted("alligator"))[0][0]["do"], "flee")  # that one anybody outwalks
        self.assertEqual(autopilot.reflex(look(ada("", health=45), OAK, beast("brown bear", 1)))[0][0]["do"], "flee")
        self.assertIn("fought", autopilot.reflex(look(ada("stone hatchet", health=45), beast("brown bear", 1)))[1])  # a good axe costs her less than its bites on the way
        self.assertEqual(autopilot.reflex(look(ada("stone hatchet", health=20), beast("brown bear", 1)))[0][0]["do"], "flee")

    def test_up_there_only_what_climbs_is_fought(self):
        up = ada(up_tree="[0xoak]")
        self.assertEqual(autopilot.reflex(look(up, beast("wolf", 1), beast("brown bear", 1, 1))), (None, ""))
        steps, what = autopilot.reflex(look(up, beast("wolf", 1), beast("jaguar", 0, 0)))
        self.assertEqual(steps, [{"do": "intent", "intent": "harm"}] + [{"do": "click", "target": beast("jaguar", 0, 0)["ref"], "alive": True}] * 3)
        self.assertIn("came up the tree", what)
        self.assertEqual(autopilot.reflex(look(up, beast("jaguar", 3))), (None, ""))
        self.assertIn("up in a tree", autopilot.summarize(look(up))[0])

    def test_she_stays_at_the_one_she_has_struck(self):
        first, second, box = beast("wolf", 1, ref="[0xa]"), beast("wolf", 0, 1, ref="[0xb]"), {}
        self.assertEqual(autopilot.reflex(look(ada(), first, second), None, box)[0][-1]["target"], "[0xa]")
        self.assertEqual(autopilot.reflex(look(ada(), second, first), None, box)[0][-1]["target"], "[0xa]")
        self.assertEqual(autopilot.reflex(look(ada(), second, dict(first, stat=2)), None, box)[0][-1]["target"], "[0xb]")

    def test_a_pack_is_kept_in_mind_like_a_bear(self):
        for armed, minded in (("hand axe", False), (FLINT, True), ("", True)):
            pack, box = [beast("wolf", 6, ref="[0xa]"), beast("wolf", 7, ref="[0xb]")], {}
            seen = look(ada(armed, health=70), *pack)
            autopilot.look_out(seen, box)
            self.assertEqual(sorted(box.get("beasts") or {}), ["[0xa]", "[0xb]"] if minded else [], armed)
            self.assertEqual(autopilot.beast_at_hand(look(ada(armed, health=70), beast("wolf", 3), beast("wolf", 4))) is not None, minded, armed)


class WornTests(unittest.TestCase):
    def test_an_axe_that_is_about_to_fall_apart_is_no_weapon(self):
        def holding(left):
            return ada("flint hatchet", left_hand={"name": FLINT}, items=[{"name": "flint hatchet", "condition": left}, {"name": FLINT}, {"name": "flint hatchet", "condition": 5, "in": "basket"}])

        self.assertEqual((arms.best(holding(60)), arms.best(holding(10))), ((50, True), (24, False)))
        self.assertEqual((autopilot.arm_steps(holding(60)), autopilot.arm_steps(holding(10))), ([], [{"do": "swap_hand"}]))
        packed = ada(FLINT, carried=["flint hatchet (in basket)"], items=[{"name": FLINT}, {"name": "flint hatchet", "condition": 5, "in": "basket"}])
        self.assertEqual((arms.best(packed), autopilot.arm_steps(packed)), ((24, True), []))


class AloftTests(unittest.TestCase):
    def turn(self, *rows, box=None, light=1.0, **kw):
        seen = dict(observe(me(up_tree="[0xoak]", **kw), rows), here={"light": light})
        sit, _ = situation(seen, box={} if box is None else box)
        choice = quiet().choose(sit)
        return choice.name, choice.plan

    def test_she_waits_until_they_have_gone(self):
        box, wolf = {}, beast("wolf", 5)
        self.assertEqual(self.turn(wolf, box=box), ("stay up the tree", [{"do": "wait", "ticks": 50}]))
        self.assertEqual(self.turn(box=box)[0], "stay up the tree")  # out of sight, just now
        for light, later, name in ((1.0, trees.GONE + 1, "climb down the tree"), (0.05, trees.GONE + 1, "stay up the tree"), (0.05, trees.GONE_DARK + 1, "climb down the tree")):
            with patch.object(trees.time, "time", return_value=time.time() + later):
                self.assertEqual(self.turn(box=dict(box, tree=dict(box["tree"])), light=light)[0], name, (light, later))
        self.assertEqual(self.turn(wolf, box={}, right_hand={"name": "hand axe"})[0], "climb down the tree")  # one that she comes off well against
        with patch.object(trees.time, "time", return_value=time.time() + trees.LONGEST + 1):
            self.assertEqual(self.turn(wolf, box=dict(box, tree=dict(box["tree"])))[0], "climb down the tree")  # she can't sit there for ever
            self.assertEqual(self.turn(beast("wolf", 2), box=dict(box, tree=dict(box["tree"])))[0], "stay up the tree")

    def test_she_sees_to_herself_up_there(self):
        bite = {"zone": "l_leg", "name": "bite", "damage": 30, "bleeding": 1, "open": 1}
        bandage = {"name": "cloth bandages", "type": "/obj/item/stack/medical/bruise_pack/bint", "ref": "[0xband]", "amount": 2}
        self.assertEqual(self.turn(beast("wolf", 3), wounds=[bite], health=70, right_hand=bandage)[1], [{"do": "treat", "target": 0}])
        river = {"ref": "[0xriver]", "name": "river", "type": "/turf/floor/beach/water/shallow", "dx": 2, "dy": 0, "sickness": 0}
        self.assertEqual(self.turn(beast("wolf", 3), river, water=60)[0], "stay up the tree")  # nothing below is worth the way down

    def test_back_on_the_ground_the_tree_is_forgotten(self):
        box = {"tree": {"since": 1, "seen": 1}}
        sit, _ = situation(dict(observe(me()), here={"light": 1.0}), box=box)
        quiet().choose(sit)
        self.assertNotIn("tree", box)


class Oak:
    """A game with one tree, which lets her up at the given try, or never."""

    def __init__(self, tries=1, dx=1, health=100, beasts=(), looks=0, **hands):
        self.tries, self.dx, self.up, self.queued, self.results = tries, dx, False, [], []
        self.looks, self.busy, self.aside = looks, 0, []  # how many looks a climb takes, how many are left, and what broke it off
        self.me, self.beasts = dict(ada("", health=health), ref="[0xme]", **hands), list(beasts)

    def request(self, action, args=None):
        if action == "character_queue":
            for step in args.get("actions") or []:
                self.queued.append({key: value for key, value in step.items() if key != "id"})
                self.results.append({"id": len(self.results) + 1, "do": step["do"], "ok": True})
                if step["do"] == "walk_to":
                    self.dx = 1
                elif step.get("name") == "Climb Tree":
                    self.tries -= 1
                    self.busy, self.up = self.looks, self.tries == 0 and not self.looks
            return {"ok": True}
        if action != "character_observe":
            self.aside.append(args)
            return {"ok": True}
        if self.busy:
            self.busy -= 1
            self.up = not self.busy
        body = dict(self.me, busy=bool(self.busy), **({"up_tree": "[0xoak]"} if self.up else {}))
        done = [row for row in self.results if row["id"] > args.get("queue_since", 0)]
        return {"ok": True, "result": {"self": body, "nearby": [dict(OAK, dx=self.dx), *self.beasts], "messages": [], "surroundings": {side: {"turf": "grass"} for side in ("north", "south", "east", "west")},
                                       "queue": {"pending": [], "running": False, "results": done}}}


class ClimbTests(unittest.TestCase):
    VERB = {"do": "verb", "name": "Climb Tree", "target": "[0xoak]"}

    def test_up_she_goes(self):
        game, box = Oak(dx=3), {}
        summary, _ = autopilot.execute(game, "[0xme]", [CLIMB], 0, box)
        self.assertIn("climb_tree ok (up the oak tree", summary)
        self.assertEqual(game.queued, [{"do": "stance", "move": "run"}, {"do": "walk_to", "x": 53, "y": 50, "flee": True}, self.VERB])
        self.assertEqual(autopilot.climb_tree(Oak(tries=2), "[0xme]", "[0xoak]", 0, {})[0], True)

    def test_no_wolf_and_no_bite_breaks_off_the_climb(self):
        """Any other long work ends with a step to the side when a beast is upon her."""
        wolf = beast("wolf", 1)
        game = Oak(looks=4, beasts=[wolf])
        self.assertEqual(autopilot.climb_tree(game, "[0xme]", "[0xoak]", 0, {})[:2], (True, "up the oak tree"))
        self.assertEqual((game.queued, game.aside), ([self.VERB], []))
        game = Oak(looks=4, beasts=[wolf])
        game.busy = 3
        autopilot.wait_for_queue(game, "[0xme]", 0, poll=0)
        self.assertTrue(game.aside[0]["break_off"])

    def test_a_tree_that_does_not_take_her_is_left_alone(self):
        game, box = Oak(tries=99), {}
        self.assertEqual(autopilot.climb_tree(game, "[0xme]", "[0xoak]", 0, box)[:2], (False, "could not get up the oak tree"))
        self.assertEqual((game.queued.count(self.VERB), list(box["treeless"])), (autopilot.CLIMBS, ["[0xoak]"]))

    def test_the_working_hand_is_empty(self):
        """A bite on a full hand makes it drop, and what a hand holds must not change on the way up."""
        axe, log = {"name": "hand axe"}, {"name": "wood logs"}
        for left, right, steps in ((None, None, []), (None, axe, ["swap_hand"]), (axe, log, ["drop"]), (log, axe, ["swap_hand", "drop"])):
            self.assertEqual([step["do"] for step in autopilot.bare_hand(ada("", left_hand=left, right_hand=right))], steps)

    def test_too_slow_to_run_she_climbs_on_her_flight(self):
        bear = beast("brown bear", 2)
        game = Oak(health=55, beasts=[bear])
        ok, detail, _ = autopilot.flee(game, "[0xme]", bear["ref"], 0, {})
        self.assertEqual((ok, detail), (True, "up the oak tree, out of reach of the brown bear"))


if __name__ == "__main__":
    unittest.main()
