"""Offline tests for scripts/gaia-host/doorman.py with the fake machine from test_gaia_host."""
import json
import os
from pathlib import Path
import socket
import struct
import sys
import threading
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_gaia_host as base  # noqa: E402

gaia_host = base.gaia_host
sys.modules.setdefault('gaia_host', gaia_host)
import doorman  # noqa: E402  (gaia_host put scripts/gaia-host on sys.path)


class Machine(base.FakeMachine):
    def __init__(self):
        super().__init__()
        self.status_calls = 0
        self.free_mb = 8192
        self.boot = None
        self.pager = None

    def free_memory_mb(self):
        return self.free_mb

    def boot_time(self):
        return self.boot

    def byond_pager_running(self):
        return self.pager

    def terminate(self, pid, expect=None):
        self.calls.append(['terminate', pid])
        self.up = False
        self.suspended = 0

    def status_topic(self, port):
        if self.suspended:
            raise OSError('frozen')
        self.status_calls += 1
        return json.dumps({'players': self.clients, 'map_name': 'Gaia', 'map_gamemode': 'Nomads'})

    def region_topic(self, port):
        if self.suspended:
            raise OSError('frozen')
        if getattr(self, 'region', None) is None:
            return json.dumps({'group': None})
        return json.dumps(dict(self.region, players=self.clients))


def request(query):
    payload = b'\0' * 5 + query.encode('ascii') + b'\0'
    return b'\x00\x83' + struct.pack('>H', len(payload)) + payload


