"""What a fight costs Ada and when she takes it on (tools/agent-control/arms.py), against test fights on a private land."""
import sys
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools" / "agent-control"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import arms  # noqa: E402
import autopilot  # noqa: E402
from test_progress import hunted, standing_house  # noqa: E402

BEASTS = {"wolf": "wolf", "alligator": "alligator", "brown bear": "bear/boar/brown", "jaguar": "panther/jaguar", "lion": "sabertooth/lion"}


def beast(name, dx=2, dy=0, **kw):
    return dict({"ref": f"[0x{name[:3]}{dx}{dy}]", "name": name, "type": f"/mob/living/simple_animal/hostile/{BEASTS[name]}", "mob": True, "stat": 0, "dx": dx, "dy": dy}, **kw)


def ada(weapon="hand axe", health=100, **kw):
    held = {"name": weapon} if weapon else None
    return dict({"active_hand": "right", "right_hand": held, "left_hand": None, "intent": "help", "health": health, "x": 50, "y": 50, "z": 1}, **kw)


def look(me, *rows):
    return {"self": me, "nearby": list(rows), "messages": [], "here": {"light": 1}, "surroundings": {}}


class CostTests(unittest.TestCase):
    # Health lost of 100 in three fights each, with everything the animals had against somebody who only strikes back.
    FOUGHT = ((["wolf"], "hand axe", (8, 9, 9)), (["wolf"], "wood spear", (7, 11, 8)), (["wolf"], "sharpened stick", (9, 8, 6)), (["wolf"], "", (52, 47, 51)),
              (["wolf"] * 2, "hand axe", (25, 27, 31)), (["wolf"] * 2, "sharpened flint", (28, 46, 34)), (["wolf"] * 3, "hand axe", (60, 58, 66)),
              (["alligator"], "hand axe", (21, 26, 0)), (["alligator"], "stone hatchet", (21, 28, 30)), (["alligator"], "wood spear", (27, 22, 29)),
              (["alligator"], "sharpened stick", (56, 54, 47)), (["alligator"], "sharpened flint", (43, 82, 56)), (["brown bear"], "hand axe", (21, 12, 0)),
              (["brown bear"], "stone hatchet", (14, 29, 23)), (["brown bear"], "wood spear", (52,)), (["jaguar"], "hand axe", (23, 23, 19)))

    def test_it_is_near_what_test_fights_cost(self):
        for foes, weapon, lost in self.FOUGHT:
            with self.subTest(foes=foes, weapon=weapon):
                self.assertAlmostEqual(arms.cost(ada(weapon), [beast(name, dx + 1) for dx, name in enumerate(foes)]), sum(lost) / len(lost), delta=20)

    def test_the_dead_the_shy_and_things_cost_nothing(self):
        self.assertEqual(arms.cost(ada(), [beast("wolf", stat=2), {"name": "wolf pelt", "dx": 1, "dy": 0}, dict(beast("wolf"), name="boar")]), 0)

    def test_the_best_weapon_is_the_one_she_can_draw(self):
        lying = {"ref": "[0x7]", "name": "steel gladius", "item": True, "dx": 1, "dy": 0}
        self.assertEqual(arms.best(ada()), (40, True))
        self.assertEqual(arms.best(ada("wood logs", carried=["hand axe (belt)"])), (40, False))
        self.assertEqual((arms.best(ada(), [lying]), arms.best(ada(), [dict(lying, dx=-1, dy=-1)])), ((60, False), (60, False)))
        self.assertEqual(arms.best(ada(), [dict(lying, dx=2)]), (40, True))
        self.assertEqual(arms.best(ada(), [dict(lying, name="iron hatchet")]), (40, True))  # not worth laying the axe in her hand down for
        self.assertEqual(arms.best(ada("", left_hand={"name": "sharpened flint"})), (24, False))
        self.assertGreater(arms.cost(ada("wood logs", carried=["hand axe (belt)"]), [beast("brown bear")]), arms.cost(ada(), [beast("brown bear")]))  # drawing takes time


