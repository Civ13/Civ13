"""Discord questions may search before answering: read-only tools, staff-only source search, bounded rounds."""
import importlib.util
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('discord_tools_bridge', ROOT / 'scripts/player_help_bridge.py')
bridge = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bridge)

CORPUS = [
    {'topic': 'Regions menu', 'text': 'Open OOC > Regions in game to see every region.', 'source': 'wiki'},
    {'topic': 'bronze ingot', 'text': 'Bronze: smelt 1 copper and 1 tin at a furnace.', 'source': 'recipe'},
    {'topic': 'fishing rod', 'text': 'Fish from a shore with a fishing rod and bait.', 'source': 'wiki'},
]


def tool_reply(name, **arguments):
    return {'message': {'role': 'assistant', 'content': '', 'tool_calls': [{'function': {'name': name, 'arguments': arguments}}]}}


class DiscordToolTests(unittest.TestCase):
    def make(self, replies, discord=True, game_root=None, **config):
        bridge._source_cache.clear()
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        sent = []
        settings = {'enabled': True, 'model': 'test', 'endpoint': 'http://localhost/api/chat', 'workers': 1, 'timeout_seconds': 30}
        settings.update(config)

        def transport(_endpoint, payload, *_):
            sent.append(payload)
            reply = replies.pop(0)
            if isinstance(reply, Exception):
                raise reply
            return reply
        instance = bridge.Bridge(Path(temp.name) / 'spool', settings, list(CORPUS), transport, discord=discord, game_root=game_root)
        self.addCleanup(instance.close)
        return instance, sent

    def request(self, **extra):
        return dict({'id': '1-2-3', 'account': 'a' * 32, 'question': 'How do I make bronze?'}, **extra)

    def test_a_discord_question_can_search_recipes_then_answer(self):
        instance, sent = self.make([tool_reply('search_recipes', query='bronze'), {'message': {'content': 'Smelt copper and tin.'}}])
        result = instance.answer(self.request())
        self.assertEqual('ok', result['status'])
        self.assertEqual(2, len(sent))
        self.assertEqual(['search_guides', 'search_recipes'], [tool['function']['name'] for tool in sent[0]['tools']])
        self.assertIn('SEARCH TOOLS', sent[0]['messages'][0]['content'])
        self.assertNotIn('There are no tools', sent[0]['messages'][0]['content'])
        tool_message = sent[1]['messages'][-1]
        self.assertEqual('tool', tool_message['role'])
        self.assertIn('1 copper and 1 tin', tool_message['content'])

    def test_game_spools_get_no_tools(self):
        instance, sent = self.make([{'message': {'content': 'Smelt copper and tin.'}}], discord=False)
        self.assertEqual('ok', instance.answer(self.request())['status'])
        self.assertNotIn('tools', sent[0])
        self.assertIn('There are no tools', sent[0]['messages'][0]['content'])

    def test_rounds_stop_at_the_limit_and_the_last_call_offers_no_tools(self):
        replies = [tool_reply('search_guides', query='fish')] * 2 + [{'message': {'content': 'Use a rod.'}}]
        instance, sent = self.make(list(replies), max_tool_calls=2)
        self.assertEqual('ok', instance.answer(self.request(question='How do I fish?'))['status'])
        self.assertEqual(3, len(sent))
        self.assertIn('tools', sent[1])
        self.assertNotIn('tools', sent[2])

    def test_a_model_without_tool_support_still_answers(self):
        instance, sent = self.make([ValueError('does not support tools'), {'message': {'content': 'Smelt copper and tin.'}}])
        self.assertEqual('ok', instance.answer(self.request())['status'])
        self.assertNotIn('tools', sent[1])

    def test_source_search_is_staff_only_and_stays_in_code_and_wiki(self):
        game = tempfile.TemporaryDirectory()
        self.addCleanup(game.cleanup)
        root = Path(game.name)
        (root / 'code/modules').mkdir(parents=True)
        (root / 'code/modules/smelt.dm').write_text('/proc/smelt_bronze()\n\tvar/tin = 1\n\treturn "bronze"\n', encoding='utf-8')
        (root / 'config').mkdir()
        (root / 'config/secret.txt').write_text('bronze token hunter2', encoding='utf-8')
        instance, sent = self.make([{'message': {'content': 'Ask staff.'}}], game_root=root)
        instance.answer(self.request())
        self.assertNotIn('search_source', [tool['function']['name'] for tool in sent[0]['tools']])
        self.assertEqual('That tool is not available.', instance.run_tool('search_source', {'query': 'bronze', 'where': 'code'}, self.request()))
        self.assertIn('hidden discoveries are for players', sent[0]['messages'][0]['content'])

        instance, sent = self.make([tool_reply('search_source', query='smelt bronze', where='code'), {'message': {'content': 'See smelt.dm.'}}], game_root=root)
        self.assertEqual('ok', instance.answer(self.request(staff=True))['status'])
        self.assertIn('search_source', [tool['function']['name'] for tool in sent[0]['tools']])
        self.assertIn('verified Civ13 staff', sent[0]['messages'][0]['content'])
        self.assertIn('SOURCE SEARCH', sent[0]['messages'][0]['content'])
        self.assertIn('code/modules/smelt.dm:1', sent[0]['messages'][0]['content'])
        self.assertNotIn('hunter2', sent[0]['messages'][0]['content'])
        self.assertNotIn('hidden discoveries are for players', sent[0]['messages'][0]['content'])
        found = sent[1]['messages'][-1]['content']
        self.assertIn('code/modules/smelt.dm:1', found)
        self.assertNotIn('hunter2', found)
        self.assertEqual('The wiki source is not on this host.', bridge.search_source(root, 'bronze', 'wiki'))

        # A staff flag means nothing on a game spool.
        instance, sent = self.make([{'message': {'content': 'No.'}}], discord=False, game_root=root)
        instance.answer(self.request(staff=True))
        self.assertNotIn('tools', sent[0])

    def test_tools_can_be_turned_off(self):
        instance, sent = self.make([{'message': {'content': 'Smelt copper and tin.'}}], discord_tools=False)
        instance.answer(self.request())
        self.assertNotIn('tools', sent[0])


    def test_discord_answers_may_run_longer_than_game_answers(self):
        long = 'Step. ' * 1200  # 7,200 characters
        instance, sent = self.make([{'message': {'content': long}}])
        result = instance.answer(self.request())
        self.assertEqual('ok', result['status'])
        self.assertEqual(long.strip(), result['answer'].strip())
        self.assertEqual(bridge.DISCORD_NUM_PREDICT, sent[0]['options']['num_predict'])
        instance, sent = self.make([{'message': {'content': long}}], discord=False)
        result = instance.answer(self.request())
        self.assertLessEqual(len(result['answer']), 4000)
        self.assertEqual(bridge.NUM_PREDICT, sent[0]['options']['num_predict'])
        instance, sent = self.make([{'message': {'content': 'ok'}}], discord_num_predict=99999)
        instance.answer(self.request())
        self.assertEqual(2000, sent[0]['options']['num_predict'])


    def test_source_search_prefers_rare_words_over_code_words(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'code/processes').mkdir(parents=True)
            (root / 'code/blacksmithing').mkdir(parents=True)
            (root / 'code/processes/profile.dm').write_text('/process/proc/profile_file()\n\thandle_file(proc)\n', encoding='utf-8')
            for number in range(5):
                (root / f'code/processes/other{number}.dm').write_text('/proc/other()\n\tvar/metal = 1\n', encoding='utf-8')
            (root / 'code/blacksmithing/molds.dm').write_text('/obj/mold/proc/pour_metal()\n\treturn cast_into(src)\n', encoding='utf-8')
            bridge._source_cache.clear()
            self.assertEqual([('casting', 'cast'), ('metal', 'metal'), ('molds', 'mold')], bridge.source_words('Which file and proc handle casting metal in molds?'))
            self.assertEqual([('status', 'status')], bridge.source_words('status'))
            found = bridge.search_source(root, 'Which file and proc handle casting metal in molds?', 'code')
            self.assertTrue(found.startswith('code/blacksmithing/molds.dm:'), found)
            self.assertNotIn('profile.dm', found)
            # An exact word beats a match on its stem alone.
            (root / 'code/blacksmithing/statue.dm').write_text('/obj/statue/proc/carve()\n', encoding='utf-8')
            (root / 'code/processes/status_window.dm').write_text('/proc/show_status()\n', encoding='utf-8')
            bridge._source_cache.clear()
            self.assertTrue(bridge.search_source(root, 'status window', 'code').startswith('code/processes/status_window.dm:'))

if __name__ == '__main__':
    unittest.main()
