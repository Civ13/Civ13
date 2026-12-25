"""Forbidden source patterns stay at or below their recorded baseline; no BYOND runtime.

The repository check is the CI contract: a file may only lower its count of
spawn(), "in world" loops, untyped WWinput results, hard del() calls,
global lists that gain src and are never pruned, and merge markers. The unit
cases pin the matcher behaviour the baseline relies on.
"""
from contextlib import redirect_stdout
import importlib.util
import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / 'scripts/check_forbidden_patterns.py'
BASELINE = ROOT / 'tools/lint/forbidden_patterns_baseline.json'


REPOSITORY_SCAN_REPORT = None


def load():
    spec = importlib.util.spec_from_file_location('check_forbidden_patterns', SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class MatcherTests(unittest.TestCase):
    def setUp(self):
        self.module = load()

    def test_comments_do_not_count(self):
        text = ('/proc/a()\n'
                '\tspawn(5) // spawn(1)\n'
                '\t// spawn(2)\n'
                '\t/* spawn(3)\n'
                '\tspawn(4) */ spawn(6)\n'
                '\tvar/s = "spawn(7)"\n')
        found = self.module.regex_matches(text, self.module.PATTERNS['spawn'][2], 'dm')
        self.assertEqual([number for number, _ in found], [2, 5])

    def test_spawn_sync_helper_is_not_a_spawn(self):
        text = '\tspawn_sync(1)\n\tlist.spawn(3)\n\tspawn (2)\n'
        found = self.module.regex_matches(text, self.module.PATTERNS['spawn'][2], 'dm')
        self.assertEqual([number for number, _ in found], [3])

    def test_in_world_loops(self):
        text = '\tfor (var/mob/M in world)\n\tfor (var/obj/O in world_list)\n\tif (x in world)\n'
        found = self.module.regex_matches(text, self.module.PATTERNS['in_world'][2], 'dm')
        self.assertEqual([number for number, _ in found], [1, 3])

    def test_call_arguments_counts_nested_calls_and_strings(self):
        count, complete = self.module.call_arguments('WWinput(H, "a, b", list("x", "y"), f(1, 2))', 7)
        self.assertEqual((count, complete), (4, True))
        count, complete = self.module.call_arguments('WWinput()', 7)
        self.assertEqual((count, complete), (0, True))
        count, complete = self.module.call_arguments('WWinput(H, "a",', 7)
        self.assertFalse(complete)

    def test_wwinput_result_needs_a_type_or_choices(self):
        text = ('\tvar/t = WWinput(H, "Title?", "Prompt", "Default")\n'
                '\tvar/u = WWinput(H, "Title?", "Prompt", "Default", "text")\n'
                '\tWWinput(H, "Notice", "Prompt")\n'
                '\tif (WWinput(H, "Sure?", "Prompt", "No", list("Yes", "No")) == "Yes")\n'
                '\tvar/v = WWinput(H, "Multi",\n'
                '\t\t"Prompt", "Default")\n'
                '\tvar/w = WWinput(H, "Multi",\n'
                '\t\t"Prompt", "Default", "num")\n')
        found = self.module.wwinput_matches(text)
        self.assertEqual([number for number, _ in found], [1, 5])

    def test_hard_del_is_not_qdel(self):
        text = ('\tdel(A)\n'
                '\tqdel(A)\n'
                '\tQDEL_NULL(A)\n'
                '\tS.del(1)\n'
                '\tdel (src)\n'
                '\tmodel(1)\n'
                '\t// del(A)\n')
        found = self.module.regex_matches(text, self.module.PATTERNS['hard_del'][2], 'dm')
        self.assertEqual([number for number, _ in found], [1, 5])

    def test_unpruned_global_list_needs_any_removal(self):
        add = 'var/global/list/things = list()\n/obj/thing/New()\n\t..()\n\tthings += src\n'
        self.assertEqual(self.module.unpruned_global_lists([add]), {'things'})
        self.assertEqual(self.module.unpruned_matches(add, {'things'}), [(4, 'things += src')])
        for removal in ('things -= src', 'things.Remove(src)', 'things.Cut(i, i + 1)',
                        'things = list()', 'GLOB.things -= src', 'global.things = null'):
            with self.subTest(removal=removal):
                other = f'/obj/thing/Destroy()\n\t{removal}\n\treturn ..()\n'
                self.assertEqual(self.module.unpruned_global_lists([add, other]), set())

    def test_unpruned_global_list_ignores_declarations_comments_and_locals(self):
        text = ('var/list/things = list()\n'
                '/obj/thing/New()\n'
                '\tGLOB.things |= src\n'
                '\t// things -= src\n'
                '\tto_chat(world, "things -= src")\n'
                '\tvar/list/mine = list()\n'
                '\tmine += src\n')
        self.assertEqual(self.module.unpruned_global_lists([text]), {'things'})

    def test_misread_comparisons(self):
        regex = self.module.PATTERNS['misread_comparison'][2]
        wrong = ('if (!config.mode == "TDM")', 'if (!GM.loc == get_turf(src))', 'if (!in_range(src, usr) > 1)',
                 'if (!get(a(b)) != c)', 'if (method & M.kind != CLIP)', 'if (H.sight == SEE_TURFS|SEE_MOBS)',
                 'if (X.rights & R_ADMIN|R_MOD)', 'if (A.vars.Find("x") == TRUE)')
        right = ('if (config.mode != "TDM")', 'if ((method & M.kind) != CLIP)', 'if (H.sight == (A|B))',
                 'if (!!a == !!b)', 'if (!a != !b)', 'if (!map.war == TRUE)', 'if (!a && b == c)',
                 'if (a == b || c)', 'if (a && b == c)', 'x &= y', 'if (X.rights & (R_ADMIN|R_MOD))', 'if (a & b || c)', 'if (L.Find(x))', 'if (!(a == b))')
        for line in wrong:
            with self.subTest(line=line):
                self.assertTrue(self.module.regex_matches('\t' + line + '\n', regex, 'dm'))
        for line in right:
            with self.subTest(line=line):
                self.assertFalse(self.module.regex_matches('\t' + line + '\n', regex, 'dm'))

    def test_merge_markers(self):
        text = '<<<<<<< HEAD\n"aa" = (/turf)\n>>>>>>> branch\n=======\n'
        found = self.module.regex_matches(text, self.module.PATTERNS['merge_marker'][2], 'any')
        self.assertEqual([number for number, _ in found], [1, 3])

    def test_raw_input_alert_skips_wrappers_comments_strings_and_heredocs(self):
        text = ('/proc/a()\n'
                '\tvar/x = input(usr, "Name?") as text\n'
                '\tvar/y = alert(usr, "Sure?", "Title", "Yes", "No")\n'
                '\tvar/z = player_input(usr, "Ok?", "T", null, "text")\n'
                '\tvar/w = player_alert(usr, "Ok?", "T", list("Yes", "No"))\n'
                '\tvar/u = WWinput(usr, "Ok?", "T", "Yes", list("Yes", "No"))\n'
                '\tWWalert(usr, "Notice", "T")\n'
                '\tfoo.input("x")\n'
                '\t// input(usr, "comment")\n'
                '\tvar/s = "alert(1)"\n'
                '\tvar/dat = {"<script>\n'
                '\talert("js");\n'
                '\t</script>"}\n'
                '\tvar/after = input(usr, "After?") as text\n')
        found = self.module.raw_input_alert_matches(text, 'code/game/example.dm')
        self.assertEqual([number for number, _ in found], [2, 3, 14])
        self.assertEqual(self.module.raw_input_alert_matches(text, 'code/_helpers/WWinput.dm'), [])
        self.assertEqual(self.module.raw_input_alert_matches(text, 'code/modules/agent_control/agent_prompts.dm'), [])


class RatchetTests(unittest.TestCase):
    def setUp(self):
        self.module = load()

    def scan_tree(self, files):
        directory = Path(tempfile.mkdtemp())
        for relative, text in files.items():
            path = directory / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding='utf-8')
        return directory, self.module.scan(directory)

    def test_new_occurrence_fails_and_lowered_count_is_reported(self):
        directory, hits = self.scan_tree({'code/a.dm': '\tspawn(1)\n\tspawn(2)\n', 'code/b.dm': '\tspawn(1)\n'})
        baseline = {name: {} for name in self.module.PATTERNS}
        baseline['spawn'] = {'code/a.dm': 3, 'code/c.dm': 1}
        violations, lowered = self.module.compare(hits, baseline)
        self.assertEqual([(name, path, allowed) for name, path, allowed, _ in violations],
                         [('spawn', 'code/b.dm', 0)])
        self.assertEqual(sorted(lowered), [('spawn', 'code/a.dm', 3, 2), ('spawn', 'code/c.dm', 1, 0)])

    def test_write_then_check_round_trip(self):
        directory, hits = self.scan_tree({'code/a.dm': '\tspawn(1)\n', 'maps/m.dmm': '"aa" = (/turf)\n'})
        baseline = directory / 'baseline.json'
        self.assertEqual(self.module.main(['--root', str(directory), '--baseline', str(baseline), '--write']), 0)
        self.assertEqual(json.loads(baseline.read_text())['patterns']['spawn'], {'code/a.dm': 1})
        self.assertEqual(self.module.main(['--root', str(directory), '--baseline', str(baseline)]), 0)
        (directory / 'code/a.dm').write_text('\tspawn(1)\n\tspawn(2)\n', encoding='utf-8')
        self.assertEqual(self.module.main(['--root', str(directory), '--baseline', str(baseline)]), 1)


