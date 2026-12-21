"""Questions from the Discord bot carry live host status: projected, bounded and prompted."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('discord_context_bridge', ROOT / 'scripts/player_help_bridge.py')
bridge = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bridge)

CONTEXT = {
    'version': 1,
    'status_age_seconds': 4,
    'servers': [{'name': 'Persistence', 'players': 7, 'play': 'https://civ13.com/play/persistence'},
                {'name': 'TDM <b>', 'players': -1, 'play': 'byond://evil:1714'}, {'players': 3}],
    'regions': [{'name': 'Gaia', 'kind': 'Land', 'state': 'Online', 'players': 5, 'epoch': '1013', 'season': 'Winter',
                 'stage': 'Mainland', 'local_time': '9:00 AM', 'mainland': True, 'port': 1714, 'admins': ['x']},
                {'name': 'Atlantic', 'kind': 'Ocean', 'state': 'Asleep'},
                {'name': 'Secret', 'kind': 'Vault', 'state': 'Online'}],
    'commands': [{'command': '/civ world', 'description': 'Lands and oceans: what is online'},
                 {'command': 'rm -rf', 'description': 'not a command'}],
}


class DiscordContextTests(unittest.TestCase):
    def test_projection_keeps_only_the_public_closed_schema(self):
        result = bridge.public_discord_context({'discord_context': CONTEXT})
        self.assertEqual(4, result['status_age_seconds'])
        self.assertEqual([{'name': 'Persistence', 'players': 7, 'play_link': 'https://civ13.com/play/persistence'},
                          {'name': 'TDM <b>'}], result['servers'])
        self.assertEqual({'name': 'Gaia', 'kind': 'Land', 'state': 'Online', 'players': 5, 'epoch': '1013', 'season': 'Winter',
                          'stage': 'Mainland', 'local_time': '9:00 AM', 'mainland': True}, result['regions'][0])
        self.assertEqual(['Gaia', 'Atlantic'], [region['name'] for region in result['regions']])
        self.assertEqual([{'command': '/civ world', 'description': 'Lands and oceans: what is online'}], result['commands'])
        self.assertIsNone(bridge.public_discord_context({}))
        self.assertIsNone(bridge.public_discord_context({'discord_context': {'version': 2}}))
        many = {'version': 1, 'regions': [{'name': f'R{i}', 'kind': 'Land', 'state': 'Online'} for i in range(80)]}
        self.assertEqual(50, len(bridge.public_discord_context({'discord_context': many})['regions']))

    def test_prompt_answers_running_regions_from_the_status_and_game_questions_omit_it(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        sent = []
        config = {'enabled': True, 'model': 'test', 'endpoint': 'http://localhost/api/chat', 'workers': 1, 'timeout_seconds': 1}
        corpus = [{'topic': 'Regions menu', 'text': 'Open OOC > Regions in game to see every region.'}]
        instance = bridge.Bridge(Path(temp.name), config, corpus, lambda _e, payload, *_: sent.append(payload) or {'message': {'content': 'Gaia is online.'}})
        self.addCleanup(instance.close)
        request = {'id': '1-2-3', 'account': 'a' * 32, 'question': 'What regions are currently running?', 'discord_context': CONTEXT}
        self.assertEqual('ok', instance.answer(request)['status'])
        system = sent[-1]['messages'][0]['content']
        self.assertIn('asked in the Civ13 Discord', system)
        self.assertIn('"name": "Gaia"', system)
        self.assertIn('/civ world', system)
        self.assertNotIn('1714', system)
        self.assertNotIn('admins', system)
        self.assertNotIn('byond://', system)
        del request['discord_context']
        instance.limiter = bridge.RequestLimiter(config)
        instance.answer(request)
        self.assertNotIn('DISCORD CONTEXT', sent[-1]['messages'][0]['content'])


if __name__ == '__main__':
    unittest.main()
