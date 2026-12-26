"""Verify advisory --warn-only mode for scripts/native_runner_sweep.py."""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest import mock


ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('native_runner_sweep', ROOT / 'scripts/native_runner_sweep.py')
SWEEP = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SWEEP)


class WarnOnlyTests(unittest.TestCase):
    def run_mocked_sweep(self, extra_args):
        fake_runner = 'tests/example/run.py'
        fake_manifest = {'runners': {}, 'skip': {}, 'known_failing': {}}
        fake_result = {'runner': fake_runner, 'status': 'fail', 'seconds': 1.2, 'tail': 'boom'}
        with tempfile.TemporaryDirectory() as tmp:
            report_path = Path(tmp) / 'report.json'
            summary_path = Path(tmp) / 'summary.md'
            stdout = io.StringIO()
            with mock.patch.object(SWEEP, 'load_manifest', return_value=fake_manifest), \
                    mock.patch.object(SWEEP, 'discover', return_value=[fake_runner]), \
                    mock.patch.object(SWEEP, 'run_one', return_value=fake_result), \
                    mock.patch.dict(os.environ, {'GITHUB_STEP_SUMMARY': str(summary_path)}), \
                    contextlib.redirect_stdout(stdout):
                code = SWEEP.main(['--byond-bin', tmp, '--output', str(report_path), *extra_args])
            report = json.loads(report_path.read_text(encoding='utf-8'))
            summary = summary_path.read_text(encoding='utf-8')
            return code, stdout.getvalue(), report, summary

    def test_failing_runner_exits_nonzero_by_default(self):
        code, output, report, summary = self.run_mocked_sweep([])
        self.assertEqual(code, 1)
        self.assertEqual(report['new_failures'], ['tests/example/run.py'])
        self.assertIn('NEW FAILURE', summary)
        self.assertNotIn('::warning title=Native runner sweep::', output)

    def test_warn_only_exits_zero_and_emits_warning_annotation(self):
        code, output, report, summary = self.run_mocked_sweep(['--warn-only'])
        self.assertEqual(code, 0)
        self.assertEqual(report['new_failures'], ['tests/example/run.py'])
        self.assertIn('NEW FAILURE', summary)
        self.assertIn('::warning title=Native runner sweep::1 runner(s) failed: tests/example/run.py', output)

    def test_workflow_passes_warn_only_on_pull_request(self):
        wf = (ROOT / '.github/workflows/native-runner-sweep.yml').read_text(encoding='utf-8')
        self.assertIn('if [ "${{ github.event_name }}" = "pull_request" ]; then', wf)
        self.assertIn('extra_args+=(--warn-only)', wf)
        self.assertIn('"${extra_args[@]}"', wf)


if __name__ == '__main__':
    unittest.main()
