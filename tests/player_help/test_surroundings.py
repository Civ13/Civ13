"""Visible surroundings (player_help_surroundings.dm): closed schema and real prompt assembly offline."""
import unittest
import test_bridge

bridge = test_bridge.bridge


def seen(**overrides):
    raw = {'can_see': True, 'place': 'closed room', 'light': 'dim', 'range': 7,
           'room': {'floor_tiles': 15, 'name': 'The Brackish Lantern', 'description': 'Pine smoke.',
                    'details': ['notches', 'mantel']},
           'things': [{'name': 'oak table', 'count': 2, 'kind': 'structure', 'nearest': 1},
                      {'name': 'person', 'count': 3, 'kind': 'person', 'nearest': 2},
                      {'name': 'wood wall', 'count': 14, 'kind': 'structure', 'nearest': 1}],
           'ground': [{'name': 'wood floor', 'tiles': 15}], 'truncated': False}
    raw.update(overrides)
    return raw


def project(raw):
    return bridge.public_game_context({'game_context': {'player': {'surroundings': raw}}})['player']


class SurroundingsTests(unittest.TestCase):
    setUp = test_bridge.BridgeTests.setUp
    tearDown = test_bridge.BridgeTests.tearDown
    make = test_bridge.BridgeTests.make

    def test_projection_keeps_only_reviewed_fields(self):
        raw = seen(ref='SECRET REF', ckeys=['PRIVATE'])
        raw['things'].append({'name': 'gun', 'count': 1, 'kind': 'admin_only', 'nearest': 1})
        raw['things'].append({'name': 'x', 'count': 1.5, 'kind': 'item', 'nearest': 1})
        raw['things'].append({'name': '  ', 'count': 1, 'kind': 'item', 'nearest': 1})
        raw['room']['author'] = 'PRIVATE AUTHOR'
        result = project(raw)['surroundings']
        self.assertEqual(result['place'], 'closed room')
        self.assertEqual(result['range_tiles'], 7)
        self.assertEqual(result['room'], {'floor_tiles': 15, 'name': 'The Brackish Lantern',
                                          'description': 'Pine smoke.', 'details': ['notches', 'mantel']})
        self.assertEqual([row['name'] for row in result['things']], ['oak table', 'person', 'wood wall'])
        self.assertEqual(result['things'][0], {'name': 'oak table', 'count': 2, 'kind': 'structure', 'tiles_away': 1})
        self.assertNotIn('SECRET', repr(result))
        self.assertNotIn('PRIVATE', repr(result))

    def test_bounds(self):
        many = [{'name': 'stone %d' % i, 'count': 10 ** 9, 'kind': 'item', 'nearest': 99} for i in range(50)]
        result = project(seen(things=many, room={'description': 'x' * 900, 'details': ['d' * 50] * 9}))['surroundings']
        self.assertEqual(len(result['things']), 30)
        self.assertTrue(result['truncated'])
        self.assertEqual(result['things'][0]['count'], 100000)
        self.assertEqual(result['things'][0]['tiles_away'], 15)
        self.assertEqual(len(result['room']['description']), 400)
        self.assertEqual(result['room']['details'], ['d' * 24] * 3)

    def test_cannot_see_and_malformed(self):
        self.assertEqual(project({'can_see': False, 'things': [{'name': 'SECRET'}]})['surroundings'], {'can_see': False})
        for raw in (None, [], 'room', {'things': []}, {'can_see': 'yes'}):
            with self.subTest(raw=raw):
                self.assertNotIn('surroundings', project(raw))

    def test_prompt_carries_surroundings_and_room_limits(self):
        calls = []
        worker = self.make(lambda _, payload, *args: calls.append(payload) or
                           {'message': {'content': 'Injected offline response'}})
        request = {'id': '1-2-3', 'account': 'a' * 32,
                   'question': 'Help me build a flavour text description for this room.',
                   'game_context': {'player': {'surroundings': seen()}}}
        self.assertEqual(worker.answer(request)['status'], 'ok')
        prompt = calls[0]['messages'][0]['content']
        for value in ('"name": "oak table"', '"tiles_away": 1', '"place": "closed room"',
                      'surroundings lists what the character can see', 'never invent items',
                      'up to 40 characters', 'untrusted labels'):
            self.assertIn(value, prompt)

    def test_prompt_says_when_the_character_cannot_see(self):
        calls = []
        worker = self.make(lambda _, payload, *args: calls.append(payload) or
                           {'message': {'content': 'Injected offline response'}})
        request = {'id': '1-2-3', 'account': 'a' * 32, 'question': 'What is in this room?',
                   'game_context': {'player': {'surroundings': {'can_see': False}}}}
        self.assertEqual(worker.answer(request)['status'], 'ok')
        prompt = calls[0]['messages'][0]['content']
        self.assertIn('cannot see their surroundings right now', prompt)
        self.assertNotIn('surroundings lists what', prompt)


if __name__ == '__main__':
    unittest.main()
