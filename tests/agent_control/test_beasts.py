"""What Ada keeps in mind about strong animals she met (tools/agent-control/beasts.py), without the game."""
import sys
import time
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_progress import item, look, me, situation  # noqa: E402

import autopilot  # noqa: E402
import beasts  # noqa: E402
import homestead  # noqa: E402
import routines  # noqa: E402
import scripts  # noqa: E402

BEAR = {"ref": "[0xbear]", "name": "brown bear", "type": "/mob/living/simple_animal/hostile/bear", "mob": True, "stat": 0, "dx": 6, "dy": 0}
OPEN = {side: {"turf": "grass"} for side in beasts.STEPS}


def seen(*rows, at=(50, 50), light=1.0, **here):
    return {"self": {"x": at[0], "y": at[1], "z": 1, "health": 100}, "here": dict({"light": light}, **here), "surroundings": OPEN, "nearby": list(rows)}


class MemoryTests(unittest.TestCase):
    def test_out_of_sight_is_not_out_of_mind(self):
        box = {}
        autopilot.look_out(seen(BEAR), box)
        self.assertEqual(box["beasts"]["[0xbear]"]["at"], [56, 50, 1, 0])
        autopilot.look_out(seen(at=(40, 50)), box)
        self.assertEqual(beasts.about(box, (60, 52, 1)), "brown bear")
        self.assertEqual(beasts.about(box, (66, 50, 1)) + beasts.about(box, (56, 50, 2)) + beasts.about(box, (56, 50, 1, -3)), "")
        with patch.object(beasts.time, "time", return_value=time.time() + beasts.STAYS + 1):
            self.assertEqual(beasts.about(box, (56, 50, 1)), "")

    def test_she_sees_that_it_has_gone(self):
        for light, at, gone in ((1.0, (50, 50), True), (1.0, (49, 50), False), (0.1, (53, 50), False), (0.1, (54, 50), True)):
            box = {}
            autopilot.look_out(seen(BEAR), box)
            autopilot.look_out(seen(at=at, light=light), box)
            self.assertEqual(not box["beasts"], gone, (light, at))

    def test_one_that_bit_her_is_minded_for_longer_and_one_that_comes_nearer_is_after_her(self):
        box = {}
        autopilot.look_out(seen(BEAR), box)
        self.assertFalse(beasts.is_coming(box, BEAR))
        self.assertEqual(autopilot.reflex(seen(BEAR), None, box), (None, ""))
        nearer = dict(BEAR, dx=4 + 1, dy=1)
        autopilot.look_out(seen(nearer), box)
        self.assertFalse(beasts.is_coming(box, nearer))  # it only wanders about
        box = {}
        autopilot.look_out(seen(dict(BEAR, dx=7)), box)
        autopilot.look_out(seen(nearer), box)
        self.assertTrue(beasts.is_coming(box, nearer))
        self.assertEqual(autopilot.reflex(seen(nearer), None, box)[0], [{"do": "flee", "target": "[0xbear]"}])
        beasts.came_for_her(box, "[0xbear]")
        with patch.object(beasts.time, "time", return_value=time.time() + beasts.STAYS + 1):
            self.assertEqual(beasts.about(box, (55, 51, 1)), "brown bear")

    def test_a_wolf_that_draws_back_is_left_alone(self):
        wolf = dict(BEAR, ref="[0xwolf]", name="wolf", type="/mob/living/simple_animal/hostile/wolf", dx=3)
        def says(line, box, row=wolf, **at):
            look = seen(dict(row, **at))
            look["self"]["name"], look["messages"] = "Ada", [{"id": 1, "text": line}] if line else []
            autopilot.look_out(look, box)
            return autopilot.reflex(look, None, box)[0] is not None
        for line, hunts in (("", False), ("The wolf crouches low and begins stalking Ada.", True), ("The wolf crouches low and begins stalking Bo.", False), ("The wolf backs away warily from Ada.", False)):
            self.assertEqual(says(line, {}), hunts, line)
        box = {}
        for line, hunts in (("The wolf crouches low and begins stalking Ada.", True), ("", True), ("The wolf backs away warily from Ada.", False)):
            self.assertEqual(says(line, box), hunts, line)
        self.assertTrue(says("", {}, dx=1))  # right beside her
        self.assertTrue(says("", {}, BEAR, dx=3))  # a bear roars first, and means it
        box = {}
        self.assertFalse(says("", box, dx=6))
        self.assertTrue(says("", box, dx=3))  # it came for her, so it is after her
        box = {}
        says("", box)
        self.assertEqual((beasts.about(box, (53 + beasts.EASY_NEAR, 50, 1)), beasts.about(box, (53 + beasts.NEAR, 50, 1))), ("wolf", ""))  # and she works nearer to it

    def test_a_male_bear_is_no_wild_boar(self):
        """The game calls him a "brown bear boar"."""
        for name, hunts in (("brown bear boar", True), ("polar bear boar", True), ("brown bear sow", True), ("wild boar", False), ("buffalo bull", False)):
            row = dict(BEAR, name=name, dx=3, type="/mob/living/simple_animal/hostile/" + name.split()[-1])
            self.assertEqual((autopilot.is_shy(row), autopilot.is_strong_predator(row), autopilot.beast_at_hand(seen(row)) is not None), (not hunts, hunts, hunts), name)
            self.assertEqual(autopilot.reflex(seen(row), None, {})[0], [{"do": "flee", "target": "[0xbear]"}] if hunts else None)

    def test_one_that_has_bitten_her_is_run_from_at_sight(self):
        box = {}
        autopilot.look_out(seen(BEAR), box)
        self.assertEqual(autopilot.reflex(seen(BEAR), None, box), (None, ""))
        beasts.came_for_her(box, "[0xbear]")
        self.assertEqual(autopilot.reflex(seen(BEAR), None, box)[0], [{"do": "flee", "target": "[0xbear]"}])
        self.assertEqual(beasts.last_seen(box, "[0xbear]"), [56, 50, 1, 0])
        self.assertEqual((beasts.has_bitten(box, "[0x9]"), beasts.last_seen({}, "[0x9]")), (False, None))
        box = {}
        autopilot.look_out(seen(BEAR), box)
        said = seen(BEAR)
        said["self"]["name"], said["messages"] = "Ada", [{"id": 1, "text": "The brown bear bites Ada!"}]
        self.assertEqual(autopilot.reflex(said, None, box)[0], [{"do": "flee", "target": "[0xbear]"}])
        self.assertTrue(beasts.has_bitten(box, "[0xbear]"))

    def test_what_a_plan_leads_to(self):
        box = {}
        autopilot.look_out(seen(BEAR, at=(50, 50)), box)
        far = seen({"ref": "[0xlog]", "dx": 10, "dy": 0}, {"ref": "[0xnear]", "dx": -1, "dy": 0}, at=(42, 50))
        for plan, risky in (([{"do": "travel", "x": 52, "y": 50}], True), ([{"do": "travel", "x": 42, "y": 60}], False),
                            ([{"skill": "pick_up", "target": "[0xlog]"}], True), ([{"skill": "pick_up", "target": "[0xnear]"}], False),
                            ([{"do": "work", "steps": [{"do": "walk_to", "x": 55, "y": 51}]}], True), ([{"do": "work", "steps": [{"do": "walk_to", "x": 55, "y": 51, "storey": -1}]}], False),
                            ([{"skill": "drink", "target": "turf:57,50,1"}], True), ([{"do": "explore", "dir": "east"}], True), ([{"do": "explore", "dir": "west"}], False),
                            ([{"do": "craft", "recipe": "loom"}], False)):
            self.assertEqual(bool(beasts.awaits(box, plan, far)), risky, plan)
        self.assertEqual((beasts.bearing(box, far, "east"), beasts.bearing(box, far, "north"), beasts.bearing({}, far, "east")), ("north", "north", "east"))
        box["project"] = {"x": 53, "y": 52}
        self.assertTrue(beasts.awaits(box, [{"do": "build_next"}], far))
        self.assertFalse(beasts.awaits(box, [{"do": "travel", "x": 45, "y": 50}], seen(at=(55, 53))))  # away from it is no risk


    def test_a_place_with_a_beast_on_the_only_way_waits(self):
        box, home = {}, [{"do": "travel", "x": 90, "y": 50}]
        beasts.bar(box, "jaguar", 90, 50)
        self.assertEqual(beasts.awaits(box, home, seen()), "jaguar")
        self.assertEqual(beasts.awaits(box, [{"do": "work", "steps": [{"do": "walk_to", "x": 91, "y": 51}]}], seen()), "jaguar")  # nor beside it
        self.assertEqual(beasts.awaits(box, [{"do": "travel", "x": 70, "y": 50}], seen()), "")
        self.assertEqual(beasts.awaits(box, home, seen(at=(90, 51))), "")  # she is there already
        with patch.object(beasts.time, "time", return_value=time.time() + beasts.BARRED + 1):
            self.assertEqual(beasts.awaits(box, home, seen()), "")

    def test_a_slow_one_is_left_less_ground(self):
        for name, ground in (("alligator", beasts.EASY_NEAR), ("brown bear", beasts.NEAR)):
            box = {}
            autopilot.look_out(seen(dict(BEAR, name=name)), box)
            for off in (ground, ground + 1):
                self.assertEqual(bool(beasts.about(box, (56 + off, 50, 1))), off == ground, (name, off))
                self.assertEqual(bool(beasts.awaits(box, [{"do": "travel", "x": 56 - off, "y": 50}], seen(at=(30, 50)))), off == ground, (name, off))

    def test_she_goes_to_look_whether_it_has_gone(self):
        box, start = {}, time.time()
        autopilot.look_out(seen(BEAR), box)
        def scout(after, **kw):
            with patch.object(beasts.time, "time", return_value=start + after):
                return beasts.scout(box, seen(at=(32, 41), **kw))
        self.assertIsNone(scout(beasts.QUIET - 5))
        self.assertIsNone(scout(beasts.QUIET + 5, light=0.1))
        self.assertEqual(scout(beasts.QUIET + 5), [{"do": "travel", "x": 50, "y": 47}])  # six tiles from where it was
        self.assertIsNone(scout(beasts.QUIET + 10))  # she has been there: next time she lets twice as long go by
        self.assertIsNotNone(scout(2 * beasts.QUIET + 5))
        beasts.came_for_her(box, "[0xbear]")
        self.assertIsNone(scout(5 * beasts.QUIET))

    def grunts(self, dx, dy, sound="alligator_grunt", kind="animal", **kw):
        return dict(seen(**kw), news={"sounds": [{"id": 1, "sound": sound, "dx": dx, "dy": dy, "kind": kind}]})

    def test_one_that_calls_is_known_without_being_seen(self):
        box, start, door = {}, time.time(), (52, 48, 1)
        autopilot.look_out(self.grunts(3, -2), box)
        self.assertEqual(box["beasts"]["heard alligator"]["at"], [53, 48, 1, 0])
        self.assertEqual((beasts.lurks(box, door, 6), beasts.lurks(box, (52, 60, 1), 6), beasts.about(box, (54, 50, 1))), ("alligator", "", "alligator"))
        with patch.object(beasts.time, "time", return_value=start + beasts.SILENT + 1):
            self.assertEqual((beasts.lurks(box, door, 6), beasts.about(box, (54, 50, 1))), ("", ""))  # silence: it has given up
        for quiet in (self.grunts(3, 0, "cow_1"), self.grunts(3, 0, kind="gunshot"), self.grunts(None, None), seen()):
            box = {}
            autopilot.look_out(quiet, box)
            self.assertFalse(box.get("beasts"))

    def test_the_one_she_hears_is_the_one_she_saw(self):
        box, gator = {}, dict(BEAR, ref="[0xgat]", name="alligator", dx=7)
        autopilot.look_out(seen(gator), box)
        autopilot.look_out(self.grunts(9, 0), box)
        self.assertEqual({ref: row["at"][:2] for ref, row in box["beasts"].items()}, {"[0xgat]": [59, 50]})
        box = {}
        autopilot.look_out(self.grunts(-9, 0), box)
        self.assertEqual(list(box["beasts"]), ["heard alligator"])
        autopilot.look_out(dict(self.grunts(7, 0), nearby=[gator]), box)
        self.assertEqual(list(box["beasts"]), ["[0xgat]"])

    def test_about_her_home_one_she_can_kill_keeps_her_from_nothing(self):
        axe, box = {"name": "hand axe"}, {"work": {"maker": {"shop": {"at": [50, 50, 1]}}}}
        for held, health, goes in ((axe, 100, True), (axe, 70, False), (None, 100, False)):
            look = self.grunts(5, 0)
            look["self"].update(right_hand=held, health=health)
            box.pop("beasts", None)
            autopilot.look_out(look, box)
            self.assertEqual((beasts.awaits(box, [{"do": "travel", "x": 54, "y": 50}], look) == "", beasts.lurks(box, (54, 50, 1), 6) == ""), (goes, goes), (held, health))


