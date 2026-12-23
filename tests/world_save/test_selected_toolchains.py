"""Selected ordinary CI migration: source and injected processes only; no native runs."""
import ast
from contextlib import redirect_stdout
from copy import deepcopy
import hashlib
import importlib.util
import io
from itertools import combinations, product
import json
import os
from pathlib import Path
import shlex
import socket
import subprocess
import sys
import tempfile
from types import SimpleNamespace as NS
import unittest
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[2]
HERE = ROOT/'tests/world_save'
WORKFLOW_SPEC = importlib.util.spec_from_file_location('reviewed_workflow_contract', ROOT/'tests/world_save/workflow_contract.py')
WORKFLOW_CONTRACT = importlib.util.module_from_spec(WORKFLOW_SPEC)
WORKFLOW_SPEC.loader.exec_module(WORKFLOW_CONTRACT)
BEFORE = 'f05659dd5d117302b7ab494ad6e226f2b3f50ab1'
# Sources at BEFORE, frozen as checked-in fixtures so the test never reads Git
# history. The workflow fixture holds only the three selected steps.
FIXTURE = HERE/'selected_toolchains_fixture'
# Reviewed table entries changed after BEFORE, as (file, table) -> key ->
# source of the new value, or None when the entry was removed. #3620 made
# stale cross-level references drop to null: the field-level and old-bed
# controls now expect that, and four historical defects became passing cases.
REVIEWED_TABLES = {
    ('run-cross-level.py', 'CONTROLS'): {
        'first-capture': """('saving.dm',
                      'if(previous && previous["atom"] == A && previous["z"] != saving_z)',
                      'if(previous && previous["atom"] == A && previous["z"] < 0)',
                      'move-direct', BASELINE_DEFECTS['move-direct'])""",
        'field-level': """('saving.dm',
                    'if(istype(value, /atom/movable) && drop_cross_level_reference(value))',
                    'if(FALSE)', 'field-direct',
                    {'pattern': r'FAIL: stale cross-level field aborted the save: Cross-level object reference cannot be represented in per-level save files: .*'})""",
    },
    ('run-cross-level.py', 'BASELINE_DEFECTS'): dict.fromkeys(
        ('field-nested', 'field-backward-direct', 'field-backward-nested', 'unplaced')),
    ('run-sleep-transfer.py', 'CONTROLS'): {
        'old-bed': "('disk', 'FAIL: protected sleeper kept its distant bed link')",
    },
}
# Reviewed edits after BEFORE to the durable runner's result checks.
REVIEWED_DURABLE_TAIL = (
    # The floodlight check now fails first, and the constructor's line is read from the source.
    ("'lighting-rebuild': 'restored custom light not rebuilt'",
     "'lighting-rebuild': 'lit map floodlight lost its light after reload'"),
    ("if 'Cannot read null.light_sources' not in import_error or 'lighting_source.dm:35' not in import_error:",
     "if not ownerless_light_failed(root, import_error):"),
    ('        # 141 wound assertions plus the generated offline-client startup check.\n',
     '        # 229 wound, limb graft and organ assertions plus the generated offline-client startup check.\n'),
    ("result.get('checks') != 142:", "result.get('checks') != 230:"),
    ("result.get('line') != 394", "result.get('line') != receipt['wound_control_line']"),
    ("'Historical wound source did not reproduce the constructor failure: '",
     "'Reverted wound fix did not reproduce the constructor failure: '"),
    # Reviewed #4448 book-mode date control and its larger import/check coverage.
    ("'year-order': 'saved date floor lost'}",
     "'year-order': 'saved date floor lost', 'year-book': 'book mode was not recorded'}"),
    ("result.get('imports') != 24 or result.get('checks') != 333:",
     "result.get('imports') != 32 or result.get('checks', 0) < 353:"),
)
# Reviewed listener census change: a host without IPv6 has no tcp6 table.
REVIEWED_LIGHTING_CENSUS = (
    "            for table in ('tcp', 'tcp6'):\n"
    "                for row in Path(f'/proc/{child.pid}/net/{table}').read_text().splitlines()[1:]:",
    "            for table in ('tcp', 'tcp6'):\n"
    "                # A host without IPv6 has no tcp6 table, so it holds no listeners.\n"
    "                path = Path(f'/proc/{child.pid}/net/{table}')\n"
    "                if table == 'tcp6' and not path.exists():\n"
    "                    continue\n"
    "                for row in path.read_text().splitlines()[1:]:")
# Verbatim reviewed #3105 helper; no other branch Git objects are needed in CI.
REVIEWED_HELPER_SHA256 = '6beb68bab01a86aa462856f6052e06f06086b750286511a72eddcdf5dca1e0ee'
STEPS = ('Offline lighting recovery regression',
         'Verify protected sleep transfers and bounded save compatibility',
         'Offline world-save round-trip regression')
DRIVERS = ('run-durable-world.py', 'run-sleep-transfer.py', 'run-cross-level.py',
           'inspect-partial-save.py', 'run-dimension-bootstrap.py', 'run-reader-contract.py')
IDENTITY = dict(version='516.1693', platform='linux', archive=dict(sha256='a'*64, bytes=4887281),
                members={name: dict(sha256='b'*64, bytes=10) for name in
                         ('DreamMaker', 'DreamDaemon', 'libbyond.so', 'libext.so')})


