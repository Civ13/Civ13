"""Offline tests for the GATEWAY region kind in scripts/shard-group (shard_group.py, group_ports.py):
an always-up world on the front door's port that hosts no play and sends players on."""
import io
import json
from pathlib import Path
import sys
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_shard_group as base  # noqa: E402

shard_group, NEWER = base.shard_group, base.NEWER


class GatewayTests(unittest.TestCase):
    setUp = base.ShardGroupTests.setUp
    tearDown = base.ShardGroupTests.tearDown
    write_group = base.ShardGroupTests.write_group
    refuse_config = base.ShardGroupTests.refuse_config
    host = base.ShardGroupTests.host

    def gateway_group(self):
        self.group['relay_port'] = 1740
        self.group['regions'][1].update(id='door', name='Gateway', kind='GATEWAY', map='maps/small/tiny.dmm')
        return self.write_group()

    def test_config_rules(self):
        self.refuse_config('GATEWAY region sends players on through the routing relay', region_kind='GATEWAY')
        self.refuse_config('mainland cannot be a GATEWAY', relay_port=1740, mainland='deep', region_kind='GATEWAY')
        self.refuse_config('start region cannot be a GATEWAY', relay_port=1740, start_region='deep', region_kind='GATEWAY')
        self.group['regions'][0]['kind'] = 'GATEWAY'
        self.refuse_config('at most one GATEWAY', relay_port=1740, mainland='deep', region_kind='GATEWAY')
        self.group['regions'][0]['kind'] = 'SURFACE'
        group = self.gateway_group()
        self.assertEqual('gaia', group['gate'], 'a gateway becomes the front door only through set-gate')
        shard_group.setup(group, self.machine)
        settings = json.loads((self.base / 'regions' / 'door' / 'config' / 'shard_region.json').read_text())
        self.assertEqual(0, settings['save_minutes'], 'a gateway never saves')
        self.assertEqual(15, json.loads((self.base / 'regions' / 'gaia' / 'config' / 'shard_region.json').read_text())['save_minutes'])

    def test_round_never_saves(self):
        path = self.base / 'config.txt'
        path.write_text('ALLOWED_GAMEMODES PERSISTENCE\n')
        shard_group.region_mode_config({'persistent': True}, {'kind': 'GATEWAY'}, path)
        self.assertEqual(['ALLOWED_GAMEMODES ALL', 'SKIP_PERSISTENCE_SAVING'], path.read_text().splitlines())

    def test_gateway_never_sleeps(self):
        group = self.gateway_group()
        shard_group.setup(group, self.machine)
        self.assertFalse(self.host(group, 'door').may_sleep())
        self.assertFalse(self.host(group, 'gaia').may_sleep(), 'the mainland never sleeps either')
        self.assertEqual('start-current', self.host(group, 'door').automatic_start_action(), 'a crashed gateway comes back at once')

    def tutorial_group(self):
        self.group['regions'][1].update(id='door', name='Tutorial', kind='TUTORIAL', map='maps/small/tiny.dmm')
        return self.write_group()

    def test_tutorial_stays_up_and_restarts_onto_updates_when_empty(self):
        # Val (2026-11-21): the tutorial stays current and available while the lands are down.
        group = self.tutorial_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'door')
        self.assertFalse(host.may_sleep())
        self.assertEqual('start-current', host.automatic_start_action())
        host.log = lambda values: None
        base.stamp_build(host, base.REVISION)
        self.machine.revision = NEWER
        self.machine.up = {1721}
        base.live_mainland(group, self.machine, NEWER)
        host.work('stage', host.request_stage()['operation'])
        self.assertTrue(group['persistent'])
        self.assertEqual(30, host.update_unsaved_while_empty())
        self.assertEqual('restart', host.read_state()['action'])

    def test_tutorial_handover_restarts_without_a_standby_and_waits_for_players(self):
        group = self.tutorial_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'door')
        host.log = lambda values: None
        base.stamp_build(host, base.REVISION)
        self.machine.revision = NEWER
        self.machine.up = {1721}
        base.live_mainland(group, self.machine, NEWER)
        self.machine.pids_by_port = {1721: 100}
        host.work('stage', host.request_stage()['operation'])
        clients = [2]
        self.machine.query = lambda port, token, action='status', operation=None, session=None, extra=None: {
            'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32, 'clients': clients[0], 'persistence_mode': 0, 'revision': self.machine.live_revisions.get(port)}
        with self.assertRaisesRegex(RuntimeError, 'players are in the tutorial'):
            host.do_handover('x', automatic=True)
        clients[0] = 0
        start = self.machine.start_task

        def start_task(name, dmb='region.dmb'):
            self.machine.up.add(1721)
            return start(name, dmb)
        self.machine.start_task = start_task
        host.precheck_handover()
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(('done', NEWER), (host.read_state()['phase'], host.built_revision()))
        self.assertFalse([argv for argv, _ in self.machine.calls if argv[0] == 'standby'])

    def restarting(self, kind='TUTORIAL', minutes=121, **status):
        """A world of kind that does not save, with two players on it and an update built beside it."""
        self.group['regions'][1].update(id='door', name='Door', kind='TUTORIAL', map='maps/small/tiny.dmm')
        group = self.write_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'door')
        host.log = lambda values: None
        base.stamp_build(host, base.REVISION)
        self.machine.revision = NEWER
        self.machine.up = {1721}
        base.live_mainland(group, self.machine, NEWER)
        host.work('stage', host.request_stage()['operation'])
        self.machine.clock += minutes * 60
        self.world = dict({'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32, 'clients': 2, 'persistence_mode': 0,
                           'planned_notice': 1, 'shutdown_in': None, 'gamestate': 3}, **status)
        self.asked = []

        def query(port, token, action='status', operation=None, session=None, extra=None):
            if action == 'planned_notice':
                self.asked.append(int(extra['seconds']))
                self.world['shutdown_in'] = int(extra['seconds'])
                return dict(self.world, notice='started')
            answer = self.world if port == host.config['port'] else dict(self.world, ready=True)
            return dict(answer, revision=self.machine.live_revisions.get(port))
        self.machine.query = query
        host.request = mock.Mock(return_value={'accepted': True})
        if kind != 'TUTORIAL':
            entry = dict(next(r for r in group['regions'] if r['id'] == 'door'), kind=kind)
            host.restarting_region = lambda group: entry
        return host

    def test_players_are_warned_before_a_world_that_does_not_save_restarts_onto_an_update(self):
        # Val (2026-12-29): "servers don't wait to be emptied before updating"; "Warn, then restart them".
        host = self.restarting()
        host.watch_step(None)
        self.assertEqual([host.shutdown_warning()], self.asked)
        host.request.assert_not_called()
        self.machine.clock += host.shutdown_warning() - 10
        self.assertEqual((None, 10), host.watch_step(None))
        host.request.assert_not_called()
        self.machine.clock += 10
        host.watch_step(None)
        host.request.assert_called_once_with('restart')
        self.assertEqual(1, len(self.asked), 'warned once')

    def test_an_admin_calls_off_a_restart_with_players_online(self):
        host = self.restarting()
        host.watch_step(None)
        self.world['shutdown_in'] = None
        for _ in range(12):
            self.machine.clock += 30
            host.watch_step(None)
        self.assertEqual(1, len(self.asked), 'that build waits until the world is empty')
        host.request.assert_not_called()

    def test_a_round_server_updates_with_players_online_between_rounds(self):
        host = self.restarting('ROUNDS')
        self.assertEqual((None, 10), host.watch_step(None), 'a round is being played')
        self.assertEqual([], self.asked)
        self.world.update(gamestate=4, ready=False)
        host.watch_step(None)
        self.assertEqual([20], self.asked)
        # The round's own reboot came first: the new lobby is warned again, then restarted.
        self.world.update(gamestate=1, session='c' * 32, shutdown_in=None)
        self.machine.clock += 20
        host.watch_step(None)
        self.assertEqual([20, 20], self.asked)
        self.machine.clock += 20
        host.watch_step(None)
        host.request.assert_called_once_with('restart')

    def test_an_empty_round_server_updates_from_its_lobby(self):
        # Deep Crew and Sol Zero: with nobody on, the lobby never reads as ready (2026-12-29).
        host = self.restarting('ROUNDS', minutes=1, clients=0, ready=False)
        host.watch_step(None)
        host.request.assert_not_called()  # a round (3) that is not ready is still starting
        self.world['gamestate'] = 1
        host.watch_step(None)
        host.request.assert_called_once_with('restart')
        self.assertEqual([], self.asked, 'nobody to warn')

    def test_an_empty_round_server_too_old_to_tell_its_round_updates_after_hours(self):
        for minutes, updates in ((119, False), (121, True)):
            with self.subTest(minutes):
                self.tearDown()
                self.setUp()
                host = self.restarting('ROUNDS', minutes=minutes, clients=0, ready=False)
                del self.world['gamestate']
                host.watch_step(None)
                self.assertEqual(updates, host.request.called)

    def test_an_empty_world_that_is_still_starting_is_left_alone(self):
        host = self.restarting(clients=0, ready=False, gamestate=1)
        host.watch_step(None)
        host.request.assert_not_called()

    def test_a_world_with_its_own_records_warns_its_players_itself(self):
        host = self.restarting('OUTBREAK', own_records='kept')
        host.watch_step(None)
        self.assertEqual([], self.asked)
        host.request.assert_called_once_with('restart')

    def test_what_holds_back_a_restart_with_players_online(self):
        for name, minutes, status, group in (('too soon', 119, {}, {}), ('cannot warn', 121, {'planned_notice': None}, {}),
                                             ('off', 121, {}, {'occupied_update_minutes': 0}),
                                             ('no warning', 121, {}, {'shutdown_warning_seconds': 0})):
            with self.subTest(name):
                self.tearDown()
                self.setUp()
                self.group.update(group)
                host = self.restarting(minutes=minutes, **status)
                for _ in range(2):
                    host.watch_step(None)
                    self.machine.clock += 1
                self.assertEqual([], self.asked)
                host.request.assert_not_called()

    def test_mainland_never_sleeps(self):
        # Val (2026-11-21): Gaia is the mainland, so it never sleeps; other lands still do.
        group = self.write_group()
        shard_group.setup(group, self.machine)
        other = group['regions'][1]['id']
        self.assertFalse(self.host(group, 'gaia').may_sleep())
        self.assertTrue(self.host(group, other).may_sleep())
        host = self.host(group, 'gaia')
        host.log = lambda values: None
        self.machine.up = {group['regions'][0]['port']}
        idle, _ = host.watch_step(None)
        for _ in range(4):
            self.machine.clock += 15 * 60
            idle, _ = host.watch_step(idle)
        self.assertFalse(host.frozen(), 'an idle mainland is never frozen')

    def test_tutorial_update_restarts_on_its_own_port_without_a_standby(self):
        group = self.tutorial_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'door')
        host.log = lambda values: None
        base.stamp_build(host, base.REVISION)
        self.machine.revision = NEWER
        self.machine.up = {1721}
        base.live_mainland(group, self.machine, NEWER)
        self.machine.pids_by_port = {1721: 100}
        start = self.machine.start_task

        def start_task(name, dmb='region.dmb'):
            self.machine.up.add(1721)
            return start(name, dmb)
        self.machine.start_task = start_task
        # Its round never saves (persistence_mode 0), so stopping it ends it.
        self.machine.query = lambda port, token, action='status', operation=None, session=None, extra=None: {
            'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32, 'clients': 0, 'persistence_mode': 0, 'revision': self.machine.live_revisions.get(port)}
        host.work('stage', host.request_stage()['operation'])
        self.assertTrue(host.update_pending(), host.read_json(host.stage_file))
        host.precheck_handover()  # no standby port or second world's memory needed
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual(('done', NEWER), (state['phase'], host.built_revision()), state)
        commands = [argv for argv, _ in self.machine.calls]
        self.assertFalse([argv for argv in commands if argv[0] == 'standby'], 'never a standby that rebinds the port')
        self.assertEqual('start', commands[-1][0])
        self.assertIn(1721, self.machine.up)

    def test_an_empty_gateway_stages_and_restarts_onto_updates_on_its_port(self):
        # Val (2026-12-06): the gateway updates like the tutorial: built beside it, then a
        # restart in place on its own port once it is empty. Never a standby handover.
        group = self.gateway_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'door')
        host.log = lambda values: None
        base.stamp_build(host, base.REVISION)
        self.machine.revision = NEWER
        self.machine.up = {1721}
        base.live_mainland(group, self.machine, NEWER)
        self.assertTrue(host.stage_if_behind(), 'the gateway builds the update beside itself')
        host.work('stage', (host.read_json(host.stage_file) or {})['operation'])
        self.assertEqual(NEWER, host.staged_revision())
        self.assertTrue(host.update_pending())
        self.assertEqual(30, host.update_unsaved_while_empty())
        self.assertEqual('restart', host.read_state().get('action'), 'a plain restart on its own port')
        self.assertIsNone(self.host(group, 'gaia').update_unsaved_while_empty(), 'saving lands still hand over')

    def test_an_empty_restart_installs_the_staged_build_without_compiling(self):
        # The TDM front door was shut for 35 seconds while a restart compiled a revision
        # newer than the staged build (2026-11-21): an always-up world installs what is staged.
        group = self.tutorial_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'door')
        host.log = lambda values: None
        base.stamp_build(host, base.REVISION)
        self.machine.revision = NEWER
        self.machine.up = {1721}
        base.live_mainland(group, self.machine, NEWER)
        self.machine.pids_by_port = {1721: 100}
        start = self.machine.start_task

        def start_task(name, dmb='region.dmb'):
            self.machine.up.add(1721)
            return start(name, dmb)
        self.machine.start_task = start_task
        self.machine.query = lambda port, token, action='status', operation=None, session=None, extra=None: {
            'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32, 'clients': 0, 'persistence_mode': 0, 'revision': self.machine.live_revisions.get(port)}
        host.work('stage', host.request_stage()['operation'])
        self.assertTrue(host.update_pending())
        self.machine.revision = 'f' * 40  # master moved on after the stage
        self.machine.calls.clear()
        host.work('restart', host.request('restart')['operation'])
        state = host.read_state()
        self.assertEqual(('done', NEWER), (state['phase'], host.built_revision()), state)
        commands = [argv for argv, _ in self.machine.calls]
        self.assertFalse([argv for argv in commands if argv[0] == 'DreamMaker'], 'no compile with the port closed')
        self.assertEqual('start', commands[-1][0])

    def test_group_wide_restart_and_update_include_the_gateway(self):
        group = self.gateway_group()
        shard_group.setup(group, self.machine)
        requested = []

        def request(host, action, skip_warning=False):
            requested.append((host.config['region'], action))
            return {'accepted': True, 'action': action}

        def request_stage(host, urgent=False):
            requested.append((host.config['region'], 'stage'))
            return {'accepted': True, 'action': 'stage'}

        def run(*argv):
            requested.clear()
            out = io.StringIO()
            with mock.patch.object(shard_group.RegionHost, 'request', request), \
                    mock.patch.object(shard_group.RegionHost, 'request_stage', request_stage), \
                    mock.patch.object(shard_group, 'ensure_coordinator', return_value=False), \
                    mock.patch('sys.stdout', out):
                shard_group.main(['--config', str(self.path)] + list(argv))
            return json.loads(out.getvalue())

        for action in ('restart', 'handover', 'stage', 'update'):
            result = run(action)
            self.assertNotIn('door', result.get('refused') or {}, action)
            self.assertEqual({('gaia', action), ('door', action)}, set(requested), action)
        run('restart', '--region', 'door')
        self.assertEqual([('door', 'start')], requested, 'naming a stopped gateway starts it')
        with mock.patch.object(shard_group.RegionPlatform, 'listening', lambda _self, port: port == group['regions'][1]['port']):
            run('restart', '--region', 'door')
        self.assertEqual([('door', 'restart')], requested, 'naming a running gateway restarts it')

    def test_add_gateway_plans_then_adds_sets_up_and_starts_it(self):
        self.group['relay_port'] = 1740
        self.group['regions'][0]['port'] = 1714
        self.group['live'] = True
        self.machine.up = {1714}  # Gaia plays on the front door meanwhile
        group = self.write_group()
        answer = shard_group.add_gateway(group, platform=self.machine)
        self.assertFalse(answer['accepted'])
        plan = answer['plan']
        self.assertEqual(('gateway', 'gaia'), (plan['region'], plan['gate']))
        self.assertNotIn(plan['port'], (1714, 1721, 1740, 1741))
        self.assertNotIn('gateway', [r['id'] for r in json.loads(self.path.read_text())['regions']], 'a plan changes nothing')
        answer = shard_group.add_gateway(group, apply=True, platform=self.machine)
        self.assertTrue(answer['accepted'])
        written = json.loads(self.path.read_text())['regions'][-1]
        self.assertEqual(('gateway', 'GATEWAY', 'maps/special/gateway.dmm', plan['port']),
                         (written['id'], written['kind'], written['map'], written['port']))
        self.assertTrue((self.base / 'regions' / 'gateway' / '.git').exists())
        self.assertEqual(['--worker', 'start', answer['start']['operation']], self.machine.detached[-1][-3:])
        self.assertEqual('set-gate --region gateway --apply', answer['next'])
        again = shard_group.add_gateway(shard_group.load_group(self.path), platform=self.machine)
        self.assertTrue(again['plan']['already'])
        self.assertEqual('set-gate --region gateway --apply', again['next'])

    def test_add_gateway_with_the_group_stopped_only_sets_it_up(self):
        self.group['relay_port'] = 1740
        self.group['regions'][0]['port'] = 1714
        self.group['live'] = True
        group = self.write_group()
        answer = shard_group.add_gateway(group, apply=True, platform=self.machine)
        self.assertTrue(answer['accepted'] and answer['plan']['offline'])
        self.assertIsNone(answer['start'], 'nothing is launched while the group is down')
        self.assertFalse(self.machine.detached)
        self.assertTrue((self.base / 'regions' / 'gateway' / '.git').exists())
        self.assertEqual('set-gate --region gateway --apply', answer['next'])
        group = shard_group.load_group(self.path)
        plan = shard_group.group_ports.plan_gate(shard_group, group, 'gateway', platform=self.machine)
        self.assertFalse(plan['problems'], plan['problems'])
        port = answer['plan']['port']
        self.assertEqual({'gateway': [port, 1714], 'gaia': [1714, port]}, {k: v['port'] for k, v in plan['changes'].items()})
        self.assertFalse(plan['regions']['gateway']['start'], 'the whole group is down: nothing is started')

    def test_add_regions_adds_the_missing_earth_regions_stopped(self):
        self.group['regions'][0]['map'] = shard_group.EARTH_MAINLAND_MAP
        self.group['regions'][1].update(id='europe', name='Europe', kind='SURFACE', map='maps/nomads/nomads_earth_europe.dmm')
        self.group['live'] = True
        self.machine.up = {1749}  # someone else listens on the Mediterranean's usual port
        group = self.write_group()
        answer = shard_group.add_regions(group, platform=self.machine)
        self.assertFalse(answer['accepted'])
        ids = [r['id'] for r in answer['plan']['regions']]
        self.assertNotIn('europe', ids, 'a region already in the group is never added again')
        self.assertIn('mediterranean', ids)
        self.assertIn('atlantic', ids)
        ports = {r['id']: r['port'] for r in answer['plan']['regions']}
        self.assertEqual(1750, ports['atlantic'], 'the usual port when it is free')
        self.assertNotEqual(1749, ports['mediterranean'], 'another port when the usual one is taken')
        self.assertEqual(len(ports), len(set(ports.values()) - {1720, 1721}))
        self.assertFalse(answer['plan']['problems'], answer['plan']['problems'])
        self.assertEqual(2, len(json.loads(self.path.read_text())['regions']), 'a plan changes nothing')
        answer = shard_group.add_regions(group, apply=True, platform=self.machine)
        self.assertTrue(answer['accepted'])
        written = {r['id']: r for r in json.loads(self.path.read_text())['regions']}
        self.assertEqual(('OCEANIC', 'maps/nomads/nomads_ocean_pacific.dmm'), (written['pacific']['kind'], written['pacific']['map']))
        self.assertTrue((self.base / 'regions' / 'mediterranean' / '.git').exists())
        self.assertFalse(self.machine.detached, 'nothing is started')
        again = shard_group.add_regions(shard_group.load_group(self.path), platform=self.machine)
        self.assertTrue(again['plan']['already'])
        self.assertFalse(again['plan']['regions'])
        # The four slots for lands across the sea come too, stopped, on their usual ports.
        slots = {r: written[r] for r in ('far1', 'far2', 'far3', 'far4')}
        self.assertEqual({'EXPEDITION'}, {r['kind'] for r in slots.values()})
        self.assertEqual({shard_group.EXPEDITION_SLOT_MAP}, {r['map'] for r in slots.values()})
        self.assertEqual([1811, 1812, 1813, 1814], [slots[r]['port'] for r in sorted(slots)])
        self.assertEqual([1831, 1832, 1833, 1834], [slots[r]['transfer_port'] for r in sorted(slots)])

    def test_the_host_adds_a_slot_whenever_the_coordinator_asks(self):
        # Val (2026-11-22): how many lands and faction islands exist or run is never capped.
        self.group['transfers'] = True
        self.group['regions'][1].update(id='far1', name='Far Land 1', kind='EXPEDITION', map=shard_group.EXPEDITION_SLOT_MAP)
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.assertIsNone(shard_group.grow_expeditions(group, self.machine), 'nothing asked, nothing added')
        wish = shard_group.expedition_slots.slots_dir(group) / 'grow' / 'request.json'
        wish.parent.mkdir(parents=True)
        wish.write_text('{"at": 1, "slots": 1}')
        launched = []
        shard_group.serve_expeditions(group, start=lambda argv, cwd, log: launched.append(argv), platform=self.machine)
        self.assertIn('expedition-grow', launched[0], 'the host pass hands it to a worker')
        answer = shard_group.grow_expeditions(group, self.machine)
        self.assertEqual('far2', answer['region'])
        self.assertFalse(wish.exists())
        written = {r['id']: r for r in json.loads(self.path.read_text())['regions']}
        self.assertEqual(('EXPEDITION', shard_group.EXPEDITION_SLOT_MAP), (written['far2']['kind'], written['far2']['map']))
        ports = [p for r in written.values() for p in (r.get('port'), r.get('transfer_port')) if p]
        self.assertEqual(len(ports), len(set(ports)), 'its ports are its own')
        self.assertNotIn(1714, (written['far2']['port'], written['far2'].get('transfer_port')))
        self.assertTrue((self.base / 'regions' / 'far2' / '.git').exists())
        self.assertFalse(self.machine.detached, 'nothing is started')
        self.assertEqual(('far3', 'Far Land 3'), shard_group.next_expedition_slot(shard_group.load_group(self.path)))

    def test_slots_do_not_count_against_the_region_cap(self):
        core = [{'id': 'r%d' % n, 'name': 'R%d' % n, 'kind': 'SURFACE', 'port': 1800 + n, 'map': 'maps/a.dmm'} for n in range(32)]
        slots = [{'id': 'far%d' % n, 'name': 'Far %d' % n, 'kind': 'EXPEDITION', 'port': 2000 + n, 'map': shard_group.EXPEDITION_SLOT_MAP}
                 for n in range(1, 41)]
        self.group['regions'] = core + slots
        self.group['mainland'] = 'r0'
        self.write_group()

    def test_add_regions_only_for_earth(self):
        with self.assertRaisesRegex(shard_group.Refused, 'does not host Earth'):
            shard_group.add_regions(self.write_group(), platform=self.machine)

    def test_a_group_holds_up_to_32_regions(self):
        regions = [{'id': 'r%d' % n, 'name': 'R%d' % n, 'kind': 'SURFACE', 'port': 1800 + n, 'map': 'maps/a.dmm'} for n in range(33)]
        self.group['regions'] = regions[:32]
        self.group['mainland'] = 'r0'
        self.write_group()
        self.group['regions'] = regions
        with self.assertRaisesRegex(ValueError, '1 to 32 regions'):
            self.write_group()
        # The worlds (the shared core's region directory) and the launcher (LocalHosting.MaxRegions) take as many.
        root = Path(__file__).resolve().parents[2]
        self.assertIn('#define REGION_MAX_REGIONS %d' % shard_group.MAX_REGIONS,
                      (root / 'core/core/modules/regions/region_directory.dm').read_text(encoding='utf-8'))
        self.assertIn('public const int MaxRegions = %d;' % shard_group.MAX_REGIONS,
                      (root / 'tools/launcher/native/LocalHosting.cs').read_text(encoding='utf-8'))

    def test_add_gateway_needs_the_relay(self):
        with self.assertRaisesRegex(shard_group.Refused, 'routing relay'):
            shard_group.add_gateway(self.write_group(), platform=self.machine)

    def test_set_gate_waits_for_a_running_gateway(self):
        group = self.gateway_group()
        self.machine.up = {1720}  # Gaia plays on the front door
        plan = shard_group.group_ports.plan_gate(shard_group, group, 'door', platform=self.machine)
        self.assertTrue(any('not running' in problem for problem in plan['problems']), plan['problems'])
        self.machine.up = {1720, 1721}
        plan = shard_group.group_ports.plan_gate(shard_group, group, 'door', platform=self.machine)
        self.assertFalse(any('not running' in problem for problem in plan['problems']), plan['problems'])
        self.assertEqual({'door': {'port': [1721, 1720]}, 'gaia': {'port': [1720, 1721]}},
                         {k: {'port': v['port']} for k, v in plan['changes'].items()})



class StatusHubTests(unittest.TestCase):
    def test_status_reports_the_real_hub_visibility(self):
        # The status topic read a global nothing ever set, so every world (the
        # gateway too) reported hub=0 while listed (2026-11-21).
        root = Path(__file__).resolve().parents[2]
        core = (root / 'core' / 'core' / 'modules' / 'host' / 'world_topic.dm').read_text(encoding='utf-8')
        self.assertIn('"hub" = world.visibility ? 1 : 0', core)
        topic = (root / 'code' / 'datums' / 'world_topic.dm').read_text(encoding='utf-8')
        self.assertNotIn('out["hub"]', topic)
        self.assertNotIn('hub_visibility', topic)

    def test_status_keeps_the_fields_the_launcher_and_bot_read(self):
        root = Path(__file__).resolve().parents[2]
        topic = (root / 'code' / 'datums' / 'world_topic.dm').read_text(encoding='utf-8')
        for field in ('players', 'map_name', 'map_age', 'map_gamemode', 'game_id', 'round_duration_in_ticks', 'launcher_presence', 'gateway', 'group_players'):
            self.assertIn(f'out["{field}"] = ', topic)
        hooks = (root / 'code' / 'datums' / 'core_hooks_civ13.dm').read_text(encoding='utf-8')
        self.assertIn('world_topic_router_type = /datum/world_topic_router/civ13', hooks)

if __name__ == '__main__':
    unittest.main()
