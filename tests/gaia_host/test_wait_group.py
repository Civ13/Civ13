"""Offline tests for scripts/windows/host/wait_group.py (the waits deploy.bat uses)."""
import importlib.util
from pathlib import Path
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('wait_group', ROOT / 'scripts/windows/host/wait_group.py')
wait_group = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(wait_group)


def region(state, phase, action='stop', listening=False, ready=None, busy=False, error=None):
    entry = {'state': state, 'listening': listening, 'busy': busy,
             'operation': {'action': action, 'phase': phase, 'error': error}}
    if ready is not None:
        entry['world'] = {'ready': ready}
    return entry


class WaitGroupTests(unittest.TestCase):
    def test_stopped_needs_every_region_down_and_idle(self):
        self.assertTrue(wait_group.reached(region('stopped', 'done'), 'stopped'))
        self.assertTrue(wait_group.reached(region('cold', 'done'), 'stopped'))
        self.assertFalse(wait_group.reached(region('awake', 'saving', listening=True), 'stopped'))
        self.assertFalse(wait_group.reached(region('stopped', 'done', busy=True), 'stopped'))

    def test_compiled_only_after_an_update(self):
        self.assertTrue(wait_group.reached(region('stopped', 'compiled', action='update'), 'compiled'))
        self.assertFalse(wait_group.reached(region('stopped', 'compiling', action='update'), 'compiled'))
        self.assertTrue(wait_group.reached(region('stopped', 'done', action='update'), 'compiled'))
        self.assertFalse(wait_group.reached(region('stopped', 'done', action='stop'), 'compiled'))

    def test_awake_needs_a_ready_world(self):
        self.assertTrue(wait_group.reached(region('awake', 'done', 'start', True, ready=1), 'awake'))
        self.assertFalse(wait_group.reached(region('awake', 'loading', 'start', True, ready=0), 'awake'))

    def test_errors_and_failures_end_the_wait(self):
        self.assertTrue(wait_group.failed(region('stopped', 'failed')))
        self.assertEqual(wait_group.failed(region('stopped', 'compiling', error='dm exited 1')), 'dm exited 1')
        self.assertIsNone(wait_group.failed(region('awake', 'saving', listening=True, busy=True), 'stopped'))

    def test_staged_waits_for_the_build_beside_the_running_world(self):
        running = region('awake', 'done', 'start', True, ready=1)
        self.assertFalse(wait_group.reached(running, 'staged'))
        self.assertIn('no build', wait_group.failed(running, 'staged'))
        for phase in ('accepted', 'waiting for another region\'s compile', 'preparing', 'compiling'):
            building = dict(running, stage={'phase': phase})
            self.assertFalse(wait_group.reached(building, 'staged'))
            self.assertIsNone(wait_group.failed(building, 'staged'))
        self.assertTrue(wait_group.reached(dict(running, stage={'phase': 'ready'}), 'staged'))
        self.assertTrue(wait_group.reached(dict(running, stage={'phase': 'current'}), 'staged'))
        broken = dict(running, stage={'phase': 'failed', 'error': 'compile failed: 1 error'})
        self.assertEqual(wait_group.failed(broken, 'staged'), 'compile failed: 1 error')
        # A world whose own last action failed can still stage.
        old_failure = dict(region('stopped', 'failed', error='old'), stage={'phase': 'compiling'})
        self.assertIsNone(wait_group.failed(old_failure, 'staged'))
        with mock.patch.object(wait_group, 'status', return_value={'gaia': broken}):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'staged']), 1)

    def test_handed_over_counts_a_region_already_on_the_latest_build(self):
        # Its handover is refused ("no staged build"), so the last action is still its start.
        revision = 'b' * 40
        current = dict(region('awake', 'done', 'start', True, ready=1), stage={'phase': 'current', 'revision': revision})
        current['world']['revision'] = revision
        self.assertTrue(wait_group.reached(current, 'handed-over'))
        stage = {'phase': 'ready', 'revision': revision}
        refused = dict(region('awake', 'done', 'start', True, ready=1), stage=stage)
        self.assertFalse(wait_group.reached(refused, 'handed-over'))
        self.assertIn('refused', wait_group.failed(refused, 'handed-over'))
        handing = dict(region('awake', 'saving', 'handover', True, busy=True), stage=stage)
        self.assertFalse(wait_group.reached(handing, 'handed-over'))
        self.assertIsNone(wait_group.failed(handing, 'handed-over'))
        done = dict(region('awake', 'done', 'handover', True, ready=1), stage=stage)
        done['world']['revision'] = revision
        self.assertTrue(wait_group.reached(done, 'handed-over'))
        with mock.patch.object(wait_group, 'status', return_value={'gaia': done, 'railyard': current}):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'handed-over']), 0)

    def test_deploy_wait_rejects_a_completed_handover_to_an_older_revision(self):
        peer = dict(region('awake', 'done', 'handover', True, ready=1),
                    stage={'phase': 'ready', 'revision': 'b' * 40})
        peer['world']['revision'] = 'a' * 40
        args = ['--config', 'g.json', '--until', 'handed-over', '--region', 'railyard', '--timeout', '0']
        with mock.patch.object(wait_group, 'status', return_value={'railyard': peer}):
            self.assertEqual(wait_group.main(args), 1)

    def test_deploy_wait_confirms_build_after_status_recovers(self):
        unknown = {'state': 'unknown', 'busy': False, 'error': 'its status could not be read'}
        peer = dict(region('awake', 'done', 'auto-handover', True, ready=1),
                    stage={'phase': 'ready', 'revision': 'b' * 40})
        unconfirmed = dict(peer, world=None)
        peer['world']['revision'] = 'b' * 40
        with mock.patch.object(wait_group, 'status', side_effect=[{'railyard': entry} for entry in (unknown, unconfirmed, peer)]) as status, \
                mock.patch.object(wait_group.time, 'sleep'):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'handed-over']), 0)
        self.assertEqual(status.call_count, 3)

    def test_deploy_wait_allows_idle_regions_that_will_update_when_started(self):
        for state in ('stopped', 'cold', 'asleep'):
            with self.subTest(state=state):
                self.assertTrue(wait_group.reached(region(state, 'done'), 'handed-over'))
                self.assertFalse(wait_group.reached(region(state, 'saving', busy=True), 'handed-over'))

    def test_a_running_region_with_no_save_under_way_never_stops(self):
        # Its stop was refused (busy or not ready world): no lock, still listening.
        refused = region('awake', 'done', action='start', listening=True, ready=1)
        self.assertIn('not saving', wait_group.failed(refused, 'stopped'))
        self.assertIsNone(wait_group.failed(refused, 'awake'))
        gave_up = region('awake', 'failed', listening=True, error='the world reported a save error: disk full')
        self.assertEqual(wait_group.failed(gave_up, 'stopped'), 'the world reported a save error: disk full')

    def test_main_returns_on_reaching_failing_and_timing_out(self):
        done = {'gaia': region('stopped', 'done'), 'railyard': region('stopped', 'done')}
        with mock.patch.object(wait_group, 'status', return_value=done):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'stopped']), 0)
        # Down is down: a stop that failed after the world went down (force-stopped mid-save)
        # still reaches stopped; the start step checks the save.
        down = {'gaia': region('stopped', 'failed', error='save failed')}
        with mock.patch.object(wait_group, 'status', return_value=down):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'stopped']), 0)
        broken = {'gaia': region('awake', 'failed', listening=True, error='save failed'),
                  'railyard': region('stopped', 'done')}
        with mock.patch.object(wait_group, 'status', return_value=broken):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'stopped']), 1)
        # One region only (deploy.bat gaia): the others may keep running and saving nothing.
        mixed = {'gaia': region('stopped', 'done'), 'railyard': region('awake', 'done', 'start', True, ready=1)}
        with mock.patch.object(wait_group, 'status', return_value=mixed):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'stopped', '--region', 'gaia']), 0)
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'stopped', '--region', 'gaia', '--region', 'railyard']), 1)
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'stopped', '--region', 'moon']), 1)
        compile_failed = {'gaia': region('stopped', 'failed', action='update', error='compile failed')}
        with mock.patch.object(wait_group, 'status', return_value=compile_failed):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'compiled']), 1)
        saving = {'gaia': region('awake', 'saving', listening=True, busy=True)}
        with mock.patch.object(wait_group, 'status', return_value=saving), \
                mock.patch.object(wait_group.time, 'sleep'), \
                mock.patch.object(wait_group.time, 'monotonic', side_effect=[0, 0, 10]):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'stopped', '--timeout', '5']), 2)

    def test_a_group_deploy_waits_for_the_gateway_too(self):
        # Val (2026-12-06): group stages and handovers include the gateway now.
        staged = region('awake', 'done', listening=True, ready=1)
        staged['stage'] = {'phase': 'ready'}
        gateway = region('awake', 'done', listening=True, ready=1)
        gateway['kind'] = 'GATEWAY'
        regions = {'gaia': staged, 'gateway': gateway}
        with mock.patch.object(wait_group, 'status', return_value=regions):
            # A gateway with no build being staged is reported, not skipped.
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'staged']), 1)
        gateway['stage'] = {'phase': 'ready'}
        with mock.patch.object(wait_group, 'status', return_value=regions):
            self.assertEqual(wait_group.main(['--config', 'g.json', '--until', 'staged']), 0)


    def test_deploy_plan_splits_only_selected_mainland_in_persistent_groups(self):
        group = {'persistent': True, 'mainland': 'gaia', 'regions': [
            {'id': 'europe', 'kind': 'SURFACE'}, {'id': 'gateway', 'kind': 'GATEWAY'}, {'id': 'gaia', 'kind': 'SURFACE'}]}
        self.assertEqual(('gaia', ['europe']), wait_group.deploy_plan(group))
        self.assertEqual(('', ['europe']), wait_group.deploy_plan(group, ['europe']))
        self.assertEqual(('gaia', []), wait_group.deploy_plan(group, ['gaia']))
        self.assertEqual(('', ()), wait_group.deploy_plan(dict(group, persistent=False)))
        with self.assertRaisesRegex(ValueError, 'no region asia'):
            wait_group.deploy_plan(group, ['asia'])

    def apply_mainland(self, answers, kind='SURFACE'):
        group = {'persistent': True, 'mainland': 'gaia', 'regions': [{'id': 'gaia', 'kind': kind}]}
        with mock.patch.object(wait_group, 'read_deploy_config', return_value=group), \
                mock.patch.object(wait_group, 'run_shard', side_effect=answers) as shard, \
                mock.patch.object(wait_group.time, 'sleep'):
            code = wait_group.main(['--config', 'g.json', '--apply-mainland', '--region', 'gaia'])
        return code, [call.args[1:] for call in shard.call_args_list]

    def mainland_status(self, action='auto-handover', operation='automatic', phase='done',
                        busy=False, updated=False, retryable=False, error=None, world_busy=False):
        state = region('awake', phase, action, True, 1, busy, error)
        state['operation'].update(operation=operation, retryable=retryable)
        state['stage'] = {'phase': 'ready', 'revision': 'b' * 40}
        state['world'].update(clients=4, revision=('b' if updated else 'a') * 40, busy=world_busy)
        return {'regions': {'gaia': state}}

    def test_a_stopped_station_keeps_its_build_for_the_next_start(self):
        stopped = self.mainland_status(action='stop', operation='stop')
        stopped['regions']['gaia'].update(state='stopped', listening=False, world=None)
        self.assertEqual((0, [('status', 'gaia')]), self.apply_mainland([stopped], kind='STATION'))
        self.assertEqual(1, self.apply_mainland([stopped])[0], 'a main world must be running, as before')

    def test_launcher_mainland_requests_warned_manual_handover_even_with_players(self):
        current = self.mainland_status(action='start', operation='start')
        is_saving = self.mainland_status(action='start', operation='start', world_busy=True)
        accepted = {'accepted': {'gaia': {'action': 'handover', 'operation': 'manual'}}}
        finished = self.mainland_status('handover', 'manual', updated=True)
        code, calls = self.apply_mainland([is_saving, current, accepted, finished])
        self.assertEqual(code, 0)
        self.assertEqual(calls, [('status', 'gaia'), ('status', 'gaia'), ('handover', 'gaia'), ('status', 'gaia')])

    def test_launcher_mainland_can_skip_the_players_countdown(self):
        group = {'persistent': True, 'mainland': 'gaia', 'regions': [{'id': 'gaia', 'kind': 'SURFACE'}]}
        current = self.mainland_status(action='start', operation='start')
        accepted = {'accepted': {'gaia': {'action': 'handover', 'operation': 'manual'}}}
        finished = self.mainland_status('handover', 'manual', updated=True)
        with mock.patch.object(wait_group, 'read_deploy_config', return_value=group), \
                mock.patch.object(wait_group, 'run_shard', side_effect=[current, accepted, finished]) as shard, \
                mock.patch.object(wait_group.time, 'sleep'):
            code = wait_group.main(['--config', 'g.json', '--apply-mainland', '--region', 'gaia', '--skip-warning'])
        self.assertEqual(code, 0)
        handover = [call for call in shard.call_args_list if call.args[1] == 'handover']
        self.assertEqual([call.kwargs for call in handover], [{'extra': ('--skip-warning',)}])
        with self.assertRaises(SystemExit), mock.patch('sys.stderr'):
            wait_group.main(['--config', 'g.json', '--until', 'staged', '--skip-warning'])

    def test_launcher_mainland_retries_as_manual_after_concurrent_empty_handover_defers(self):
        current = self.mainland_status(action='start', operation='start')
        refused = {'refused': {'gaia': 'another action is still running: auto-handover'}}
        automatic = self.mainland_status(phase='saving', busy=True)
        deferred = self.mainland_status(phase='failed', retryable=True, error='players arrived')
        accepted = {'accepted': {'gaia': {'action': 'handover', 'operation': 'manual'}}}
        finished = self.mainland_status('handover', 'manual', updated=True)
        for intermediate in ([], [automatic]):
            with self.subTest(intermediate=intermediate):
                code, calls = self.apply_mainland([current, refused, *intermediate, deferred, accepted, finished])
                self.assertEqual(code, 0)
                self.assertEqual(calls.count(('handover', 'gaia')), 2)

    def test_launcher_mainland_accepts_completed_automatic_handover_but_not_real_failure(self):
        running = self.mainland_status(phase='saving', busy=True)
        for updated, code in ((True, 0), (False, 1)):
            with self.subTest(updated=updated):
                final = self.mainland_status(updated=updated, phase='done' if updated else 'failed',
                                            error=None if updated else 'save failed: disk full')
                self.assertEqual(self.apply_mainland([running, final]),
                                 (code, [('status', 'gaia'), ('status', 'gaia')]))

    def test_launcher_mainland_does_not_retry_an_accepted_manual_save_failure(self):
        current = self.mainland_status(action='start', operation='start')
        accepted = {'accepted': {'gaia': {'operation': 'manual'}}}
        failed = self.mainland_status('handover', 'manual', phase='failed', error='load failed')
        self.assertEqual(self.apply_mainland([current, accepted, failed]),
                         (1, [('status', 'gaia'), ('handover', 'gaia'), ('status', 'gaia')]))

    def test_mainland_active_wait_refuses_old_or_unavailable_world(self):
        revision = 'f' * 40
        entry = region('awake', 'done', action='handover', listening=True, ready=1)
        entry['stage'] = {'phase': 'ready', 'revision': revision}
        entry['world']['revision'] = 'e' * 40
        self.assertFalse(wait_group.reached(entry, 'mainland-active'))
        entry['world']['revision'] = revision
        self.assertTrue(wait_group.reached(entry, 'mainland-active'))
        entry['world']['ready'] = 0
        self.assertFalse(wait_group.reached(entry, 'mainland-active'))
        stopped = region('stopped', 'done')
        self.assertIn('must be awake', wait_group.failed(stopped, 'mainland-active'))

    def test_apply_mainland_succeeds_even_if_followup_op_replaced_operation_id(self):
        current = self.mainland_status(action='start', operation='start')
        accepted = {'accepted': {'gaia': {'operation': 'manual'}}}
        updated_other_op = self.mainland_status(action='start', operation='followup', phase='done', updated=True)
        self.assertEqual(self.apply_mainland([current, accepted, updated_other_op]),
                         (0, [('status', 'gaia'), ('handover', 'gaia'), ('status', 'gaia')]))

    def test_apply_mainland_fails_on_silent_worker_death_and_tolerates_transient_status_error(self):
        current = self.mainland_status(action='start', operation='start')
        accepted = {'accepted': {'gaia': {'operation': 'manual'}}}
        dead = self.mainland_status('handover', 'manual', phase='saving', busy=False, updated=False)
        self.assertEqual(self.apply_mainland([current, accepted, ValueError('partial json'), dead]),
                         (1, [('status', 'gaia'), ('handover', 'gaia'), ('status', 'gaia'), ('status', 'gaia')]))


if __name__ == '__main__':
    unittest.main()