def load(path):
    spec = importlib.util.spec_from_file_location('selected_'+path.stem.replace('-', '_'), path)
    module = importlib.util.module_from_spec(spec)
    if path.name == 'inspect-partial-save.py' and sys.platform != 'linux':
        with patch.dict(sys.modules, resource=NS()): spec.loader.exec_module(module)
    else: spec.loader.exec_module(module)
    return module


def calls(workflow):
    """Expand fixed selected shell loops as data, without executing shell commands."""
    result = []
    def walk(lines, env):
        i = 0
        while i < len(lines):
            line = lines[i].strip()
            if line.startswith('for ') and line.endswith('; do'):
                header = shlex.split(line[:-4]); depth = 1; end = i+1
                while depth:
                    current = lines[end].strip()
                    if current.startswith('for ') and current.endswith('; do'): depth += 1
                    if current == 'done': depth -= 1
                    end += 1
                for value in header[3:]: walk(lines[i+1:end-1], dict(env, **{header[1]: value}))
                i = end; continue
            line = line.removeprefix('if ! ').removesuffix('; then')
            if line.startswith('python3 tests/') and any(name+' ' in line for name in DRIVERS):
                tokens = [env.get(token.removeprefix('$'), token) for token in shlex.split(line)]
                result.append((tokens[1], tokens[2:]))
            i += 1
    for step in STEPS:
        block = workflow.split('      - name: '+step+'\n', 1)[1].split('      - name:', 1)[0]
        walk(block.splitlines(), {})
    return result


CURRENT = load(HERE/'current_runtime.py')
CONTRACT = load(ROOT/'tests/new_z_budget/z_budget_evidence.py')


