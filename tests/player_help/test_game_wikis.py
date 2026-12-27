"""Ask for Help and /civstaff code read the wikis of the new modes and of the other games a host runs."""
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('game_wikis_bridge', ROOT / 'scripts/player_help_bridge.py')
bridge = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bridge)

CIV13 = [
    {'topic': 'maps/Squads.md Squads', 'aliases': 'squad order', 'headings': 'Squads', 'source': 'wiki', 'wiki_page': 'guides/Squads.md',
     'text': 'PLAYER WIKI civ13:\n"Civ13 squad leaders order their squad about."'},
    {'topic': 'gamemodes/Pocket_Stronghold.md Joining', 'aliases': 'pocket stronghold fortress mode', 'headings': 'Joining', 'source': 'wiki',
     'wiki_page': 'gamemodes/Pocket_Stronghold.md', 'text': 'PLAYER WIKI civ13:\n"Join the lobby from TDM."'},
    {'topic': 'bronze ingot', 'text': 'Bronze: smelt copper and tin to order.', 'source': 'recipe'},
]


class GameWikiTests(unittest.TestCase):
    def setUp(self):
        bridge._source_cache.clear()
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.ps13 = self.base / 'ps13'
        self.write(self.ps13, 'wiki/src/fortress/work-details.md',
                   '# Work Details\n\n## Ordering dwarves\nOpen **Work Details** and tick the work each dwarf may do.\n\nA strange mood is not magic.\n')
        self.write(self.ps13, 'wiki/src/SUMMARY.md', '# Summary order dwarves\n')
        self.write(self.ps13, 'wiki/src/contributing.md', '# Editing order dwarves\n')
        self.write(self.ps13, 'dwarfs/code/work.dm', '/datum/work_detail/proc/assign_labor(dwarf)\n\treturn TRUE\n')
        self.write(self.ps13, 'config/secret.txt', 'assign_labor hunter2')
        self.civ13 = self.base / 'civ13'
        self.write(self.civ13, 'code/labor.dm', '/proc/assign_labor_civ()\n')

    def write(self, root, relative, text):
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding='utf-8')

    def worker(self, replies=(), corpus=None, discord=True, games=True):
        sent, replies = [], list(replies)

        def transport(_endpoint, payload, *_):
            sent.append(payload)
            return replies.pop(0) if replies else {'message': {'content': 'Answer'}}
        known = {'ps13': self.ps13} if games else {}
        corpus = [dict(entry) for entry in (CIV13 if corpus is None else corpus)]
        for game, root in known.items():
            corpus += bridge.other_game_knowledge(game, root)
        instance = bridge.Bridge(self.base / ('spool%d' % time.monotonic_ns()), {
            'enabled': True, 'model': 'test', 'endpoint': 'http://localhost/api/chat', 'workers': 1, 'timeout_seconds': 30,
            'limits': {'cooldown_seconds': 1, 'global_requests': 4096}}, corpus, transport, discord=discord, game_root=self.civ13, games=known)
        self.addCleanup(instance.close)
        return instance, sent

    def ask(self, instance, sent, question, earlier=(), **extra):
        request = {'id': '1-2-3', 'account': os.urandom(16).hex(), 'question': question, **extra}
        if earlier:
            request['conversation'] = {'version': 1, 'turns': [{'question': one, 'answer': 'An answer.'} for one in earlier]}
        self.assertEqual('ok', instance.answer(request)['status'])
        return sent[-1]['messages'][0]['content']

    def test_every_player_page_of_the_other_wiki_is_read_whole(self):
        entries = bridge.other_game_knowledge('ps13', self.ps13)
        self.assertEqual({'ps13:fortress/work-details.md'}, {entry['wiki_page'] for entry in entries})
        text = ' '.join(entry['text'] for entry in entries)
        self.assertIn('https://valgorithms.github.io/Pocket-Stronghold-13/wiki/fortress/work-details.html', text)
        self.assertIn('A strange mood is not magic.', text)  # Civ13's hidden topics are Civ13's
        self.assertEqual([], bridge.other_game_knowledge('ps13', self.base / 'missing'))

    def test_a_question_about_the_other_game_is_answered_from_its_wiki_alone(self):
        for discord in (True, False):
            instance, sent = self.worker(discord=discord)
            system = self.ask(instance, sent, 'For fortress mode: is there any way of ordering these lazy NPCs around?')
            self.assertIn('tick the work each dwarf may do', system)
            self.assertIn('This question is about Pocket Stronghold', system)
            self.assertNotIn('You answer Civ13 gameplay questions only', system)
            self.assertNotIn('squad leaders order', system)
            self.assertNotIn('smelt copper', system)

    def test_a_civ13_question_never_sees_the_other_game(self):
        instance, sent = self.worker()
        for question in ('How do I order my squad?', 'In Sol Zero, how do I order the crew?'):
            system = self.ask(instance, sent, question)
            self.assertIn('squad leaders order', system)
            self.assertNotIn('tick the work', system)
            self.assertIn('You answer Civ13 gameplay questions only', system)

    def test_words_of_both_games_search_both(self):
        instance, sent = self.worker()
        for question in ('How do I order my dwarves?', 'Can I order people in Fortress Mode from Gaia?'):
            system = self.ask(instance, sent, question)
            self.assertIn('tick the work', system)
            self.assertIn('squad leaders order', system)
            self.assertIn('say which game the answer is for', system)

    def test_a_follow_up_stays_with_the_game(self):
        instance, sent = self.worker()
        self.assertIn('tick the work', self.ask(instance, sent, 'How do I order them?', ['How does fortress mode work?']))
        system = self.ask(instance, sent, 'And how do I order people in gaia?', ['How does fortress mode work?'])
        self.assertIn('squad leaders order', system)

    def test_without_its_wiki_civ13s_own_page_answers(self):
        instance, sent = self.worker(games=False)
        system = self.ask(instance, sent, 'How do I join fortress mode?')
        self.assertIn('Join the lobby from TDM', system)
        self.assertIn('You answer Civ13 gameplay questions only', system)

    def test_the_guide_of_the_mode_leads(self):
        corpus = [{'topic': 'guides/Water.md Water', 'aliases': 'water ice', 'headings': 'Water', 'source': 'wiki', 'wiki_page': 'guides/Water.md',
                   'text': 'PLAYER WIKI u:\n"Water from a well. %d"' % number} for number in range(4)]
        corpus.append({'topic': 'gamemodes/Sol_Zero.md Survival', 'aliases': 'sol zero', 'headings': 'Survival', 'source': 'wiki',
                       'wiki_page': 'gamemodes/Sol_Zero.md', 'text': 'PLAYER WIKI u:\n"Melt ice for water in the ice melter."'})
        instance, sent = self.worker(corpus=corpus, discord=False)
        asked = self.ask(instance, sent, 'How do I get water in Sol Zero?')
        played = self.ask(instance, sent, 'How do I get water?', game_context={'map': 'Mars', 'gamemode': 'Landing party'})
        for system in (asked, played):
            self.assertLess(system.index('Melt ice'), system.index('Water from a well'))
        elsewhere = self.ask(instance, sent, 'How do I get water?', game_context={'map': 'Gaia', 'gamemode': 'Nomads'})
        self.assertLess(elsewhere.index('Water from a well'), elsewhere.index('Melt ice'))

    def test_a_mode_is_not_answered_from_the_nomads_first_day(self):
        page = lambda name, text: {'topic': name + ' First night', 'aliases': 'survive', 'headings': 'First night', 'source': 'wiki', 'wiki_page': name,
                                   'text': 'PLAYER WIKI u:\n"%s"' % text}
        corpus = [page('Starter_Guide.md', 'Survive the first night: knap a flint axe.'), page('guides/Guide_to_Your_First_Day.md', 'Survive: read a book.'),
                  page('New_Player_Guide.md', 'Your first night: fire, shelter, water, in that order.'), page('New_Player_Guide.md', 'Survive: get the launcher.'),
                  page('gamemodes/Outbreak.md', 'Search houses.'), page('guides/Guide_to_Survival.md', 'Survive the cold night.')]
        instance, sent = self.worker(corpus=corpus, discord=False)
        asked = self.ask(instance, sent, 'How do I survive the first night in Outbreak?')
        played = self.ask(instance, sent, 'How do I survive the first night?', game_context={'map': 'County', 'gamemode': 'Outbreak'})
        for system in (asked, played):
            self.assertLess(system.index('Search houses'), system.index('Survive the cold'))
            self.assertNotIn('flint axe', system)
            self.assertNotIn('read a book', system)
            self.assertNotIn('in that order', system)
            self.assertIn('get the launcher', system)
            self.assertIn('its own guide (Outbreak)', system)
        nomads = self.ask(instance, sent, 'How do I survive the first night?', game_context={'map': 'Gaia', 'gamemode': 'Nomads'})
        self.assertIn('flint axe', nomads)
        self.assertNotIn('with its own guide', nomads)

    def test_an_older_build_gets_the_guides_of_newer_modes(self):
        spare = self.base / 'spare'
        for name in ('gamemodes/Sol_Zero.md', 'gamemodes/Outbreak.md', 'guides/Guide_to_Survival.md'):
            self.write(spare, 'src/' + name, '# Page\n\nThe newer page.\n')
        self.write(self.civ13, 'wiki/src/gamemodes/Outbreak.md', '# Page\n\nThe older page.\n')
        status = {}
        pages = {entry['wiki_page']: entry['text'] for entry in bridge.gameplay_knowledge(self.civ13, None, status, spare) if entry.get('source') == 'wiki'}
        self.assertEqual({'gamemodes/Sol_Zero.md', 'gamemodes/Outbreak.md'}, set(pages))
        self.assertIn('newer', pages['gamemodes/Sol_Zero.md'])
        self.assertIn('older', pages['gamemodes/Outbreak.md'])  # its own page stands
        self.assertEqual(2, status['loaded_guides'])

    def test_every_mode_guide_is_a_listed_page(self):
        for _, pages in bridge.MODE_GUIDES:
            for page in pages:
                self.assertIn(page, bridge.WIKI_GUIDES)
                self.assertTrue((ROOT / bridge.WIKI_SOURCE / page).is_file(), page)
        for page in bridge.NOMADS_START_GUIDES:
            self.assertIn(page, bridge.WIKI_GUIDES)
        for about in bridge.OTHER_GAMES.values():
            self.assertTrue(set(about['civ13_pages']) <= set(bridge.WIKI_GUIDES))

    def test_the_code_command_searches_the_game_asked_about(self):
        instance, sent = self.worker()
        system = self.ask(instance, sent, 'Which proc handles assign_labor in Pocket Stronghold?', staff=True)
        self.assertIn('(Pocket Stronghold 13 repository)', system)
        self.assertIn('dwarfs/code/work.dm:1', system)
        self.assertNotIn('code/labor.dm', system)
        self.assertNotIn('hunter2', system)
        tool = sent[-1]['tools'][-1]['function']
        self.assertEqual(['civ13', 'ps13'], tool['parameters']['properties']['game']['enum'])
        system = self.ask(instance, sent, 'Which proc handles assign_labor?', staff=True)
        self.assertIn('code/labor.dm:1', system)
        self.assertNotIn('dwarfs/code', system)

        request = {'id': '1-2-3', 'question': 'assign_labor', 'staff': True}
        search = lambda **more: instance.run_tool('search_source', {'query': 'dwarf work', **more}, request)
        self.assertIn('wiki/src/fortress/work-details.md', search(where='wiki', game='ps13'))
        self.assertEqual('The Kepler Station code source is not on this host.', search(where='code', game='kepler'))
        self.assertEqual('That game is not known here.', search(where='code', game='../etc'))
        self.assertEqual('That tool is not available.', instance.run_tool('search_source', {'query': 'dwarf', 'where': 'code', 'game': 'ps13'}, {'id': '1', 'question': 'x'}))

    def test_a_group_reads_the_games_its_host_lists(self):
        manifest = self.base / 'help' / 'regions.json'
        manifest.parent.mkdir()
        manifest.write_text(json.dumps({'gaia': {'game_root': str(self.civ13)}}))
        group = bridge.GroupBridge(manifest, {'enabled': True, 'model': 'x', 'endpoint': 'http://invalid/api/chat', 'workers': 1, 'timeout_seconds': 5},
                                   lambda *_: {'message': {'content': 'Answer'}}, lambda *_: ([dict(entry) for entry in CIV13], {}))
        self.addCleanup(group.close)
        now = [time.monotonic()]

        def until(done):
            deadline = time.monotonic() + 5
            while not done() and time.monotonic() < deadline:
                now[0] += 2
                group.tick(now=now[0])
                time.sleep(0.01)
            self.assertTrue(done())
        held = lambda region: region in group.bridges and any(entry.get('game') == 'ps13' for entry in group.bridges[region].corpus)
        until(lambda: {'gaia', bridge.DISCORD_SPOOL} <= set(group.bridges))
        self.assertFalse(held(bridge.DISCORD_SPOOL))
        # A game switched on later reaches Discord without a restart.
        (manifest.parent / 'games.json').write_text(json.dumps({'ps13': str(self.ps13), 'other': '/x', 'kepler': 'relative'}))
        until(lambda: held(bridge.DISCORD_SPOOL))
        self.assertEqual({'ps13': self.ps13}, group.games)


if __name__ == '__main__':
    unittest.main()
