"""An agent character that looks after its own life: tools/agent-control/lifecycle.py, the autopilot around it, the journey step."""

import json
import os
import sys
import tempfile
import types
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "agent-control"))

import autopilot  # noqa: E402
import lifecycle  # noqa: E402
import routines  # noqa: E402

ADA = {"ref": "[0x1]", "kind": "spawned", "name": "Ada", "stat": 0, "waiting": True, "lasting": True}


class World:
    """The lands of a group: land -> its character rows, None while it sleeps, or an error string."""

    def __init__(self, **lands):
        self.lands, self.departed, self.calls, self.now = lands, {}, [], 0.0
        self.spawn_error = ""

    def client(self, land):
        world = self

        class Client:
            def request(self, action, args=None):
                world.calls.append((land, action, args))
                rows = world.lands[land]
                if rows is None:
                    raise OSError("no answer")
                if isinstance(rows, str):
                    return {"ok": False, "error": rows}
                if action == "character_list":
                    return {"ok": True, "result": {"characters": list(rows), "departed": world.departed.get(land, [])}}
                if action == "land_wake":
                    return {"ok": True, "result": {"state": "WAKING"}}
                if world.spawn_error:
                    return {"ok": False, "error": world.spawn_error}
                world.lands[land] = [dict(ADA, ref="[0x2]")]
                return {"ok": True, "result": {"x": 5, "y": 6}}

        return Client()

    def asked(self, action):
        return [(land, args) for land, name, args in self.calls if name == action]


class LifeTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = tmp.name
        self.group = os.path.join(self.dir, "earth.json")
        with open(self.group, "w", encoding="utf-8") as out:
            json.dump({"regions": [{"id": "gaia", "port": 1}, {"id": "europe", "port": 2}, {"id": "asia", "port": 3}]}, out)

    def life(self, world):
        ports = {1: "gaia", 2: "europe", 3: "asia"}
        life = lifecycle.Life(self.group, "gaia", "Ada", self.dir, lambda host, port: world.client(ports[port]), clock=lambda: world.now)
        life.say = lambda text: None
        return life

    def test_a_living_character_is_played_where_it_was_last_seen(self):
        world = World(gaia=[], europe=[ADA], asia=None)
        Path(self.dir, "life.json").write_text('{"region": "europe"}', encoding="utf-8")
        life = self.life(world)
        self.assertEqual(life.poll()[0]["ref"], "[0x1]")
        self.assertEqual(life.child_env()["CIV13_PORT"], "2")
        self.assertEqual({land for land, _, _ in world.calls}, {"europe"})

    def test_a_new_life_starts_when_nobody_is_alive_anywhere(self):
        world = World(gaia=[dict(ADA, stat=2)], europe=[], asia=None)
        life = self.life(world)
        self.assertIsNone(life.poll())
        self.assertFalse(world.asked("character_spawn"))  # it makes sure first
        world.now = lifecycle.GONE_CONFIRM + 1
        life.poll()
        self.assertEqual(world.asked("character_spawn"), [("gaia", {"start": True, "name": "Ada"})])
        self.assertEqual(life.poll()[0]["ref"], "[0x2]")

    def test_no_second_life_while_one_lives_in_another_land(self):
        world = World(gaia=[], europe=[], asia=[ADA])
        life = self.life(world)
        life.poll()
        world.now = lifecycle.GONE_CONFIRM + 1
        life.poll()
        self.assertFalse(world.asked("character_spawn"))
        self.assertEqual(life.region, "asia")

    def test_the_respawn_delay_is_waited_out_without_hammering(self):
        world = World(gaia=[], europe=[], asia=[])
        world.spawn_error = "respawn_delay"
        life = self.life(world)
        for second in range(0, lifecycle.GONE_CONFIRM + 3 * lifecycle.SPAWN_RETRY, 10):
            world.now = float(second)
            life.poll()
        self.assertLessEqual(len(world.asked("character_spawn")), 3)

    def test_a_journey_is_followed_once(self):
        world = World(gaia=[], europe=None, asia=[])
        world.departed["gaia"] = [{"ref": "[0x1]", "name": "Ada", "destination": "europe", "time": 7}]
        life = self.life(world)
        self.assertIsNone(life.poll())
        self.assertEqual(life.region, "europe")
        life.poll()
        world.now = lifecycle.UNANSWERED + 1
        life.poll()
        self.assertEqual(world.asked("land_wake"), [("gaia", {"region": "europe"})])
        world.lands["europe"] = [dict(ADA, ref="[0x9]")]
        self.assertEqual(life.poll()[0]["ref"], "[0x9]")
        # Dead abroad: the next life starts at home, and the old journey is not followed again.
        world.lands["europe"] = []
        world.now += 1
        life.poll()
        world.now += lifecycle.GONE_CONFIRM + 1
        life.poll()
        self.assertEqual(life.region, "gaia")
        world.lands["gaia"] = []
        again = self.life(world)
        again.poll()
        self.assertEqual(again.region, "gaia")

    def test_an_arrival_gets_time_before_a_new_life_starts(self):
        world = World(gaia=[], europe=[], asia=[])
        world.departed["gaia"] = [{"ref": "[0x1]", "destination": "europe", "time": 7}]
        life = self.life(world)
        life.poll()
        life.poll()
        world.now = lifecycle.ARRIVAL_WAIT - 1
        life.poll()
        self.assertFalse(world.asked("character_spawn"))
        world.now = lifecycle.ARRIVAL_WAIT + 1
        life.poll()
        self.assertTrue(world.asked("character_spawn"))

    def test_a_land_that_refuses_the_token_is_left_alone(self):
        world = World(gaia=[ADA], europe="unauthorized", asia=[])
        life = self.life(world)
        self.assertIn("does not know you", life.ready("europe"))
        life.ready("europe")
        self.assertEqual(len([c for c in world.calls if c[0] == "europe"]), 1)
        self.assertEqual(life.ready("asia"), "")

    def test_a_group_file_being_rewritten_keeps_the_old_ports(self):
        world = World(gaia=[ADA], europe=[], asia=[])
        life = self.life(world)
        Path(self.group).write_text("{", encoding="utf-8")
        self.assertTrue(life.poll())

    def test_the_watcher_plays_starts_again_and_beats(self):
        world = World(gaia=[ADA], europe=[], asia=[])
        life = self.life(world)
        launched = []

        class Proc:
            def poll(self):
                return 1 if world.now < 100 else 0  # the first run fails at once

        def popen(command, stdout=None, stderr=None, env=None):
            launched.append((command, env["CIV13_PORT"]))
            return Proc()

        def sleep(seconds):
            world.now += 10
            if world.now > 60:
                world.now = 200.0
                raise KeyboardInterrupt

        args = types.SimpleNamespace(goal="Live", log_dir=self.dir, life=life, autonomous=self.group, home="gaia", name="Ada", steps=5, release=False)
        self.assertEqual(autopilot.watch(None, args, clock=lambda: world.now, sleep=sleep, popen=popen), 0)
        self.assertGreaterEqual(len(launched), 2)  # not held back for good
        self.assertIn("--autonomous", launched[0][0])
        self.assertNotIn("--no-follow", launched[0][0])
        self.assertTrue(Path(self.dir, "watcher.alive").exists())
        self.assertFalse(json.loads(Path(self.dir, "watcher.json").read_text(encoding="utf-8"))["keep"])  # stopped by hand


