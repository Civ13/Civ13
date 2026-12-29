"""Offline tests for scripts/shard-group/group_deploy.py with a fake git, systemctl and shard_group."""
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('group_deploy', ROOT / 'scripts/shard-group/group_deploy.py')
group_deploy = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(group_deploy)

OLD, NEW = 'a' * 40, 'b' * 40


class FakeMachine:
    """Answers the commands a deploy runs; records every argv."""

    def __init__(self, dirty='', pull=0, scripts_changed=True, restart_answers=None, final_phase='done',
                 host_restart=0, submodules=0):
        self.calls = []
        self.head = OLD
        self.dirty = dirty
        self.pull_code = pull
        self.scripts_changed = scripts_changed
        self.restart_answers = restart_answers or {}
        self.final_phase = final_phase
        self.host_restart = host_restart
        self.submodules = submodules

    def __call__(self, argv, timeout):
        self.calls.append(list(argv))
        if 'status' in argv and '--porcelain' in argv:
            return 0, self.dirty
        if 'rev-parse' in argv:
            return 0, self.head + '\n'
        if 'pull' in argv:
            if self.pull_code == 0:
                self.head = NEW
            return self.pull_code, '' if self.pull_code == 0 else 'fatal: Not possible to fast-forward'
        if 'submodule' in argv:
            return self.submodules, '' if self.submodules == 0 else 'Could not resolve host'
        if 'diff' in argv:
            return (1 if self.scripts_changed else 0), ''
        if argv[-2:] == ['restart', 'civ13-tdm-host.service'] and 'systemctl' in argv[-3]:
            return self.host_restart, ''
        if 'is-active' in argv:
            return 0, 'active\n'
        if 'restart' in argv and any(arg.startswith('--region=') for arg in argv):
            region = next(arg for arg in argv if arg.startswith('--region='))[9:]
            answer = self.restart_answers.get(region, 'accept')
            if answer == 'accept':
                return 0, json.dumps({'ok': True, 'accepted': {region: {'accepted': True, 'action': 'restart',
                                                                        'operation': 'op-' + region}}, 'refused': {}})
            return 1, json.dumps({'ok': False, 'refused': {region: answer}})
        if 'status' in argv and any(arg.startswith('--region=') for arg in argv):
            region = next(arg for arg in argv if arg.startswith('--region='))[9:]
            return 0, json.dumps({'ok': True, 'regions': {region: {
                'operation': {'action': 'restart', 'operation': 'op-' + region, 'phase': self.final_phase}}}})
        raise AssertionError('unexpected command %r' % argv)


class DeployTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        base = Path(self.folder.name)
        self.source = base / 'src'
        (self.source / '.git').mkdir(parents=True)
        (self.source / 'scripts/shard-group').mkdir(parents=True)
        (self.source / 'scripts/shard-group/shard_group.py').write_text('', encoding='utf-8')
        self.root = base / 'tdm'
        self.config = base / 'tdm.json'
        self.config.write_text(json.dumps({'group': 'tdm', 'root': str(self.root), 'repository': str(self.source),
                                           'regions': [{'id': 'gateway', 'kind': 'GATEWAY', 'port': 1714},
                                                       {'id': 'barracks', 'kind': 'BARRACKS', 'port': 1716},
                                                       {'id': 'battle', 'kind': 'BATTLE', 'port': 1715}]}),
                               encoding='utf-8')

    def tearDown(self):
        self.folder.cleanup()

    def deploy(self, machine, host_unit='civ13-tdm-host.service', euid=1000):
        clock = [1000.0]
        return group_deploy.Deploy(self.config, host_unit=host_unit, run=machine, now=lambda: clock[0],
                                   sleep=lambda seconds: clock.__setitem__(0, clock[0] + seconds),
                                   python='/usr/bin/python3', euid=euid)

    def run_worker(self, deploy, deploy_id='d1'):
        group_deploy.write_json(deploy.status_file, {'id': deploy_id, 'phase': 'accepted'})
        group_deploy.write_json(deploy.lock_file, {'id': deploy_id, 'pid': os.getpid()})
        return deploy.work(deploy_id)

    def test_full_deploy_skips_gateway_and_restarts_host_when_scripts_changed(self):
        machine = FakeMachine()
        deploy = self.deploy(machine)
        self.assertEqual(0, self.run_worker(deploy))
        status = deploy.status()
        self.assertEqual('done', status['phase'])
        self.assertTrue(status['host_restarted'])
        self.assertEqual({'barracks', 'battle'}, set(status['regions']))
        self.assertFalse(status['running'])
        self.assertFalse(deploy.lock_file.exists())
        flat = [' '.join(call) for call in machine.calls]
        self.assertIn('/usr/bin/sudo -n /usr/bin/systemctl restart civ13-tdm-host.service', flat)
        self.assertFalse(any('--region=gateway' in call for call in flat))
        # Host restart comes before any region restart, and each restart uses the pulled script.
        host = flat.index('/usr/bin/sudo -n /usr/bin/systemctl restart civ13-tdm-host.service')
        first_region = next(i for i, call in enumerate(flat) if 'restart --region=' in call)
        self.assertLess(host, first_region)
        self.assertIn(str(self.source / 'scripts/shard-group/shard_group.py'), flat[first_region])

    def test_root_skips_sudo_and_unchanged_scripts_skip_host_restart(self):
        machine = FakeMachine(scripts_changed=False)
        deploy = self.deploy(machine, euid=0)
        self.assertEqual(0, self.run_worker(deploy))
        self.assertNotIn('host_restarted', deploy.status())
        self.assertFalse(any('systemctl' in ' '.join(call) for call in machine.calls))

    def test_dirty_checkout_refuses_before_pulling(self):
        machine = FakeMachine(dirty=' M code/game.dm\n')
        deploy = self.deploy(machine)
        self.assertEqual(1, self.run_worker(deploy))
        status = deploy.status()
        self.assertEqual('failed', status['phase'])
        self.assertIn('local changes', status['error'])
        self.assertFalse(any('pull' in call for call in machine.calls))
        self.assertFalse(any('--region=' in ' '.join(call) for call in machine.calls))

    def test_diverged_pull_stops_before_restarts(self):
        machine = FakeMachine(pull=1)
        deploy = self.deploy(machine)
        self.assertEqual(1, self.run_worker(deploy))
        self.assertIn('ff-only', deploy.status()['error'])
        self.assertFalse(any('--region=' in ' '.join(call) for call in machine.calls))

    def test_submodules_are_fetched_after_the_pull_and_before_any_region_restart(self):
        machine = FakeMachine()
        self.assertEqual(0, self.run_worker(self.deploy(machine)))
        self.assertFalse(any('submodule' in call for call in machine.calls), 'no .gitmodules, no command')
        (self.source / '.gitmodules').write_text('[submodule "core"]\n')
        machine = FakeMachine()
        self.assertEqual(0, self.run_worker(self.deploy(machine)))
        flat = [' '.join(call) for call in machine.calls]
        update = flat.index('git -C %s submodule update --init --recursive' % self.source)
        self.assertLess(next(i for i, call in enumerate(flat) if ' pull ' in call), update)
        self.assertLess(update, next(i for i, call in enumerate(flat) if 'restart --region=' in call))
        self.assertIn('--ignore-submodules=all', flat[0], 'a submodule behind its recorded commit is no local edit')

    def test_an_unreachable_submodule_stops_the_deploy_with_the_worlds_running(self):
        (self.source / '.gitmodules').write_text('[submodule "core"]\n')
        machine = FakeMachine(submodules=1)
        deploy = self.deploy(machine)
        self.assertEqual(1, self.run_worker(deploy))
        status = deploy.status()
        self.assertIn('no region was restarted: Could not resolve host', status['error'])
        self.assertTrue(status['host_restarted'], 'the pulled host scripts are loaded all the same')
        self.assertFalse(any('--region=' in ' '.join(call) for call in machine.calls))

    def test_failed_host_restart_stops_before_region_restarts(self):
        machine = FakeMachine(host_restart=1)
        deploy = self.deploy(machine)
        self.assertEqual(1, self.run_worker(deploy))
        self.assertIn('sudoers', deploy.status()['error'])
        self.assertFalse(any('--region=' in ' '.join(call) for call in machine.calls))

    def test_refused_region_is_reported_and_others_still_restart(self):
        machine = FakeMachine(restart_answers={'battle': 'another action is still running: update'})
        deploy = self.deploy(machine)
        self.assertEqual(1, self.run_worker(deploy))
        status = deploy.status()
        self.assertEqual('failed', status['phase'])
        self.assertEqual('done', status['regions']['barracks']['phase'])
        self.assertEqual('refused', status['regions']['battle']['phase'])
        self.assertIn('another action', status['regions']['battle']['error'])

    def test_failed_region_restart_fails_the_deploy(self):
        deploy = self.deploy(FakeMachine(final_phase='failed'))
        self.assertEqual(1, self.run_worker(deploy))
        self.assertIn('barracks', deploy.status()['error'])

    def test_restart_without_operation_id_cannot_claim_a_completed_deploy(self):
        machine = FakeMachine()

        def run(argv, timeout):
            code, output = machine(argv, timeout)
            if argv[-2:] == ['restart', '--region=battle']:
                data = json.loads(output)
                del data['accepted']['battle']['operation']
                return code, json.dumps(data)
            if argv[-2:] == ['status', '--region=battle']:
                data = json.loads(output)
                del data['regions']['battle']['operation']['operation']
                return code, json.dumps(data)
            return code, output

        deploy = self.deploy(run)
        self.assertEqual(1, self.run_worker(deploy))
        status = deploy.status()
        self.assertEqual('failed', status['phase'])
        self.assertEqual('done', status['regions']['barracks']['phase'])
        self.assertEqual('unknown', status['regions']['battle']['phase'])
        self.assertIn('operation ID', status['regions']['battle']['error'])
        self.assertFalse(any(call[-2:] == ['status', '--region=battle'] for call in machine.calls))

    def test_second_deploy_is_refused_while_one_runs(self):
        deploy = self.deploy(FakeMachine())
        group_deploy.write_json(deploy.lock_file, {'id': 'other', 'pid': os.getpid()})
        with self.assertRaises(group_deploy.Refused):
            deploy.start()

    def test_start_detaches_worker_in_its_own_session(self):
        from unittest import mock
        deploy = self.deploy(FakeMachine())
        with mock.patch.object(group_deploy.subprocess, 'Popen') as popen:
            popen.return_value.pid = os.getpid()
            answer = deploy.start(by='Val')
        self.assertTrue(answer['accepted'])
        self.assertEqual(['barracks', 'battle'], answer['regions'])
        argv, options = popen.call_args
        self.assertTrue(options['start_new_session'])
        self.assertEqual(['--host-unit', 'civ13-tdm-host.service', 'worker', answer['id']], argv[0][-4:])
        self.assertEqual(answer['id'], json.loads(deploy.lock_file.read_text())['id'])
        self.assertEqual('accepted', deploy.status()['phase'])
        with self.assertRaises(group_deploy.Refused):
            deploy.start()

    def test_dead_worker_lock_reads_as_failed(self):
        deploy = self.deploy(FakeMachine())
        group_deploy.write_json(deploy.status_file, {'id': 'x', 'phase': 'pulling'})
        group_deploy.write_json(deploy.lock_file, {'id': 'x', 'pid': 2 ** 22 + 12345})
        status = deploy.status()
        self.assertEqual('failed', status['phase'])
        self.assertFalse(status['running'])

    def test_bad_host_unit_is_refused(self):
        with self.assertRaises(group_deploy.Refused):
            self.deploy(FakeMachine(), host_unit='x; reboot')

    def test_cli_status_answers_one_json_line(self):
        from io import StringIO
        from contextlib import redirect_stdout
        out = StringIO()
        with redirect_stdout(out):
            code = group_deploy.main(['--config', str(self.config), 'status'])
        self.assertEqual(0, code)
        answer = json.loads(out.getvalue())
        self.assertTrue(answer['ok'])
        self.assertFalse(answer['deploy']['running'])

    def test_wait_for_regions_detects_killed_dead_and_superseded_operations(self):
        def run(argv, timeout):
            if argv[-1] == '--region=barracks':
                return 0, json.dumps({'ok': True, 'regions': {'barracks': {'busy': False, 'operation': {'operation': 'op-1', 'phase': 'killed'}}}})
            if argv[-1] == '--region=battle':
                return 0, json.dumps({'ok': True, 'regions': {'battle': {'busy': False, 'operation': {'operation': 'op-2', 'phase': 'saving'}}}})
            return 0, json.dumps({'ok': True, 'regions': {'other': {'busy': False, 'operation': {'operation': 'op-x', 'phase': 'done'}}}})
        deploy = self.deploy(run)
        regions = {'barracks': {'phase': 'accepted', 'operation': 'op-1'},
                   'battle': {'phase': 'accepted', 'operation': 'op-2'},
                   'other': {'phase': 'accepted', 'operation': 'op-3'}}
        result = deploy.wait_for_regions(regions)
        self.assertEqual('failed', result['barracks']['phase'])
        self.assertIn('killed', result['barracks']['error'])
        self.assertEqual('failed', result['battle']['phase'])
        self.assertIn('stopped before finishing', result['battle']['error'])
        self.assertEqual('failed', result['other']['phase'])
        self.assertIn('superseded', result['other']['error'])


class MultiHostDeployTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        base = Path(self.folder.name)
        self.source = base / 'src'
        (self.source / '.git').mkdir(parents=True)
        (self.source / 'scripts/shard-group').mkdir(parents=True)
        (self.source / 'scripts/shard-group/shard_group.py').write_text('', encoding='utf-8')
        self.root = base / 'tdm'
        self.config = base / 'tdm.json'

    def tearDown(self):
        self.folder.cleanup()

    def write_config(self, host_id=None, regions=None):
        data = {
            'group': 'tdm',
            'root': str(self.root),
            'repository': str(self.source),
            'hosts': {
                'box1': {'primary': True, 'public_host': 'box1.example'},
                'box2': {'public_host': 'box2.example'},
            },
            'regions': regions if regions is not None else [
                {'id': 'gateway', 'kind': 'GATEWAY', 'port': 1714},
                {'id': 'barracks', 'kind': 'BARRACKS', 'port': 1716},
                {'id': 'battle', 'kind': 'BATTLE', 'port': 1715, 'host': 'box2'},
            ],
        }
        if host_id is not None:
            data['host_id'] = host_id
        self.config.write_text(json.dumps(data), encoding='utf-8')

    def deploy(self, machine, host_unit='civ13-tdm-host.service'):
        clock = [1000.0]
        return group_deploy.Deploy(self.config, host_unit=host_unit, run=machine, now=lambda: clock[0],
                                   sleep=lambda seconds: clock.__setitem__(0, clock[0] + seconds),
                                   python='/usr/bin/python3', euid=1000)

    def run_worker(self, deploy, deploy_id='d1'):
        group_deploy.write_json(deploy.status_file, {'id': deploy_id, 'phase': 'accepted'})
        group_deploy.write_json(deploy.lock_file, {'id': deploy_id, 'pid': os.getpid()})
        return deploy.work(deploy_id)

    def test_single_host_omits_host_and_remote_hosts(self):
        self.config.write_text(json.dumps({
            'group': 'tdm', 'root': str(self.root), 'repository': str(self.source),
            'regions': [{'id': 'barracks', 'kind': 'BARRACKS', 'port': 1716}],
        }), encoding='utf-8')
        from unittest import mock
        deploy = self.deploy(FakeMachine())
        with mock.patch.object(group_deploy.subprocess, 'Popen') as popen:
            popen.return_value.pid = os.getpid()
            answer = deploy.start()
        self.assertNotIn('host', answer)
        self.assertNotIn('remote_hosts', answer)
        self.assertNotIn('host', deploy.status())
        self.assertNotIn('remote_hosts', deploy.status())

    def test_multi_host_deploys_only_local_regions_and_reports_remote_hosts(self):
        from unittest import mock
        self.write_config(host_id='box1')
        machine = FakeMachine()
        deploy = self.deploy(machine)
        with mock.patch.object(group_deploy.subprocess, 'Popen') as popen:
            popen.return_value.pid = os.getpid()
            answer = deploy.start()
        self.assertEqual(['barracks'], answer['regions'])
        self.assertEqual('box1', answer['host'])
        self.assertEqual({'box2': ['battle']}, answer['remote_hosts'])
        self.assertEqual(0, deploy.work(answer['id']))
        status = deploy.status()
        self.assertEqual('done', status['phase'])
        self.assertEqual('box1', status['host'])
        self.assertEqual({'box2': ['battle']}, status['remote_hosts'])
        self.assertEqual({'barracks'}, set(status['regions']))
        flat = [' '.join(call) for call in machine.calls]
        self.assertTrue(any('--region=barracks' in call for call in flat))
        self.assertFalse(any('--region=battle' in call for call in flat))
        self.assertFalse(any('--region=gateway' in call for call in flat))

    def test_civ13_host_id_overrides_config_host_id(self):
        from unittest import mock
        self.write_config(host_id='box1')
        machine = FakeMachine()
        with mock.patch.dict(os.environ, {'CIV13_HOST_ID': 'box2'}):
            deploy = self.deploy(machine)
            self.assertEqual(0, self.run_worker(deploy))
            status = deploy.status()
        self.assertEqual('done', status['phase'])
        self.assertEqual('box2', status['host'])
        self.assertEqual({'box1': ['barracks']}, status['remote_hosts'])
        self.assertEqual({'battle'}, set(status['regions']))
        flat = [' '.join(call) for call in machine.calls]
        self.assertTrue(any('--region=battle' in call for call in flat))
        self.assertFalse(any('--region=barracks' in call for call in flat))

    def test_remote_only_host_pulls_restarts_host_unit_and_finishes_done(self):
        from unittest import mock
        self.write_config(host_id='box1', regions=[
            {'id': 'gateway', 'kind': 'GATEWAY', 'port': 1714},
            {'id': 'barracks', 'kind': 'BARRACKS', 'port': 1716, 'host': 'box2'},
            {'id': 'battle', 'kind': 'BATTLE', 'port': 1715, 'host': 'box2'},
        ])
        (self.source / '.gitmodules').write_text('[submodule "core"]\n', encoding='utf-8')
        machine = FakeMachine()
        deploy = self.deploy(machine)
        with mock.patch.object(group_deploy.subprocess, 'Popen') as popen:
            popen.return_value.pid = os.getpid()
            answer = deploy.start()
        self.assertEqual([], answer['regions'])
        self.assertEqual({'box2': ['barracks', 'battle']}, answer['remote_hosts'])
        self.assertEqual(0, deploy.work(answer['id']))
        status = deploy.status()
        self.assertEqual('done', status['phase'])
        self.assertEqual({}, status['regions'])
        self.assertTrue(status['host_restarted'])
        self.assertEqual('box1', status['host'])
        self.assertEqual({'box2': ['barracks', 'battle']}, status['remote_hosts'])
        flat = [' '.join(call) for call in machine.calls]
        self.assertTrue(any(' pull ' in call for call in flat))
        self.assertTrue(any('submodule update' in call for call in flat))
        self.assertIn('/usr/bin/sudo -n /usr/bin/systemctl restart civ13-tdm-host.service', flat)
        self.assertFalse(any('--region=' in call for call in flat))


