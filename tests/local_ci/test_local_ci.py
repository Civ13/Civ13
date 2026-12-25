"""Offline checks for scripts/local_ci.py: every forged or stale pass must fall back to hosted CI."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('local_ci', ROOT / 'scripts/local_ci.py')
local_ci = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(local_ci)

HEAD, TREE, OTHER = 'a' * 40, 'b' * 40, 'c' * 40
VAL, TAISLIN, STRANGER = 7202504, 14982498, 999
VERSION = '516.1694'


def plan(paths=('code/game/x.dm',), compile_selected=True, extensive=False, new_tests=(), event='pull_request',
         gating=True):
    return dict(head=HEAD, event=event, extensive=extensive, new_tests=list(new_tests),
                eligibility=dict(gating=dict(eligible=gating, reason='r')),
                comparison=dict(status='available', paths=list(paths)),
                compile=dict(selected=compile_selected, reason='r'),
                baseline=dict(suites={'policy': dict(selected=True), 'grinder': dict(selected=False)}))


def receipt(selection, **changes):
    core = local_ci.selection_core(selection)
    value = dict(schema=1, kind='local-ci', status='passed', head=HEAD, tree=TREE, byond=VERSION,
                 selection_core=core, selection_core_sha256=local_ci.sha256_text(local_ci.canonical(core)),
                 baseline=dict(status='passed'), compile=dict(status='passed'),
                 dreamchecker=dict(status='passed'), attester='valzargaming')
    value.update(changes)
    return value


def published(value, creator=VAL, commenter=None, commit=HEAD, digest=None, state='success', comment_id=42):
    text = local_ci.canonical(value)
    status = dict(context=local_ci.CONTEXT, state=state, creator=dict(id=creator),
                  description='local-ci v1 sha256=' + (digest or local_ci.sha256_text(text)),
                  target_url=f'https://github.com/{local_ci.REPO}/commit/{HEAD}#commitcomment-{comment_id}')
    comment = dict(id=comment_id, user=dict(id=commenter or creator), commit_id=commit,
                   body=f'{local_ci.MARKER}\nLocal CI pass\n\n```json\n{text}\n```\n')
    return [status], {comment_id: comment}


def decide(selection, statuses=(), comments=None, labels=(), label_events=(), tree=TREE, version=VERSION):
    return local_ci.decide(head=HEAD, tree=tree, plan=selection, statuses=list(statuses),
                           get_comment=lambda number: (comments or {}).get(number),
                           attesters={VAL, TAISLIN}, version=version, labels=list(labels),
                           label_events=list(label_events))


class RepositoryTests(unittest.TestCase):
    def remote(self, url):
        done = subprocess.CompletedProcess([], 0, stdout=url + '\n', stderr='')
        with mock.patch.dict(os.environ, {'GITHUB_REPOSITORY': ''}), \
                mock.patch.object(local_ci.subprocess, 'run', return_value=done):
            return local_ci._repository()

    def test_hosted_runner_names_the_repository(self):
        with mock.patch.dict(os.environ, {'GITHUB_REPOSITORY': 'valzargaming/Civ13'}):
            self.assertEqual(local_ci._repository(), 'valzargaming/Civ13')

    def test_forks_attest_to_their_origin(self):
        self.assertEqual(self.remote('https://github.com/valzargaming/Civ13.git'), 'valzargaming/Civ13')
        self.assertEqual(self.remote('git@github.com:Civ13/Civ13.git'), 'Civ13/Civ13')

    def test_an_unknown_origin_falls_back_to_upstream(self):
        self.assertEqual(self.remote('/srv/mirror/civ13'), 'Civ13/Civ13')
        self.assertEqual(self.remote(''), 'Civ13/Civ13')


class ReadyGateTests(unittest.TestCase):
    OFFLINE = dict(status='passed', counts=dict(passed=1, partial=0, skipped=1, failed=0),
                   suites=[dict(id='mcp', status='passed'), dict(id='native-launcher', status='skipped')])

    def ready(self, value, creator=VAL, tree=TREE):
        statuses, comments = published(value, creator=creator)
        return local_ci.readiness(head=HEAD, tree=tree, statuses=statuses, get_comment=comments.get,
                                  attesters={VAL, TAISLIN})

    def test_a_trusted_run_all_covers_the_head_and_names_what_it_skipped(self):
        verdict = self.ready(receipt(plan(), offline=self.OFFLINE))
        self.assertTrue(verdict['covered'], verdict)
        self.assertEqual(verdict['not_run'], ['native-launcher'])

    def test_hosted_required_runs_still_count_for_review(self):
        self.assertTrue(self.ready(receipt(plan(), status='hosted_required', offline=self.OFFLINE))['covered'])

    def test_missing_failed_foreign_or_untrusted_runs_do_not_cover(self):
        cases = {
            'Local run did not include the workflow suites (run --all)': self.ready(receipt(plan())),
            'Offline workflow suites did not pass': self.ready(receipt(plan(), offline=dict(self.OFFLINE, status='failed'))),
            'Local run did not pass': self.ready(receipt(plan(), status='failed', offline=self.OFFLINE)),
            'Receipt is for another commit or tree': self.ready(receipt(plan(), offline=self.OFFLINE), tree=OTHER),
            'Status creator is not a trusted attester': self.ready(receipt(plan(), offline=self.OFFLINE), creator=STRANGER),
        }
        for reason, verdict in cases.items():
            self.assertFalse(verdict['covered'], reason)
            self.assertEqual(verdict['reasons'], [reason])

    def test_a_hosted_required_receipt_never_skips_hosted_jobs(self):
        selection = plan()
        value = receipt(selection, status='hosted_required', offline=self.OFFLINE)
        statuses, comments = published(value)
        self.assertFalse(decide(selection, statuses, comments)['skip'])


class SubmoduleTests(unittest.TestCase):
    def test_only_a_submodule_never_downloaded_is_filled(self):
        environment = dict(GIT_CONFIG_COUNT='1', GIT_CONFIG_KEY_0='protocol.file.allow', GIT_CONFIG_VALUE_0='always')
        with tempfile.TemporaryDirectory(prefix='local-ci-') as folder, mock.patch.dict(os.environ, environment):
            base = Path(folder)

            def git(cwd, *args):
                return subprocess.run(['git', '-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.invalid', *args],
                                      cwd=cwd, check=True, capture_output=True, text=True).stdout
            for name in ('core', 'origin'):
                git(base, 'init', '-q', '-b', 'master', name)
                (base / name / 'file.dm').write_text('one')
                git(base / name, 'add', '.')
                git(base / name, 'commit', '-qm', 'one')
            git(base, 'clone', '-q', 'origin', 'plain')
            git(base / 'origin', 'submodule', 'add', '-q', str(base / 'core'), 'core')
            git(base / 'origin', 'commit', '-qm', 'core')
            git(base, 'clone', '-q', 'origin', 'clone')
            with mock.patch.object(local_ci, 'ROOT', base / 'plain'), \
                    mock.patch.object(local_ci.subprocess, 'run', side_effect=AssertionError('no command')):
                local_ci.fill_submodules()
            with mock.patch.object(local_ci, 'ROOT', base / 'clone'):
                local_ci.fill_submodules()
                self.assertEqual((base / 'clone/core/file.dm').read_text(), 'one')
                (base / 'clone/core/file.dm').write_text('my work')
                git(base / 'clone/core', 'commit', '-qam', 'my work')
                local_ci.fill_submodules()
                self.assertEqual((base / 'clone/core/file.dm').read_text(), 'my work')


class AttestationTests(unittest.TestCase):
    def test_valid_pass_skips_heavy_jobs(self):
        selection = plan()
        verdict = decide(selection, *published(receipt(selection)))
        self.assertEqual((verdict['skip'], verdict['mode'], verdict['skip_dreamchecker']), (True, 'attested', True))

    def test_second_attester_is_trusted(self):
        selection = plan()
        self.assertTrue(decide(selection, *published(receipt(selection), creator=TAISLIN))['skip'])

    def test_no_status_runs_hosted(self):
        verdict = decide(plan())
        self.assertFalse(verdict['skip'])
        self.assertIn('No local-ci/attested status', verdict['reasons'])

    def test_untrusted_creator_runs_hosted(self):
        selection = plan()
        self.assertFalse(decide(selection, *published(receipt(selection), creator=STRANGER))['skip'])

    def test_comment_by_someone_else_runs_hosted(self):
        selection = plan()
        self.assertFalse(decide(selection, *published(receipt(selection), commenter=STRANGER))['skip'])

    def test_receipt_edited_after_status_runs_hosted(self):
        selection = plan()
        self.assertFalse(decide(selection, *published(receipt(selection), digest='f' * 64))['skip'])

    def test_receipt_for_other_commit_runs_hosted(self):
        selection = plan()
        self.assertFalse(decide(selection, *published(receipt(selection, head=OTHER)))['skip'])
        self.assertFalse(decide(selection, *published(receipt(selection), commit=OTHER))['skip'])

    def test_different_tree_runs_hosted(self):
        selection = plan()
        self.assertFalse(decide(selection, *published(receipt(selection)), tree=OTHER)['skip'])

    def test_failed_or_pending_status_runs_hosted(self):
        selection = plan()
        for state in ('failure', 'pending', 'error'):
            with self.subTest(state=state):
                self.assertFalse(decide(selection, *published(receipt(selection), state=state))['skip'])

    def test_latest_status_wins(self):
        selection = plan()
        statuses, comments = published(receipt(selection))
        stale = dict(statuses[0], state='failure')
        self.assertFalse(decide(selection, [stale] + statuses, comments)['skip'])

    def test_stale_selection_runs_hosted(self):
        local = plan()
        hosted = plan()
        hosted['baseline']['suites']['grinder']['selected'] = True
        verdict = decide(hosted, *published(receipt(local)))
        self.assertFalse(verdict['skip'])
        self.assertIn('Local selection differs from hosted selection', verdict['reasons'])

    def test_wrong_compiler_runs_hosted(self):
        selection = plan()
        self.assertFalse(decide(selection, *published(receipt(selection, byond='516.1681')))['skip'])

    def test_failed_local_steps_run_hosted(self):
        selection = plan()
        for change in (dict(status='failed'), dict(baseline=dict(status='failed')),
                       dict(compile=dict(status='skipped'))):
            with self.subTest(change=change):
                self.assertFalse(decide(selection, *published(receipt(selection, **change)))['skip'])

    def test_crlf_comment_body_still_verifies(self):
        selection = plan()
        statuses, comments = published(receipt(selection))
        comments[42]['body'] = comments[42]['body'].replace('\n', '\r\n')
        self.assertTrue(decide(selection, statuses, comments)['skip'])

    def test_link_to_another_repository_runs_hosted(self):
        selection = plan()
        statuses, comments = published(receipt(selection))
        statuses[0]['target_url'] = statuses[0]['target_url'].replace(local_ci.REPO, 'evil/Civ13')
        self.assertFalse(decide(selection, statuses, comments)['skip'])

    def test_dreamchecker_not_run_locally_keeps_hosted_dreamchecker(self):
        selection = plan()
        verdict = decide(selection, *published(receipt(selection, dreamchecker=dict(status='not_run'))))
        self.assertTrue(verdict['skip'])
        self.assertFalse(verdict['skip_dreamchecker'])


class ScopeTests(unittest.TestCase):
    def test_native_or_introduced_suites_run_hosted(self):
        for selection in (plan(extensive=True), plan(new_tests=['tests/extraction'])):
            with self.subTest(selection=selection['extensive']):
                self.assertFalse(decide(selection, *published(receipt(selection)))['skip'])

    def test_control_paths_run_hosted(self):
        for path in ('.github/workflows/test.yml', 'scripts/local_ci.py', 'tools/ci/local_attesters.json',
                     'scripts/select-ci.py', 'scripts/ci_skill_prose.py', 'tools/byond/version.json'):
            with self.subTest(path=path):
                selection = plan(paths=[path])
                self.assertFalse(decide(selection, *published(receipt(selection)))['skip'])

    def test_push_and_informational_runs_never_skip(self):
        for selection in (plan(event='push'), plan(gating=False)):
            self.assertFalse(decide(selection, *published(receipt(selection)))['skip'])


class WaiverTests(unittest.TestCase):
    label = local_ci.WAIVER_PREFIX + HEAD

    def events(self, actor=VAL, last='labeled', name=None):
        return [dict(event=last, label=dict(name=name or self.label), actor=dict(id=actor))]

    def test_maintainer_waiver_skips_non_game_change(self):
        verdict = decide(plan(paths=['scripts/foo.py']), labels=[self.label], label_events=self.events())
        self.assertEqual((verdict['skip'], verdict['mode']), (True, 'waived'))

    def test_waiver_refused_for_game_files(self):
        for path in ('code/x.dm', 'maps/x.dmm', 'icons/x.dmi', 'civ13.dme', 'core', '.gitmodules'):
            with self.subTest(path=path):
                self.assertFalse(decide(plan(paths=[path]), labels=[self.label], label_events=self.events())['skip'])

    def test_waiver_needs_trusted_labeller(self):
        self.assertFalse(decide(plan(paths=['docs/x.md']), labels=[self.label],
                                label_events=self.events(actor=STRANGER))['skip'])

    def test_waiver_is_bound_to_head(self):
        old = local_ci.WAIVER_PREFIX + OTHER
        self.assertFalse(decide(plan(paths=['docs/x.md']), labels=[old],
                                label_events=self.events(name=old))['skip'])

    def test_waiver_refused_for_control_paths(self):
        self.assertFalse(decide(plan(paths=['.github/workflows/x.yml']), labels=[self.label],
                                label_events=self.events())['skip'])


class HelperTests(unittest.TestCase):
    def test_checked_in_attesters_are_val_and_taislin(self):
        ids = local_ci.load_attesters(ROOT / local_ci.ATTESTERS)
        self.assertEqual(ids, {VAL, TAISLIN})

    def test_malformed_attesters_are_refused(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'a.json'
            for value in ({}, dict(schema=1, attesters=[dict(login='x', id='7')]),
                          dict(schema=1, attesters=[dict(login='x', id=0)])):
                path.write_text(json.dumps(value))
                with self.assertRaises(ValueError):
                    local_ci.load_attesters(path)

    def test_verify_never_fails_and_falls_back_on_errors(self):
        with tempfile.TemporaryDirectory() as directory:
            out, verdict = Path(directory) / 'out', Path(directory) / 'verdict.json'
            args = ['verify', '--head', HEAD, '--checkout', directory, '--selection', str(Path(directory) / 'missing.json'),
                    '--attesters', str(ROOT / local_ci.ATTESTERS), '--verdict', str(verdict), '--output', str(out)]
            with mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': ''}):
                self.assertEqual(local_ci.main(args), 0)
            self.assertIn('skip=false', out.read_text())
            self.assertFalse(json.loads(verdict.read_text())['skip'])

    def test_aggregate_requires_gate_skip(self):
        jobs = {'changes': dict(result='success'),
                'local-attestation': dict(result='success', outputs=dict(skip='true', mode='attested')),
                'baseline': dict(result='skipped'), 'evidence-checker': dict(result='skipped'),
                'build': dict(result='skipped'), 'extraction-instances': dict(result='skipped')}
        with tempfile.TemporaryDirectory() as directory:
            output = str(Path(directory) / 'aggregate.json')
            with mock.patch.dict('os.environ', {'CI_NEEDS': json.dumps(jobs), 'GITHUB_STEP_SUMMARY': ''}):
                self.assertEqual(local_ci.main(['aggregate', '--head', HEAD, '--output', output]), 0)
            jobs['local-attestation']['outputs']['skip'] = 'false'
            with mock.patch.dict('os.environ', {'CI_NEEDS': json.dumps(jobs), 'GITHUB_STEP_SUMMARY': ''}):
                self.assertEqual(local_ci.main(['aggregate', '--head', HEAD, '--output', output]), 1)
            jobs['local-attestation']['outputs'].update(skip='true')
            jobs['build']['result'] = 'failure'
            with mock.patch.dict('os.environ', {'CI_NEEDS': json.dumps(jobs), 'GITHUB_STEP_SUMMARY': ''}):
                self.assertEqual(local_ci.main(['aggregate', '--head', HEAD, '--output', output]), 1)

    def test_workflow_gate_reads_trusted_base_and_skips_heavy_jobs(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        gate = workflow.split('\n  local-attestation:\n', 1)[1]
        self.assertIn('ref: ${{ github.event.pull_request.base.sha }}', gate)
        self.assertIn('trusted/scripts/local_ci.py verify', gate)
        self.assertIn('--attesters trusted/tools/ci/local_attesters.json', gate)
        self.assertNotIn('statuses: write', workflow)
        for name in ('baseline', 'evidence-checker', 'build', 'extraction-instances'):
            block = workflow.split('\n  ' + name + ':\n', 1)[1].split('\n    runs-on:', 1)[0]
            self.assertIn("needs.local-attestation.outputs.skip != 'true'", block, name)
        dream = workflow.split('\n  dreamchecker:\n', 1)[1].split('\n    runs-on:', 1)[0]
        self.assertIn("needs.local-attestation.outputs.skip_dreamchecker != 'true'", dream)


class SuiteAttestationTests(unittest.TestCase):
    def suite_receipt(self, *, status='passed', suite='server-management', suite_status='passed',
                      os_name='windows', partial=None, head=HEAD, tree=TREE):
        row = dict(id=suite, status=suite_status, os=os_name)
        if partial:
            row['partial'] = partial
        return receipt(plan(), status=status, head=head, tree=tree,
                       offline=dict(status='passed', suites=[row]))

    def test_valid_passed_receipt_skips_matching_os_only(self):
        statuses, comments = published(self.suite_receipt(os_name='windows'))
        verdict = local_ci.suite_verdict(
            suite='server-management', head=HEAD, tree=TREE, statuses=statuses,
            get_comment=comments.get, attesters={VAL}, os_name='windows',
        )
        self.assertTrue(verdict['skip'])
        self.assertTrue(verdict['skip_windows'])
        self.assertFalse(verdict['skip_linux'])
        miss = local_ci.suite_verdict(
            suite='server-management', head=HEAD, tree=TREE, statuses=statuses,
            get_comment=comments.get, attesters={VAL}, os_name='linux',
        )
        self.assertFalse(miss['skip'])

    def test_rejects_hosted_required_skipped_partial_missing_and_untrusted(self):
        cases = [
            ('hosted_required', published(self.suite_receipt(status='hosted_required'))),
            ('suite_skipped', published(self.suite_receipt(suite_status='skipped'))),
            ('suite_partial', published(self.suite_receipt(partial='partial only'))),
            ('missing_offline', published(receipt(plan()))),
            ('untrusted_creator', published(self.suite_receipt(), creator=STRANGER)),
            ('head_mismatch', published(self.suite_receipt(head=OTHER))),
            ('tree_mismatch', published(self.suite_receipt(tree=OTHER))),
        ]
        for label, (statuses, comments) in cases:
            with self.subTest(label=label):
                verdict = local_ci.suite_verdict(
                    suite='server-management', head=HEAD, tree=TREE, statuses=statuses,
                    get_comment=comments.get, attesters={VAL},
                )
                self.assertFalse(verdict['skip'])
                self.assertFalse(verdict['skip_linux'])
                self.assertFalse(verdict['skip_windows'])

    def test_verify_suite_cli_matrix_and_fail_open_fallback(self):
        statuses, comments = published(self.suite_receipt(os_name='windows'))
        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory) / 'out'
            args = ['verify-suite', '--suite', 'server-management', '--head', HEAD,
                    '--checkout', directory, '--attesters', str(ROOT / local_ci.ATTESTERS),
                    '--output', str(out)]
            with mock.patch.object(local_ci, 'git', return_value=TREE), \
                    mock.patch.object(local_ci, 'api', side_effect=lambda _m, path, **_k: statuses if '/statuses' in path else comments[42]), \
                    mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': '', 'GITHUB_TOKEN': 'tok'}):
                self.assertEqual(local_ci.main(args), 0)
            text = out.read_text(encoding='utf-8')
            self.assertIn('skip_windows=true', text)
            self.assertIn('skip_linux=false', text)
            self.assertIn('skip_all=false', text)
            self.assertIn('os_matrix=["ubuntu-latest"]', text)

            err_out = Path(directory) / 'err_out'
            err_args = ['verify-suite', '--suite', 'server-management', '--head', HEAD,
                        '--checkout', directory, '--attesters', str(ROOT / local_ci.ATTESTERS),
                        '--output', str(err_out)]
            with mock.patch.object(local_ci, 'git', side_effect=RuntimeError('boom')), \
                    mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': ''}):
                self.assertEqual(local_ci.main(err_args), 0)
            err_text = err_out.read_text(encoding='utf-8')
            self.assertIn('skip=false', err_text)
            self.assertIn('skip_all=false', err_text)
            self.assertIn('os_matrix=["ubuntu-latest","windows-latest"]', err_text)

    def test_four_workflows_use_base_trusted_verify_suite(self):
        for wf_name, suite_id in (
            ('server-management.yml', 'server-management'),
            ('transfer-storage.yml', 'transfer-storage'),
            ('mcp.yml', 'mcp'),
            ('api-docs.yml', 'api-docs'),
        ):
            with self.subTest(workflow=wf_name):
                content = (ROOT / '.github/workflows' / wf_name).read_text(encoding='utf-8')
                self.assertIn('statuses: read', content)
                self.assertNotIn('statuses: write', content)
                self.assertIn('ref: ${{ github.event.pull_request.base.sha }}', content)
                self.assertIn(f'trusted/scripts/local_ci.py verify-suite --suite {suite_id}', content)
                self.assertIn('--attesters trusted/tools/ci/local_attesters.json', content)

    def test_verify_suite_os_any_accepts_any_platform(self):
        for os_name in ('linux', 'windows', 'macos'):
            with self.subTest(os_name=os_name):
                statuses, comments = published(self.suite_receipt(os_name=os_name))
                verdict = local_ci.suite_verdict(
                    suite='server-management', head=HEAD, tree=TREE, statuses=statuses,
                    get_comment=comments.get, attesters={VAL}, os_name='any',
                )
                self.assertTrue(verdict['skip'])
                self.assertEqual(verdict['os'], os_name)

        statuses, comments = published(self.suite_receipt(os_name='windows'))
        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory) / 'out'
            args = ['verify-suite', '--suite', 'server-management', '--os', 'any', '--head', HEAD,
                    '--checkout', directory, '--attesters', str(ROOT / local_ci.ATTESTERS),
                    '--output', str(out)]
            with mock.patch.object(local_ci, 'git', return_value=TREE), \
                    mock.patch.object(local_ci, 'api', side_effect=lambda _m, path, **_k: statuses if '/statuses' in path else comments[42]), \
                    mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': '', 'GITHUB_TOKEN': 'tok'}):
                self.assertEqual(local_ci.main(args), 0)
            self.assertIn('skip=true\n', out.read_text(encoding='utf-8'))

    def test_reusable_local_attestation_and_wired_workflows(self):
        reusable = (ROOT / '.github/workflows/local-attestation.yml').read_text(encoding='utf-8')
        self.assertIn('workflow_call:', reusable)
        self.assertIn('statuses: read', reusable)
        self.assertNotIn('statuses: write', reusable)
        self.assertIn('ref: ${{ github.event.pull_request.base.sha }}', reusable)
        self.assertIn("grep -q \"'macos', 'any'\" trusted/scripts/local_ci.py", reusable)

        ready_wf = (ROOT / '.github/workflows/ready-gate.yml').read_text(encoding='utf-8')
        self.assertIn('edited', ready_wf)
        self.assertIn('pull-requests: read', ready_wf)
        self.assertIn("grep -q -- '--require' trusted/scripts/local_ci.py", ready_wf)

        for wf_name, suite_id in (
            ('comment-review-checks.yml', 'comment-review'),
            ('changelog-checks.yml', 'changelog'),
            ('raw-refs.yml', 'raw-refs'),
            ('storey-lookups.yml', 'storey-lookups'),
            ('wiki.yml', 'wiki'),
            ('wiki-links.yml', 'wiki-links'),
            ('liminal-maps.yml', 'liminal-maps'),
            ('procedural-maps.yml', 'procedural-maps'),
            ('dagger-map.yml', 'dagger-map'),
            ('reserved-lighting-containment.yml', 'reserved-lighting'),
            ('dreamseeker-smoke.yml', 'dreamseeker-smoke'),
            ('social-companion.yml', 'social-companion'),
            ('admin-map-browser.yml', 'admin-map-browser'),
            ('chat-browser.yml', 'chat'),
            ('tgui.yml', 'tgui'),
        ):
            with self.subTest(workflow=wf_name):
                content = (ROOT / '.github/workflows' / wf_name).read_text(encoding='utf-8')
                self.assertIn('statuses: read', content)
                self.assertNotIn('statuses: write', content)
                self.assertIn('uses: ./.github/workflows/local-attestation.yml', content)
                self.assertIn(f'suite: {suite_id}', content)


class OfflineReportReadyGateTests(unittest.TestCase):
    def offline_report(self, *, head=HEAD, tree=TREE, status='passed', kind='offline-ci', **extra):
        payload = dict(
            schema=1, kind=kind, status=status, head=head, tree=tree,
            platform='Windows 11', counts={'passed': 1, 'partial': 0, 'skipped': 0, 'failed': 0},
            suites=[{'id': 'raw-refs', 'status': 'passed', 'os': 'windows'}],
        )
        payload.update(extra)
        return f'{local_ci.REPORT_MARKER}\nSummary text.\n\n```json\n{json.dumps(payload, indent=2)}\n```\n'

    def test_pr_body_and_comment_reports_satisfy_readiness(self):
        body = self.offline_report()
        verdict = local_ci.readiness(head=HEAD, tree=TREE, statuses=[], get_comment=lambda _n: None,
                                     attesters={VAL}, pr_body=body, pr_comments=[])
        self.assertTrue(verdict['covered'])
        self.assertEqual(verdict['source'], 'pr-body')

        data = dict(
            schema=1, kind='local-ci', status='hosted_required', head=HEAD, tree=TREE,
            byond='516.1694', platform='Windows 11',
            baseline={'status': 'passed', 'suites_run': 5, 'failed': []},
            compile={'status': 'skipped', 'result': None},
            offline={'status': 'passed', 'counts': {'passed': 1, 'partial': 1, 'skipped': 0, 'failed': 0},
                     'suites': [{'id': 'raw-refs', 'status': 'passed', 'os': 'windows'},
                                {'id': 'tgui', 'status': 'partial', 'os': 'windows'}]},
        )
        summary = local_ci.format_local_summary(data)
        verdict = local_ci.readiness(head=HEAD, tree=TREE, statuses=[], get_comment=lambda _n: None,
                                     attesters={VAL}, pr_body='', pr_comments=[{'body': summary}])
        self.assertTrue(verdict['covered'])
        self.assertEqual(verdict['source'], 'pr-comment')
        self.assertEqual(verdict['not_run'], ['tgui'])

    def test_rejects_stale_failed_and_incomplete_reports(self):
        cases = [
            ('wrong_head', self.offline_report(head=OTHER)),
            ('wrong_tree', self.offline_report(tree=OTHER)),
            ('failed_offline', self.offline_report(status='failed')),
            ('local_bad_baseline', self.offline_report(
                kind='local-ci', baseline={'status': 'failed'}, compile={'status': 'passed'},
                offline={'status': 'passed', 'suites': []})),
            ('local_bad_compile', self.offline_report(
                kind='local-ci', baseline={'status': 'passed'}, compile={'status': 'failed'},
                offline={'status': 'passed', 'suites': []})),
            ('local_bad_offline', self.offline_report(
                kind='local-ci', baseline={'status': 'passed'}, compile={'status': 'passed'},
                offline={'status': 'failed', 'suites': []})),
            ('invalid_json', f'{local_ci.REPORT_MARKER}\n```json\n{{bad\n```\n'),
        ]
        for label, body in cases:
            with self.subTest(label=label):
                verdict = local_ci.readiness(head=HEAD, tree=TREE, statuses=[], get_comment=lambda _n: None,
                                             attesters={VAL}, pr_body=body)
                self.assertFalse(verdict['covered'])

    def test_ready_cli_require_and_fail_open_modes(self):
        with tempfile.TemporaryDirectory() as directory:
            base_args = ['ready', '--head', HEAD, '--checkout', directory,
                         '--attesters', str(ROOT / local_ci.ATTESTERS), '--pr', '123']

            def api_missing(_m, path, **_k):
                if '/pulls/' in path:
                    return {'body': 'no report here'}
                return []

            with mock.patch.object(local_ci, 'git', return_value=TREE), \
                    mock.patch.object(local_ci, 'api', side_effect=api_missing), \
                    mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': '', 'GITHUB_TOKEN': 'tok'}):
                self.assertEqual(local_ci.main(base_args), 0)
                self.assertEqual(local_ci.main(base_args + ['--require']), 1)

            body = self.offline_report()

            def api_with_body(_m, path, **_k):
                if '/pulls/' in path:
                    return {'body': body}
                return []

            with mock.patch.object(local_ci, 'git', return_value=TREE), \
                    mock.patch.object(local_ci, 'api', side_effect=api_with_body), \
                    mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': '', 'GITHUB_TOKEN': 'tok'}):
                self.assertEqual(local_ci.main(base_args + ['--require']), 0)

            with mock.patch.object(local_ci, 'git', side_effect=RuntimeError('boom')), \
                    mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': ''}):
                self.assertEqual(local_ci.main(base_args), 0)
                self.assertEqual(local_ci.main(base_args + ['--require']), 1)


if __name__ == '__main__':
    unittest.main()