class DoormanTests(base.GaiaHostTests):
    def setUp(self):
        super().setUp()
        self.machine = Machine()
        self.host = gaia_host.Host(self.config, self.machine, script=Path('gaia_host.py'))
        self.host.log = lambda values: None
        self.clock = [1000.0]
        self.door = doorman.Doorman([self.host], self.machine, clock=lambda: self.clock[0], wall=lambda: self.clock[0])
        self.instance = self.door.instances[1714]

    def ask(self, query, address='203.0.113.9'):
        return self.door.handle(query, address)

    def test_status_shows_the_cache_and_asleep_without_waking(self):
        self.running()
        self.door.step()
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'awake')
        self.host.freeze()
        self.clock[0] += 120
        entry = self.ask('host_status=1')['instances'][0]
        self.assertEqual((entry['state'], entry['map_name'], entry['players'], entry['cached_age']), ('asleep', 'Gaia', 0, 120))
        self.assertFalse(entry['cold'])  # frozen in memory: thaws at once
        self.assertEqual(self.machine.suspended, 1)

    def test_host_status_carries_the_region_answer_of_a_grouped_world(self):
        # Regions read each other from here instead of a blocking world.Export poll.
        self.running()
        self.door.step()
        self.assertNotIn('region', self.ask('host_status=1')['instances'][0])
        self.machine.region = {'group': 'earth', 'region': 'gaia', 'name': 'Gaia', 'kind': 'MAINLAND', 'map': 'Gaia',
                               'ordinal_age': 8, 'secret': 'never copied'}
        self.clock[0] += doorman.REFRESH_SECONDS
        self.door.step()
        entry = self.ask('host_status=1')['instances'][0]
        self.assertEqual(entry['region'], {'group': 'earth', 'region': 'gaia', 'name': 'Gaia', 'kind': 'MAINLAND',
                                           'map': 'Gaia', 'ordinal_age': 8, 'players': self.machine.clients})
        self.machine.region = 'not json at all'
        self.machine.region_topic = lambda port: 'garbage'
        self.clock[0] += doorman.REFRESH_SECONDS
        self.door.step()
        self.assertNotIn('region', self.ask('host_status=1')['instances'][0])

    def test_launcher_observations_expire_and_are_not_public(self):
        self.running()
        self.machine.region = {'group': 'earth', 'region': 'gaia', 'event_away': 3}
        with mock.patch.object(doorman.time, 'monotonic', return_value=1000.0):
            self.door.step()
            lifecycle, region = self.door.launcher_observations([self.host])[1714]
            self.assertTrue(lifecycle['ready'])
            self.assertEqual(3, region['event_away'])
            self.assertNotIn('event_away', self.ask('host_status=1')['instances'][0]['region'])
        with mock.patch.object(doorman.time, 'monotonic', return_value=1046.0):
            self.assertEqual({1714: (None, None)}, self.door.launcher_observations([self.host]))
        unrelated = gaia_host.Host(self.config, self.machine, script=Path('gaia_host.py'))
        self.assertIsNone(self.door.launcher_observations([unrelated]))

    def test_wake_thaws_once_and_reads_waking_until_the_world_answers(self):
        self.running()
        self.door.step()
        self.host.freeze()
        reply = self.ask('wake=1&port=1714')
        self.assertEqual((reply['ok'], reply['state'], self.machine.suspended), (True, 'waking', 0))
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'waking')
        self.door.step()
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'awake')

    def test_wake_is_refused_without_memory_headroom(self):
        self.running()
        self.host.freeze()
        self.machine.free_mb = 700
        reply = self.ask('wake=1&port=1714')
        self.assertEqual(reply, {'schema': 1, 'ok': False, 'error': 'low memory', 'port': 1714, 'free_mb': 700, 'need_mb': 1024})
        self.assertEqual(self.machine.suspended, 1)
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'asleep')
        # A refusal does not use up the address's wake spacing.
        self.machine.free_mb = 1024
        self.assertEqual(self.ask('wake=1&port=1714')['state'], 'waking')
        self.assertEqual(self.machine.suspended, 0)

    def test_memory_check_is_configurable_and_unknown_does_not_block(self):
        self.running()
        self.host.freeze()
        self.machine.free_mb = None
        self.assertTrue(self.ask('wake=1&port=1714')['ok'])
        self.door.step()
        self.host.freeze()
        self.machine.free_mb = 10
        self.host.config['wake_min_free_mb'] = 0
        self.assertTrue(self.ask('wake=1&port=1714', address='198.51.100.7')['ok'])
        self.assertEqual(self.machine.suspended, 0)

    # -- low-memory eviction -------------------------------------------------
    def test_low_memory_stops_a_frozen_world_which_then_starts_from_its_save(self):
        self.running()
        self.saved_at(50)
        self.host.freeze()
        self.machine.free_mb = 500
        self.door.step()
        self.assertIn(['terminate', 4242], self.machine.calls)
        self.assertEqual(self.host.cold()['evicted'], 'low memory: 500 MB free')
        entry = self.ask('host_status=1')['instances'][0]
        self.assertEqual((entry['state'], entry['cold']), ('asleep', True))
        self.door.step()  # spaced: nothing left to stop, and no second attempt yet
        self.assertEqual(self.machine.calls.count(['terminate', 4242]), 1)

    def test_eviction_needs_a_save_before_freezing_and_can_be_turned_off(self):
        self.running()
        self.host.config['freeze_requires_save'] = False
        self.host.freeze()
        self.machine.free_mb = 500
        self.door.step()
        self.assertNotIn(['terminate', 4242], self.machine.calls)
        with self.assertRaisesRegex(gaia_host.Refused, 'saved before freezing'):
            self.host.evict()
        self.host.config['freeze_requires_save'] = True
        self.host.config['evict_below_free_mb'] = 0
        self.clock[0] += 120
        self.door.step()
        self.assertNotIn(['terminate', 4242], self.machine.calls)

    def test_a_wake_stops_the_longest_asleep_other_world_to_make_room(self):
        class Sleeper:
            def __init__(self, port, frozen_at, machine):
                self.config = dict(gaia_host.FREEZE_DEFAULTS, port=port)
                self.state = {'pid': port, 'frozen_at': frozen_at}
                self.cold_state = None
                self.machine = machine
                self.log = lambda values: None

            def frozen(self):
                return self.state

            def cold(self):
                return self.cold_state

            def byond_signed_in(self):
                return True

            def evict(self, reason, memory=False):
                self.cold_state, self.state = {'evicted': reason}, None
                self.machine.free_mb += 1000
                return {'evicted': True}

            def thaw(self, reason):
                self.state = None
                return {'thawed': True}

        machine = Machine()
        machine.free_mb = 300
        old, newer, wanted = Sleeper(1801, 10, machine), Sleeper(1802, 20, machine), Sleeper(1803, 5, machine)
        door = doorman.Doorman([old, newer, wanted], machine, clock=lambda: self.clock[0], wall=lambda: self.clock[0])
        reply = door.handle('wake=1&port=1803', '203.0.113.9')
        self.assertEqual((reply['ok'], reply['state']), (True, 'waking'))
        # 1803 itself froze first but is the one being woken; 1801 is the longest-asleep other world.
        self.assertEqual((old.cold_state, newer.cold_state), ({'evicted': 'memory for waking port 1803'}, None))
        self.assertIsNone(wanted.state)

    # -- lands kept ready for players next door (Val, 2026-11-22) -------------
    def lands(self):
        test = self

        class Land:
            def __init__(self, port, region, neighbours, exempt=False):
                self.config = dict(gaia_host.FREEZE_DEFAULTS, port=port)
                self.region, self.neighbours, self.exempt = region, neighbours, exempt
                self.awake, self.players, self.frozen_state, self.cold_state = False, 0, None, None
                self.lock = test.root / ('no-lock-%d' % port)
                self.started, self.kept_down, self.sleepers = [], False, False
                self.log = lambda values: None

            def keeps_sleepers(self):
                return self.sleepers

            def readiness(self):
                return {'group': 'earth', 'region': self.region, 'neighbours': self.neighbours,
                        'exempt': self.exempt, 'cold_after_minutes': 15}

            def frozen(self):
                return self.frozen_state

            def cold(self):
                return self.cold_state

            def keep_down(self):
                return self.kept_down

            def byond_signed_in(self):
                return True

            def evict(self, reason, memory=False):
                self.cold_state, self.frozen_state = {'evicted': reason}, None
                return {'evicted': True}

            def start_cold(self, reason):
                self.started.append(reason)
                self.cold_state = None
                return {'accepted': True}

        class Ports(Machine):
            def listening(self, port):
                land = lands.get(port)
                return bool(land and (land.awake or land.frozen_state))

        lands = {}
        machine = Ports()
        gaia = Land(1801, 'gaia', ['atlantic'])
        atlantic = Land(1802, 'atlantic', ['gaia', 'europe'], exempt=True)
        europe = Land(1803, 'europe', ['atlantic', 'asia'])
        asia = Land(1804, 'asia', ['europe'])
        for land in (gaia, atlantic, europe, asia):
            lands[land.config['port']] = land
        door = doorman.Doorman(list(lands.values()), machine, clock=lambda: self.clock[0], wall=lambda: self.clock[0])
        for land in lands.values():
            door.instances[land.config['port']].status = {'players': 0}
        return door, machine, gaia, atlantic, europe, asia

    def test_a_land_next_to_players_is_started_ahead_from_cold_storage(self):
        door, machine, gaia, atlantic, europe, asia = self.lands()
        europe.awake = True
        door.instances[1803].status = {'players': 2}
        asia.cold_state = atlantic.cold_state = {'evicted': 'earlier'}
        # One start at a time: the always-ready Atlantic first (lowest port), Asia on a later pass.
        self.assertEqual(door.keep_ready(self.clock[0]), {1802: 'started ahead'})
        self.assertEqual((len(atlantic.started), asia.started), (1, []))
        atlantic.awake = True
        door.instances[1802].waking_since = None
        self.assertEqual(door.keep_ready(self.clock[0]), {1804: 'started ahead'})
        self.assertEqual(asia.started, ['ready: next to players in europe'])
        # A land kept down is never started ahead.
        asia.cold_state, asia.started, asia.kept_down = {'evicted': 'again'}, [], True
        door.instances[1804].next_ready_start = 0
        self.assertEqual(door.keep_ready(self.clock[0]), {})

    def test_a_land_with_nobody_next_door_goes_to_cold_storage_after_15_minutes(self):
        door, machine, gaia, atlantic, europe, asia = self.lands()
        for land in (atlantic, europe, asia):
            land.frozen_state = {'pid': 1, 'frozen_at': 1}
        start = self.clock[0]
        self.assertEqual(door.keep_ready(start), {})
        self.assertEqual(door.keep_ready(start + 14 * 60), {})
        # Players arrive in Gaia: the Atlantic is next door (and always ready anyway), Europe and Asia are not.
        gaia.awake = True
        door.instances[1801].status = {'players': 1}
        self.assertEqual(door.keep_ready(start + 15 * 60), {1803: 'cold storage', 1804: 'cold storage'})
        self.assertEqual(europe.cold_state, {'evicted': 'cold storage: no players next door for 15 minutes'})
        self.assertIsNotNone(atlantic.frozen_state, 'the oceans around the mainland stay ready')
        # A player next door resets the wait: Europe stays suspended while Asia has players.
        europe.cold_state, europe.frozen_state = None, {'pid': 2, 'frozen_at': 2}
        asia.awake, asia.cold_state = True, None
        door.instances[1804].status = {'players': 1}
        self.assertEqual(door.keep_ready(start + 16 * 60), {})
        self.assertEqual(door.keep_ready(start + 40 * 60), {})
        self.assertIsNone(europe.cold_state)
        # Asia empties: Europe waits another full 15 minutes before cold storage.
        door.instances[1804].status = {'players': 0}
        self.assertEqual(door.keep_ready(start + 41 * 60), {})
        self.assertEqual(door.keep_ready(start + 55 * 60), {})
        self.assertEqual(door.keep_ready(start + 56 * 60), {1803: 'cold storage'})

    def test_a_land_with_recent_sleepers_stays_suspended_and_is_started_ahead(self):
        # Val (2026-12-03): players asleep in a land who played this week keep it out of cold storage.
        door, machine, gaia, atlantic, europe, asia = self.lands()
        europe.frozen_state = asia.frozen_state = {'pid': 1, 'frozen_at': 1}
        europe.sleepers = True
        start = self.clock[0]
        door.keep_ready(start)
        self.assertEqual(door.keep_ready(start + 60 * 60), {1804: 'cold storage'})
        self.assertIsNotNone(europe.frozen_state)
        # On disk after an update: started ahead again, to be suspended once it is idle.
        europe.frozen_state, europe.cold_state = None, {'evicted': 'installing the update'}
        self.assertEqual(door.keep_ready(start + 61 * 60), {1803: 'started ahead'})
        self.assertEqual(europe.started, ['ready: players asleep here played in the last 7 days'])

    def test_low_memory_stops_a_world_kept_for_its_sleepers_last(self):
        class Sleeper:
            def __init__(self, port, frozen_at, sleepers):
                self.config = dict(gaia_host.FREEZE_DEFAULTS, port=port)
                self.state, self.sleepers, self.evicted = {'pid': port, 'frozen_at': frozen_at}, sleepers, None
                self.log = lambda values: None

            def frozen(self):
                return self.state

            def keeps_sleepers(self):
                return self.sleepers

            def evict(self, reason, memory=False):
                self.evicted, self.state = memory, None
                return {'evicted': True}

        kept, plain = Sleeper(1801, 1, True), Sleeper(1802, 50, False)
        door = doorman.Doorman([kept, plain], Machine(), clock=lambda: self.clock[0], wall=lambda: self.clock[0])
        self.assertIs(door.evict_one('low memory').host, plain)
        self.assertIs(door.evict_one('low memory').host, kept)
        self.assertEqual((plain.evicted, kept.evicted), (True, True))

    def test_lands_outside_the_world_links_are_left_alone(self):
        self.running()
        self.host.freeze()
        self.assertEqual(self.door.keep_ready(self.clock[0] + 3600), {})
        self.assertIsNotNone(self.host.frozen())

    def test_routed_instances_are_marked_for_the_launcher(self):
        self.running()
        self.assertNotIn('routed', self.ask('host_status=1')['instances'][0])
        self.host.config['routed'] = True
        self.assertTrue(self.ask('host_status=1')['instances'][0]['routed'])

    def test_one_address_may_wake_two_worlds_in_a_row(self):
        # The routing relay asks from loopback for every region; spacing is per port.
        class Sleeper:
            def __init__(self, port):
                self.config = dict(gaia_host.FREEZE_DEFAULTS, port=port)
                self.state = {'pid': port, 'frozen_at': 1}
                self.log = lambda values: None

            def frozen(self):
                return self.state

            def cold(self):
                return None

            def thaw(self, reason):
                self.state = None
                return {'thawed': True}

        first, second = Sleeper(1801), Sleeper(1802)
        door = doorman.Doorman([first, second], Machine(), clock=lambda: self.clock[0], wall=lambda: self.clock[0])
        door.handle('wake=1&port=1801', '127.0.0.1')
        door.handle('wake=1&port=1802', '127.0.0.1')
        self.assertEqual((first.state, second.state), (None, None))

    # -- surviving a power-down ---------------------------------------------
    def saved_at(self, moment):
        base.write_save(self.repo / 'map_saves')
        os.utime(self.repo / 'map_saves' / 'save_complete.txt', (moment, moment))

    def test_freeze_waits_for_a_save_newer_than_the_last_player(self):
        self.running(clients=1)
        self.saved_at(50)
        self.machine.clock = 100
        self.assertEqual(self.host.watch_step(None), (None, 30))  # remembers the player
        self.machine.clients = 0
        idle, _ = self.host.watch_step(None)
        self.machine.clock = 100 + 15 * 60
        self.assertEqual(self.host.watch_step(idle), (idle, 60))
        with self.assertRaisesRegex(gaia_host.Refused, 'save newer than the last player'):
            self.host.freeze()
        self.assertEqual(self.machine.suspended, 0)
        self.saved_at(200)  # the world saved itself once it was empty
        self.host.watch_step(idle)
        self.assertEqual(self.machine.suspended, 1)

    def test_a_power_down_leaves_a_cold_server_that_starts_from_its_save_on_wake(self):
        self.running()
        self.saved_at(50)
        self.host.freeze()
        self.machine.up = False  # the machine went down; nothing listens after the reboot
        self.machine.suspended = 0
        self.assertIsNone(self.host.frozen())
        self.assertIsNotNone(self.host.cold())
        entry = self.ask('host_status=1')['instances'][0]
        self.assertEqual((entry['state'], entry['wake_estimate'], entry['cold']), ('asleep', 300, True))
        self.machine.free_mb = 2000  # enough to thaw, not enough to load a save
        refused = self.ask('wake=1&port=1714')
        self.assertEqual((refused['ok'], refused['need_mb']), (False, 2560))
        self.machine.free_mb = 8192
        reply = self.ask('wake=1&port=1714')
        self.assertEqual((reply['ok'], reply['state'], reply['eta']), (True, 'waking', 300))
        self.assertEqual(self.machine.detached[-1][-2], 'start')
        self.assertIsNone(self.host.cold())
        self.clock[0] += 200  # a cold start reads waking for much longer than a thaw
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'waking')
        self.machine.up = True
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'waking')
        self.door.step()
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'awake')

    def test_a_reused_pid_after_a_reboot_is_not_thawed(self):
        self.running()
        self.saved_at(50)
        self.host.freeze()
        self.machine.boot = 10_000  # rebooted after the freeze; the old pid now names another process
        self.machine.up = False
        self.machine.alive = lambda pid: True
        self.assertIsNone(self.host.frozen())
        self.assertIsNotNone(self.host.cold())

    def test_a_cold_start_clears_an_action_lock_left_by_the_power_down(self):
        self.running()
        self.saved_at(50)
        self.host.freeze()
        self.host.lock.write_text('x')
        os.utime(self.host.lock, (100, 100))
        self.machine.up = False
        self.machine.boot = 5_000
        self.host.frozen()
        self.assertTrue(self.ask('wake=1&port=1714')['ok'])
        self.assertEqual(self.machine.detached[-1][-2], 'start')

    def test_a_cold_server_without_a_valid_save_stays_down(self):
        self.running()
        self.saved_at(50)
        self.host.freeze()
        self.machine.up = False
        self.host.frozen()
        (self.repo / 'map_saves' / 'save_complete.txt').unlink()
        reply = self.ask('wake=1&port=1714')
        self.assertEqual((reply['ok'], reply['state']), (True, 'asleep'))
        self.assertEqual(self.machine.detached, [])

    def test_a_cold_start_waits_for_the_byond_pager(self):
        self.host.config['start_requires_byond_pager'] = True
        self.running()
        self.saved_at(50)
        self.host.freeze()
        self.machine.up = False
        self.host.frozen()
        self.machine.pager = False
        self.assertEqual(self.ask('wake=1&port=1714'), {'schema': 1, 'ok': False, 'error': 'byond signed out', 'port': 1714})
        self.assertEqual(self.machine.detached, [])
        with self.assertRaisesRegex(gaia_host.Refused, 'BYOND is not signed in'):
            self.host.request('start')
        self.assertIsNotNone(self.host.cold())
        self.machine.pager = True
        self.assertFalse(self.ask('wake=1&port=1714')['ok'], 'a pager that has just started may still be signing in')
        self.clock[0] += 45
        self.machine.clock += 45
        self.assertTrue(self.ask('wake=1&port=1714', address='198.51.100.7')['ok'])
        self.assertEqual(self.machine.detached[-1][-2], 'start')

    def test_supervisors_run_every_half_minute_and_never_stop_the_doorman(self):
        calls = []
        def broken():
            calls.append('broken')
            raise OSError('cannot start the agent')
        door = doorman.Doorman([self.host], self.machine, clock=lambda: self.clock[0], wall=lambda: self.clock[0],
                               supervisors=[broken, lambda: calls.append('ok') or {}])
        with mock.patch('builtins.print'):
            door.step()
            self.clock[0] += 10
            door.step()
            self.assertEqual(['broken', 'ok'], calls)
            self.clock[0] += doorman.SUPERVISE_SECONDS
            door.step()
        self.assertEqual(['broken', 'ok', 'broken', 'ok'], calls)

    def test_a_waiting_fortress_is_looked_at_between_supervise_passes(self):
        answers = [({}, True), ({'fort1': {'loading': 'a1b2c3d4'}}, True), ({'fort1': {'start_error': 'no memory'}}, False)]
        calls = []
        watch = mock.Mock()
        watch.poll.return_value = None
        watch.serve_waiting.side_effect = lambda: calls.append(self.clock[0]) or answers[len(calls) - 1]
        door = doorman.Doorman([self.host], self.machine, clock=lambda: self.clock[0], wall=lambda: self.clock[0], groups=[watch])
        began = self.clock[0]
        with mock.patch('builtins.print') as said:
            for _ in range(8):  # 0 to 28 seconds
                door.step()
                self.clock[0] += 4
        self.assertEqual([0, 8, 16], [when - began for when in calls], 'one that failed waits for half a minute')
        self.assertIn('"loading": "a1b2c3d4"', said.call_args_list[0].args[0])
        watch.serve_waiting.side_effect = OSError('no store')
        self.clock[0] += 60
        with mock.patch('builtins.print') as said:
            door.step()
        self.assertIn('no store', said.call_args_list[0].args[0])

    def test_a_long_supervise_pass_is_written_down(self):
        def slow():
            self.clock[0] += doorman.SLOW_SUPERVISE_SECONDS
        door = doorman.Doorman([self.host], self.machine, clock=lambda: self.clock[0], wall=lambda: self.clock[0], supervisors=[slow])
        with mock.patch('builtins.print') as said:
            door.step()
        self.assertIn('"supervise_slow_seconds": %d' % doorman.SLOW_SUPERVISE_SECONDS, said.call_args_list[0].args[0])

    def test_meminfo(self):
        self.assertEqual(gaia_host.parse_meminfo('MemTotal: 16000000 kB\nMemAvailable:    2097152 kB\n'), 2048)
        self.assertIsNone(gaia_host.parse_meminfo('MemTotal: 16000000 kB\n'))

    def test_wake_requests_are_spaced_per_address(self):
        self.running()
        self.host.freeze()
        self.ask('wake=1&port=1714')
        self.door.step()
        self.host.freeze()
        self.clock[0] += 5
        self.ask('wake=1&port=1714')
        self.assertEqual(self.machine.suspended, 1)  # the same address cannot keep it awake every few seconds
        self.ask('wake=1&port=1714', address='198.51.100.7')
        self.assertEqual(self.machine.suspended, 0)

    def test_stopped_and_unknown(self):
        self.give_token()
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'stopped')
        self.assertEqual(self.ask('wake=1&port=1715'), {'schema': 1, 'ok': False, 'error': 'unknown port'})
        for bad in ('status=1', 'wake=1', 'host_status=1&extra=2', 'host_status', '%%%'):
            self.assertIsNone(self.ask(bad), bad)

    # -- a traveller's wake starts a stopped world (Val, 2026-11-22) ----------
    def stopped_with_save(self):
        self.give_token()
        self.saved_at(50)
        self.machine.up = False

    def test_a_travellers_wake_starts_a_stopped_world_once(self):
        self.stopped_with_save()
        entry = self.ask('host_status=1')['instances'][0]
        self.assertEqual((entry['state'], entry['startable']), ('stopped', True))
        # The launcher's Join (a remote caller) never starts it, even when it asks to.
        self.assertEqual(self.ask('wake=1&port=1714&start=1')['state'], 'stopped')
        self.assertEqual(self.ask('wake=1&port=1714', address='127.0.0.1')['state'], 'stopped')
        self.assertEqual(self.machine.detached, [])
        reply = self.ask('wake=1&port=1714&start=1', address='127.0.0.1')
        self.assertEqual((reply['ok'], reply['state'], reply['eta'], reply['preparing']), (True, 'waking', 600, True))
        self.assertEqual(self.machine.detached[-1][-2], 'start')
        # Another traveller (or the same one again) waits on that start: no second one.
        self.clock[0] += 60
        again = self.ask('wake=1&port=1714&start=1', address='127.0.0.1')
        self.assertEqual((again['ok'], again['state'], again['preparing']), (True, 'waking', True))
        self.assertEqual(len(self.machine.detached), 1)
        entry = self.ask('host_status=1')['instances'][0]
        self.assertEqual((entry['state'], entry['preparing'], entry['wake_estimate']), ('waking', True, 600))
        # It comes up and answers: awake, and nothing more is prepared.
        self.host.lock.unlink()
        self.machine.up = True
        self.door.step()
        entry = self.ask('host_status=1')['instances'][0]
        self.assertEqual(entry['state'], 'awake')
        self.assertNotIn('preparing', entry)

    def test_a_start_already_running_is_only_waited_on(self):
        self.stopped_with_save()
        self.host.request('start')  # the launcher's Start, still compiling
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'waking')
        reply = self.ask('wake=1&port=1714&start=1', address='127.0.0.1')
        self.assertEqual((reply['ok'], reply['state'], reply['preparing'], reply['eta']), (True, 'waking', True, 600))
        self.assertEqual(len(self.machine.detached), 1)

    def test_a_world_kept_down_or_given_up_on_is_never_started(self):
        self.stopped_with_save()
        self.host.config['keep_down'] = True
        self.assertFalse(self.ask('host_status=1')['instances'][0]['startable'])
        self.assertEqual(self.ask('wake=1&port=1714&start=1', address='127.0.0.1'),
                         {'schema': 1, 'ok': False, 'error': 'kept down', 'reason': 'kept down', 'port': 1714})
        self.host.config['keep_down'] = False
        self.host.write_json(self.host.watchdog_file, {'gave_up': 5})
        reply = self.ask('wake=1&port=1714&start=1', address='127.0.0.1')
        self.assertEqual((reply['ok'], reply['error']), (False, 'not startable'))
        self.host.watchdog_file.unlink()
        self.host.lock.write_text('other')
        self.host.record(action='update', phase='compiling')
        reply = self.ask('wake=1&port=1714&start=1', address='127.0.0.1')
        self.assertEqual((reply['ok'], reply['reason']), (False, 'busy: update'))
        self.assertEqual(self.machine.detached, [])

    def test_a_travel_start_needs_memory_and_the_byond_pager(self):
        self.host.config['start_requires_byond_pager'] = True
        self.stopped_with_save()
        self.machine.free_mb = 2000
        reply = self.ask('wake=1&port=1714&start=1', address='127.0.0.1')
        self.assertEqual((reply['ok'], reply['error'], reply['need_mb']), (False, 'low memory', 2560))
        self.machine.free_mb = 8192
        self.machine.pager = False
        self.assertEqual(self.ask('wake=1&port=1714&start=1', address='127.0.0.1')['error'], 'byond signed out')
        self.assertEqual(self.machine.detached, [])

    def test_a_failed_travel_start_reads_stopped_again_with_its_reason(self):
        self.stopped_with_save()
        self.assertTrue(self.ask('wake=1&port=1714&start=1', address='127.0.0.1')['ok'])
        self.host.lock.unlink()
        self.host.record(phase='failed', error='region.dme did not compile')
        entry = self.ask('host_status=1')['instances'][0]
        self.assertEqual(entry['state'], 'stopped')
        self.clock[0] += 5  # within the wake spacing: not started again, and told why
        reply = self.ask('wake=1&port=1714&start=1', address='127.0.0.1')
        self.assertEqual((reply['ok'], reply['reason']), (False, 'region.dme did not compile'))
        self.assertEqual(len(self.machine.detached), 1)
        self.clock[0] += doorman.WAKE_SPACING
        self.assertTrue(self.ask('wake=1&port=1714&start=1', address='127.0.0.1')['ok'])
        self.assertEqual(len(self.machine.detached), 2)

    def test_a_refused_travel_start_is_reported(self):
        self.stopped_with_save()
        self.machine.task_is_ready = False
        reply = self.ask('wake=1&port=1714&start=1', address='127.0.0.1')
        self.assertEqual((reply['ok'], reply['error'], reply['reason']), (False, 'not startable', 'the scheduled task is not Ready'))
        self.assertEqual(self.machine.detached, [])

    def test_requests_are_rate_limited_per_address(self):
        self.give_token()
        for _ in range(doorman.REQUESTS_PER_MINUTE):
            self.assertIsNotNone(self.ask('host_status=1'))
        self.assertIsNone(self.ask('host_status=1'))
        self.assertIsNotNone(self.ask('host_status=1', address='198.51.100.7'))
        self.clock[0] += 61
        self.assertIsNotNone(self.ask('host_status=1'))

    def test_loopback_callers_are_not_rate_limited(self):
        self.give_token()
        for address in ('127.0.0.1', '::1', '::ffff:127.0.0.1'):
            for _ in range(doorman.REQUESTS_PER_MINUTE + 5):
                self.assertIsNotNone(self.ask('host_status=1', address=address), address)
        self.assertFalse(doorman.is_loopback('not an address'))
        self.assertFalse(doorman.is_loopback('::ffff:203.0.113.9'))

    def test_a_direct_connection_wake_also_reads_waking(self):
        self.running()
        self.host.freeze()
        self.instance.next_watch = 0
        self.machine.peers = ['203.0.113.9']
        status_topic = self.machine.status_topic
        self.machine.status_topic = lambda port: (_ for _ in ()).throw(OSError('still paging in'))
        self.door.step()
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'waking')
        self.machine.status_topic = status_topic
        self.instance.next_refresh = 0
        self.door.step()
        self.assertEqual(self.ask('host_status=1')['instances'][0]['state'], 'awake')

    def test_framing_round_trip_over_a_socket(self):
        self.running()
        self.config['doorman_port'] = 0
        self.config['doorman_bind'] = '127.0.0.1'
        self.door = doorman.Doorman([self.host], self.machine)
        server = self.door.listen()
        port = server.getsockname()[1]
        threading.Thread(target=self.door.accept_forever, args=(server,), daemon=True).start()
        with socket.create_connection(('127.0.0.1', port), timeout=5) as connection:
            connection.sendall(request('?host_status=1'))
            header = doorman._read(connection, 4)
            body = doorman._read(connection, struct.unpack('>H', header[2:])[0])
        self.assertEqual((header[:2], body[:1], body[-1:]), (b'\x00\x83', b'\x06', b'\x00'))
        self.assertEqual(json.loads(body[1:-1])['instances'][0]['port'], 1714)
        with socket.create_connection(('127.0.0.1', port), timeout=5) as connection:
            connection.sendall(b'\x00\x83\xff\xff')  # oversized request is dropped unanswered
            self.assertEqual(connection.recv(10), b'')
        server.close()

    def test_http_get_answers_the_same_queries(self):
        # DM worlds cannot reach this port with world.Export (it opens a BYOND
        # world handshake, not a Topic frame), so regions ask over HTTP.
        self.running()
        self.config['doorman_port'] = 0
        self.config['doorman_bind'] = '127.0.0.1'
        self.door = doorman.Doorman([self.host], self.machine)
        server = self.door.listen()
        port = server.getsockname()[1]
        threading.Thread(target=self.door.accept_forever, args=(server,), daemon=True).start()
        def get(path):
            with socket.create_connection(('127.0.0.1', port), timeout=5) as connection:
                connection.sendall(('GET %s HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n' % path).encode())
                data = b''
                while True:
                    part = connection.recv(4096)
                    if not part:
                        return data
                    data += part
        reply = get('/?host_status=1')
        self.assertTrue(reply.startswith(b'HTTP/1.1 200 OK\r\n'))
        self.assertEqual(json.loads(reply.split(b'\r\n\r\n', 1)[1])['instances'][0]['port'], 1714)
        self.assertTrue(get('/?nonsense=1').startswith(b'HTTP/1.1 404'))
        self.assertTrue(get('/status').startswith(b'HTTP/1.1 404'))
        server.close()

    def test_parse_request(self):
        self.assertEqual(doorman.parse_request(request('?wake=1&port=1714')), 'wake=1&port=1714')
        self.assertIsNone(doorman.parse_request(request('x')[:-1]))
        self.assertIsNone(doorman.parse_request(b'\x00\x84' + request('x')[2:]))

    def test_world_export_handshake_is_neither_topic_nor_http(self):
        # What DreamDaemon 516 sends first for world.Export("byond://...") (measured).
        first = bytes.fromhex('0015001804020000db010000')
        self.assertIsNone(doorman.parse_request(first))
        self.assertFalse(doorman.is_http(first))


