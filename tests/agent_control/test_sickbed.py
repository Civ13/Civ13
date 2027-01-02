"""What Ada does about a grave illness (tools/agent-control/sickbed.py): water, a bed, and up again."""
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_progress import AXE, BENCH, ME, boards, ground, hunted, item, look, me, situation, standing_house  # noqa: E402

import autopilot  # noqa: E402
import goods  # noqa: E402
import progress  # noqa: E402
import prosperity  # noqa: E402
import routines  # noqa: E402
import sickbed  # noqa: E402
import water  # noqa: E402
import ways  # noqa: E402

BED = {"ref": "[0xbed]", "name": "bed", "type": "/obj/structure/bed/wood", "dx": 1, "dy": 0}
RIVER = dict(ground("/turf/floor/beach/water/shallow", 2, 0, "river"), sickness=1)
WAIT, UP = [{"do": "wait", "ticks": 50}], [{"do": "work", "steps": [{"do": "resist"}], "patience": 10, "why": "get out of bed"}]


def cholera(seconds, **kw):
    return dict({"type": "cholera", "severe": 1, "progression": seconds, "course": 0, "stage": "worsening", "remedy": 0}, **kw)


def sick(near=(), seconds=300, full=1.0, box=None, terrain=(), **kw):
    state = dict({"illness": cholera(seconds), "water": 300 * full, "known": ["basic_tools"]}, **kw)
    return situation(look(me(**state), near, terrain=terrain), box if box is not None else {"home": {"x": 50, "y": 50, "z": 1}})


def lies(**kw):
    return sick(buckled={"ref": BED["ref"], "type": BED["type"], "name": "bed"}, **kw)


