import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('offline_ci', ROOT / 'scripts/offline_ci.py')
offline_ci = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(offline_ci)

WORKFLOW = """name: Example
on:
  push:
    branches: [master]
  pull_request:
    paths:
      - 'tools/example/**'
      - "!tools/example/README.md"
      - .github/workflows/example.yml # this file
  workflow_dispatch:

jobs:
  first:
    runs-on: ubuntu-latest
    steps:
      - run: echo first
  second-job:
    needs: first
    runs-on: ubuntu-latest
    steps:
      - run: |
          echo second
"""


class WorkflowReadingTests(unittest.TestCase):
    def test_paths_and_jobs_are_read_without_yaml(self):
        self.assertEqual(offline_ci.pr_trigger(WORKFLOW),
                         (True, ['tools/example/**', '!tools/example/README.md', '.github/workflows/example.yml']))
        self.assertEqual(offline_ci.job_names(WORKFLOW), ['first', 'second-job'])

    def test_trigger_forms(self):
        self.assertEqual(offline_ci.pr_trigger('on: [push, pull_request]\njobs:\n'), (True, None))
        self.assertEqual(offline_ci.pr_trigger('on:\n  pull_request_target:\n'), (False, None))
        self.assertEqual(offline_ci.pr_trigger('on:\n  pull_request:\n    types: [opened]\n'), (True, None))
        self.assertEqual(offline_ci.pr_trigger('on:\n  push:\n'), (False, None))

    def test_glob_rules_follow_github(self):
        patterns = ['tools/example/**', '!tools/example/README.md']
        self.assertTrue(offline_ci.path_matches('tools/example/a/b.py', patterns))
        self.assertFalse(offline_ci.path_matches('tools/example/README.md', patterns))
        self.assertFalse(offline_ci.path_matches('tools/other/a.py', patterns))
        self.assertTrue(offline_ci.path_matches('code/x/y.dm', ['**.dm']))
        self.assertTrue(offline_ci.path_matches('y.dm', ['**/*.dm']))
        self.assertFalse(offline_ci.path_matches('code/y.dm', ['*.dm']))


class CoverageTests(unittest.TestCase):
    def test_every_pull_request_job_is_offline_or_hosted_only(self):
        errors = offline_ci.coverage_errors(offline_ci.load(), offline_ci.pr_workflows())
        self.assertEqual(errors, [])

    def test_unlisted_and_stale_jobs_are_reported(self):
        workflows = {'a.yml': (None, ['x', 'y'])}
        data = dict(suites=[dict(id='s', workflow='a.yml', jobs=['x', 'gone'])], hosted_only={'b.yml': {'z': 'r'}})
        errors = offline_ci.coverage_errors(data, workflows)
        self.assertIn('s: a.yml has no job gone', errors)
        self.assertIn('hosted_only b.yml:z does not exist', errors)
        self.assertIn('a.yml:y is in no offline suite and not marked hosted_only', errors)

    def test_selection_uses_suite_paths_then_workflow_filter(self):
        workflows = {'a.yml': (['tools/a/**'], ['j']), 'b.yml': (None, ['j'])}
        data = dict(suites=[dict(id='a', workflow='a.yml'), dict(id='b', workflow='b.yml'),
                            dict(id='c', workflow='b.yml', paths=['tools/c/**'])])
        ids = lambda changed: [s['id'] for s in offline_ci.select(data, changed, workflows)]
        self.assertEqual(ids(['tools/a/x.py']), ['a', 'b'])
        self.assertEqual(ids(['tools/c/x.py']), ['b', 'c'])


class RunTests(unittest.TestCase):
    def run_suite(self, suite):
        with tempfile.TemporaryDirectory() as tmp, mock.patch.object(offline_ci, 'sparse_checkout', return_value=False):
            row = offline_ci.run_suite(dict(dict(id='t', full_tree=False), **suite), Path(tmp), timeout=60)
            for command in row['commands']:
                command.pop('log', None)
            return row

    def test_pass_fail_and_expected_output(self):
        say = ['{python}', '-c', 'print("PASS 3 assertions")']
        self.assertEqual(self.run_suite(dict(needs=['python'], commands=[dict(run=say, expect=r'^PASS \d+')]))['status'],
                         'passed')
        row = self.run_suite(dict(needs=['python'], commands=[dict(run=say, expect='^nope')]))
        self.assertEqual((row['status'], row['commands'][0]['reason']), ('failed', 'No line matched ^nope'))
        stop = self.run_suite(dict(needs=['python'], commands=[dict(run=['{python}', '-c', 'raise SystemExit(4)']),
                                                               dict(run=say)]))
        self.assertEqual((stop['status'], stop['commands'][0]['exit'], len(stop['commands'])), ('failed', 4, 1))

    def test_missing_tools_and_other_platforms_skip_without_failing(self):
        self.assertEqual(self.run_suite(dict(needs=['no-such-tool-xyz'], commands=[]))['status'], 'skipped')
        other = 'linux' if offline_ci.this_os() == 'windows' else 'windows'
        self.assertEqual(self.run_suite(dict(os=[other], commands=[]))['status'], 'skipped')
        row = self.run_suite(dict(needs=['python'], commands=[dict(run=['{absent-tool}'], needs=['absent-tool-xyz'])]))
        self.assertEqual(row['status'], 'partial')

    def test_sparse_checkout_refuses_full_tree_suites(self):
        with tempfile.TemporaryDirectory() as tmp, mock.patch.object(offline_ci, 'sparse_checkout', return_value=True):
            row = offline_ci.run_suite(dict(id='t', needs=['python'], commands=[]), Path(tmp), timeout=60)
        self.assertEqual(row['status'], 'skipped')
        self.assertIn('sparse', row['reason'])


