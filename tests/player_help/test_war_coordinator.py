"""Offline unit tests for the opt-in War Coordinator on player_help_bridge.py."""
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('war_coord_bridge', ROOT / 'scripts/player_help_bridge.py')
bridge = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bridge)


def sample_snapshot(**overrides):
    data = {
        'version': 1,
        'active_pods': 3,
        'max_active_pods': 8,
        'active_npcs': 9,
        'max_active_npcs': 24,
        'salvage_drops_total': 4,
        'by_faction': {'imc': 1, 'militia': 1, 'scav_raider': 1},
        'mission': {
            'contract_id': 'sabotage',
            'primary_done': 1,
            'primary_target': 2,
            'primary_complete': False,
            'evac_unlocked': False,
        },
        'career_split': {'pilots': 2, 'scavs': 3, 'hostile_scavs': 1},
    }
    data.update(overrides)
    return data


def war_request(request_id='100-1-1', account=None, snapshot=None):
    return {
        'id': request_id,
        'account': account or ('c' * 32),
        'kind': 'war_coordinator',
        'question': 'Issue one warzone coordinator directive from the snapshot.',
        'war_coordinator': sample_snapshot() if snapshot is None else snapshot,
    }


class WarCoordinatorTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.config = {
            'enabled': True,
            'model': 'test',
            'endpoint': 'http://localhost/api/chat',
            'workers': 1,
            'timeout_seconds': 2,
        }
        self.calls = []
        self.reply = json.dumps({
            'action': 'reinforce_faction',
            'faction': 'militia',
            'radio_chatter': 'Drop-pod inbound on sector north.',
        })
        self.fail_error = None
        self.instances = []

    def tearDown(self):
        for inst in self.instances:
            inst.close()
        self.temp.cleanup()

    def make_bridge(self, config=None, cards=False):
        cfg = dict(self.config if config is None else config)

        def transport(endpoint, payload, headers, timeout):
            self.calls.append((endpoint, payload, headers, timeout))
            if self.fail_error is not None:
                raise self.fail_error
            return {'message': {'content': self.reply}}

        inst = bridge.Bridge(
            self.root / f'spool-{len(self.instances)}',
            cfg,
            [{'topic': 'bronze', 'text': 'Bronze is copper and tin.'}],
            transport,
            cards=cards,
        )
        self.instances.append(inst)
        return inst

    def next_account(self, tag):
        return hashlib.md5(f'war-{tag}-{len(self.calls)}'.encode('ascii')).hexdigest()

    def test_valid_directives_for_all_allowlisted_actions(self):
        inst = self.make_bridge()
        for idx, action in enumerate(bridge.WAR_COORDINATOR_ACTIONS):
            faction = bridge.WAR_COORDINATOR_FACTIONS[idx % len(bridge.WAR_COORDINATOR_FACTIONS)]
            self.reply = json.dumps({
                'action': action,
                'faction': faction,
                'radio_chatter': f'Dispatch {action} for {faction}.',
            })
            result = inst.answer(war_request(f'100-1-{idx + 1}', self.next_account(action)))
            self.assertEqual(result['status'], 'ok')
            self.assertEqual(result['kind'], 'war_coordinator')
            self.assertEqual(result['directive']['action'], action)
            self.assertEqual(result['directive']['faction'], faction)
            self.assertIn(action, result['directive']['radio_chatter'])
        # Confirm backend schema & shared config were reused
        _, payload, _, timeout = self.calls[0]
        self.assertEqual(payload['model'], 'test')
        self.assertEqual(timeout, 2)
        self.assertEqual(payload['format']['properties']['action']['enum'], list(bridge.WAR_COORDINATOR_ACTIONS))
        self.assertEqual(payload['format']['properties']['faction']['enum'], list(bridge.WAR_COORDINATOR_FACTIONS))

    def test_unknown_action_and_faction_clamp_cleanly(self):
        inst = self.make_bridge()
        self.reply = json.dumps({
            'action': 'orbital_nuke_all',
            'faction': 'rogue_god_mode',
            'radio_chatter': 'Stand by \u2014 sector locked <b>now</b>!' + ('x' * 220),
        })
        result = inst.answer(war_request('101-1-1', self.next_account('clamp')))
        self.assertEqual(result['status'], 'ok')
        directive = result['directive']
        self.assertEqual(directive['action'], 'hold_steady')
        self.assertEqual(directive['faction'], 'imc')
        self.assertLessEqual(len(directive['radio_chatter']), 160)
        self.assertNotIn('\u2014', directive['radio_chatter'])
        self.assertNotIn('\u2013', directive['radio_chatter'])
        self.assertNotIn('<', directive['radio_chatter'])
        self.assertNotIn('>', directive['radio_chatter'])

    def test_malformed_json_clamps_to_hold_steady(self):
        inst = self.make_bridge()
        bad_replies = [
            'not json at all',
            '{broken json',
            '["reinforce_faction", "imc"]',
            '{"action": 123, "faction": null}',
            '',
            '```json\nnot valid\n```',
        ]
        for idx, raw in enumerate(bad_replies):
            with self.subTest(raw=raw):
                self.reply = raw
                result = inst.answer(war_request(f'102-1-{idx + 1}', self.next_account(f'bad-{idx}')))
                self.assertEqual(result['status'], 'ok')
                self.assertEqual(result['directive'], {
                    'action': 'hold_steady',
                    'faction': 'imc',
                    'radio_chatter': '',
                })

    def test_fenced_json_is_parsed_strictly(self):
        self.assertEqual(
            bridge.parse_war_directive('```json\n{"action":"trigger_airdrop","faction":"scav_raider","radio_chatter":"Supply pod away."}\n```'),
            {'action': 'trigger_airdrop', 'faction': 'scav_raider', 'radio_chatter': 'Supply pod away.'},
        )

    def test_offline_disabled_and_timeout_fail_closed(self):
        # Disabled bridge never calls transport
        disabled_cfg = dict(self.config, enabled=False)
        disabled = self.make_bridge(config=disabled_cfg)
        result = disabled.answer(war_request('103-1-1', self.next_account('disabled')))
        self.assertEqual(result['status'], 'unavailable')
        self.assertEqual(len(self.calls), 0)

        # Timeout / transport error fails closed without leaking error text
        inst = self.make_bridge()
        self.fail_error = TimeoutError('secret-internal-host:11434 timed out')
        result = inst.answer(war_request('103-1-2', self.next_account('timeout')))
        self.assertEqual(result, {'id': '103-1-2', 'status': 'unavailable'})

        # Malformed snapshot rejected before calling transport
        calls_before = len(self.calls)
        self.fail_error = None
        for bad_snap in ('bad', {'version': 99}, [1, 2, 3]):
            res = inst.answer(war_request('103-1-3', self.next_account('badsnap'), snapshot=bad_snap))
            self.assertEqual(res['status'], 'unavailable')
        self.assertEqual(len(self.calls), calls_before)

    def test_cards_spool_rejects_war_coordinator(self):
        cards_bridge = self.make_bridge(cards=True)
        res = cards_bridge.answer(war_request('104-1-1', self.next_account('cards')))
        self.assertEqual(res['status'], 'unavailable')
        self.assertEqual(len(self.calls), 0)
        health = json.loads((cards_bridge.root / 'health.json').read_text(encoding='utf-8')) if (cards_bridge.root / 'health.json').exists() else None
        if health is not None:
            self.assertNotIn('war_coordinator', health)

    def test_shared_rate_limiter_applies_and_health_advertised(self):
        inst = self.make_bridge()
        account = self.next_account('rate')
        first = inst.answer(war_request('105-1-1', account))
        second = inst.answer(war_request('105-1-2', account))
        self.assertEqual(first['status'], 'ok')
        self.assertEqual(second['status'], 'rate_limited')
        inst.heartbeat(admit=True)
        health_raw = (inst.root / 'health.json').read_text(encoding='utf-8')
        self.assertLessEqual(len(health_raw.encode('ascii')), 256)
        self.assertEqual(json.loads(health_raw)['war_coordinator'], 1)

    def test_spool_roundtrip_and_regular_help_preserved(self):
        inst = self.make_bridge()
        req = war_request('106-1-1', self.next_account('spool'))
        (inst.root / '1.request.json').write_text(json.dumps(req), encoding='ascii')
        (inst.root / '1.ready').write_text(req['id'] + '\n', encoding='ascii')
        self.assertEqual(inst.tick(), 1)
        for _ in range(50):
            inst.tick()
            resp_path = inst.root / '1.response.json'
            if resp_path.exists():
                break
        resp = json.loads(resp_path.read_text(encoding='utf-8'))
        self.assertEqual(resp['id'], req['id'])
        self.assertEqual(resp['status'], 'ok')
        self.assertEqual(resp['directive']['action'], 'reinforce_faction')

        # Regular Player Help question still works unmodified
        self.reply = 'Smelt copper and tin to make bronze.'
        plain = inst.answer({'id': '106-1-2', 'account': self.next_account('plain'), 'question': 'How do I make bronze?'})
        self.assertEqual(plain['status'], 'ok')
        self.assertNotIn('directive', plain)
        self.assertIn('Smelt copper', plain['answer'])

    def test_dm_module_contract_rules(self):
        dm_path = ROOT / 'code/modules/1713/titanfall/war_coordinator_llm.dm'
        source = dm_path.read_text(encoding='utf-8')
        self.assertIn('/datum/warzone_llm_coordinator', source)
        self.assertIn('var/enabled = FALSE', source)
        self.assertIn('enqueue_war_coordinator', source)
        self.assertIn('addtimer(', source)
        self.assertNotIn('spawn(', source)
        self.assertNotIn('\u2014', source)
        self.assertNotIn('\u2013', source)
        for action in bridge.WAR_COORDINATOR_ACTIONS:
            self.assertIn(f'"{action}"', source)
        self.assertNotIn('var/global/list/', source)


if __name__ == '__main__':
    unittest.main()