class AmbiguousIn(unittest.TestCase):
    def test_flags_tests_the_compiler_groups_differently(self):
        check = load().is_ambiguous_in
        for line in ('\tvar/remote = action in list("a", "b")', '\tsame = "armor" in stats(S)',
                     '\tif (raw in a || raw in b)', '\tif (done || I in .)', '\tif (x in L && y)',
                     '\tplan.heading = drawer.dir in cardinal ? drawer.dir : NORTH', '\tif (!x in L)',
                     '\tif (locate(src) in T || near)'):
            self.assertTrue(check(line), line)

    def test_leaves_clear_tests_alone(self):
        check = load().is_ambiguous_in
        for line in ('\tvar/remote = (action in list("a", "b"))', '\tif ((raw in a) || !(raw in b))',
                     '\tfor (var/x in L)', '\tfor (var/T in path ? list() : range(2, home))',
                     '\tvar/obj/roof/R = locate(/obj/roof) in T', '\tif (a && locate(/obj/roof) in T)',
                     '\tvar/x = input(usr, "Which?") as null|anything in L', '\treturn x in L',
                     '\tC = T ? locate(/obj/x) in T : null'):
            self.assertFalse(check(line), line)


class RepositoryContract(unittest.TestCase):
    def test_no_file_exceeds_its_baseline(self):
        module = load()
        self.assertTrue(BASELINE.is_file(), 'tools/lint/forbidden_patterns_baseline.json is missing')
        global REPOSITORY_SCAN_REPORT
        report = io.StringIO()
        with redirect_stdout(report):
            status = module.main([])
        REPOSITORY_SCAN_REPORT = dict(exit_code=status, text=report.getvalue())
        self.assertEqual(status, 0, report.getvalue())

    def test_zero_tolerance_patterns_have_no_baseline_rows(self):
        baseline = json.loads(BASELINE.read_text(encoding='utf-8'))['patterns']
        self.assertEqual(baseline.get('merge_marker', {}), {})
        self.assertEqual(baseline.get('ambiguous_in', {}), {})