class TopicClientTests(unittest.TestCase):
    def test_framing_boundaries(self):
        from byond_topic import frame_query
        self.assertEqual(request('?status=1'), frame_query(b'?status=1'))
        self.assertEqual(b'\x00\x83\xff\xff', frame_query(b'x' * 65529)[:4])
        with self.assertRaises(struct.error):
            frame_query(b'x' * 65530)

    def test_fragmented_reply_preserves_request_and_timeout(self):
        connection = mock.MagicMock()
        connection.recv.side_effect = [b'\x00', b'\x83\x00', b'\x04', b'\x06', b'o', b'k\x00']
        with mock.patch.object(doorman.socket, 'create_connection') as connect:
            connect.return_value.__enter__.return_value = connection
            self.assertEqual('ok', doorman.topic(1714, '?status=1', timeout=2))
        connect.assert_called_once_with(('127.0.0.1', 1714), timeout=2)
        connection.sendall.assert_called_once_with(request('?status=1'))

    def test_malformed_and_truncated_replies_keep_errors(self):
        for parts, message in (([b'\x00\x84\x00\x00'], 'invalid Topic reply'),
                               ([b'\x00\x83\x00\x01', b'\x05'], 'Topic reply is not text'),
                               ([b'\x00\x83', b''], 'connection closed early')):
            with self.subTest(message=message):
                connection = mock.MagicMock()
                connection.recv.side_effect = parts
                with mock.patch.object(doorman.socket, 'create_connection') as connect:
                    connect.return_value.__enter__.return_value = connection
                    with self.assertRaisesRegex(RuntimeError, message):
                        doorman.topic(1714, 'status=1')