class ExtractCommitTests(unittest.TestCase):
    def test_extracts_only_the_named_paths_of_a_commit(self):
        spec = importlib.util.spec_from_file_location('extract_commit', ROOT / 'tools/ci/extract_commit.py')
        extract_commit = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(extract_commit)
        path = 'scripts/offline_ci.py'
        expected = offline_ci.git('show', f'HEAD:{path}')
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp) / 'out'
            (dest / 'stale').mkdir(parents=True)
            extract_commit.extract('HEAD', dest, [path])
            self.assertEqual([path], [p.relative_to(dest).as_posix() for p in dest.rglob('*') if p.is_file()])
            self.assertEqual(expected.strip(), (dest / path).read_text(encoding='utf-8').replace('\r\n', '\n').strip())


class ReviewRegressionTests(unittest.TestCase):
    def test_job_names_accepts_quoted_keys_and_rejects_unrecognized_syntax(self):
        text = 'jobs:\n  "new-job":\n    runs-on: ubuntu-latest\n  \'other-job\':\n    runs-on: ubuntu-latest\n  plain_job:\n    runs-on: ubuntu-latest\n'
        self.assertEqual(offline_ci.job_names(text), ['new-job', 'other-job', 'plain_job'])
        with self.assertRaises(ValueError):
            offline_ci.job_names('jobs:\n  bad key with spaces:\n    runs-on: ubuntu-latest\n')

    def test_changed_paths_keeps_both_sides_of_a_rename(self):
        import subprocess
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            run = lambda *a: subprocess.run(['git', *a], cwd=repo, check=True, capture_output=True, text=True)
            run('init', '-b', 'main')
            run('config', 'user.email', 'test@example.invalid')
            run('config', 'user.name', 'Test')
            src = repo / 'tests/dagger_map/layout.py'
            src.parent.mkdir(parents=True)
            src.write_text('x = 1\n' * 10, encoding='utf-8')
            run('add', '.')
            run('commit', '-m', 'base')
            base = run('rev-parse', 'HEAD').stdout.strip()
            run('mv', 'tests/dagger_map/layout.py', 'tests/layout.py')
            run('commit', '-m', 'move')
            with mock.patch.object(offline_ci, 'ROOT', repo):
                paths = offline_ci.changed_paths(base)
        self.assertEqual(sorted(paths), ['tests/dagger_map/layout.py', 'tests/layout.py'])

    def test_timeout_terminates_descendant_processes(self):
        import time
        with tempfile.TemporaryDirectory() as tmp, mock.patch.object(offline_ci, 'sparse_checkout', return_value=False):
            marker = Path(tmp) / 'child-wrote.txt'
            child_code = f'import pathlib, time; time.sleep(0.5); pathlib.Path({str(marker)!r}).write_text("late")'
            parent_code = f'import subprocess, sys, time; subprocess.Popen([sys.executable, "-c", {child_code!r}]); time.sleep(5)'
            suite = dict(id='t', full_tree=False, needs=['python'],
                         commands=[dict(run=['{python}', '-c', parent_code])])
            row = offline_ci.run_suite(suite, Path(tmp), timeout=0.15)
            self.assertEqual((row['status'], row['commands'][0]['exit']), ('failed', 'timeout'))
            time.sleep(0.7)
            self.assertFalse(marker.exists(), 'descendant process kept running after timeout')

    def test_mcp_and_api_docs_selectors_cover_reviewed_inputs(self):
        data, workflows = offline_ci.load(), offline_ci.pr_workflows()
        ids = lambda changed: {s['id'] for s in offline_ci.select(data, changed, workflows)}
        self.assertIn('mcp', ids(['scripts/nomads-lifecycle/agent_debug.py']))
        self.assertIn('mcp', ids(['code/modules/persistence/saving.dm']))
        self.assertIn('api-docs', ids(['civ13.dme']))
        self.assertIn('api-docs', ids(['docs/api/index.md']))

    def test_local_ci_run_all_uses_offline_changed_paths(self):
        source = (ROOT / 'scripts/local_ci.py').read_text(encoding='utf-8')
        run_all_block = source.split('    if args.all:\n', 1)[1].split('\n    checks_ok =', 1)[0]
        self.assertIn('offline_ci.select(data, offline_ci.changed_paths(base), workflows)', run_all_block)
        self.assertNotIn("plan.get('comparison', {}).get('paths', [])", run_all_block)

    def test_api_docs_os_excludes_macos(self):
        api_docs = next(s for s in offline_ci.load()['suites'] if s['id'] == 'api-docs')
        self.assertEqual(api_docs['os'], ['linux', 'windows'])

    def test_keyboard_interrupt_terminates_descendant_processes(self):
        import time
        with tempfile.TemporaryDirectory() as tmp:
            marker = Path(tmp) / 'child-wrote.txt'
            log = Path(tmp) / 'log.txt'
            child_code = f'import pathlib, time; time.sleep(0.5); pathlib.Path({str(marker)!r}).write_text("late")'
            parent_code = f'import subprocess, sys, time; subprocess.Popen([sys.executable, "-c", {child_code!r}]); time.sleep(5)'
            real_popen = offline_ci.subprocess.Popen

            class InterruptingPopen:
                def __init__(self, *args, **kwargs):
                    self._proc = real_popen(*args, **kwargs)
                    self.pid = self._proc.pid
                    self._interrupted = False

                def wait(self, timeout=None):
                    if not self._interrupted and timeout is not None:
                        self._interrupted = True
                        time.sleep(0.1)
                        raise KeyboardInterrupt()
                    return self._proc.wait(timeout=timeout)

                def poll(self):
                    return self._proc.poll()

                def kill(self):
                    return self._proc.kill()

            first = True

            def popen_factory(*args, **kwargs):
                nonlocal first
                if first:
                    first = False
                    return InterruptingPopen(*args, **kwargs)
                return real_popen(*args, **kwargs)

            with log.open('w', encoding='utf-8') as handle, mock.patch.object(offline_ci.subprocess, 'Popen', popen_factory):
                with self.assertRaises(KeyboardInterrupt):
                    offline_ci._run_with_tree_timeout([sys.executable, '-c', parent_code], tmp, handle, os.environ.copy(), 5)
                offline_ci.subprocess.run([sys.executable, '-c', 'pass'], capture_output=True, check=True)
            time.sleep(0.7)
            self.assertFalse(marker.exists(), 'descendant process kept running after KeyboardInterrupt')

    def test_base_placeholder_and_command_env_expansion(self):
        with tempfile.TemporaryDirectory() as tmp, mock.patch.object(offline_ci, 'sparse_checkout', return_value=False):
            script = 'import os; print(os.environ["MY_BASE"], os.environ["MY_TMP"])'
            suite = dict(id='env-test', full_tree=False, needs=['python'],
                         commands=[dict(run=['{python}', '-c', script, '{base}'],
                                        env={'MY_BASE': '{base}', 'MY_TMP': '{tmp}'})])
            skipped = offline_ci.run_suite(suite, Path(tmp), timeout=60, base=None)
            self.assertEqual(skipped['status'], 'partial')
            passed = offline_ci.run_suite(suite, Path(tmp), timeout=60, base='a' * 40)
            self.assertEqual(passed['status'], 'passed')
            output = Path(passed['commands'][0]['log']).read_text(encoding='utf-8')
            self.assertIn('a' * 40, output)
            self.assertIn('env-test', output)

    def test_format_summary_emits_report_marker_and_json(self):
        result = dict(
            kind='offline-ci', status='passed', head='a' * 40, tree='b' * 40,
            platform='Windows 11', counts={'passed': 1, 'partial': 0, 'skipped': 0, 'failed': 0},
            suites=[{'id': 'raw-refs', 'status': 'passed', 'os': 'windows'}],
        )
        summary = offline_ci.format_summary(result)
        self.assertIn(offline_ci.REPORT_MARKER, summary)
        raw_json = summary.split('```json\n', 1)[1].split('\n```', 1)[0]
        payload = json.loads(raw_json)
        self.assertEqual(payload['schema'], 1)
        self.assertEqual(payload['head'], 'a' * 40)
        self.assertEqual(payload['tree'], 'b' * 40)
        self.assertEqual(payload['suites'][0]['id'], 'raw-refs')

    def test_find_chromium_respects_env_var(self):
        with tempfile.NamedTemporaryFile(delete=False) as handle:
            fake = handle.name
        try:
            with mock.patch.dict(os.environ, {'CHROMIUM_PATH': fake}):
                self.assertEqual(offline_ci.find_chromium(), fake)
        finally:
            os.unlink(fake)


if __name__ == '__main__':
    unittest.main()
