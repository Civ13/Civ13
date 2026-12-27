"""The Magic card game asks the shared Help worker about decks: its own spool, prompts and limits, and no guides."""
import importlib.util
import json
from pathlib import Path
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('card_help_bridge', ROOT / 'scripts/player_help_bridge.py')
bridge = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bridge)

CONFIG = {'enabled': True, 'model': 'test', 'endpoint': 'http://localhost/api/chat', 'workers': 1, 'timeout_seconds': 30}
MESSAGES = [{'role': 'system', 'content': 'Fill in the form.'}, {'role': 'user', 'content': 'a fast red deck'}]
SCHEMA = {'type': 'object', 'properties': {'style': {'type': 'string'}}}


class CardHelpTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base, self.sent = Path(temp.name), []

    def transport(self, _endpoint, payload, *_):
        self.sent.append(payload)
        return {'message': {'content': ' {"style":"fast"} '}}

    def make(self, cards=True):
        instance = bridge.Bridge(self.base / 'spool', CONFIG, [], self.transport, cards=cards)
        self.addCleanup(instance.close)
        clock = [0]
        instance.limiter.clock = lambda: clock.__setitem__(0, clock[0] + 3) or clock[0]
        return instance

    def request(self, **more):
        return {'id': '1-2-3', 'account': 'a' * 32, 'question': 'a fast red deck', 'card_help': {'messages': MESSAGES, **more}}

    def test_the_servers_own_prompt_reaches_the_model_and_nothing_else(self):
        instance = self.make()
        self.assertEqual({'id': '1-2-3', 'status': 'ok', 'answer': '{"style":"fast"}'}, instance.answer(self.request(schema=SCHEMA, num_predict=200)))
        self.assertEqual((MESSAGES, SCHEMA, 200), (self.sent[0]['messages'], self.sent[0]['format'], self.sent[0]['options']['num_predict']))
        self.assertEqual('ok', instance.answer(self.request())['status'])
        self.assertNotIn('format', self.sent[1])
        self.assertEqual(bridge.CARDS_NUM_PREDICT, self.sent[1]['options']['num_predict'])

    def test_other_requests_are_refused_here_and_card_requests_elsewhere(self):
        refused = {'id': '1-2-3', 'status': 'unavailable'}
        cards = self.make()
        plain = self.request()
        del plain['card_help']
        self.assertEqual(refused, cards.answer(plain))
        for bad in ({'model': 'other'}, {'messages': []}, {'messages': 'x'}, {'messages': MESSAGES[:1]}, {'messages': MESSAGES * 7},
                    {'messages': [{'role': 'tool', 'content': 'x'}]}, {'messages': [{'role': 'user', 'content': 1}]},
                    {'messages': [dict(MESSAGES[1], images=['x'])]}, {'schema': 'x'}, {'num_predict': 5000}, {'num_predict': True}):
            self.assertEqual(refused, cards.answer(self.request(**bad)), bad)
        cards.close()
        self.assertEqual(refused, self.make(cards=False).answer(self.request()))
        self.assertEqual([], self.sent)

    def test_health_says_so_and_a_failure_says_nothing(self):
        instance = self.make()
        instance.heartbeat()
        self.assertEqual(1, json.loads((instance.root / 'health.json').read_text())['card_help'])
        instance.transport = lambda *_: {'message': {'content': ''}}
        self.assertEqual({'id': '1-2-3', 'status': 'unavailable'}, instance.answer(self.request()))

    def test_the_group_worker_serves_the_spool_that_cards_json_names(self):
        manifest = self.base / 'help' / 'regions.json'
        manifest.parent.mkdir()
        manifest.write_text(json.dumps({'gaia': {'game_root': str(self.base / 'gaia')}}))
        spool = self.base / 'cards'
        loaded = []
        group = bridge.GroupBridge(manifest, CONFIG, self.transport, lambda root, _: loaded.append(root) or ([{'topic': 'x', 'text': 'x'}], {}))
        self.addCleanup(group.close)
        now = [time.monotonic()]

        def until(done):
            for _ in range(300):
                now[0] += 0.5
                group.tick(now=now[0])
                if done():
                    return
                time.sleep(0.01)
            self.fail('never happened')
        until(lambda: bridge.DISCORD_SPOOL in group.bridges)
        self.assertNotIn(bridge.CARDS_SPOOL, group.bridges)
        manifest.with_name('cards.json').write_text(json.dumps({'spool': 'relative'}))
        until(lambda: group.refresh_at > now[0])
        self.assertNotIn(bridge.CARDS_SPOOL, group.regions)
        manifest.with_name('cards.json').write_text(json.dumps({'spool': str(spool)}))
        until(lambda: bridge.CARDS_SPOOL in group.bridges)
        self.assertEqual({self.base / 'gaia'}, set(loaded))
        (spool / '1.request.json').write_text(json.dumps(dict(self.request(), id='7-8-1')))
        (spool / '1.ready').write_text('7-8-1')
        until((spool / '1.response.json').exists)
        self.assertEqual({'id': '7-8-1', 'status': 'ok', 'answer': '{"style":"fast"}'}, json.loads((spool / '1.response.json').read_text()))
        # A card game server that is gone is left alone, and the worlds go on.
        manifest.with_name('cards.json').write_text('{}')
        until(lambda: bridge.CARDS_SPOOL not in group.bridges)
        self.assertIn('gaia', group.bridges)


if __name__ == '__main__':
    unittest.main()