class FederatedDoormanTests(unittest.TestCase):
    def _host(self, port, region_id, group_name='earth', frozen=False, lock_exists=False, built=None, world=None):
        host = mock.Mock()
        host.config = {
            'port': port, 'region': region_id, 'group': group_name,
            'doorman_port': 1701, 'doorman_bind': '127.0.0.1',
            'wake_estimate_seconds': 5, 'cold_start_estimate_seconds': 60,
            'wake_min_free_mb': 0, 'cold_start_min_free_mb': 0,
            'freeze_requires_save': True, 'evict_below_free_mb': 0,
        }
        host.lock = mock.Mock()
        host.lock.exists.return_value = lock_exists
        host.frozen.return_value = {'frozen_at': 100} if frozen else None
        host.cold.return_value = None
        host.built_revision.return_value = built
        host.world.return_value = world
        host.read_state.return_value = {}
        host.byond_signed_in.return_value = True
        host.starting.return_value = False
        host.keep_down.return_value = False
        host.keeps_sleepers.return_value = False
        host.log = lambda _v: None
        return host

    def _watch(self, group, hosts=()):
        watch = mock.Mock()
        watch.group = group
        watch.hosts = list(hosts)
        watch.shard_group = mock.Mock()
        watch.shard_group.this_host.return_value = group.get('host_id')
        watch.poll.return_value = None
        return watch

    def test_zero_local_hosts_refresh_merge_ttl_and_no_transitivity(self):
        clock = [1000.0]
        platform = mock.Mock()
        platform.listening.return_value = False
        platform.free_memory_mb.return_value = 8192
        group = {
            'host_id': 'box3', 'doorman_port': 1703, 'doorman_bind': '127.0.0.1',
            'hosts': {
                'box1': {'doorman_port': 1701},
                'box2': {'doorman_port': 1702},
                'box3': {'doorman_port': 1703},
            },
        }
        asked = []

        def fake_topic(dport, query, timeout=2):
            asked.append((dport, query))
            if dport == 1701:
                return json.dumps({'schema': 1, 'instances': [
                    {'port': 1714, 'state': 'awake', 'players': 3,
                     'region': {'group': 'earth', 'region': 'mainland'}},
                    # Transitive entry carrying 'host' must be ignored.
                    {'port': 1720, 'state': 'awake', 'host': 'box2'},
                ]})
            raise OSError('box2 down')

        door = doorman.Doorman([], platform, clock=lambda: clock[0], wall=lambda: clock[0],
                               groups=[self._watch(group)], remote_topic=fake_topic)
        self.assertEqual(('127.0.0.1', 1703), (door.bind, door.port))
        self.assertEqual([('box1', 1701), ('box2', 1702)], door.remote_peers())
        door.step()
        reply = door.handle('host_status=1', '203.0.113.5')
        self.assertEqual([{'port': 1714, 'state': 'awake', 'players': 3,
                           'region': {'group': 'earth', 'region': 'mainland'}, 'host': 'box1'}],
                         reply['instances'])

        # Past TTL, stale remote entries are dropped from host_status.
        clock[0] += doorman.REMOTE_TTL_SECONDS + 1
        self.assertEqual([], door.handle('host_status=1', '203.0.113.5')['instances'])

    def test_wake_forwarding_strips_start_for_non_loopback_and_feeds_keep_ready(self):
        clock = [1000.0]
        local_host = self._host(1720, 'ocean')
        local_host.config['doorman_port'] = 1702
        local_host.cold.return_value = {'cold': True}
        local_host.readiness.return_value = {
            'group': 'earth', 'region': 'ocean', 'neighbours': ['mainland'],
            'exempt': False, 'cold_after_minutes': 15,
        }
        platform = mock.Mock()
        platform.listening.return_value = False
        platform.free_memory_mb.return_value = 8192
        forwarded = []

        def fake_topic(dport, query, timeout=2):
            if query == 'host_status=1':
                return json.dumps({'schema': 1, 'instances': [
                    {'port': 1714, 'state': 'awake', 'players': 2,
                     'region': {'group': 'earth', 'region': 'mainland'}},
                    # Attempted collision with local port 1720 must be ignored.
                    {'port': 1720, 'state': 'stopped'},
                ]})
            forwarded.append((dport, query))
            if query == 'wake=1&port=1714':
                return json.dumps({'schema': 1, 'ok': True, 'port': 1714, 'state': 'waking'})
            if query == 'wake=1&port=1714&start=1':
                return json.dumps({'schema': 1, 'ok': True, 'port': 1714, 'state': 'waking', 'preparing': True})
            raise OSError('down')

        door = doorman.Doorman([local_host], platform, clock=lambda: clock[0], wall=lambda: clock[0],
                               remote_peers=[('box1', 1701)], remote_topic=fake_topic)
        door.refresh_remotes(clock[0])
        self.assertNotIn(1720, door.remote_instances)
        # Non-loopback caller cannot forward start=1.
        self.assertEqual('waking', door.handle('wake=1&port=1714&start=1', '203.0.113.9')['state'])
        # Loopback caller forwards start=1.
        self.assertTrue(door.handle('wake=1&port=1714&start=1', '127.0.0.1')['preparing'])
        self.assertEqual([(1701, 'wake=1&port=1714'), (1701, 'wake=1&port=1714&start=1')], forwarded)

        # Fresh remote occupancy in mainland causes local cold neighbour ocean to wake ahead.
        done = door.keep_ready(clock[0])
        self.assertEqual({1720: 'started ahead'}, done)
        local_host.start_cold.assert_called_once_with('ready: next to players in mainland')

        # Unavailable remote returns error object.
        door.remote_topic = lambda _p, _q, timeout=2: (_ for _ in ()).throw(OSError('offline'))
        err = door.handle('wake=1&port=1714', '127.0.0.1')
        self.assertFalse(err['ok'])
        self.assertEqual('remote host unavailable', err['error'])

    def test_build_record_is_loopback_and_local_only(self):
        rev = 'a' * 40
        local_host = self._host(1714, 'mainland', built=rev,
                                world={'revision': rev, 'ready': True, 'restart_hold': False,
                                       'standby': False, 'session': 'b' * 32, 'secret': 'drop'})
        platform = mock.Mock()
        platform.listening.return_value = True
        door = doorman.Doorman([local_host], platform, remote_peers=[('box2', 1702)],
                               remote_topic=lambda *_a, **_kw: (_ for _ in ()).throw(AssertionError('never forward')))
        self.assertIsNone(door.handle('build_record=1&region=mainland', '203.0.113.9'))
        self.assertEqual({'schema': 1, 'ok': False, 'error': 'unknown region'},
                         door.handle('build_record=1&region=ocean', '127.0.0.1'))
        rec = door.handle('build_record=1&group=earth&region=mainland', '127.0.0.1')
        self.assertEqual({
            'schema': 1, 'ok': True, 'group': 'earth', 'region': 'mainland',
            'built': rev, 'built_again': rev,
            'lock_held': False, 'frozen': False, 'listening': True,
            'world': {'revision': rev, 'ready': True, 'restart_hold': False, 'standby': False, 'session': 'b' * 32},
        }, rec)
        self.assertEqual({'schema': 1, 'ok': False, 'error': 'invalid group'},
                         door.handle('build_record=1&group=../bad&region=mainland', '127.0.0.1'))
        self.assertEqual({'schema': 1, 'ok': False, 'error': 'invalid region'},
                         door.handle('build_record=1&group=earth&region=' + ('a' * 33), '127.0.0.1'))
        local_host.frozen.return_value = {'frozen_at': 10}
        local_host.world.side_effect = AssertionError('frozen world is not queried')
        rec_frozen = door.handle('build_record=1&region=mainland', '127.0.0.1')
        self.assertTrue(rec_frozen['frozen'])
        self.assertIsNone(rec_frozen['world'])

        # Leading '_' and '-' region ids accepted (matching shard_group.ID).
        for special_id in ('_deep', '-west'):
            special_host = self._host(1740, special_id, built=rev)
            special_door = doorman.Doorman([special_host], platform)
            ans = special_door.handle('build_record=1&group=earth&region=%s' % special_id, '127.0.0.1')
            self.assertTrue(ans['ok'], ans)
            self.assertEqual(special_id, ans['region'])
        self.assertEqual({'schema': 1, 'ok': False, 'error': 'invalid region'},
                         door.handle('build_record=1&region=../bad', '127.0.0.1'))

        # Two served groups sharing region id 'mainland' are disambiguated by group; omitting group fails closed.
        earth_host = self._host(1714, 'mainland', group_name='earth', built='1' * 40)
        station_host = self._host(1715, 'mainland', group_name='station', built='2' * 40)
        shared_door = doorman.Doorman([earth_host, station_host], platform)
        self.assertEqual({'schema': 1, 'ok': False, 'error': 'ambiguous region'},
                         shared_door.handle('build_record=1&region=mainland', '127.0.0.1'))
        self.assertEqual('1' * 40, shared_door.handle('build_record=1&group=earth&region=mainland', '127.0.0.1')['built'])
        self.assertEqual('2' * 40, shared_door.handle('build_record=1&group=station&region=mainland', '127.0.0.1')['built'])

    def test_regionless_doorman_uses_host_map_doorman_port(self):
        platform = mock.Mock()
        platform.listening.return_value = False
        group = {
            'host_id': 'box3', 'doorman_bind': '127.0.0.1',
            'hosts': {
                'box1': {'primary': True, 'doorman_port': 1800},
                'box3': {'doorman_port': 1803},
            },
        }
        door = doorman.Doorman([], platform, groups=[self._watch(group)])
        self.assertEqual(1803, door.port)

    def test_auto_update_sync_polls_main_and_external_companion_repos_and_triggers_supervise(self):
        import tempfile
        with tempfile.TemporaryDirectory(prefix='civ13-dm-autoup-') as tmp:
            base_dir = Path(tmp)
            clock = [1000.0]
            civ_repo = str(base_dir / 'civ13-src')
            ps_repo = str(base_dir / 'ps13-src')
            kep_repo = str(base_dir / 'kepler-src')
            civ_host = self._host(1714, 'gaia', group_name='main-world')
            civ_host.next_update_check = 999.0
            ps_host = self._host(1750, 'ps13-lobby', group_name='pocket-stronghold')
            ps_host.next_update_check = 999.0
            kep_host = self._host(1760, 'kepler', group_name='kepler-station')
            kep_host.next_update_check = 999.0

            w_main = self._watch({
                'group': 'main-world', 'game': 'civ13', 'repository': civ_repo,
                'auto_update': True, 'auto_update_interval_minutes': 5,
                'fetch': 'origin', 'revision': 'origin/master',
            }, hosts=[civ_host])
            w_tdm = self._watch({
                'group': 'tdm', 'game': 'civ13', 'repository': civ_repo,
                'auto_update': True, 'auto_update_interval_minutes': 5,
                'fetch': 'origin', 'revision': 'origin/master',
            }, hosts=[])
            w_ps = self._watch({
                'group': 'pocket-stronghold', 'game': 'ps13', 'repository': ps_repo,
                'auto_update': True, 'auto_update_interval_minutes': 5,
                'fetch': 'origin', 'revision': 'HEAD',
            }, hosts=[ps_host])
            w_kep = self._watch({
                'group': 'kepler-station', 'game': 'kepler', 'repository': kep_repo,
                'auto_update': True, 'auto_update_interval_minutes': 5,
                'fetch': 'origin', 'revision': 'HEAD',
            }, hosts=[kep_host])

            platform = mock.Mock()
            platform.listening.return_value = False
            door = doorman.Doorman([civ_host, ps_host, kep_host], platform,
                                   clock=lambda: clock[0], wall=lambda: clock[0],
                                   groups=[w_main, w_tdm, w_ps, w_kep])
            door.next_supervise = 5000.0
            synced = []

            def fake_sync(repo, git='git', remote='origin', branch=None, platform=None):
                synced.append((repo, remote, branch))
                updated = repo in (ps_repo, kep_repo)
                return {'ok': True, 'updated': updated, 'before': '1' * 40, 'revision': '2' * 40}

            with mock.patch.object(gaia_host, 'sync_auto_update_source', side_effect=fake_sync), \
                    mock.patch('builtins.print'):
                wait = door.auto_update_sync(clock[0])

            self.assertEqual(wait, 300)
            self.assertEqual([item[0] for item in synced], [civ_repo, ps_repo, kep_repo])
            self.assertEqual(civ_host.next_update_check, 999.0)
            self.assertEqual(ps_host.next_update_check, 0.0)
            self.assertEqual(kep_host.next_update_check, 0.0)
            self.assertEqual(door.next_supervise, 0.0)

    def test_check_self_reload_is_noop_when_auto_update_is_disabled(self):
        import tempfile
        with tempfile.TemporaryDirectory(prefix='civ13-dm-noreexec-') as tmp:
            host = self._host(1714, 'gaia')
            self.assertFalse(host.config.get('auto_update', False))
            platform = mock.Mock()
            platform.listening.return_value = False
            reexec_calls = []
            script = Path(tmp) / 'gaia_host.py'
            script.write_text('# stub\n', encoding='utf-8')

            with mock.patch.object(gaia_host, 'host_scripts_fingerprint', return_value='fp-v1'):
                door = doorman.Doorman(
                    [host], platform,
                    raw_argv=['--config', 'D:/private/gaia-host.json', 'serve'],
                    script_path=script,
                    reexec=reexec_calls.append,
                )
                fake_sock = mock.Mock()
                door.server_socket = fake_sock

            with mock.patch.object(gaia_host, 'host_scripts_fingerprint', return_value='fp-v2'):
                self.assertFalse(door.check_self_reload())
            fake_sock.close.assert_not_called()
            self.assertEqual(reexec_calls, [])

    def test_check_self_reload_closes_socket_and_reexecs_when_host_scripts_change(self):
        import tempfile
        with tempfile.TemporaryDirectory(prefix='civ13-dm-reexec-') as tmp:
            host = self._host(1714, 'gaia')
            host.config['auto_update'] = True
            platform = mock.Mock()
            platform.listening.return_value = False
            reexec_calls = []
            script = Path(tmp) / 'gaia_host.py'
            script.write_text('# stub\n', encoding='utf-8')

            with mock.patch.object(gaia_host, 'host_scripts_fingerprint', return_value='fp-v1'):
                door = doorman.Doorman(
                    [host], platform,
                    raw_argv=['--group', '/srv/civ13/groups/main-world.json', 'serve'],
                    script_path=script,
                    reexec=reexec_calls.append,
                )
                fake_sock = mock.Mock()
                door.server_socket = fake_sock
                self.assertFalse(door.check_self_reload())
                self.assertEqual(reexec_calls, [])

            with mock.patch.object(gaia_host, 'host_scripts_fingerprint', return_value='fp-v2'), \
                    mock.patch('builtins.print'):
                self.assertTrue(door.check_self_reload())

            fake_sock.close.assert_called_once()
            self.assertIsNone(door.server_socket)
            self.assertEqual(len(reexec_calls), 1)
            self.assertEqual(
                reexec_calls[0],
                [sys.executable, '-I', '-B', str(script.resolve()), '--group', '/srv/civ13/groups/main-world.json', 'serve'],
            )
            with mock.patch.object(gaia_host, 'host_scripts_fingerprint', return_value='fp-v3'):
                self.assertFalse(door.check_self_reload())

    def test_reload_groups_dynamically_attaches_new_also_serve_companion(self):
        import tempfile
        with tempfile.TemporaryDirectory(prefix='civ13-dm-also-') as tmp:
            base_dir = Path(tmp)
            main_host = self._host(1714, 'gaia', group_name='main-world')
            kep_host = self._host(1760, 'kepler', group_name='kepler-station')
            main_path = base_dir / 'main-world.json'
            kep_path = base_dir / 'kepler-station.json'
            main_path.write_text('{}\n', encoding='utf-8')
            kep_path.write_text('{}\n', encoding='utf-8')

            w_main = self._watch({'group': 'main-world', 'also_serve': [str(kep_path)]}, hosts=[main_host])
            w_main.path = str(main_path)
            w_main.shard_group = mock.Mock()
            w_main.poll = mock.Mock(return_value=([main_host], [main_host]))

            w_kep = self._watch({'group': 'kepler-station'}, hosts=[kep_host])
            w_kep.path = str(kep_path)
            w_kep.supervise = mock.Mock(return_value={})

            platform = mock.Mock()
            platform.listening.return_value = False
            door = doorman.Doorman([main_host], platform, groups=[w_main])

            with mock.patch.object(gaia_host, 'also_served', return_value=[w_kep]), \
                    mock.patch('builtins.print'):
                door.reload_groups()

            self.assertIn(1760, door.instances)
            self.assertIn(w_kep, door.groups)
            self.assertIn(w_kep.supervise, door.supervisors)


# The inherited GaiaHostTests cases already run in test_gaia_host.
for name in [name for name in dir(base.GaiaHostTests) if name.startswith('test_')]:
    if name not in DoormanTests.__dict__:
        setattr(DoormanTests, name, None)

if __name__ == '__main__':
    unittest.main()