class JourneyTests(unittest.TestCase):
    ME = {"x": 10, "y": 10, "ways": [
        {"id": "asia", "name": "Asia", "side": "east", "by": "foot", "open": True, "x": 90, "y": 12, "z": 1},
        {"id": "atlantic", "name": "Atlantic", "side": "west", "by": "ship", "open": True}]}

    def test_the_step_is_read_and_ends_the_plan(self):
        plan = autopilot.parse_plan('{"plan": [{"do": "journey", "to": "Asia"}, {"do": "wait"}]}', ["[0x1]"])
        self.assertEqual(plan, [{"do": "journey", "to": "asia"}])
        self.assertIn('"journey"', json.dumps(autopilot.director_format(2)))

    def test_it_walks_to_the_edge_and_then_over_it(self):
        plan, note = autopilot.journey_plan([{"do": "journey", "to": "asia"}], self.ME)
        self.assertEqual((plan, note), ([{"do": "travel", "x": 90, "y": 12}], ""))
        plan, note = autopilot.journey_plan([{"do": "journey", "to": "asia"}], dict(self.ME, x=90, y=12))
        self.assertEqual(plan[0], {"do": "move", "dir": "east"})

    def test_it_says_why_it_cannot(self):
        self.assertIn("ship", autopilot.journey_plan([{"do": "journey", "to": "atlantic"}], self.ME)[1])
        self.assertIn("no way", autopilot.journey_plan([{"do": "journey", "to": "mars"}], self.ME)[1])
        life = types.SimpleNamespace(ready=lambda land: "that land does not know you yet")
        plan, note = autopilot.journey_plan([{"do": "journey", "to": "asia"}], dict(self.ME, x=90, y=12), life)
        self.assertEqual(plan, [])
        self.assertIn("does not know you", note)

    def test_the_lands_are_named_to_the_model(self):
        self.assertEqual(autopilot.land_lines(self.ME), "Asia (on foot over the east edge at (90,12)); Atlantic (by ship, west)")

    def test_a_standing_order_can_be_a_journey(self):
        order = routines.parse_order({"do": "journey", "to": "Asia"})
        self.assertEqual(order["to"], "asia")
        self.assertIn("to asia", routines.describe_order(order))
        self.assertIsNone(routines.parse_order({"do": "journey"}))