class DeployR2GateTests(unittest.TestCase):
    setUp = DeployTests.setUp
    tearDown = DeployTests.tearDown
    deploy = DeployTests.deploy
    run_worker = DeployTests.run_worker

    def _write_r2_cfg(self, **extra):
        cfg = {
            'group': 'tdm',
            'root': str(self.root),
            'repository': str(self.source),
            'regions': [
                {'id': 'gateway', 'kind': 'GATEWAY', 'port': 1714},
                {'id': 'barracks', 'kind': 'BARRACKS', 'port': 1716},
            ],
        }
        cfg.update(extra)
        self.config.write_text(json.dumps(cfg), encoding='utf-8')

    def test_deploy_blocks_region_restarts_when_r2_publish_fails(self):
        from unittest import mock
        sys.path.insert(0, str(ROOT / 'scripts/gaia-host'))
        import asset_packs

        out_dir = Path(self.folder.name) / 'packed-assets'
        self._write_r2_cfg(
            asset_pack_out_dir=str(out_dir),
            asset_pack_base_url='https://assets.example.com/tdm',
            asset_pack_r2={
                'enabled': True,
                'prefix': 'tdm',
                'credentials_file': '/etc/civ13/r2.env',
                'max_gib': 8.5,
                'keep_generations': 3,
            },
        )
        machine = FakeMachine()
        deploy = self.deploy(machine)
        with mock.patch.object(
            asset_packs,
            'build_and_sync_packs',
            side_effect=asset_packs.AssetPackError('R2 publish failed: HTTP 503'),
        ):
            rc = self.run_worker(deploy)
        self.assertEqual(rc, 1)
        status = deploy.status()
        self.assertEqual(status['phase'], 'failed')
        self.assertIn('R2 publish failed', status['error'])
        flat = [' '.join(call) for call in machine.calls]
        self.assertFalse(any('--region=' in call for call in flat), 'no live region may restart when R2 publish fails')

    def test_deploy_forwards_r2_config_and_syncs_region_manifests(self):
        from unittest import mock
        sys.path.insert(0, str(ROOT / 'scripts/gaia-host'))
        import asset_packs

        out_dir = Path(self.folder.name) / 'packed-assets'
        r2_cfg = {
            'enabled': True,
            'prefix': 'tdm',
            'credentials_file': '/etc/civ13/r2.env',
            'max_gib': 8.5,
            'keep_generations': 3,
        }
        self._write_r2_cfg(
            asset_pack_out_dir=str(out_dir),
            asset_pack_base_url='https://assets.example.com/tdm',
            asset_pack_r2=r2_cfg,
        )
        (self.root / 'barracks/data').mkdir(parents=True, exist_ok=True)
        captured = {}

        def fake_build(repo, out, **kwargs):
            captured['kwargs'] = kwargs
            Path(out).mkdir(parents=True, exist_ok=True)
            manifest = Path(out) / 'manifest.json'
            manifest.write_text('{"schema": 1, "generation": "r2-ok"}\n', encoding='utf-8')
            dest = Path(repo) / kwargs['manifest_dest']
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_text('{"schema": 1, "generation": "r2-ok"}\n', encoding='utf-8')
            return {'ok': True, 'manifest_out': str(manifest), 'manifest_dest': str(dest), 'warnings': []}

        machine = FakeMachine()
        deploy = self.deploy(machine)
        with mock.patch.object(asset_packs, 'build_and_sync_packs', side_effect=fake_build):
            rc = self.run_worker(deploy)
        self.assertEqual(rc, 0)
        self.assertEqual(captured['kwargs']['r2_config'], r2_cfg)
        self.assertEqual(captured['kwargs']['default_game'], 'civ13')
        region_manifest = self.root / 'barracks/data/assets/manifest.json'
        self.assertTrue(region_manifest.is_file())
        self.assertEqual(json.loads(region_manifest.read_text(encoding='utf-8'))['generation'], 'r2-ok')


if __name__ == '__main__':
    unittest.main()