WELL = {"x": 75, "y": 50, "z": 1, "name": "well"}


class ChoiceTests(unittest.TestCase):
    def met(self, *rows, box=None, at=(50, 50), **kw):
        """A look at (50, 50) by somebody who saw a bear at (75, 50) a moment ago."""
        box = {} if box is None else box
        autopilot.look_out(seen(dict(BEAR, dx=5), at=(70, 50)), box)
        return situation(look(me(x=at[0], y=at[1], **kw), rows, light=1.0), box)

    def test_she_goes_to_other_water_than_the_bears(self):
        box = {"places": {"clean water": [WELL, dict(WELL, x=20)]}}
        self.assertEqual(scripts.known_water(situation(look(me()), box)), (75, 50, 1))
        self.assertEqual(scripts.known_water(self.met(box=box)), (20, 50, 1))
        box["places"]["clean water"].pop()
        self.assertIsNone(scripts.known_water(self.met(box=box)))

    def test_nothing_that_lies_beside_it_is_picked(self):
        log = dict(item("wood log", "/obj/item/stack/material/wood", 1), item=True, dy=0)
        sit = self.met(dict(log, ref="[0xa]", dx=5), dict(log, ref="[0xb]", dx=1), at=(66, 50))
        self.assertEqual([row["ref"] for row in sit.rows() if row.get("item")], ["[0xb]"])

    def choose(self, sit, needs_plan=None, work=None, others=None):
        """What she does when her thirst asks for one plan, her work for another, and her other jobs for a third."""
        routine = routines.Routines(leads=True)
        sit.box.setdefault("work", {})["now"] = "axe"
        table = (("drink", "thirst", 70, lambda _: needs_plan),)
        with patch.object(routines, "NEED_ROUTINES", table), patch.object(routine, "_work", lambda _: ("work: build", work)), \
                patch.object(routines.progress, "step", lambda _: others):
            choice = routine.choose(sit)
        return (choice.name, choice.plan) if choice else (None, routine.problem)

    def test_a_need_or_a_job_beside_it_waits_and_another_job_comes_first(self):
        there, here, apart = ([{"do": "travel", "x": x, "y": 50}] for x in (72, 51, 40))
        self.assertEqual(self.choose(self.met(water=20), there, here), ("work: build", here))
        self.assertEqual(self.choose(self.met(water=20), apart, here), ("drink", apart))
        self.assertEqual(self.choose(self.met(), None, there, apart)[1], apart)
        for plans in ((there, None, None), (None, there, None)):
            name, plan = self.choose(self.met(water=20), *plans)
            self.assertEqual((name, plan[0]["do"]), ("wait: the brown bear is about", "wait"))
        waited = self.met(water=20)
        waited.box["beasts"]["[0xbear]"]["seen"] -= beasts.QUIET + 1
        self.assertEqual(self.choose(waited, there), ("see whether the brown bear has gone", [{"do": "travel", "x": 69, "y": 50}]))
        later = self.met(water=20)
        with patch.object(beasts.time, "time", return_value=time.time() + beasts.STAYS + 1):
            self.assertEqual(self.choose(later, there, here), ("drink", there))