class WaterAndHuntTests(unittest.TestCase):
    DEER = {"ref": "[0x5]", "name": "deer", "type": "/mob/living/simple_animal/deer", "mob": True, "stat": 0, "dx": 1, "dy": 0}

    def game(self, looks):
        """A client that shows one observation after another and records what was queued."""
        looks, queued = iter(looks), []

        class Client:
            def request(self, action, args=None):
                if action == "character_queue":
                    queued.extend(args["actions"])
                    return {"ok": True}
                return {"ok": True, "result": next(looks)}

        self.addCleanup(setattr, autopilot, "wait_for_queue", autopilot.wait_for_queue)
        autopilot.wait_for_queue = lambda *a, **k: []
        return Client(), queued

    def test_a_corner_step_never_leads_into_deep_water(self):
        # North is a lake: the straight step is blocked, and the corners beside it are water too.
        look = {"self": {"x": 5, "y": 5, "can_move": True}, "here": {"deep_sides": ["north", "northeast", "northwest"]},
                "surroundings": {"north": {"blocked": True, "deep_water": True}, "south": {}, "east": {}, "west": {}}}
        client, queued = self.game([look] * 20)
        autopilot.walk(client, "[0x1]", 0, direction="north")
        self.assertTrue(queued)
        self.assertFalse({"north", "northeast", "northwest"} & {item["dir"] for item in queued})

    def test_a_corner_of_the_sea_counts_as_water(self):
        sand = {"turf": "sand"}
        look = {"surroundings": {"north": {"turf": "saltwater"}, "east": sand, "south": sand, "west": sand}, "here": {}}
        self.assertEqual(autopilot.wet_sides(look), {"north", "northeast", "northwest"})  # the look names the straight sides only
        heights = [[0.5] * 9 for _ in range(9)]
        heights[5][5] = None  # with the heights of the ground she knows each corner: this one is up and to the right
        self.assertEqual(autopilot.wet_sides(dict(look, here={"ground": heights})), {"north", "northeast"})

    def test_swimming_is_a_danger_that_comes_before_every_need(self):
        observation = {"self": {"ref": "[0x1]", "x": 5, "y": 5, "nutrition": 10}, "here": {"swimming": {"dx": -4, "dy": 1}}, "nearby": [], "terrain": []}
        self.assertIn("deep water", autopilot.danger(observation))
        sit = routines.Situation(observation, ["[0x1]"], types.SimpleNamespace(target_rows=autopilot.target_rows))
        self.assertEqual(sit.levels["safety"], 0)
        self.assertEqual(routines.plan_swim_out(sit), [{"do": "swim_out"}])
        # A slow model must not be waited for: a sea current once carried her out of the shallows and she drowned waiting.
        self.assertEqual(autopilot.reflex(observation)[0], [{"do": "swim_out"}])
        self.assertEqual(autopilot.reflex(dict(observation, here={})), (None, ""))

    def test_she_swims_to_the_nearest_ground(self):
        swim = [{"here": {"swimming": {"dx": -2, "dy": 0}}}, {"here": {"swimming": {"dx": -1, "dy": 0}}}, {"here": {}}]
        client, queued = self.game(swim + [{"here": {"turf": "sand"}, "self": {"x": 5, "y": 5}}])
        ok, detail, _since = autopilot.swim_out(client, "[0x1]", 0)
        self.assertTrue(ok, detail)
        self.assertEqual([item["dir"] for item in queued], ["west", "west"])
        # The shallows have a current too: it does not end there while dry ground is near.
        heights = [[None] * 9 for _ in range(9)]
        heights[0][3], heights[2][4] = 1, 0.5  # rows run from south to north, 4 tiles around her
        client, queued = self.game(swim + [{"here": {"turf": "saltwater", "ground": heights}, "self": {"x": 5, "y": 5}}])
        self.assertTrue(autopilot.swim_out(client, "[0x1]", 0)[0])
        self.assertEqual(queued[2:], [{"do": "walk_to", "x": 5, "y": 3}])

    def test_she_does_not_step_into_a_burning_fire(self):
        fire = {"ref": "[0x6]", "name": "campfire", "type": "/obj/structure/oven/fireplace", "lit": 1, "dx": 1, "dy": 1}
        observation = {"surroundings": {"north": {"blocked": 1}, "west": "edge", "east": {"blocked": 0}}, "nearby": [fire, self.DEER]}
        self.assertEqual(autopilot.closed_sides(observation), {"north", "west", "northeast"})
        self.assertEqual(autopilot.closed_sides(dict(observation, nearby=[dict(fire, lit=0)])), {"north", "west"})

    def test_only_living_things_are_attacked(self):
        tree = {"ref": "[0x7]", "name": "tree", "branches": 3, "dx": 1, "dy": 0}
        me = {"ref": "[0x1]", "active_hand": "right", "intent": "help"}
        steps, problem = autopilot.expand_plan([{"skill": "attack", "target": "[0x7]"}], me, {"[0x7]": tree})
        self.assertEqual(steps, [])
        self.assertIn("a living thing", problem)
        steps, problem = autopilot.expand_plan([{"skill": "attack", "target": "[0x5]"}], me, {"[0x5]": self.DEER})
        self.assertEqual(steps[-1], {"do": "strike", "target": "[0x5]"})

    def test_an_animal_is_struck_with_the_weapon_she_holds_or_the_best_she_carries(self):
        # Live, 2026-12-29: she laid the hand axe down for the iron hatchet in her bag before each blow at a horse, and took it up again for the next job.
        def drawn(**held):
            me = dict({"ref": "[0x1]", "active_hand": "left", "intent": "harm", "left_hand": "empty", "right_hand": "empty"}, **held)
            return autopilot.expand_plan([{"skill": "attack", "target": "[0x5]"}], me, {"[0x5]": self.DEER})[0][:-1]

        basket, axe = {"name": "pack basket"}, {"name": "flint hatchet"}
        self.assertEqual(drawn(left_hand=basket, right_hand=axe), [{"do": "swap_hand"}])
        self.assertEqual(drawn(left_hand=axe, right_hand=basket), [])
        self.assertEqual(drawn(left_hand=basket, worn=["flint hatchet"]), [{"do": "swap_hand"}, {"do": "take", "item": "flint hatchet"}])
        self.assertEqual(drawn(left_hand={"name": "stone knife"}, carried=["iron machete (in bag)"]), [{"do": "swap_hand"}, {"do": "take", "item": "iron machete"}])
        self.assertEqual(drawn(left_hand=axe, carried=["iron machete (in bag)", "wood spear (in bag)"]), [])  # a weapon in her hand will do
        self.assertEqual(drawn(left_hand=basket), [])  # nothing better: with what she has

    def test_an_animal_that_may_be_somebodys_is_not_struck(self):
        # Live, 2026-12-29: she all but killed a horse for its meat, and could not have told whose it was.
        me = {"ref": "[0x1]", "active_hand": "left", "intent": "harm", "left_hand": {"name": "flint hatchet"}, "right_hand": "empty"}
        horse = {"ref": "[0x5]", "name": "horse", "type": "/mob/living/simple_animal/horse/beige", "mob": True, "stat": 0, "dx": 1, "dy": 0}
        for row, hit in ((dict(horse, kept=0), True), (dict(horse, kept=1), False), (horse, False), (dict(self.DEER, kept=0), True), (self.DEER, True), (dict(self.DEER, kept=1), False)):
            steps, why = autopilot.expand_plan([{"skill": "attack", "target": "[0x5]"}], me, {"[0x5]": row})
            self.assertEqual((bool(steps), why), (hit, "" if hit else f"the {row['name']} may be somebody's animal"), row)

    def test_an_animal_is_struck_until_it_falls(self):
        near = {"self": {"health": 100}, "nearby": [self.DEER]}
        client, queued = self.game([near, near, {"self": {"health": 90}, "nearby": [dict(self.DEER, stat=2)]}])
        ok, detail, _since = autopilot.chase(client, "[0x1]", "[0x5]", 0)
        self.assertTrue(ok)
        self.assertIn("killed the deer", detail)
        self.assertEqual(queued, [{"do": "click", "target": "[0x5]", "alive": True}] * 2)  # a dead one would be butchered on the spot

    def test_thrown_down_in_a_hunt_she_gets_up_before_the_next_blow(self):
        near = {"self": {"health": 100}, "nearby": [self.DEER]}
        client, queued = self.game([near, dict(near, self={"health": 90, "can_move": False}), near, {"self": {"health": 90}, "nearby": [dict(self.DEER, stat=2)]}])
        self.assertTrue(autopilot.chase(client, "[0x1]", "[0x5]", 0)[0])
        self.assertEqual(queued, [{"do": "click", "target": "[0x5]", "alive": True}, {"do": "resist"}, {"do": "click", "target": "[0x5]", "alive": True}])

    def test_blows_without_breath_are_no_blows(self):
        near, gasp = {"self": {"health": 100}, "nearby": [self.DEER]}, [{"id": 7, "text": "You need to catch your breath!"}]
        blow, rest = {"do": "click", "target": "[0x5]", "alive": True}, {"do": "wait", "ticks": autopilot.GASP}
        old = dict(near, messages=gasp)  # said before the hunt began
        client, queued = self.game([old, dict(near, messages=gasp), near, near, {"self": {"health": 90}, "nearby": [dict(self.DEER, stat=2)]}])
        ok, detail, _since = autopilot.chase(client, "[0x1]", "[0x5]", 0)
        self.assertEqual((ok, detail, queued), (True, "killed the deer", [blow, rest, blow, blow]))  # she gets it back while she stands still
        client, queued = self.game([near, near] + [dict(near, messages=gasp), near] * autopilot.WINDED)
        ok, detail, _since = autopilot.chase(client, "[0x1]", "[0x5]", 0)
        self.assertEqual((ok, detail), (False, "out of breath after 1 blows; let the deer go"))
        self.assertEqual(queued, [blow, blow, rest, blow, rest, blow])

    def test_a_losing_fight_is_left(self):
        client, _queued = self.game([{"self": {"health": 100}, "nearby": [self.DEER]}, {"self": {"health": 55}, "nearby": [self.DEER]}])
        ok, detail, _since = autopilot.chase(client, "[0x1]", "[0x5]", 0)
        self.assertFalse(ok)
        self.assertIn("let it go", detail)


class GameSourceTests(unittest.TestCase):
    def test_the_game_side_is_wired(self):
        read = lambda path: (ROOT / path).read_text(encoding="utf-8")  # noqa: E731
        self.assertIn("agent_lifecycle.dm", read("civ13.dme"))
        self.assertIn('"land_wake" = list("scope" = "characters")', read("code/modules/agent_control/agent_control.dm"))
        self.assertIn("note_agent_death(normal_respawn_delay)", read("code/game/mob/living/carbon/human/death.dm"))
        self.assertIn("agent_awake_characters()", read("code/modules/agent_control/faction_away_travel.dm"))


if __name__ == "__main__":
    unittest.main()