class SelectedToolchains(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        def old(path):
            return (FIXTURE/(Path(path).name+'.txt')).read_text(encoding='utf-8')
        cls.before = {path: old(path) for path in (
            'tests/world_save/run-durable-world.py',
            'tests/world_save/run-cross-level.py', 'tests/world_save/run-sleep-transfer.py',
            'tests/world_save/run-dimension-bootstrap.py', 'tests/world_save/run-reader-contract.py',
            'tests/world_save/partial_save_inspector/inspect-partial-save.py')}
        cls.before['.github/workflows/test.yml'] = (FIXTURE/'test-steps.yml.txt').read_text(encoding='utf-8')

    def setUp(self):
        self.enterContext(patch.object(socket, 'socket', side_effect=AssertionError('Socket forbidden')))
        self.enterContext(patch.object(subprocess, 'Popen', side_effect=AssertionError('Native launch forbidden')))
        self.enterContext(patch.object(subprocess, 'run', side_effect=AssertionError('Native run forbidden')))

    def runtime(self):
        verifier = NS(verify_linux=Mock(return_value=deepcopy(IDENTITY)))
        with patch.object(CURRENT.sys, 'platform', 'linux'), patch.object(CURRENT, 'load', side_effect=[verifier, CONTRACT]):
            return CURRENT.CurrentRuntime('inert-bin', 'inert.zip')

    def tools(self, root):
        binary = root/'tools'; binary.mkdir()
        for name in ('dm.exe', 'dd.exe', 'DreamMaker', 'DreamDaemon'):
            (binary/name).write_bytes(b'Nonexecutable placeholder')
        return binary

    def git(self, command, **kwargs):
        self.assertEqual(command[0], 'git')
        self.assertNotEqual(command[1], 'show', 'Tests must not read Git history')
        return BEFORE+'\n' if kwargs.get('text') else b''

    def test_reviewed_helper_is_verbatim_and_workflow_changes_only_thread_identity_and_offline_test(self):
        self.assertEqual(hashlib.sha256((HERE/'current_runtime.py').read_text().encode()).hexdigest(), REVIEWED_HELPER_SHA256)
        workflow = (ROOT/'.github/workflows/test.yml').read_text()
        WORKFLOW_CONTRACT.assert_workflow_contract(workflow)
        marker = '      - name: Verify protected sleep transfers and bounded save compatibility\n'
        current_guard = workflow.split(marker, 1)[1].split('\n', 1)[0]
        self.assertEqual(current_guard, '        id: protected_sleep')
        for command in ('--case field-direct', '--case move-direct', '--negative-control first-capture'):
            self.assertIn(command, workflow.split(marker, 1)[1].split('      - name:', 1)[0])
        selected = calls(workflow)
        self.assertEqual(len(selected), 43)
        for path, args in selected:
            with self.subTest(path=path, args=args):
                module = load(ROOT/path)
                target = module.BASE if path.endswith('run-sleep-transfer.py') else module
                self.assertIn('--byond-archive', args)
                with patch.object(sys, 'argv', [path, *args]), \
                     patch.object(target, 'selected_runtime', side_effect=ValueError('identity gate')), \
                     patch.object(os, 'geteuid', return_value=1000, create=True), \
                     self.assertRaisesRegex(ValueError, 'identity gate'):
                    module.main()

    def test_scoped_workflow_contract_refuses_mutations_and_accepts_unrelated_step(self):
        workflow = (ROOT/'.github/workflows/test.yml').read_text(encoding='utf-8')
        WORKFLOW_CONTRACT.assert_workflow_contract(workflow)
        unrelated = '      - name: An unrelated sawmill baseline wiring change\n        run: echo unrelated\n'
        unrelated_workflow = workflow.replace(
            '      - name: Verify bounded animal harvesting and binding conservation\n',
            unrelated + '      - name: Verify bounded animal harvesting and binding conservation\n', 1)
        self.assertNotEqual(unrelated_workflow, workflow)
        WORKFLOW_CONTRACT.assert_workflow_contract(unrelated_workflow)
        fixtures = json.loads(WORKFLOW_CONTRACT.FIXTURE.read_text(encoding='utf-8'))
        incomplete = dict(fixtures)
        incomplete.pop('Retain compiler diagnostics and source receipts including failures')
        with patch.object(WORKFLOW_CONTRACT.json, 'loads', return_value=incomplete), \
             self.assertRaisesRegex(AssertionError, 'fixture step list'):
            WORKFLOW_CONTRACT.assert_workflow_contract(workflow)
        mutations = (
            ('Verify protected sleep transfers and bounded save compatibility',
             'inputs.protected_sleep_regressions == true', 'inputs.protected_sleep_regressions == false'),
            ('Check exclusion dispatch source while native execution is held',
             'github.event.pull_request.base.sha || github.event.before || inputs.exclusion_comparison_base',
             'github.sha || inputs.exclusion_comparison_base'),
            ('Verify continuous persistence rounds and negative controls',
             '--byond-archive "$PWD/BYOND/pinned.zip"', '--byond-archive "$PWD/BYOND/other.zip"'),
            ('Record compilation outcome and source receipts',
             'SELECTION_ATTEMPT: ${{ needs.changes.outputs.attempt }}',
             'SELECTION_ATTEMPT: ${{ github.run_attempt }}'),
            ('Run required bounded offline baseline',
             'SELECTION_ATTEMPT: ${{ needs.changes.outputs.attempt }}',
             'SELECTION_ATTEMPT: ${{ github.run_attempt }}'),
            ('Run required bounded offline baseline',
             'Baseline execution did not complete', 'baseline falsely succeeded'),
            ('Run required bounded offline baseline',
             "github.event_name == 'workflow_dispatch' && inputs.comparison_base || ", ''),
            ('Record compilation outcome and source receipts',
             'Compilation receipt did not complete', 'compilation falsely succeeded'),
            ('Require successful change selection',
             'NEW_TEST_SELECTION: ${{ needs.changes.outputs.new_tests }}',
             'NEW_TEST_SELECTION: ${{ needs.changes.outputs.game }}'),
            ('Record failed baseline verdict', "exit 1", 'exit 0'),
            ('Retain offline commands, counts, logs and skips',
             "steps.baseline.outcome != 'skipped'", "steps.baseline.outcome == 'skipped'"),
            ('Retain bounded save source and native evidence',
             'if-no-files-found: error', 'if-no-files-found: ignore'),
            ('Require selected jobs and exact-source execution receipts',
             'BASELINE_ATTEMPT: ${{ needs.baseline.outputs.attempt }}',
             'BASELINE_ATTEMPT: ${{ github.run_attempt }}'),
            ('Require selected jobs and exact-source execution receipts',
             'COMPILE_ATTEMPT: ${{ needs.build.outputs.attempt }}',
             'COMPILE_ATTEMPT: ${{ github.run_attempt }}'),
            ('Require selected jobs and exact-source execution receipts',
             'SELECTION_ATTEMPT: ${{ needs.changes.outputs.attempt }}',
             'SELECTION_ATTEMPT: ${{ github.run_attempt }}'),
            ('Require selected jobs and exact-source execution receipts',
             '--baseline .ci/baseline/baseline.json', '--baseline .ci/elsewhere/baseline.json'),
            ('Retain aggregate verdict and dependency outcomes',
             'path: .ci/aggregate/', 'path: .ci/elsewhere/'),
        )
        for name, old, new in mutations:
            with self.subTest(name=name):
                body = fixtures[name]
                self.assertIn(old, body)
                altered = workflow.replace(body, body.replace(old, new, 1), 1)
                self.assertNotEqual(altered, workflow)
                with self.assertRaises(AssertionError):
                    WORKFLOW_CONTRACT.assert_workflow_contract(altered)
        for old, new in (('  BYOND_MINOR: "1693"', '  BYOND_MINOR: "1681"'),
                         ('      build_prefix: true', '      build_prefix: false'),
                         ('      lint_workflows: true', '      lint_workflows: false'),
                         ("needs.changes.result != 'success' || needs.changes.outputs.skip_duplicate != 'true'", "needs.changes.outputs.skip_duplicate != 'true'"),
                         ('      exclusion_comparison_base:', '      renamed_comparison_base:')):
            with self.subTest(old=old):
                self.assertIn(old, workflow)
                with self.assertRaises(AssertionError):
                    WORKFLOW_CONTRACT.assert_workflow_contract(workflow.replace(old, new, 1))
        before_baseline, baseline_and_after = workflow.split('  baseline:\n', 1)
        baseline, after_baseline = baseline_and_after.split('  evidence-checker:\n', 1)
        for old, new in (
            ('fetch-depth: 1', 'fetch-depth: 0'),
            ('scripts/ci_checkout_refs.py --head', 'scripts/ci_checkout_refs.py --wrong-head'),
            ('BASE_REF: ${{ github.event_name == \'workflow_dispatch\' && inputs.comparison_base || github.event.pull_request.base.sha || github.event.before || \'\' }}',
             'BASE_REF: ${{ github.sha }}'),
            ('BASE_REF: ${{ github.event_name == \'workflow_dispatch\' && inputs.comparison_base || github.event.pull_request.base.sha || github.event.before || \'\' }}',
             'BASE_REF: ${{ github.event.pull_request.base.sha || github.event.before || \'\' }}'),
            ('HEAD_REF: ${{ github.event.pull_request.head.sha || github.sha }}',
             'HEAD_REF: ${{ github.event.pull_request.base.sha }}'),
        ):
            with self.subTest(baseline_mutation=old):
                self.assertIn(old, baseline)
                altered = before_baseline + '  baseline:\n' + baseline.replace(old, new, 1) + '  evidence-checker:\n' + after_baseline
                with self.assertRaises(AssertionError):
                    WORKFLOW_CONTRACT.assert_workflow_contract(altered)
        before_build, build_and_after = workflow.split('  build:\n', 1)
        build, after_build = build_and_after.split('  ci-required:\n', 1)
        for old, new in (
            ('fetch-depth: 0', 'fetch-depth: 1'),
            ('          fetch-depth: 1\n', '          fetch-depth: 0\n'),
            ("needs.changes.outputs.new_tests != '[]' ||", "needs.changes.outputs.new_tests == '[]' ||"),
            ("needs.changes.outputs.extensive == 'false' && needs.changes.outputs.new_tests == '[]'", "needs.changes.outputs.extensive == 'false'"),
            ('        id: simple_prepare\n', '        id: skipped_prepare\n'),
            ('scripts/ci_checkout_refs.py --head', 'scripts/ci_checkout_refs.py --wrong-head'),
        ):
            with self.subTest(build_mutation=old):
                self.assertIn(old, build)
                with self.assertRaises(AssertionError):
                    WORKFLOW_CONTRACT.assert_workflow_contract(before_build + '  build:\n' + build.replace(old, new, 1) + '  ci-required:\n' + after_build)
        prefix, aggregate = workflow.split('  ci-required:\n', 1)
        for old, new in (
            ('needs: [changes, local-attestation, attested-policy, baseline, evidence-checker, build, extraction-instances, load-construction]',
             'needs: [changes, local-attestation, baseline, evidence-checker, build, extraction-instances]'),
            ('name: ci-baseline-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ needs.baseline.outputs.attempt }}',
             'name: ci-baseline-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ github.run_attempt }}'),
            ('name: ci-selection-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ needs.changes.outputs.attempt }}',
             'name: ci-selection-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ github.run_attempt }}'),
            ('name: ci-compile-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ needs.build.outputs.attempt }}',
             'name: ci-compile-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ github.run_attempt }}'),
            ('path: .ci/compile', 'path: .ci/wrong-compile'),
            ('fetch-depth: 1', 'fetch-depth: 0'),
            ("needs.changes.result != 'success' || needs.changes.outputs.skip_duplicate != 'true'", "needs.changes.outputs.skip_duplicate != 'true'"),
            ('scripts/ci_checkout_refs.py --head', 'scripts/ci_checkout_refs.py --wrong-head'),
            ('BASE_REF: ${{ github.event_name == \'workflow_dispatch\' && inputs.comparison_base || github.event.pull_request.base.sha || github.event.before || \'\' }}',
             'BASE_REF: ${{ github.sha }}'),
            ('BASE_REF: ${{ github.event_name == \'workflow_dispatch\' && inputs.comparison_base || github.event.pull_request.base.sha || github.event.before || \'\' }}',
             'BASE_REF: ${{ github.event.pull_request.base.sha || github.event.before || \'\' }}'),
            ('ref: ${{ github.event.pull_request.head.sha || github.sha }}', 'ref: master'),
            ("CI_BASE: ${{ github.event_name == 'workflow_dispatch' && inputs.comparison_base || github.event.pull_request.base.sha || github.event.before || '' }}",
             'CI_BASE: ${{ github.sha }}'),
        ):
            with self.subTest(aggregate_mutation=old):
                self.assertIn(old, aggregate)
                with self.assertRaises(AssertionError):
                    WORKFLOW_CONTRACT.assert_workflow_contract(prefix + '  ci-required:\n' + aggregate.replace(old, new, 1))
        marker = '      - name: Summarize explicit execution and skip meanings\n'
        self.assertIn(marker, aggregate)
        unrelated_aggregate = prefix + '  ci-required:\n' + aggregate.replace(marker,
            '      - name: Unrelated aggregate reporting\n        run: echo unrelated\n' + marker, 1)
        WORKFLOW_CONTRACT.assert_workflow_contract(unrelated_aggregate)
        first = '      - name: Check exclusion dispatch source while native execution is held\n' + fixtures['Check exclusion dispatch source while native execution is held']
        second = '      - name: Verify Linux exclusion dispatch parity and mutation controls\n' + fixtures['Verify Linux exclusion dispatch parity and mutation controls']
        self.assertIn(first, workflow)
        self.assertIn(second, workflow)
        moved = workflow.replace(first, '__FIRST_REVIEWED_STEP__', 1).replace(second, first, 1).replace(
            '__FIRST_REVIEWED_STEP__', second, 1)
        with self.assertRaisesRegex(AssertionError, 'ordering'):
            WORKFLOW_CONTRACT.assert_workflow_contract(moved)

    def test_all_existing_process_arguments_timeouts_and_control_tables_are_preserved(self):
        for path, before in self.before.items():
            if not path.endswith('.py'): continue
            after = (ROOT/path).read_text()
            def launches(source):
                return [ast.dump(node) for node in ast.walk(ast.parse(source)) if isinstance(node, ast.Call)
                        and isinstance(node.func, ast.Attribute) and isinstance(node.func.value, ast.Name)
                        and node.func.value.id == 'subprocess' and node.func.attr in ('run', 'Popen')]
            with self.subTest(path=path): self.assertEqual(launches(before), launches(after))
            for name in ('CASES', 'CONTROLS', 'BASELINE_DEFECTS', 'MINIMUM_CHECKS'):
                def table(source):
                    return [ast.dump(node) for node in ast.parse(source).body if isinstance(node, ast.Assign)
                            and any(isinstance(target, ast.Name) and target.id == name for target in node.targets)]
                reviewed = REVIEWED_TABLES.get((Path(path).name, name))
                if reviewed is not None:
                    def entries(source):
                        node = next(n.value for n in ast.parse(source).body if isinstance(n, ast.Assign)
                                    and any(isinstance(t, ast.Name) and t.id == name for t in n.targets))
                        return {ast.literal_eval(k): ast.dump(v) for k, v in zip(node.keys, node.values)}
                    expected = entries(before)
                    for key, value in reviewed.items():
                        if value is None: del expected[key]
                        else: expected[key] = ast.dump(ast.parse(value, mode='eval').body)
                    with self.subTest(path=path, table=name): self.assertEqual(entries(after), expected)
                else:
                    with self.subTest(path=path, table=name): self.assertEqual(table(before), table(after))
        def function(source, name):
            return ast.dump(next(n for n in ast.parse(source).body if isinstance(n, ast.FunctionDef) and n.name == name))
        for path, names in {
            'tests/world_save/run-durable-world.py': ('run_lighting',),
            'tests/world_save/run-cross-level.py': ('owned_process', 'adjudicate', 'prepare'),
            'tests/world_save/partial_save_inspector/inspect-partial-save.py': ('limits', 'selftest', 'stable_copy', 'sanitize_report')
        }.items():
            for name in names:
                before = self.before[path]
                if name == 'run_lighting':
                    self.assertEqual(before.count(REVIEWED_LIGHTING_CENSUS[0]), 1)
                    before = before.replace(*REVIEWED_LIGHTING_CENSUS)
                self.assertEqual(function(before, name), function((ROOT/path).read_text(), name))
        marker = "        result_path = output / 'metadata-result.json'"
        tail = self.before['tests/world_save/run-durable-world.py'].split(marker, 1)[1]
        for old, new in REVIEWED_DURABLE_TAIL + (REVIEWED_LIGHTING_CENSUS,):
            self.assertEqual(tail.count(old), 1, old)
            tail = tail.replace(old, new, 1)
        self.assertEqual(tail, (HERE/'run-durable-world.py').read_text().split(marker, 1)[1])

    def test_explicit_current_mode_keeps_platform_version_and_held_mode_boundaries(self):
        with patch.object(CURRENT, 'load') as loader:
            self.assertIsNone(CURRENT.select('inert', None)); loader.assert_not_called()
        with patch.object(CURRENT.sys, 'platform', 'win32'), self.assertRaisesRegex(ValueError, 'requires Linux'):
            CURRENT.select('inert', 'inert.zip')
        wrong = deepcopy(IDENTITY); wrong['version'] = '516.1681'
        with patch.object(CURRENT.sys, 'platform', 'linux'), patch.object(CURRENT, 'load', side_effect=[
                NS(verify_linux=Mock(return_value=wrong)), CONTRACT]), self.assertRaisesRegex(ValueError, 'exactly 516.1693'):
            CURRENT.select('inert', 'inert.zip')
        rejected = {'run-durable-world.py': (['--roof-areas'], ['--zone-topology'], ['--persistence-year'], ['--prepare-only']),
                    'run-cross-level.py': (['--compile-only'], ['--run-native', '--case', 'pins'],
                                           ['--run-native', '--case', 'move-direct', '--expect-current-defects'],
                                           ['--run-native', '--negative-control', 'binder'],
                                           ['--run-native', '--negative-control', 'first-capture', '--case', 'field-direct']),
                    'run-sleep-transfer.py': (['--compile-only'], ['--run-native', '--case', 'entry']),
                    'run-dimension-bootstrap.py': (['--prepare-only'], ['--negative-control', 'memory-admission'])}
        for name, rows in rejected.items():
            for flags in rows:
                module = load(HERE/name); target = module.BASE if name == 'run-sleep-transfer.py' else module
                with self.subTest(name=name, flags=flags), patch.object(sys, 'argv', [name, '--byond-bin', 'inert', '--byond-archive', 'inert.zip', *flags]), \
                     patch.object(target, 'selected_runtime') as selected, patch.object(sys, 'stderr', io.StringIO()), self.assertRaises(SystemExit): module.main()
                selected.assert_not_called()

    def test_current_compiler_and_identity_drift_remain_fail_closed(self):
        runtime = self.runtime()
        good = 'DM compiler version 516.1693\nprobe.dmb - 0 errors, 0 warnings\n'
        runtime.validate_compile(0, good, 'probe.dmb')
        for log in (good.replace('1693', '1681'), good.replace('1693', '16930'), good+good,
                    good.replace('probe.dmb', 'wrong.dmb'), good+'warning: extra', good+'runtime error:'):
            with self.subTest(log=log), self.assertRaises(RuntimeError): runtime.validate_compile(0, log, 'probe.dmb')
        with tempfile.TemporaryDirectory() as directory:
            runtime.before_launch('compile', directory)
            changed = deepcopy(IDENTITY); changed['members']['libbyond.so']['sha256'] = 'c'*64
            runtime.verifier.verify_linux.return_value = changed
            with self.assertRaisesRegex(ValueError, 'identity changed'): runtime.before_launch('daemon', directory)
            self.assertEqual(runtime.checks, ['compile'])
            self.assertIn('error', json.loads((Path(directory)/'runtime-identity.json').read_text()))

    def test_durable_current_admission_matches_pinned_workflow_exhaustively(self):
        module = load(HERE/'run-durable-world.py')
        modes = ('lighting', 'wounds', 'dimension_bootstrap', 'recovery_reconnect', 'lifecycle_shutdown', 'startup_only')
        expected = set()
        historical_workflow = self.before['.github/workflows/test.yml'].replace(
            'Verify protected sleep transfers and version-2 saves',
            'Verify protected sleep transfers and bounded save compatibility')
        for path, args in calls(historical_workflow):
            if not path.endswith('run-durable-world.py'): continue
            active = tuple(name for name in modes if '--'+name.replace('_', '-') in args)
            profile = args[args.index('--profile')+1] if '--profile' in args else 'gaia'
            control = args[args.index('--negative-control')+1] if '--negative-control' in args else None
            expected.add((active, profile, control))
        self.assertEqual(len(expected), 26)
        controls = next(ast.literal_eval(keyword.value) for node in ast.walk(ast.parse(
            self.before['tests/world_save/run-durable-world.py'])) if isinstance(node, ast.Call)
            and node.args and isinstance(node.args[0], ast.Constant) and node.args[0].value == '--negative-control'
            for keyword in node.keywords if keyword.arg == 'choices')
        defaults = dict(prepare_only=False, zone_topology=False, roof_areas=False, roof_control=None, persistence_year=False)
        accepted = set()
        for enabled, profile, control in product(product((False, True), repeat=len(modes)), ('gaia', 'europe'), (None, *controls)):
            flags = dict(zip(modes, enabled))
            args = NS(**defaults, **flags, profile=profile, negative_control=control)
            signature = (tuple(name for name in modes if flags[name]), profile, control)
            self.assertEqual(module.current_ci_case(args), signature in expected, signature)
            if module.current_ci_case(args): accepted.add(signature)
        self.assertEqual(accepted, expected)
        rejected = [['--'+first.replace('_', '-'), '--'+second.replace('_', '-')] for first, second in combinations(modes, 2)]
        rejected += [['--lighting', '--negative-control', control] for control in controls if not control.startswith('lighting-')]
        rejected += [['--lighting', '--profile', 'europe']]
        for flags in rejected:
            with self.subTest(flags=flags), patch.object(sys, 'argv', ['durable', '--byond-bin', 'inert', '--byond-archive', 'inert.zip', *flags]), \
                 patch.object(module, 'selected_runtime') as selected, patch.object(module.tempfile, 'mkdtemp') as stage, \
                 patch.object(sys, 'stderr', io.StringIO()), self.assertRaises(SystemExit): module.main()
            selected.assert_not_called(); stage.assert_not_called()

    def test_frozen_dimension_projection_changes_only_one_exact_build_assertion(self):
        module = load(HERE/'run-dimension-bootstrap.py')
        source = (HERE/'dimension_bootstrap_probe.dm').read_text()
        projected, receipt = module.current_probe(source)
        self.assertEqual(projected, source.replace('world.byond_build == 1681', 'world.byond_build == 1693', 1))
        self.assertEqual(receipt['original_sha256'], hashlib.sha256(source.encode()).hexdigest())
        for bad in (source+'\n', source.replace('1681', '1693'), source+source):
            with self.assertRaisesRegex(RuntimeError, 'hash or runtime assertion'): module.current_probe(bad)

    def test_cross_and_sleep_selected_cases_preserve_exact_results_and_verify_each_child(self):
        selected = [(path, args) for path, args in calls((ROOT/'.github/workflows/test.yml').read_text())
                    if path.endswith(('run-cross-level.py', 'run-sleep-transfer.py'))]
        for path, args in selected:
            with self.subTest(path=path, args=args), tempfile.TemporaryDirectory() as directory:
                root = Path(directory); binary = self.tools(root); output = root/'packet'; output.mkdir()
                module = load(ROOT/path); base = module.BASE if path.endswith('run-sleep-transfer.py') else module
                runtime = self.runtime(); launched = []
                def popen(command, **kwargs):
                    cwd = Path(kwargs['cwd']); compiler = Path(command[0]).name in ('dm.exe', 'DreamMaker')
                    label = 'compile' if compiler else 'daemon:'+cwd.name
                    self.assertEqual(runtime.checks[-1], label); launched.append(label)
                    if compiler: kwargs['stdout'].write('DM compiler version 516.1693\nprobe.dmb - 0 errors, 0 warnings\n')
                    else:
                        receipt = json.loads((output/'receipt.json').read_text()); result = receipt['expected_results'].get(cwd.name, 'PASS')
                        if isinstance(result, dict): result = result['pattern'].replace('[1-9][0-9]*', '1')
                        (cwd/'native.log').write_text('clean')
                        (cwd/'result.json').write_text(json.dumps(dict(case=cwd.name, done=1, runtime_failed=0, checks=100, port=0, result=result)))
                    return NS(pid=123, wait=lambda timeout: None, poll=lambda: 0)
                args = list(args); args[args.index('--byond-bin')+1] = str(binary)
                with patch.object(sys, 'argv', [path, *args]), patch.object(base, 'selected_runtime', return_value=runtime), \
                     patch.object(module.tempfile, 'mkdtemp', return_value=str(output)), patch.object(subprocess, 'Popen', side_effect=popen), \
                     patch.object(subprocess, 'check_output', side_effect=self.git), \
                     redirect_stdout(io.StringIO()): module.main()
                self.assertEqual(launched, runtime.checks)
                self.assertTrue(json.loads((output/'receipt.json').read_text())['native_verified'])

    def dimension(self, control=None, wrong_build=False):
        module = load(HERE/'run-dimension-bootstrap.py'); runtime = self.runtime(); launched = []
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); binary = self.tools(root); output = root/'packet'; output.mkdir()
            def popen(command, **kwargs):
                cwd = Path(kwargs['cwd']); writer = cwd.name.startswith('write'); compiler = Path(command[0]).name in ('dm.exe', 'DreamMaker')
                label = 'compile' if compiler else cwd.name
                self.assertEqual(runtime.checks[-1], label); launched.append(label)
                if compiler: kwargs['stdout'].write('DM compiler version 516.1693\ndimension_bootstrap.dmb - 0 errors, 0 warnings\n')
                else:
                    allocated = cwd.name in ('positive', 'custody-positive', 'allocation-failure', 'exact-post') or bool(control)
                    count = int(cwd.name[-1]) if writer else 3 if allocated else 2
                    (cwd/'map_saves').mkdir(exist_ok=True); (cwd/'map_saves/seed.sav').write_bytes(b'synthetic')
                    (cwd/'runtime.log').write_text('clean')
                    (cwd/'result.txt').write_text('FAIL: rejected save allocated levels' if control and not writer else 'PASS')
                    (cwd/'receipt.json').write_text(json.dumps(dict(checks=4 if writer else 20, maxz=count,
                        allocations=0 if writer else int(allocated), byond_version=516, byond_build=1681 if wrong_build else 1693)))
                return NS(pid=123, wait=lambda timeout: None, poll=lambda: 0)
            args = ['dimension', '--byond-bin', str(binary), '--byond-archive', 'inert.zip']
            if control: args += ['--negative-control', control]
            with patch.object(sys, 'argv', args), patch.object(module, 'selected_runtime', return_value=runtime), \
                 patch.object(module.tempfile, 'mkdtemp', return_value=str(output)), patch.object(subprocess, 'Popen', side_effect=popen), redirect_stdout(io.StringIO()):
                if wrong_build:
                    with self.assertRaisesRegex(RuntimeError, 'Pinned runtime'): module.main()
                else: module.main()
            self.assertEqual(launched, runtime.checks)
            return json.loads((output/'summary.json').read_text())

    def test_dimension_full_current_matrix_keeps_custody_and_rejects_wrong_observed_runtime(self):
        receipt = self.dimension()
        self.assertTrue({'custody-positive', 'custody-denied', 'custody-binding'} <= receipt['cases'].keys())
        self.assertEqual(len(receipt['processes']), 31)
        self.assertEqual(len(self.dimension('preflight')['processes']), 5)
        self.dimension(wrong_build=True)

    def test_all_selected_durable_variants_compile_strictly_and_recheck_before_first_daemon(self):
        class ReachedDaemon(Exception): pass
        selected = [(path, args) for path, args in calls((ROOT/'.github/workflows/test.yml').read_text())
                    if path.endswith('run-durable-world.py')]
        self.assertEqual(len(selected), 26)
        for path, args in selected:
            with self.subTest(args=args), tempfile.TemporaryDirectory() as directory:
                output = Path(directory); module = load(ROOT/path); runtime = self.runtime()
                def run(command, **kwargs):
                    if Path(command[0]).name in ('DreamMaker', 'dm.exe'):
                        self.assertEqual(runtime.checks, ['compile'])
                        self.assertEqual(kwargs['timeout'], 180)
                        dme = ROOT/command[-1]
                        for suffix in ('.dmb', '.rsc'): dme.with_suffix(suffix).write_bytes(b'inert')
                        return NS(returncode=0, stdout='DM compiler version 516.1693\n'+dme.with_suffix('.dmb').name+' - 0 errors, 0 warnings\n', stderr='')
                    self.assertEqual(runtime.checks[-1], 'daemon:write' if '--dimension-bootstrap' in args else 'daemon')
                    raise ReachedDaemon()
                def collector(*unused):
                    self.assertEqual(runtime.checks, ['compile', 'daemon']); raise ReachedDaemon()
                with patch.object(sys, 'argv', [path, *args]), patch.object(module, 'selected_runtime', return_value=runtime), \
                     patch.object(module.tempfile, 'mkdtemp', return_value=str(output)), patch.object(subprocess, 'check_output', side_effect=self.git), \
                     patch.object(subprocess, 'run', side_effect=run), patch.object(module, 'run_lighting', side_effect=collector), \
                     redirect_stdout(io.StringIO()), self.assertRaises(ReachedDaemon): module.main()
                self.assertEqual(len(runtime.checks), 2)
                self.assertFalse(list(ROOT.glob('.durable_world_*')))

    def reader(self, control=None, current=True, wrong_build=False, drift=False):
        module = load(HERE/'run-reader-contract.py'); runtime = self.runtime(); launched = []
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); binary = self.tools(root); output = root/'packet'; output.mkdir()
            version = '516.1693' if current else '516.1681'
            def compile(command, **kwargs):
                self.assertEqual(kwargs['timeout'], 60)
                if current: self.assertEqual(runtime.checks, ['compile'])
                launched.append('compile')
                if drift: runtime.verifier.verify_linux.side_effect = ValueError('member changed')
                return NS(returncode=0, stdout='DM compiler version '+version+'\nprobe.dmb - 0 errors, 0 warnings\n', stderr='')
            def popen(command, **kwargs):
                role = command[-1].split('=')[1]
                if current: self.assertEqual(runtime.checks[-1], 'daemon:'+role)
                launched.append(role)
                if role == 'owner': (output/'owner_locked.txt').write_text('locked')
                result = ('UNSUPPORTED: WRONG_OPERATION_REJECTED' if control == 'binding' and role == 'owner'
                          else 'UNSUPPORTED: PEER_LOCK_AFTER_OWNER_CLOSE' if control == 'close' and role == 'peer' else 'PASS')
                (output/(role+'.result')).write_text(result)
                (output/(role+'.json')).write_text(json.dumps(dict(result=result, byond_version=516,
                    byond_build=1681 if wrong_build else int(version.split('.')[1]))))
                return NS(pid=123, returncode=0, poll=lambda: 0)
            args = ['reader', '--byond-bin', str(binary)]
            if current: args += ['--byond-archive', 'inert.zip']
            if control: args += ['--negative-control', control]
            with patch.object(sys, 'argv', args), patch.object(module, 'selected_runtime', return_value=runtime if current else None), \
                 patch.object(module.tempfile, 'mkdtemp', return_value=str(output)), patch.object(subprocess, 'run', side_effect=compile), \
                 patch.object(subprocess, 'Popen', side_effect=popen), redirect_stdout(io.StringIO()):
                if wrong_build or drift:
                    with self.assertRaisesRegex((RuntimeError, ValueError), 'Runtime receipt|member changed'): module.main()
                else: module.main()
            if drift: self.assertEqual(launched, ['compile'])
            else: self.assertEqual(launched, ['compile', 'owner', 'peer'])

    def test_reader_positive_and_controls_keep_receipts_historical_mode_and_drift_rejection(self):
        for current in (False, True):
            for control in (None, 'binding', 'close'):
                with self.subTest(current=current, control=control): self.reader(control, current)
        self.reader(wrong_build=True)
        self.reader(drift=True)

    def test_inspector_identity_keeps_privacy_limits_and_rejects_private_source_current_mode(self):
        module = load(HERE/'partial_save_inspector/inspect-partial-save.py'); runtime = self.runtime()
        with tempfile.TemporaryDirectory() as directory:
            stage = Path(directory)
            def run(command, **kwargs):
                self.assertEqual(runtime.checks[-1], 'writer-compile')
                self.assertEqual(kwargs['timeout'], 60)
                self.assertIs(kwargs['preexec_fn'], module.limits)
                self.assertEqual(kwargs['stdin'], subprocess.DEVNULL)
                kwargs['stdout'].write(b'DM compiler version 516.1693\nwriter.dmb - 0 errors, 0 warnings\n')
                (stage/'writer.dmb').write_bytes(b'inert')
                return NS(returncode=0)
            with patch.object(module, 'CURRENT_RUNTIME', runtime), patch.object(subprocess, 'run', side_effect=run):
                module.compile_world(stage, 'writer', 'synthetic')
            self.assertEqual(runtime.checks, ['writer-compile'])
        with patch.object(sys, 'argv', ['inspector', '--byond-archive', 'inert.zip', '--byond-bin', 'inert',
                                        '--source', 'C:/private/map_saves/2.sav']), \
             patch.object(module, 'selected_runtime') as selected, self.assertRaisesRegex(RuntimeError, 'synthetic self-test only'):
            module.main()
        selected.assert_not_called()


if __name__ == '__main__': unittest.main()