class CIReportTests(unittest.TestCase):
    def setUp(self):
        self.module = load()
        self.head = 'a' * 40
        folder = self.enterContext(tempfile.TemporaryDirectory())
        self.path = Path(folder) / 'baseline.json'
        self.enterContext(patch.dict('os.environ', {'GITHUB_RUN_ID': '42', 'GITHUB_RUN_ATTEMPT': '3'}))
        self.report = dict(exit_code=0, text='No new forbidden patterns: spawn=5\n')
        self.row = dict(selected=True, status='passed', counts={'lint_report': self.report})
        self.receipt = dict(schema_version=1, kind='baseline', status='passed',
                            head=self.head, observed_head_before=self.head, observed_head_after=self.head,
                            run_id='42', job_attempt='3', source_unchanged=True,
                            tracked_dirty=False, tracked_dirty_after=False,
                            suites={'forbidden_patterns': self.row})
        self.args = ['--ci-receipt', str(self.path), '--ci-head', self.head]

    def invoke(self):
        self.path.write_text(json.dumps(self.receipt), encoding='utf-8')
        with redirect_stdout(io.StringIO()) as out:
            status = self.module.main(self.args)
        return status, out.getvalue()

    def test_complete_report_prints_without_a_second_scan(self):
        with patch.object(self.module, 'scan', side_effect=AssertionError('Duplicate scan')):
            status, text = self.invoke()
            self.assertEqual(status, 0)
            self.assertTrue(text.endswith(self.report['text']))
            self.receipt['status'] = self.row['status'] = 'failed'
            self.report.update(exit_code=1, text='1 forbidden-pattern violation(s)\n')
            status, text = self.invoke()
            self.assertEqual(status, 1)
            self.assertTrue(text.endswith(self.report['text']))

    def test_wrong_run_attempt_head_or_dirty_source_scans_again(self):
        for key, value in dict(head='b' * 40, observed_head_after='b' * 40, run_id='43',
                               job_attempt='2', tracked_dirty_after=True, status='running').items():
            with self.subTest(key=key), patch.dict(self.receipt, {key: value}), patch.object(
                    self.module, 'scan', return_value={name: {} for name in self.module.PATTERNS}) as scan:
                status, _ = self.invoke()
                self.assertEqual(status, 0)
                scan.assert_called_once()

    def test_unselected_missing_and_invalid_reports_scan_again(self):
        for change in (dict(selected=False), dict(counts={}), dict(counts={
                'lint_report': {'exit_code': False, 'text': 'bad report'}})):
            with self.subTest(change=change), patch.dict(self.row, change), patch.object(
                    self.module, 'scan', return_value={name: {} for name in self.module.PATTERNS}) as scan:
                self.assertEqual(self.invoke()[0], 0)
                scan.assert_called_once()


if __name__ == '__main__':
    unittest.main()
