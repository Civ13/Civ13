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


class GameSourceTests(unittest.TestCase):
    def test_the_game_side_is_wired(self):
        read = lambda path: (ROOT / path).read_text(encoding="utf-8")  # noqa: E731
        self.assertIn("agent_lifecycle.dm", read("civ13.dme"))
        self.assertIn('"land_wake" = list("scope" = "characters")', read("code/modules/agent_control/agent_control.dm"))
        self.assertIn("note_agent_death(normal_respawn_delay)", read("code/game/mob/living/carbon/human/death.dm"))
        self.assertIn("agent_awake_characters()", read("code/modules/agent_control/faction_away_travel.dm"))


if __name__ == "__main__":
    unittest.main()