class StandTests(unittest.TestCase):
    def test_she_stands_where_she_comes_off_well(self):
        for rows, me, barred, answer in ((["wolf"], ada(health=30), False, True), (["wolf"], ada("", health=100), False, False), (["wolf"], ada(health=20), False, False),
                                         (["wolf"] * 2, ada(health=75), False, True), (["wolf"] * 2, ada(health=60), False, False), (["wolf"] * 3, ada(), False, True),
                                         (["wolf"] * 3, ada(health=85), False, False), (["jaguar"], ada(health=60), False, True), (["lion"], ada("sharpened flint", health=60), False, False),
                                         (["alligator"], ada(), False, False), (["alligator"], ada(), True, True), (["alligator"], ada(health=80), True, False),
                                         (["alligator"], ada("sharpened flint"), True, False), (["brown bear"], ada("stone hatchet"), True, True)):
            foes = [beast(name, dx + 1) for dx, name in enumerate(rows)]
            with self.subTest(rows=rows, me=me, barred=barred):
                self.assertEqual(arms.stands(me, foes, foes[0], barred), answer)

    def test_the_first_blow_at_a_fast_one_is_hers(self):
        steps, what = autopilot.reflex(look(ada("wood logs", carried=["hand axe (belt)"]), beast("jaguar", 3)), None, hunted("jaguar"))
        self.assertEqual(steps[-1], {"do": "strike", "target": beast("jaguar", 3)["ref"]})
        self.assertIn({"do": "take", "item": "hand axe"}, steps)
        self.assertIn("went for the jaguar", what)
        self.assertEqual(autopilot.reflex(look(ada(health=50), beast("jaguar", 3)), None, hunted("jaguar"))[0][0]["do"], "flee")
        self.assertEqual(autopilot.reflex(look(ada(), beast("alligator", 3)), None, hunted("alligator"))[0][0]["do"], "flee")  # anybody outwalks it

    def test_about_her_home_she_goes_for_what_she_could_run_from(self):
        door = {"brackets": False, "bar": False, "lock": False}
        near, far = (hunted("alligator", **standing_house(x=x, y=54, door=door)) for x in (50, 90))
        for box, does in ((near, "strike"), (far, "flee")):
            self.assertEqual(autopilot.reflex(look(ada(), beast("alligator", 3)), None, box)[0][-1]["do"], does)
        self.assertEqual(near["fight"]["ref"], beast("alligator", 3)["ref"])
        ref = near["fight"]["ref"]
        hurt = look(ada(health=45), beast("alligator", 1, ref=ref))
        self.assertIn("fought", autopilot.reflex(hurt, None, near)[1])  # once at it she goes on
        self.assertEqual(autopilot.reflex(look(ada(health=25), beast("alligator", 1, ref=ref)), None, near)[0][0]["do"], "flee")
        near["fight"]["at"] = time.time() - autopilot.FIGHT - 1
        self.assertEqual(autopilot.reflex(hurt, None, near)[0][0]["do"], "flee")

    def test_thrown_down_she_gets_up_before_she_strikes(self):
        wolf = beast("wolf", 1)
        self.assertEqual([step["do"] for step in autopilot.reflex(look(ada(can_move=False), wolf))[0]][:1], ["resist"])
        for kept in ({}, {"can_move": False, "buckled": "a bed"}, {"can_move": False, "stat": 1}):
            self.assertNotIn({"do": "resist"}, autopilot.reflex(look(ada(**kept), wolf))[0], kept)

    def test_from_a_pack_she_runs_home_while_she_is_hurt(self):
        pack, box = [beast("wolf", 2), beast("wolf", 3)], hunted("wolf", **standing_house(x=46, y=52, door={"brackets": False, "bar": False, "lock": False}))
        steps, what = autopilot.reflex(look(ada(health=55), *pack), None, box)
        self.assertEqual(steps, [{"do": "flee", "target": pack[0]["ref"]}])
        self.assertIn("ran home", what)
        self.assertNotEqual(autopilot.reflex(look(ada(), *pack), None, box)[0], steps)
        self.assertNotIn("flee", str(autopilot.reflex(look(ada(health=55), *pack), None, {})[0]))  # they are as fast as she is


if __name__ == "__main__":
    unittest.main()
