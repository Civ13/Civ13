import json
from pathlib import Path
import sys
from threading import Event
import unittest
from urllib.parse import parse_qs


sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools/agent-control"))
from civ13_agent import AgentClient
from inactive_jobs import Worker, choose_rock


class ControllerFixture:
    """Correlated AgentClient transport with the server's restricted job envelope."""

    def __init__(self):
        self.jobs = {"body-a": "grant-a", "body-b": "grant-b"}
        self.study = set()
        self.queued = []
        self.client = AgentClient("fixture", "fixture-token", transport=self.request, correlated=True)

    def request(self, host, port, query, timeout):
        fields = parse_qs(query)
        args = json.loads(fields.get("args", ["{}"])[0])
        action = fields["action"][0]
        if action == "character_list":
            result = {"inactive_jobs": [{"ref": ref, "job": grant} for ref, grant in self.jobs.items()]}
        elif action == "character_observe":
            ref = args["character"]
            grant = self.jobs[ref]
            result = {"job": grant, "status": "waiting", "guard": f"observe-{grant}", "rocks": [
                {"target": f"{ref}-east", "direction": "east"},
                {"target": f"{ref}-west", "direction": "west"},
            ]}
            if ref in self.study:
                result.update(action="study_toolmaking", ready=True, rocks=[])
        elif action == "character_queue":
            ref, grant = args["character"], args["job"]
            if self.jobs.get(ref) != grant or args["guard"] != f"observe-{grant}":
                return json.dumps({"ok": False, "error": "stale_action", "request_id": fields["request_id"][0]})
            self.queued.append((ref, grant, args["actions"]))
            result = {"state": "accepted"}
        else:
            raise AssertionError(f"unexpected action {action}")
        return json.dumps({"ok": True, "action": action, "result": result, "request_id": fields["request_id"][0]})


class InactiveSlotWorkerTests(unittest.TestCase):
    def test_one_shot_cycle_submits_the_model_choice_before_returning(self):
        fixture = ControllerFixture()
        del fixture.jobs["body-b"]
        worker = Worker(fixture.client, ask=lambda _: '{"rock":2}')
        try:
            worker.cycle(wait_for_choice=True)
            self.assertEqual(fixture.queued, [("body-a", "grant-a", [{"do": "gather_flint", "target": "body-a-west"}])])
        finally:
            worker.close()

    def test_study_and_gathering_use_separate_guarded_actions(self):
        fixture = ControllerFixture()
        fixture.study.add("body-a")
        worker = Worker(fixture.client)
        try:
            worker.cycle()
            self.assertEqual(fixture.queued, [
                ("body-a", "grant-a", [{"do": "study_toolmaking"}]),
                ("body-b", "grant-b", [{"do": "gather_flint", "target": "body-b-east"}]),
            ])
        finally:
            worker.close()

    def test_slow_substitute_never_blocks_other_jobs_and_reclaim_drops_its_result(self):
        fixture = ControllerFixture()
        entered, release = Event(), Event()
        messages = []

        def model(prompt):
            messages.extend(prompt)
            entered.set()
            release.wait(2)
            return '{"rock":2}'

        worker = Worker(fixture.client, ask=model)
        try:
            worker.cycle()
            self.assertTrue(entered.wait(1))
            self.assertEqual(fixture.queued, [("body-b", "grant-b", [{"do": "gather_flint", "target": "body-b-east"}])])
            self.assertEqual(messages[1]["content"], "1. east\n2. west")
            self.assertNotIn("body-a", json.dumps(messages))
            self.assertNotIn("grant-a", json.dumps(messages))
            del fixture.jobs["body-a"]
            worker.cycle()
            release.set()
            worker.decision[3].result(timeout=1)
            worker.cycle()
            self.assertTrue(all(ref == "body-b" for ref, _, _ in fixture.queued))
            self.assertGreater(len(fixture.queued), 1)
        finally:
            release.set()
            worker.close()

    def test_same_life_observation_accepts_only_a_validated_number(self):
        fixture = ControllerFixture()
        del fixture.jobs["body-b"]
        worker = Worker(fixture.client, ask=lambda _: '{"rock":2}')
        try:
            worker.cycle()
            worker.decision[3].result(timeout=1)
            worker.cycle()
            self.assertEqual(fixture.queued, [("body-a", "grant-a", [{"do": "gather_flint", "target": "body-a-west"}])])
        finally:
            worker.close()
        for answer in ('{"rock":999}', '{"rock":true}', '{"rock":"body-b-east"}', ''):
            self.assertEqual(choose_rock(lambda _: answer, ("east", "west")), 0)

    def test_failed_model_falls_back_without_stalling_either_job(self):
        fixture = ControllerFixture()

        def model(_):
            raise TimeoutError("simulated timeout")

        worker = Worker(fixture.client, ask=model)
        try:
            worker.cycle()
            worker.decision[3].result(timeout=1)
            worker.cycle()
            self.assertEqual({ref for ref, _, _ in fixture.queued}, set(fixture.jobs))
        finally:
            worker.close()


if __name__ == "__main__":
    unittest.main()
