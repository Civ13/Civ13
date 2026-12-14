"""Player-facing text review: scanner, rules, allowlist and new-finding comparison; no BYOND runtime.

scripts/check_player_text.py is advisory, so these cases pin what it reads and
what it reports rather than a count. The repository cases keep the data file
loadable and prove the scanner survives every DM file in the tree.
"""
from contextlib import redirect_stderr, redirect_stdout
import importlib.util
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / 'scripts/check_player_text.py'
CONFIG = ROOT / 'tools/lint/player_text.json'


def load():
    spec = importlib.util.spec_from_file_location('check_player_text', SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


MODULE = load()
BASE_CONFIG = dict(roots=['code'], exclude_paths=['code/modules/admin/'],
                   exclude_contexts=[r'\blog_\w+\(', r'\bCRASH\('], phrases=[
                       dict(rule='dev_voice', pattern=r'\b(?:placeholder|not yet implemented)\b'),
                       dict(rule='stock_phrase', pattern=r'\bneedless to say\b'),
                       dict(rule='antithesis', pattern=r',\s+not\s+[^.!?;:,]{1,40}[.!]$', only_last_sentence=True)])


def config(**changes):
    return MODULE.Config({**BASE_CONFIG, **changes})


def rules(text, **changes):
    return [rule for rule, _ in MODULE.review(text, config(**changes))]


class ScannerTests(unittest.TestCase):
    def strings(self, source):
        return [(line, raw) for line, _, raw in MODULE.scan(source)]

    def test_comments_and_file_references_hold_no_strings(self):
        source = ('// "a comment string"\n'
                  '/* "block"\n /* "nested" */ "still" */\n'
                  "/obj/a\n\ticon = 'icons/it\\'s.dmi'\n"
                  '\tdesc = "A real string." // "trailing"\n')
        self.assertEqual(self.strings(source), [(6, 'A real string.')])

    def test_embedded_expressions_become_one_placeholder(self):
        source = '\tto_chat(user, "You hand [M.name ? "[M]" : "them"] the [src]\'s key.")\n'
        found = self.strings(source)
        self.assertEqual(found[0], (1, f'You hand {MODULE.PLACEHOLDER} the {MODULE.PLACEHOLDER}\'s key.'))
        self.assertEqual([raw for _, raw in found[1:]], [MODULE.PLACEHOLDER, 'them'])

    def test_escaped_quotes_and_line_numbers(self):
        source = '\tvar/a = "She says \\"no\\"."\n\n\tvar/b = {"First line.\nSecond "quoted" line."}\n\tvar/c = "after"\n'
        self.assertEqual(self.strings(source), [(1, 'She says \\"no\\".'),
                                                (3, 'First line.\nSecond "quoted" line.'),
                                                (5, 'after')])

    def test_continued_line_joins_without_a_break(self):
        source = '\tdesc = "One long \\\n\t\tsentence."\n\tname = "next"\n'
        found = self.strings(source)
        self.assertEqual(found[0][0], 1)
        self.assertIn('One long', found[0][1])
        self.assertEqual(found[1], (3, 'next'))

    def test_context_names_the_open_calls(self):
        source = ('/proc/a()\n'
                  '\tlog_game("Someone did a thing here.")\n'
                  '\tto_chat(user, SPAN_NOTICE("You did a thing here."))\n')
        contexts = {raw: context for _, context, raw in MODULE.scan(source)}
        self.assertIn('log_game(', contexts['Someone did a thing here.'])
        self.assertIn('SPAN_NOTICE(', contexts['You did a thing here.'])
        self.assertNotIn('log_game', contexts['You did a thing here.'])

    def test_unbalanced_bracket_does_not_leak_into_the_next_definition(self):
        source = ('#define BROKEN(x) log_game(x\n'
                  '/obj/a\n'
                  '\tdesc = "A plain wooden chair."\n')
        contexts = {raw: context for _, context, raw in MODULE.scan(source)}
        self.assertNotIn('log_game', contexts['A plain wooden chair.'])


class ReadingTests(unittest.TestCase):
    def entries(self, source, path='code/a.dm', **changes):
        return MODULE.entries_in(path, source, config(**changes))

    def test_markup_and_text_macros_are_removed(self):
        text = MODULE.clean('<span class=\'notice\'>\\The [x] is <b>full</b>.</span><br>Empty it first&nbsp;please.')
        self.assertEqual(text, 'The [x] is full.\nEmpty it first please.')

    def test_short_log_and_code_strings_are_not_reviewed(self):
        source = ('/proc/a()\n'
                  '\tlog_game("A iron bar was used by somebody.")\n'
                  '\tCRASH("A iron bar had no owner at all.")\n'
                  '\tvar/css = "a { color: red; } b { margin: 0; }"\n'
                  '\tvar/sound = "sound/music/A iron bar song.ogg"\n'
                  '\tname = "iron bar"\n'
                  '\tdesc = "A iron bar for a door."\n')
        found = self.entries(source)
        self.assertEqual([(row.line, row.text) for row in found], [(7, 'A iron bar for a door.')])
        self.assertEqual([rule for rule, _ in found[0].found], ['article'])

    def test_excluded_folder_is_skipped(self):
        source = '\tdesc = "A iron bar for a door."\n'
        self.assertEqual(self.entries(source, path='code/modules/admin/a.dm'), [])

    def test_allowlist_silences_one_rule_for_one_text(self):
        source = '\tdesc = "A iron bar for a door. It waits."\n'
        allow = [dict(text='A iron bar for a door.  It WAITS.', rules=['short_closer'], reason='test')]
        found = self.entries(source, allow=allow)
        self.assertEqual([rule for rule, _ in found[0].found], ['article'])

    def test_allow_entry_needs_a_reason(self):
        with self.assertRaises(ValueError):
            config(allow=[dict(text='Some text here.', rules=['article'])])

    def test_phrase_rule_names_are_checked(self):
        with self.assertRaises(ValueError):
            config(phrases=[dict(rule='article', pattern='x')])


class RuleTests(unittest.TestCase):
    def test_article(self):
        self.assertEqual(rules('A iron chisel, for carving stone walls.'), ['article'])
        self.assertEqual(rules('An bolt with a sandstone tip.'), ['article'])
        for fine in ('A unique uniform for a European user.', 'An hour with an honest SMG gunner.',
                     'A one-handed axe and an MRE ration.', 'A Union pin for an iron worker.',
                     'The seed is an F1 hybrid in a USSR helmet.', 'Joins list A and list B into one list.',
                     f'You hold a {MODULE.PLACEHOLDER} and an {MODULE.PLACEHOLDER} now.'):
            self.assertEqual(rules(fine), [], fine)

    def test_doubled_word(self):
        self.assertEqual(rules('A hat made with with feathers.'), ['doubled_word'])
        self.assertEqual(rules('You poke the the ground with the probe.'), ['doubled_word'])
        for fine in ('BWAAAAARK BWAK BWAK BWAK!', 'They had had enough of that that day.',
                     'hah hah hah hah, baka ne', 'Combines inputs with AND, OR or XOR as set.'):
            self.assertEqual(rules(fine, doubled_word_ok=['had', 'that']), [], fine)
        heading = MODULE.clean('<big>Area Capture</big><br>Capture the Senate to gain points for your team.')
        self.assertIn('Capture\n', heading)
        self.assertEqual(rules(heading), [])

    def test_missing_space(self):
        self.assertEqual(rules('The Soviets hold the hill.The Mujahideen take the station!'), ['missing_space'])
        self.assertEqual(rules('Fires a 7.62x51mm round. See the U.S. Army manual, e.g. page 4.'), [])

    def test_dash(self):
        self.assertEqual(rules('A sturdy chair ' + chr(0x2014) + ' built to last a lifetime.'), ['em_dash'])
        self.assertEqual(rules('A sturdy chair - built to last a lifetime.'), [])

    def test_repeated_sentence(self):
        self.assertEqual(rules('The world is saving right now. Try again soon. The world is saving right now.'), ['repeated_sentence'])

    def test_phrases_from_the_data_file(self):
        self.assertEqual(rules('A placeholder shotgun chambered in 12 gauge.'), ['dev_voice'])
        self.assertEqual(rules('Needless to say, the door is locked tight.'), ['stock_phrase'])
        self.assertEqual(rules('An industrial quarry charge. Greater rock penetration, not a wider blast.'),
                         ['antithesis'])
        self.assertEqual(rules('Swim along the shore, not against it, to break free.'), [])

    def test_short_closer(self):
        self.assertEqual(rules('The Unspoken waits for you. Nothing comes after it.'), ['short_closer'])
        self.assertEqual(rules('You leave it on the altar. It is taken.'), ['short_closer'])
        for fine in ('It is taken.',                                     # the whole text, not a closer
                     'You light the forge. You need more coal.',         # tells the player what to do
                     'The forge is lit. It burns 2 coal a minute.',      # carries a number
                     f'The forge is lit. It heats the {MODULE.PLACEHOLDER}.',
                     'The battle is over! They have won!',               # announcement
                     'The forge is lit. It will now smelt iron ore and copper ore.'):
            self.assertNotIn('short_closer', rules(fine), fine)

    def test_negative_closer(self):
        self.assertEqual(rules('Drawing saved on the sheet. No mechanism was built or operated.'), [])
        self.assertEqual(rules('A decorative plastic pipe for a wall. It does not carry fluids of any kind at all.'),
                         ['negative_closer'])
        self.assertEqual(rules('It does not carry fluids of any kind at all.'), [])

    def test_restated(self):
        text = 'Gives the shell the circuit is installed in. A circuit not in a shell gives nothing.'
        self.assertEqual(rules(text), ['restated'])
        self.assertEqual(rules('Gives the shell the circuit is installed in. Wire it to a sensor to read the shell.'), [])
        long_parallel = ('The Japanese will win if they capture the Soviet command. '
                         'The Soviets will win if they manage to capture the Japanese command post first.')
        self.assertEqual(rules(long_parallel), [])


def run_git(root, *args):
    env = {**os.environ, 'GIT_AUTHOR_NAME': 't', 'GIT_AUTHOR_EMAIL': 't@example.invalid',
           'GIT_COMMITTER_NAME': 't', 'GIT_COMMITTER_EMAIL': 't@example.invalid'}
    subprocess.run(['git', '-c', 'commit.gpgsign=false', *args], cwd=root, check=True, capture_output=True, env=env)


class ComparisonTests(unittest.TestCase):
    """Only text a change adds or edits is reported."""

    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        (self.root / 'code').mkdir()
        (self.root / 'tools/lint').mkdir(parents=True)
        (self.root / 'tools/lint/player_text.json').write_text(json.dumps(BASE_CONFIG), encoding='utf-8')
        self.write('code/old.dm', '/obj/a\n\tdesc = "A iron chisel, for carving stone walls."\n'
                                  '/obj/b\n\tdesc = "A long plank of seasoned oak for building a ship hull."\n')
        self.write('code/other.dm', '/obj/c\n\tdesc = "A heavy stone anvil that every smith in the village shares."\n')
        run_git(self.root, 'init', '-q')
        run_git(self.root, 'add', '.')
        run_git(self.root, 'commit', '-q', '-m', 'base')

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding='utf-8')

    def run_check(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            status = MODULE.main(['--root', str(self.root), '--base', 'HEAD', *args])
        return status, out.getvalue() + err.getvalue()

    def test_backlog_is_not_reported(self):
        status, text = self.run_check()
        self.assertEqual(status, 0)
        self.assertIn('0 new finding(s) in 0 changed DM file(s)', text)

    def test_new_text_is_reported_and_old_text_in_the_same_file_is_not(self):
        self.write('code/old.dm', '// moved down a line\n/obj/a\n\tdesc = "A iron chisel, for carving stone walls."\n'
                                  '/obj/b\n\tdesc = "A long plank of seasoned oak for building a ship hull."\n'
                                  '/obj/d\n\tdesc = "An bolt with a sandstone tip."\n')
        status, text = self.run_check()
        self.assertEqual(status, 0)
        self.assertIn('code/old.dm:7: [fix] article "An bolt"', text)
        self.assertNotIn('A iron', text)
        self.assertIn('1 new finding(s) in 1 changed DM file(s)', text)

    def test_text_moved_between_files_is_not_new(self):
        self.write('code/old.dm', '/obj/b\n\tdesc = "A long plank of seasoned oak for building a ship hull."\n')
        self.write('code/new.dm', '/obj/a\n\tdesc = "A iron chisel, for carving stone walls."\n')
        status, text = self.run_check()
        self.assertIn('0 new finding(s) in 2 changed DM file(s)', text)

    def test_copy_of_existing_text_is_reported_once(self):
        self.write('code/new.dm', '/obj/e\n\tdesc = "A heavy stone anvil that every smith in the village shares."\n'
                                  '/obj/f\n\tdesc = "A heavy stone anvil that every smith in the village shares."\n')
        status, text = self.run_check()
        self.assertEqual(text.count('[review] duplicate'), 1)
        self.assertIn('also at code/', text)

    def test_every_new_string_is_listed_for_rereading(self):
        self.write('code/old.dm', '/obj/b\n\tdesc = "A long plank of seasoned oak for building a ship hull."\n'
                                  '/obj/g\n\tdesc = "A clean line of new text with nothing wrong in it."\n'
                                  '/obj/h\n\tname = "oak plank"\n')
        self.write('code/new.dm', '/obj/a\n\tdesc = "A iron chisel, for carving stone walls."\n')
        status, text = self.run_check()
        self.assertIn('0 new finding(s) in 2 changed DM file(s)', text)
        self.assertIn('New or edited player-facing text in this change (1 string(s))', text)
        self.assertIn('code/old.dm:4: A clean line of new text with nothing wrong in it.', text)
        self.assertNotIn('code/new.dm:2', text)
        self.assertNotIn('New or edited', self.run_check('--reread', '0')[1])
        target = self.root / 'out.json'
        self.run_check('--json', str(target))
        self.assertEqual(json.loads(target.read_text(encoding='utf-8'))['added'],
                         [{'path': 'code/old.dm', 'line': 4,
                           'text': 'A clean line of new text with nothing wrong in it.'}])

    def test_fail_on_is_opt_in(self):
        self.write('code/new.dm', '/obj/d\n\tdesc = "An bolt with a sandstone tip. It is taken."\n')
        self.assertEqual(self.run_check()[0], 0)
        self.assertEqual(self.run_check('--fail-on', 'fix')[0], 1)
        self.write('code/new.dm', '/obj/d\n\tdesc = "A bolt with a sandstone tip. It is taken."\n')
        self.assertEqual(self.run_check('--fail-on', 'fix')[0], 0)
        self.assertEqual(self.run_check('--fail-on', 'any')[0], 1)

    def test_github_output_caps_annotations_and_writes_a_summary(self):
        lines = ''.join(f'/obj/n{i}\n\tdesc = "An bolt number {i} with a sandstone tip."\n' for i in range(15))
        self.write('code/new.dm', lines)
        summary = self.root / 'summary.md'
        with patch.dict(os.environ, {'GITHUB_STEP_SUMMARY': str(summary)}):
            status, text = self.run_check('--github')
        self.assertEqual(status, 0)
        self.assertEqual(text.count('::warning file=code/new.dm,line='), 10)
        written = summary.read_text(encoding='utf-8')
        self.assertIn('15 new finding(s)', written)
        self.assertIn('| `code/new.dm:2` | fix: article |', written)
        self.assertIn('<details><summary>All 15 new or edited player-facing string(s), to reread</summary>', written)
        self.assertIn('| `code/new.dm:30` | An bolt number 14 with a sandstone tip. |', written)

    def test_unknown_base_is_an_error_not_a_pass(self):
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            status = MODULE.main(['--root', str(self.root), '--base', 'no-such-ref'])
        self.assertEqual(status, 2)
        self.assertIn('cannot compare', err.getvalue())

    def test_named_files_and_reports(self):
        report = self.root / 'out/backlog.md'
        listing = self.root / 'out/findings.json'
        out = io.StringIO()
        with redirect_stdout(out):
            status = MODULE.main(['--root', str(self.root), '--all', '--report', str(report), '--json', str(listing)])
        self.assertEqual(status, 0)
        self.assertIn('## article (fix, 1)', report.read_text(encoding='utf-8'))
        rows = json.loads(listing.read_text(encoding='utf-8'))['findings']
        self.assertEqual([(row['path'], row['line'], row['rule'], row['tier']) for row in rows],
                         [('code/old.dm', 2, 'article', 'fix')])
        out = io.StringIO()
        with redirect_stdout(out):
            MODULE.main(['--root', str(self.root), str(self.root / 'code/old.dm')])
        self.assertIn('code/old.dm:2: [fix] article "A iron"', out.getvalue())


class RepositoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.config = MODULE.load_config(CONFIG)
        cls.tree = MODULE.scan_tree(ROOT, cls.config)

    def test_data_file_loads_and_names_only_known_rules(self):
        data = json.loads(CONFIG.read_text(encoding='utf-8'))
        for row in data['allow']:
            self.assertTrue(set(row.get('rules', ['*'])) <= set(MODULE.RULES) | {'*'}, row)

    def test_every_source_file_is_read(self):
        self.assertGreater(len(self.tree), 2000)
        self.assertGreater(sum(len(rows) for rows in self.tree.values()), 30000)

    def test_allow_entries_still_match_text_in_the_tree(self):
        keys = {row.key for rows in self.tree.values() for row in rows}
        data = json.loads(CONFIG.read_text(encoding='utf-8'))
        stale = [row['text'] for row in data['allow'] if MODULE.allow_key(row['text']) not in keys]
        self.assertEqual(stale, [], 'Remove allow entries whose text is gone')

    def test_ci_step_is_advisory_and_survives_a_red_shard(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        step = workflow.split('      - name: Review player-facing text this change adds\n', 1)[1].split('\n      - name: ', 1)[0]
        self.assertIn("        if: always() && !cancelled()\n", step)
        self.assertIn('        continue-on-error: true\n', step)
        self.assertNotIn('steps.baseline.outcome', step)
        self.assertIn('[ ! -f scripts/check_player_text.py ]', step)

    def test_every_rule_is_documented(self):
        text = (ROOT / 'docs/player-text-check.md').read_text(encoding='utf-8')
        for rule in MODULE.RULES:
            self.assertIn(f'`{rule}`', text, rule)


if __name__ == '__main__':
    unittest.main()