class SickbedTests(unittest.TestCase):
    def plan(self, sit):
        return sickbed.plan(sit, routines.plan_drink)

    def test_she_drinks_whatever_is_near_and_then_lies_down(self):
        self.assertEqual(self.plan(sick([BED], full=0.5, terrain=[RIVER])), [{"skill": "drink", "target": RIVER["ref"]}])
        lie = {"do": "drag", "target": ME, "onto": BED["ref"]}
        self.assertEqual(self.plan(sick([BED], terrain=[RIVER]))[0]["steps"], [{"do": "walk_to", "x": 51, "y": 50}, lie])
        self.assertEqual(self.plan(sick([dict(BED, dx=0)]))[0]["steps"], [lie])
        self.assertEqual(self.plan(sick([BED], full=0.5))[0]["steps"][-1], lie)  # no water known: a search would only tire her
        self.assertEqual(self.plan(sick([BED], full=0.1))[0]["do"], "explore")

    def test_a_chair_a_strangers_bed_and_one_somebody_lies_in_are_not_hers(self):
        self.assertFalse(sickbed.is_bed({"type": "/obj/structure/bed/chair/wood"}))
        self.assertIsNone(self.plan(sick([BED], box={"home": {"x": 90, "y": 50, "z": 1}})))
        self.assertIsNone(self.plan(sick([BED, {"ref": "[0xhe]", "name": "Tom", "type": "/mob/living/human", "mob": True, "dx": 1, "dy": 0}])))

    def test_who_has_learned_to_make_one_makes_a_bed(self):
        known = ["basic_tools", "basic_furniture"]
        self.assertEqual(self.plan(sick(known=known, right=boards(4))), [{"do": "craft", "recipe": "bed", "material": goods.PLANK}])
        self.assertNotEqual(self.plan(sick(known=known, right=AXE)), None)  # wood for the planks first

    def test_her_house_has_a_bed_in_it(self):
        box = standing_house("cabin")
        with patch.object(prosperity, "room", return_value=""):
            sit = sick(box=box)
            self.assertEqual(self.plan(sit), progress._go_in(sit, progress._floor(prosperity.site_of(sit, "cabin"))[0]))
        with patch.object(prosperity, "room", return_value="cabin"):
            self.assertIsNone(self.plan(sick(box=box)))  # it stands without one, and she cannot make one yet

    def test_without_a_bed_she_works_on_until_it_is_about_to_lay_her_low(self):
        self.assertIsNone(self.plan(sick(seconds=600)))
        self.assertEqual(self.plan(sick(seconds=750, full=0.5, terrain=[RIVER])), [{"skill": "drink", "target": RIVER["ref"]}])
        self.assertEqual(self.plan(sick(seconds=750)), WAIT)
        self.assertEqual(self.plan(sick(seconds=750, box={"home": {"x": 70, "y": 50, "z": 1}}))[0]["do"], "travel")

    def test_the_cold_comes_first_and_a_light_illness_needs_no_bed(self):
        self.assertIsNone(self.plan(sick([BED], bodytemperature=270)))
        self.assertIsNone(self.plan(sick([BED], illness=dict(cholera(300), severe=0))))
        self.assertIsNone(self.plan(sick([BED], illness=None)))

    def test_she_lies_there_until_it_is_over_or_she_has_to_drink(self):
        for plan, sit in ((WAIT, lies()), (UP, lies(illness=None)), (UP, lies(full=0.1)), (UP, lies(bodytemperature=270)),
                          (WAIT, lies(full=0.1, seconds=1000))):  # laid low she cannot get up
            self.assertEqual(sickbed.abed(sit), plan)
        self.assertIsNone(sickbed.abed(sick()))
        herbs = lies(items=[item("healing herbs", "/obj/item/stack/medical/advanced/herbs", 3)])
        self.assertIn({"do": "use"}, sickbed.abed(herbs))

    def test_in_bed_nothing_else_is_asked_of_her(self):
        choice = routines.Routines().choose(lies(near=[dict(BENCH, dx=2)]))
        self.assertEqual((choice.name, choice.plan, choice.need), ("lie in bed", WAIT, "health"))
        choice = routines.Routines().choose(sick([BED]))
        self.assertEqual((choice.name, choice.need), ("sickbed", "health"))

    def test_a_beast_gets_her_out_of_bed_before_she_runs_or_fights(self):
        wolf = {"ref": "[0xwolf]", "name": "wolf", "type": "/mob/living/simple_animal/hostile/wolf", "mob": True, "stat": 0, "dx": 2, "dy": 0, "predator": True}
        with patch.object(autopilot, "is_predator", return_value=True):
            steps, what = autopilot.reflex(lies(near=[wolf]).observation, None, hunted("wolf"))
        self.assertEqual((steps[0]["steps"], what), ([{"do": "resist"}], "got out of bed because of the wolf"))

    def test_somebody_gravely_ill_may_drink_any_water(self):
        self.assertTrue(water.dying({"water": 250, "max_water": 500, "illness": cholera(10)}))
        self.assertFalse(water.dying({"water": 250, "max_water": 500, "illness": {"type": "a cold", "severe": 0}}))
        self.assertFalse(water.dying({"water": 250, "max_water": 500}))

    def test_what_she_may_drink_while_ill_is_not_refused(self):
        # On Gaia she asked for the puddle beside her some thirty times, and her own check called it unclean each time.
        ill, well = sick(full=0.5, terrain=[RIVER]).me, me(water=150)
        steps, wrong = autopilot.expand_skill({"skill": "drink", "target": RIVER["ref"]}, ill, {RIVER["ref"]: RIVER})
        self.assertEqual((wrong, steps[-1]["do"], steps[-1]["target"]), ("", "click", RIVER["ref"]))
        self.assertIn("unclean", autopilot.expand_skill({"skill": "drink", "target": RIVER["ref"]}, well, {RIVER["ref"]: RIVER})[1])

    def test_she_drinks_from_her_mug_unboiled_while_ill(self):
        mug = item("wood mug", ways.MUG, size=2, liquids={"water": 20, "cholera": 2})
        self.assertTrue(water.soon(sick(right=mug).observation))
        self.assertEqual(water.next_need(sick(right=mug).observation)[0], [{"do": "drink_mug", "item": "wood mug"}])
        self.assertFalse(water.soon(look(me(right=mug))))
        self.assertNotEqual(water.next_need(look(me(right=mug), [], terrain=[RIVER]))[0], [{"do": "drink_mug", "item": "wood mug"}])
        spoilt = dict(mug, liquids={"water": 20, "cholera": 2, "tannin": 2})
        self.assertEqual(water.next_need(sick(right=spoilt).observation)[0], [{"do": "tip_out", "item": "wood mug"}])

    def test_water_too_far_down_for_her_hands_comes_up_in_a_mug(self):
        well = {"ref": "[0xwell]", "name": "well", "type": "/obj/structure/sink/well/dug", "dx": 1, "dy": 0, "sickness": 1, "water_down": 4}
        self.assertTrue(water.too_deep(well))
        empty = item("wood mug", ways.MUG, size=2, liquids={})
        self.assertEqual(autopilot.thirst_plan(sick([well], right=empty, full=0.3).observation), {"do": "boil_water"})  # which fills the mug and drinks
        self.assertEqual(autopilot.thirst_plan(sick([well], full=0.3).observation)["do"], "explore")  # nine clicks at it gave her nothing
        self.assertIn("too far down", autopilot.expand_skill({"skill": "drink", "target": well["ref"]}, sick().me, {well["ref"]: well})[1])
        self.assertEqual(autopilot.thirst_plan(sick([dict(well, water_down=1)], full=0.3).observation), {"skill": "drink", "target": well["ref"]})


if __name__ == "__main__":
    unittest.main()