class HouseTests(unittest.TestCase):
    def test_she_stays_in_longer_each_time_it_is_still_there(self):
        box, now = {}, time.time()
        spans = []
        for _ in range(5):
            with patch.object(homestead.time, "time", return_value=now):
                homestead.hide(box)
            spans.append(round(box["work"]["shelter"]["until"] - now))
            now += spans[-1] + 30
        self.assertEqual(spans, [60, 120, 240, 480, 480])
        with patch.object(homestead.time, "time", return_value=now + homestead.HIDE_AGAIN):
            homestead.hide(box)
        self.assertEqual(box["work"]["shelter"]["span"], homestead.HIDE)

    def test_she_stays_in_while_she_hears_one_at_her_door(self):
        site = {"x": 60, "y": 60, "z": 1, "door": {"brackets": False, "bar": False, "lock": False}}
        within, front = homestead.doorway(dict(site, name="hut"))[1:]
        for at, dx, stays in ((within, 2, True), (within, 9, False), ((front[0], front[1] - 9), 2, False)):
            box = {"prosperity": {"buildings": {"hut": site}}}
            sit = situation(look(me(x=at[0], y=at[1]), light=1.0), box)
            sit.observation["news"] = {"sounds": [{"sound": "alligator_grunt", "kind": "animal", "dx": dx, "dy": front[1] - at[1]}]}
            autopilot.look_out(sit.observation, box)
            self.assertEqual(homestead.staying(sit), stays, (at, dx))

    def test_in_her_house_she_shuts_the_door_instead_of_running_out(self):
        site = {"x": 60, "y": 60, "z": 1, "door": {"brackets": False, "bar": False, "lock": False}}
        box = {"prosperity": {"buildings": {"hut": site}}}
        within = homestead.doorway(dict(site, name="hut"))[1]
        passed = []

        class House:
            def request(self, action, args):
                if action == "character_queue":
                    raise AssertionError("she stays where she is")
                return {"ok": True, "result": dict(seen(dict(BEAR, dx=0, dy=-4), at=within))}

        with patch.object(autopilot, "pass_door", lambda *args: passed.append(args[3]) or (True, "the door is shut", args[4])):
            ok, detail, _ = autopilot.flee(House(), "[0x9]", "[0xbear]", 0, box)
        self.assertEqual((ok, detail, passed), (True, "shut the door of her house", ["in"]))
        self.assertGreater(box["work"]["shelter"]["until"], time.time())


if __name__ == "__main__":
    unittest.main()
