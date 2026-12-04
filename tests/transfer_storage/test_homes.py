"""Home worlds: one region per account, decided by the coordinator over HTTP."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
import json
import os
import secrets
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import patch

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, ROOT)
from tools.transfer_storage.agent import make_server  # noqa: E402
from tools.transfer_storage.managed_returns import managed_join_effect  # noqa: E402
from tools.transfer_storage.coordinator import Coordinator, call, start_read_lane  # noqa: E402
from tools.transfer_storage.region import OUT, RegionStore, TransferError  # noqa: E402

TOKENS = {'alpha': 'a' * 40, 'beta': 'b' * 40, 'gamma': 'c' * 40}


class HomeTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.stores, self.servers, self.urls = {}, {}, {}
        for name in ('alpha', 'beta', 'gamma'):
            self.start(name)
        self.coordinator = self.new_coordinator()

    def start(self, name):
        store = RegionStore(os.path.join(self.tmp.name, name + '.sqlite'), name, 'g')
        server = make_server(store, TOKENS[name])
        threading.Thread(target=server.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True).start()
        self.stores[name], self.servers[name] = store, server
        self.urls[name] = 'http://127.0.0.1:%d' % server.server_address[1]

    def stop(self, name):
        self.servers[name].shutdown()
        self.servers[name].server_close()
        self.stores[name].close()

    def new_coordinator(self, file='coordinator.sqlite'):
        c = Coordinator(os.path.join(self.tmp.name, file), 'g', bootstrap_new_group=True)
        for name in self.stores:
            c.enroll(name, self.urls[name], TOKENS[name])
        return c

    def tearDown(self):
        for name in list(self.servers):
            self.stop(name)
        self.coordinator.close()
        self.tmp.cleanup()

    def ask(self, region, ckey, op='claim', dest=None, body_here=False):
        body = {'ckey': ckey, 'op': op}
        if dest:
            body['region'] = dest
        if body_here:
            body['body'] = True
        answer = call(self.urls[region], TOKENS[region], '/account', body)
        self.assertTrue(answer.get('ok'), answer)
        return answer['result']['verdict'] if op == 'claim' else answer['result']

    def test_first_claim_wins_and_other_regions_see_it(self):
        self.assertEqual('PENDING', self.ask('alpha', 'val'))
        self.assertEqual('PENDING', self.ask('beta', 'val'))
        self.assertEqual('PENDING', self.ask('alpha', 'val'), 'a repeated claim does not queue twice')
        self.assertEqual(2, self.coordinator.homes_once())
        self.assertEqual({'val': 'alpha'}, self.coordinator.homes())
        self.assertEqual('HOME', self.ask('alpha', 'val'))
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val'))
        self.assertEqual('ELSEWHERE', self.ask('gamma', 'val'))
        self.assertEqual(0, self.coordinator.homes_once(), 'answered claims need no new request')

    def test_managed_slot_uses_normal_start_land_and_keeps_home_on_release(self):
        owner = '@2managed@ada'
        self.coordinator.start_region = 'alpha'
        self.coordinator.homes_once()
        self.assertEqual('ELSEWHERE', self.ask('beta', owner))
        self.assertEqual('PENDING', self.ask('alpha', owner))
        self.assertEqual('PENDING', self.ask('alpha', owner))
        self.assertEqual(1, self.coordinator.homes_once())
        self.assertEqual({'state': 'HOME', 'region': 'alpha'}, self.coordinator.lobby_home(owner))
        self.assertEqual('CLEAR', self.stores['alpha'].lobby_account_status(owner)['state'])
        self.assertIsNone(self.coordinator.home('managed@ada'))
        self.assertIsNone(self.coordinator.home('@2managedada'))
        self.ask('alpha', owner, 'release')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('alpha', owner))
        self.assertEqual(0, self.coordinator.homes_once())

    def test_managed_escrow_requires_current_local_custody(self):
        owner = '@2managed@ada'
        payload = json.dumps({'kind': 'character', 'owner': owner})
        self.stores['alpha'].enroll('beta', OUT)
        with self.assertRaisesRegex(TransferError, 'custody is not clear'):
            self.stores['alpha'].begin_escrow('beta', [payload], fast=True)
        self.assertEqual('PENDING', self.ask('alpha', owner))
        self.coordinator.homes_once()
        self.ask('alpha', owner, 'depart', 'beta')
        self.coordinator.homes_once()
        self.assertEqual('beta', self.coordinator.home(owner))
        with self.assertRaisesRegex(TransferError, 'custody is not clear'):
            self.stores['alpha'].begin_escrow('beta', [payload], fast=True)
        self.assertEqual([], self.stores['alpha'].status()['active'])

    def test_plain_release_survives_restart_without_a_world_save_effect(self):
        owner = '@2managed@ada'
        self.coordinator.start_region = 'alpha'
        self.ask('alpha', owner)
        self.coordinator.homes_once()
        self.ask('alpha', owner, 'depart', 'beta')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('beta', owner))

        # An ordinary release changes the durable directory independently of
        # the world's last committed checkpoint. It is no witness of a death.
        checkpoint = {'generation': 'before-release', 'effects': [], 'ledger_seq': 0}
        saved = call(self.urls['beta'], TOKENS['beta'], '/save', checkpoint)
        self.assertTrue(saved['ok'], saved)
        self.ask('beta', owner, 'release')
        self.assertEqual(1, self.coordinator.homes_once())
        self.assertEqual([], self.stores['beta'].account_requests()['requests'])

        self.stop('beta')
        self.start('beta')
        self.coordinator.close()
        self.coordinator = self.new_coordinator()
        self.coordinator.start_region = 'alpha'
        self.assertEqual(0, self.coordinator.homes_once())
        self.assertEqual('alpha', self.coordinator.home(owner))
        target = self.stores['alpha'].lobby_account_status(owner)
        self.assertEqual(('alpha', 'CLEAR'), (target['home'], target['state']))
        self.assertGreater(target['home_ttl'], 0)

        loaded = call(self.urls['beta'], TOKENS['beta'], '/load', checkpoint)
        self.assertTrue(loaded['ok'], loaded)
        self.assertEqual([], loaded['result']['replay'])
        self.assertEqual(saved['result']['ledger_seq'], loaded['result']['ledger_seq'])

        # Ordinary resuscitation uses this same arrival operation after the
        # body is already alive. The previous destination snapshot cannot
        # reserve the replacement life against that later custody change.
        self.ask('beta', owner, 'arrive')
        self.assertEqual(1, self.coordinator.homes_once())
        self.assertEqual('beta', self.coordinator.home(owner))
        self.assertEqual('beta', self.stores['alpha'].lobby_account_status(owner)['home'])

    def managed_death_load(self, typed_release=False):
        owner = '@2managed@ada'
        record = {'v': 1, 'owner': owner, 'life': 'a' * 32, 'death': 'd' * 32,
                  'group': 'g', 'region': 'beta', 'deadline': [9501, 80]}
        self.coordinator.start_region = 'alpha'
        self.ask('alpha', owner)
        self.coordinator.homes_once()
        self.ask('alpha', owner, 'depart', 'beta')
        self.coordinator.homes_once()
        if typed_release:
            result = call(self.urls['beta'], TOKENS['beta'], '/account',
                          {'ckey': owner, 'op': 'release', 'record': record})
            self.assertTrue(result['ok'], result)
        else:
            self.ask('beta', owner, 'release')
        self.coordinator.homes_once()
        self.assertEqual('alpha', self.coordinator.home(owner))
        self.assertIsNone(self.managed_death_feed())
        status = self.stores['beta'].lobby_account_status(owner)
        witness = {'epoch': status['epoch'], 'rev': status['rev'], 'records': [record]}
        return {'generation': 'round-v2:' + '1' * 32, 'ledger_seq': 0, 'effects': [], 'managed_source_deaths': witness}

    def managed_death_feed(self):
        answer = call(self.urls['beta'], TOKENS['beta'], '/accounts')
        return answer['result'].get('managed_source_deaths')

    def managed_revival(self, source, record, owner=None):
        return call(*source, '/account', {'op': 'managed_revival', 'ckey': owner or record['owner'], 'record': record})

    def test_live_source_death_publication_requires_the_exact_save_acknowledgment(self):
        payload = self.managed_death_load(typed_release=True)
        witness = payload.pop('managed_source_deaths')
        record, = witness['records']
        source = self.urls['beta'], TOKENS['beta']
        proof = dict(generation=payload['generation'], ledger_seq=1, managed_source_deaths=witness)
        self.assertEqual({'published': False}, call(*source, '/save', proof)['result'])
        self.assertIsNone(self.managed_death_feed())
        self.assertEqual({'ledger_seq': 1}, call(*source, '/save', payload)['result'])
        self.assertIsNone(self.managed_death_feed(), 'a lost ordinary reply cannot publish a proof by itself')
        self.assertEqual({'published': False}, call(*source, '/save', dict(proof, ledger_seq=2))['result'])
        self.assertEqual({'published': True}, call(*source, '/save', proof)['result'])
        self.assertEqual({'published': True}, call(*source, '/save', proof)['result'])
        self.assertEqual([record], self.managed_death_feed()['records'])
        self.assertEqual(1, self.stores['beta'].ledger_seq())

        next_save = dict(payload, generation='round-v2:' + '5' * 32, ledger_seq=1)
        self.assertEqual({'ledger_seq': 2}, call(*source, '/save', next_save)['result'])
        self.assertEqual({'published': False}, call(*source, '/save', proof)['result'])
        self.assertIsNone(self.managed_death_feed())
        # Reconciliation still accepts stale ordinary effect reports, while
        # their new sequence cannot authorize a proof for an old generation.
        self.assertEqual({'ledger_seq': 3}, call(*source, '/save', payload)['result'])
        self.assertEqual({'published': False}, call(*source, '/save', dict(proof, ledger_seq=3))['result'])
        self.assertIsNone(self.managed_death_feed())

    def test_live_source_revival_before_acknowledgment_defeats_later_publication(self):
        payload = self.managed_death_load(typed_release=True)
        witness = payload.pop('managed_source_deaths')
        record, = witness['records']
        source = self.urls['beta'], TOKENS['beta']
        self.assertEqual({'allowed': True}, self.managed_revival(source, record)['result'])
        self.assertEqual({'ledger_seq': 1}, call(*source, '/save', payload)['result'])
        proof = dict(generation=payload['generation'], ledger_seq=1, managed_source_deaths=witness)
        self.assertEqual({'published': False}, call(*source, '/save', proof)['result'])
        self.assertIsNone(self.managed_death_feed())

    def test_managed_return_recovers_the_same_reservation_and_consumes_only_a_committed_save(self):
        load = self.managed_death_load(typed_release=True)
        record, = load['managed_source_deaths']['records']
        owner = record['owner']
        source, dest = (self.urls['beta'], TOKENS['beta']), (self.urls['alpha'], TOKENS['alpha'])
        old = {'generation': 'round-v2:' + '8' * 32, 'ledger_seq': 0, 'effects': []}
        self.assertTrue(call(*dest, '/load', old)['ok'])
        self.assertTrue(call(*source, '/load', load)['ok'])
        self.coordinator.homes_once()
        offer = self.stores['alpha'].lobby_account_status(owner)['managed_return']
        self.assertIsNone(offer['claim_id'])
        join = {'ckey': owner, 'op': 'managed_return', 'record': record['death']}
        self.assertEqual({}, call(*dest, '/account', dict(join, ckey='@3managed@ada'))['result'])
        self.assertEqual({}, call(*dest, '/account', dict(join, record='c' * 32))['result'])
        self.assertEqual('PENDING', call(*dest, '/account', join)['result']['verdict'])
        self.coordinator.homes_once()  # durable intent and acknowledgement to the destination
        reserved = []

        def lose_reservation_reply(url, token, path, body=None, **kwargs):
            result = call(url, token, path, body, **kwargs)
            if path == '/account' and body.get('op') == 'managed_reserve':
                reserved.append(result['result'])
                raise TimeoutError('fixture drops the source reply after reservation')
            return result

        with patch('tools.transfer_storage.coordinator.call', side_effect=lose_reservation_reply):
            self.coordinator.homes_once()
        receipt, = reserved
        self.assertEqual({'allowed': False}, self.managed_revival(source, record)['result'])
        self.coordinator.close()
        self.coordinator = self.new_coordinator()
        self.coordinator.start_region = 'alpha'
        self.coordinator.homes_once()
        grant = self.stores['alpha'].lobby_account_status(owner)['managed_return']
        self.assertEqual(receipt['claim_id'], grant['claim_id'])
        self.assertEqual(receipt['new_life'], grant['new_life'])
        begin = {'ckey': owner, 'op': 'managed_begin', 'record': grant['claim_id']}
        expected = {'claim_id': grant['claim_id'], 'new_life': grant['new_life']}
        self.assertEqual({}, call(*dest, '/account', dict(begin, ckey='@3managed@ada'))['result'])
        self.assertEqual(expected, call(*dest, '/account', begin)['result'])
        self.assertNotIn('managed_return_saved', self.stores['alpha'].lobby_account_status(owner))

        # Crash before the save: the old generation can retry the same life.
        self.stop('alpha')
        self.start('alpha')
        self.coordinator.enroll('alpha', self.urls['alpha'], TOKENS['alpha'])
        dest = self.urls['alpha'], TOKENS['alpha']
        self.assertTrue(call(*dest, '/load', old)['ok'])
        self.coordinator.homes_once()
        self.assertEqual(expected, call(*dest, '/account', begin)['result'])

        wrong_owner = {'generation': 'round-v2:' + '7' * 32, 'ledger_seq': 1,
                       'effects': [managed_join_effect('@3managed@ada', grant['new_life'], grant['claim_id'])]}
        self.assertTrue(call(*dest, '/load', wrong_owner)['ok'])
        self.assertNotIn('managed_return_saved', self.stores['alpha'].lobby_account_status(owner))
        self.assertEqual({}, call(*dest, '/account', begin)['result'])

        # The disk save is complete before the agent sees the save receipt.
        completed = {'generation': 'round-v2:' + '9' * 32, 'ledger_seq': 2,
                     'effects': [managed_join_effect(owner, grant['new_life'], grant['claim_id'])]}
        self.stop('alpha')
        self.start('alpha')
        self.coordinator.enroll('alpha', self.urls['alpha'], TOKENS['alpha'])
        dest = self.urls['alpha'], TOKENS['alpha']
        self.assertTrue(call(*dest, '/load', completed)['ok'])
        self.assertTrue(call(*dest, '/load', completed)['ok'])
        self.coordinator.homes_once()
        status = self.stores['alpha'].lobby_account_status(owner)
        self.assertEqual(expected, status['managed_return_saved'])
        self.assertNotIn('managed_return', status)
        self.assertEqual({}, call(*dest, '/account', begin)['result'])
        self.assertEqual({}, call(*dest, '/account', join)['result'])
        self.assertEqual({'allowed': False}, self.managed_revival(source, record)['result'])
        self.assertEqual(1, self.coordinator.db.execute(
            'SELECT consumed FROM managed_return WHERE owner=?', (owner,)).fetchone()[0])

    def test_untyped_managed_release_routes_home_without_return_authority(self):
        load = self.managed_death_load()
        self.assertTrue(call(self.urls['beta'], TOKENS['beta'], '/load', load)['ok'])
        self.coordinator.homes_once()
        self.assertNotIn('managed_return', self.stores['alpha'].lobby_account_status('@2managed@ada'))

    def test_revival_that_wins_against_a_queued_join_keeps_the_source_life(self):
        load = self.managed_death_load(typed_release=True)
        record, = load['managed_source_deaths']['records']
        owner = record['owner']
        source, dest = (self.urls['beta'], TOKENS['beta']), (self.urls['alpha'], TOKENS['alpha'])
        self.assertTrue(call(*source, '/load', load)['ok'])
        self.coordinator.homes_once()
        self.assertEqual('PENDING', call(*dest, '/account',
                            {'op': 'managed_return', 'ckey': owner, 'record': record['death']})['result']['verdict'])
        self.coordinator.homes_once()
        self.assertTrue(self.coordinator.managed_return_locked(owner))
        self.assertEqual({'allowed': True}, self.managed_revival(source, record)['result'])
        self.ask('beta', owner, 'arrive')
        self.coordinator.homes_once()
        self.assertFalse(self.coordinator.managed_return_locked(owner))
        self.coordinator.homes_once()
        self.assertEqual('beta', self.coordinator.home(owner))
        self.assertNotIn('managed_return', self.stores['alpha'].lobby_account_status(owner))

    def test_managed_source_revival_before_load_vetoes_claim_after_restart(self):
        load = self.managed_death_load()
        record, = load['managed_source_deaths']['records']
        source = self.urls['beta'], TOKENS['beta']
        self.assertFalse(self.managed_revival(source, record, '@3managed@ada').get('ok'))
        self.assertEqual({'allowed': True}, self.managed_revival(source, record)['result'])
        self.stop('beta')
        self.start('beta')
        source = self.urls['beta'], TOKENS['beta']
        view = load['managed_source_deaths']
        self.stores['beta'].apply_homes(view['epoch'], view['rev'], [], [], start_region='alpha')
        loaded = call(*source, '/load', load)['result']
        witness = dict(epoch=view['epoch'], rev=view['rev'], generation=load['generation'], seq=loaded['ledger_seq'])
        self.assertIsNone(self.managed_death_feed())
        self.assertIsNone(self.stores['beta'].reserve_managed_death(record, witness, '1' * 32))
        self.assertEqual({'allowed': True}, self.managed_revival(source, record)['result'])

    def test_managed_source_claim_checks_exact_death_and_retries_with_one_life(self):
        load = self.managed_death_load()
        source = self.urls['beta'], TOKENS['beta']
        self.assertTrue(call(*source, '/load', load)['ok'])
        frame = self.managed_death_feed()
        record, = frame.pop('records')
        store = self.stores['beta']
        claim_id = '2' * 32
        for changed in (dict(frame, generation='round-v2:' + '7' * 32), dict(frame, rev=frame['rev'] - 1),
                        dict(frame, seq=frame['seq'] + 1), dict(frame, epoch='wrong')):
            self.assertIsNone(store.reserve_managed_death(record, changed, claim_id), changed)
        for changed in (dict(record, owner='@3managed@ada'), dict(record, life='b' * 32),
                        dict(record, death='e' * 32)):
            self.assertIsNone(store.reserve_managed_death(changed, frame, claim_id), changed)
        just_before = (946684800 * 10 + record['deadline'][0] * 864000 + record['deadline'][1] - 1) * 100_000_000
        with patch('tools.transfer_storage.region.time.time_ns', return_value=just_before):
            self.assertIsNone(store.reserve_managed_death(record, frame, claim_id))
        receipt = store.reserve_managed_death(record, frame, claim_id)
        self.assertEqual('alpha', receipt['destination'])
        self.assertNotEqual(record['life'], receipt['new_life'])
        self.assertIsNone(self.managed_death_feed())
        self.assertEqual({'allowed': False}, self.managed_revival(source, record)['result'])
        self.stop('beta')
        self.start('beta')
        self.assertEqual(receipt, self.stores['beta'].reserve_managed_death(record, frame, claim_id))
        self.assertIsNone(self.stores['beta'].reserve_managed_death(record, frame, '3' * 32))
        source = self.urls['beta'], TOKENS['beta']
        self.assertEqual({'allowed': False}, self.managed_revival(source, record)['result'])
        self.assertEqual('alpha', self.coordinator.home(record['owner']))

    def test_managed_source_claim_and_live_revival_compete_across_connections(self):
        load = self.managed_death_load()
        source = self.urls['beta'], TOKENS['beta']
        self.assertTrue(call(*source, '/load', load)['ok'])
        frame = self.managed_death_feed()
        record, = frame.pop('records')
        simultaneous = threading.Barrier(2, timeout=4)

        def claim(store):
            simultaneous.wait()
            return store.reserve_managed_death(record, frame, '4' * 32)

        def revive():
            simultaneous.wait()
            return self.managed_revival(source, record)['result']['allowed']

        with closing(RegionStore(os.path.join(self.tmp.name, 'beta.sqlite'), 'beta', 'g')) as other:
            other.apply_homes(frame['epoch'], frame['rev'], [], [], start_region='alpha')
            with ThreadPoolExecutor(max_workers=2) as pool:
                pending_claim, pending_revive = pool.submit(claim, other), pool.submit(revive)
                receipt, revived = pending_claim.result(timeout=10), pending_revive.result(timeout=10)
        self.assertNotEqual(bool(receipt), revived)
        self.assertIsNone(self.managed_death_feed())
        self.assertEqual('alpha', self.coordinator.home(record['owner']))

    def test_managed_death_feed_survives_restart_and_revocation_by_resuscitation(self):
        load = self.managed_death_load()
        record = load['managed_source_deaths']['records'][0]
        owner = record['owner']
        answer = call(self.urls['beta'], TOKENS['beta'], '/load', load)
        self.assertTrue(answer['ok'], answer)
        self.assertEqual([record], self.managed_death_feed()['records'])
        self.assertEqual('alpha', self.coordinator.home(owner))
        self.assertNotIn('managed_source_deaths', self.stores['alpha'].lobby_account_status(owner))

        self.stop('beta')
        self.start('beta')
        self.coordinator.close()
        self.coordinator = self.new_coordinator()
        self.coordinator.start_region = 'alpha'
        self.assertIsNone(self.managed_death_feed(), 'a reopened source needs a fresh home snapshot')
        self.coordinator.homes_once()
        self.assertEqual([record], self.managed_death_feed()['records'])
        self.ask('beta', owner, 'arrive')
        self.assertIsNone(self.managed_death_feed(), 'ordinary resuscitation supersedes the observation immediately')
        self.assertTrue(call(self.urls['beta'], TOKENS['beta'], '/load', load)['ok'])
        self.assertIsNone(self.managed_death_feed(), 'a repeated load cannot restore the report')
        self.coordinator.homes_once()
        self.assertEqual('beta', self.coordinator.home(owner))

    def test_managed_death_feed_requires_exact_view_and_well_formed_record(self):
        original = self.managed_death_load()
        source = self.urls['beta'], TOKENS['beta']
        # Each bad observation arrives with a valid new transfer generation.
        # Optional evidence must never change the ordinary load verdict.
        for seq, change in enumerate(({'owner': '@3managed@ada'}, {'life': 'unknown'},
                                      {'deadline': [9501, 864000]}, {'region': 'alpha'}, {})):
            with self.subTest(change=change):
                report = json.loads(json.dumps(original))
                report.update(generation=f'round-v2:{seq + 1:032x}', ledger_seq=seq)
                witness = report['managed_source_deaths']
                witness['records'][0].update(change)
                if not change:
                    witness['rev'] -= 1
                self.assertTrue(call(*source, '/load', report)['ok'])
                self.assertIsNone(self.managed_death_feed())
        current = dict(original, generation='round-v2:' + '6' * 32, ledger_seq=5)
        self.assertTrue(call(*source, '/load', current)['ok'])
        self.assertIsNotNone(self.managed_death_feed())
        self.ask('alpha', 'other')
        self.coordinator.homes_once()
        self.assertIsNone(self.managed_death_feed(), 'an observation cannot carry over to a new home revision')
        self.assertTrue(call(*source, '/load', current)['ok'])
        self.assertIsNone(self.managed_death_feed())

    def test_managed_death_feed_is_superseded_by_a_new_save_and_ignores_old_load(self):
        report = self.managed_death_load()
        source = self.urls['beta'], TOKENS['beta']
        self.assertTrue(call(*source, '/load', report)['ok'])
        self.assertIsNotNone(self.managed_death_feed())
        revived = {'generation': 'round-v2:' + '2' * 32, 'ledger_seq': 1, 'effects': []}
        self.assertTrue(call(*source, '/save', revived)['ok'])
        self.assertIsNone(self.managed_death_feed())
        self.assertTrue(call(*source, '/load', revived)['ok'])
        self.assertIsNone(self.managed_death_feed())
        self.assertTrue(call(*source, '/load', report).get('held'))
        self.assertIsNone(self.managed_death_feed())

    def test_inactive_assignment_is_atomic_across_two_home_shards(self):
        shared = {'alpha': '@2shared', 'beta': '@3shared'}
        grants = dict(alpha='a' * 32, beta='b' * 32)
        for region, owner in (*shared.items(), ('alpha', '@2other'), ('beta', '@2another')):
            self.ask(region, owner, 'arrive')
        self.coordinator.homes_once()
        homes = self.coordinator.homes()
        stop = threading.Event()
        lane = start_read_lane(os.path.join(self.tmp.name, 'coordinator.sqlite'), self.coordinator, stop,
                               0.05, None, custody=True)

        def ask(region, owner, grant, operation):
            body = {'owner': owner, 'grant': grant, 'operation': operation, 'id': secrets.token_hex(16)}
            deadline = time.monotonic() + 4
            while time.monotonic() < deadline:
                reply = call(self.urls[region], TOKENS[region], '/inactive-custody/lookup', body)
                self.assertTrue(reply['ok'], reply)
                state = reply['result']['state']
                if state != 'WAITING':
                    return state
                time.sleep(0.02)
            self.fail(f'{operation} did not return for {owner}')

        barrier = threading.Barrier(2)

        def contend(region):
            barrier.wait(timeout=2)
            return region, ask(region, shared[region], grants[region], 'acquire')

        try:
            with ThreadPoolExecutor(max_workers=2) as worlds:
                results = dict(worlds.map(contend, shared))
            self.assertCountEqual(results.values(), ['LOCAL', 'BUSY'])
            winner, = (region for region, value in results.items() if value == 'LOCAL')
            later, = (region for region, value in results.items() if value == 'BUSY')
            self.coordinator.close()
            self.coordinator = self.new_coordinator()
            self.assertEqual('BUSY', ask(later, shared[later], grants[later], 'acquire'))
            self.assertEqual('LOCAL', ask('alpha', '@2other', 'c' * 32, 'acquire'))
            self.assertEqual('LOCAL', ask('beta', '@2another', 'd' * 32, 'acquire'))
            self.assertEqual('RELEASED', ask(winner, shared[winner], grants[winner], 'release'))
            self.assertEqual('LOCAL', ask(later, shared[later], 'e' * 32, 'acquire'))
            self.assertEqual('STALE', ask(winner, shared[winner], grants[winner], 'award'))
            self.assertEqual('STALE', ask(winner, shared[winner], grants[winner], 'release'))
            self.assertEqual('LOCAL', ask(later, shared[later], 'e' * 32, 'award'))
            self.assertEqual(homes, self.coordinator.homes())
        finally:
            stop.set()
            lane.join()

    def test_a_trip_moves_the_home_and_blocks_the_source_meanwhile(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.ask('alpha', 'val', 'depart', 'beta')
        # Between the gate and the next pass the source cannot start a new character.
        self.assertEqual('PENDING', self.ask('alpha', 'val'))
        self.coordinator.homes_once()
        self.assertEqual('ELSEWHERE', self.ask('alpha', 'val'))
        self.ask('beta', 'val', 'arrive')
        self.assertEqual('PENDING', self.ask('beta', 'val'), 'the arrival is not decided yet')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('beta', 'val'))
        self.assertEqual({'val': 'beta'}, self.coordinator.homes())

    def test_no_new_character_while_one_is_travelling_here(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        body = json.dumps({'v': 1, 'kind': 'character', 'owner': 'val', 'name': 'Pepijn'})
        # beta cannot take the trip yet (held or down): it waits in alpha's escrow.
        self.stores['alpha'].enroll('beta', 'out')
        self.stores['alpha'].begin_escrow('beta', [body], fast=True)
        self.assertEqual([{'ckey': 'val', 'region': 'beta'}], self.stores['alpha'].account_requests()['travelling'])
        self.ask('alpha', 'val', 'depart', 'beta')
        self.coordinator.homes_once()
        # Home moved at departure, but beta's lobby must not offer a new character.
        self.assertEqual({'val': 'beta'}, self.coordinator.homes())
        self.assertEqual('ELSEWHERE', self.ask('alpha', 'val'), 'the source points to the new home once it is known')
        answer = call(self.urls['beta'], TOKENS['beta'], '/account', {'ckey': 'val', 'op': 'claim'})['result']
        self.assertEqual(('TRAVELLING', 'alpha'), (answer['verdict'], answer['from']))
        self.assertEqual('HOME', self.ask('beta', 'val', body_here=True), 'a living character already there is still played')
        # alpha goes quiet; beta still knows on the next pass.
        self.stop('alpha')
        del self.servers['alpha']
        self.coordinator.homes_once()
        self.assertEqual('TRAVELLING', self.ask('beta', 'val'))
        # The character is built in beta: the arrival ends the wait even though alpha never reported again.
        self.ask('beta', 'val', 'arrive')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('beta', 'val'))

    def test_reconnect_waits_for_the_source_to_return_a_character(self):
        self.ask('alpha', 'val')
        self.ask('alpha', 'other')
        self.coordinator.homes_once()
        self.stores['alpha'].enroll('beta', 'out')
        self.stores['beta'].enroll('alpha', 'in')
        body = json.dumps({'v': 1, 'kind': 'character', 'owner': 'val', 'name': 'Pepijn'})
        source = self.urls['alpha'], TOKENS['alpha']
        escrow = call(*source, '/escrow', {'peer': 'beta', 'payloads': [body], 'fast': True})['result']
        # The player was disconnected after escrow and the source has not told
        # the coordinator about the departure. The source is still their home.
        claim = call(*source, '/account', {'ckey': 'val', 'op': 'claim'})['result']
        self.assertEqual(('TRAVELLING', 'alpha', True), (claim['verdict'], claim['home'], claim.get('source_escrow')))
        self.assertEqual('HOME', self.ask('alpha', 'other'))

        self.assertTrue(call(*source, '/abort', {'transfer_id': escrow['transfer_id']})['ok'])
        self.assertEqual('TRAVELLING', self.ask('alpha', 'val'), 'wait for the peer to acknowledge the cancel')
        for _ in range(3):
            self.coordinator.relay_once()
        self.assertEqual('TRAVELLING', self.ask('alpha', 'val'), 'wait for the source to rebuild the body')
        returned = call(*source, '/return', {'transfer_id': escrow['transfer_id'], 'fast': True})['result']
        self.assertEqual([body], returned['payloads'])
        self.ask('alpha', 'val', 'arrive')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('alpha', 'val', body_here=True))

    def test_loading_a_checkpoint_clears_the_unconfirmed_departure_hold(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.stores['alpha'].enroll('beta', 'out')
        body = json.dumps({'v': 1, 'kind': 'character', 'owner': 'val'})
        source = self.urls['alpha'], TOKENS['alpha']
        self.assertTrue(call(*source, '/escrow', {'peer': 'beta', 'payloads': [body]})['ok'])
        self.assertEqual('TRAVELLING', self.ask('alpha', 'val'))
        self.assertEqual('HOME', self.ask('alpha', 'val', body_here=True), 'a surviving local body can be reclaimed')

        # The loaded world predates the departure and still owns the body.
        result = call(*source, '/load', {'generation': 'checkpoint', 'effects': [], 'ledger_seq': 0})['result']
        self.assertEqual([], result['replay'])
        self.assertEqual('HOME', self.ask('alpha', 'val'))

    def test_a_refused_trip_comes_home(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.ask('alpha', 'val', 'depart', 'beta')
        self.coordinator.homes_once()
        # beta refused; the character is rebuilt at the source.
        self.ask('alpha', 'val', 'arrive')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('alpha', 'val'))
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val'))

    def test_a_refused_trip_decided_in_one_pass_stays_home(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        # The depart and the refused trip's return land in the same pass.
        self.ask('alpha', 'val', 'depart', 'beta')
        self.ask('alpha', 'val', 'arrive')
        self.coordinator.homes_once()
        self.assertEqual({'val': 'alpha'}, self.coordinator.homes())
        self.assertEqual('HOME', self.ask('alpha', 'val'))
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val'))

    def test_a_lost_ledger_keeps_a_living_character_where_it_is(self):
        self.coordinator.close()
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'm1.sqlite'), 'g', 'alpha', bootstrap_new_group=True)
        for name in self.stores:
            self.coordinator.enroll(name, self.urls[name], TOKENS[name])
        self.ask('alpha', 'val', 'depart', 'beta')
        self.ask('beta', 'val', 'arrive')
        self.coordinator.homes_once()
        self.assertEqual({'val': 'beta'}, self.coordinator.homes())
        # A replacement must not clear surviving agent homes.
        self.coordinator.close()
        self.coordinator = self.new_coordinator('replacement.sqlite')
        self.assertEqual(0, self.coordinator.homes_once())
        self.assertEqual({}, self.coordinator.homes())
        self.assertEqual('HOME', self.ask('beta', 'val'))
        self.assertEqual('ELSEWHERE', self.ask('alpha', 'val'))

    def test_a_body_claim_does_not_override_a_home(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val', body_here=True))
        self.coordinator.homes_once()
        self.assertEqual({'val': 'alpha'}, self.coordinator.homes())

    def test_departure_from_a_region_that_is_not_home_changes_nothing(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.ask('beta', 'val', 'depart', 'gamma')
        self.coordinator.homes_once()
        self.assertEqual({'val': 'alpha'}, self.coordinator.homes())

    def test_death_frees_the_home_only_where_it_is(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.ask('beta', 'val', 'release')
        self.coordinator.homes_once()
        self.assertEqual({'val': 'alpha'}, self.coordinator.homes(), 'a release from elsewhere is ignored')
        self.ask('alpha', 'val', 'release')
        self.coordinator.homes_once()
        self.assertEqual({}, self.coordinator.homes())
        self.assertEqual('PENDING', self.ask('gamma', 'val'), 'a freed account may start anywhere')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('gamma', 'val'))
        self.assertEqual('ELSEWHERE', self.ask('alpha', 'val'))

    def test_arrival_is_decided_before_a_competing_claim(self):
        self.ask('beta', 'val', 'arrive')
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.assertEqual({'val': 'beta'}, self.coordinator.homes())

    def test_an_unreachable_agent_waits_and_catches_up(self):
        self.ask('alpha', 'val')
        self.stop('gamma')
        self.coordinator.homes_once()
        self.start('gamma')
        self.coordinator.enroll('gamma', self.urls['gamma'], TOKENS['gamma'])
        self.ask('beta', 'kim')
        self.coordinator.homes_once()
        self.assertEqual('ELSEWHERE', self.ask('gamma', 'val'), 'missed rows arrive on the next pass')
        self.assertEqual('ELSEWHERE', self.ask('gamma', 'kim'))

    def test_a_lost_coordinator_file_starts_a_new_ledger(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.coordinator.close()
        self.coordinator = self.new_coordinator('fresh.sqlite')
        self.coordinator.homes_once()
        self.assertEqual('quarantined', self.coordinator.recovery_status()['state'])
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val'))
        self.assertEqual(0, self.coordinator.homes_once())
        self.assertEqual('HOME', self.ask('alpha', 'val'))

    def test_a_lost_acknowledgement_never_replays_an_old_request(self):
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.ask('beta', 'val', 'arrive')
        # beta's agent misses the answer, so its arrive stays queued there.
        original = self.stores['beta'].apply_homes
        self.stores['beta'].apply_homes = lambda *a, **k: (_ for _ in ()).throw(TransferError('lost'))
        self.assertEqual(1, self.coordinator.homes_once())
        self.assertEqual({'val': 'beta'}, self.coordinator.homes())
        # An admin moves the account by hand; the stale arrive must not undo it.
        self.coordinator.db.execute('BEGIN IMMEDIATE')
        self.coordinator._set_home('val', 'gamma')
        self.coordinator.db.execute('COMMIT')
        self.stores['beta'].apply_homes = original
        self.assertEqual(0, self.coordinator.homes_once(), 'the queued arrive was already decided')
        self.assertEqual({'val': 'gamma'}, self.coordinator.homes())
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val'))
        self.assertEqual([], self.stores['beta'].account_requests()['requests'], 'the late answer acknowledged it')

    def test_mainland_is_where_everyone_starts_and_returns_after_death(self):
        self.coordinator.close()
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'main.sqlite'), 'g', 'alpha', bootstrap_new_group=True)
        for name in self.stores:
            self.coordinator.enroll(name, self.urls[name], TOKENS[name])
        self.coordinator.homes_once()  # agents learn the mainland
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val'), 'a new player cannot start off the mainland')
        self.assertEqual('alpha', self.stores['beta'].account('val', 'claim')['home'])
        self.assertEqual('PENDING', self.ask('alpha', 'val'))
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('alpha', 'val'))
        # Travel out, then die abroad: back to the mainland, not free.
        self.ask('alpha', 'val', 'depart', 'beta')
        self.ask('beta', 'val', 'arrive')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('beta', 'val'))
        self.ask('beta', 'val', 'release')
        self.coordinator.homes_once()
        self.assertEqual({'val': 'alpha'}, self.coordinator.homes())
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val'))
        self.assertEqual('ELSEWHERE', self.ask('gamma', 'val'))
        self.assertEqual('HOME', self.ask('alpha', 'val'))
        # Dying on the mainland keeps the mainland.
        self.ask('alpha', 'val', 'release')
        self.coordinator.homes_once()
        self.assertEqual({'val': 'alpha'}, self.coordinator.homes())

    def test_a_start_region_apart_from_the_mainland_takes_new_and_fallen_characters(self):
        # The host's start_region (Gaia) while the mainland (North America) keeps the era.
        self.coordinator.close()
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'start.sqlite'), 'g', 'alpha', bootstrap_new_group=True,
                                       start_region='gamma')
        for name in self.stores:
            self.coordinator.enroll(name, self.urls[name], TOKENS[name])
        self.coordinator.homes_once()  # agents learn the mainland and the start region
        self.assertEqual('gamma', self.stores['alpha'].start_region())
        self.assertEqual('alpha', self.stores['alpha'].lands()['mainland'])
        self.assertEqual('gamma', self.stores['beta'].lands()['start_region'])
        # A new player at the mainland (the gate) is sent to the start region.
        self.assertEqual('ELSEWHERE', self.ask('alpha', 'new'))
        self.assertEqual('gamma', self.stores['alpha'].account('new', 'claim')['home'])
        self.ask('alpha', 'new')
        self.coordinator.homes_once()
        self.assertEqual({}, self.coordinator.homes(), 'the mainland cannot claim a new player')
        self.assertEqual('PENDING', self.ask('gamma', 'new'))
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('gamma', 'new'))
        # An existing mainland home stays put, and so does a death there with a bed
        # (DM sends no release then); a death without one goes to the start region.
        self.coordinator._set_home('old', 'alpha')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('alpha', 'old'), 'an existing character keeps its home')
        self.ask('alpha', 'old', 'release')
        self.coordinator.homes_once()
        self.assertEqual('gamma', self.coordinator.home('old'))
        self.assertEqual('ELSEWHERE', self.ask('alpha', 'old'))
        # Back on the mainland: a coordinator without a start region uses it.
        self.coordinator.close()
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'start.sqlite'), 'g', 'alpha')
        for name in self.stores:
            self.coordinator.enroll(name, self.urls[name], TOKENS[name])
        self.coordinator.homes_once()
        self.assertEqual('alpha', self.stores['beta'].start_region())

    def test_a_home_with_nothing_left_in_it_goes_back_to_the_start_region(self):
        # region_home_stranded(): a home in beta whose world lost the character
        # (no living body, no bed) sends a release on Join, and the next
        # character is sent to the start region; an arrival later takes it back.
        self.coordinator.close()
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'stranded.sqlite'), 'g', 'gamma', bootstrap_new_group=True,
                                       start_region='gamma')
        for name in self.stores:
            self.coordinator.enroll(name, self.urls[name], TOKENS[name])
        self.coordinator._set_home('val', 'beta')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('beta', 'val'))
        self.ask('beta', 'val', 'release')
        self.assertEqual('PENDING', self.ask('beta', 'val'), 'Join keeps waiting while the release is queued')
        self.coordinator.homes_once()
        self.assertEqual('gamma', self.coordinator.home('val'))
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val'))
        self.assertEqual('gamma', self.stores['beta'].account('val', 'claim')['home'])
        self.assertEqual('HOME', self.ask('gamma', 'val'))
        # A character that was still on its way to beta takes the home back once built.
        self.ask('beta', 'val', 'arrive')
        self.coordinator.homes_once()
        self.assertEqual('beta', self.coordinator.home('val'))

    def test_an_older_coordinator_without_a_start_region_means_the_mainland(self):
        store = self.stores['beta']
        store.apply_homes('e1', 0, [], [], reset=True, mainland='alpha')
        self.assertEqual('alpha', store.start_region())
        self.assertEqual('alpha', store.account('val', 'claim')['home'])

    def test_a_raid_death_sends_the_home_back_where_the_raider_came_from(self):
        # region_raid.dm: a raid world notes a death as a depart to the origin.
        self.coordinator.close()
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'main.sqlite'), 'g', 'alpha', bootstrap_new_group=True)
        for name in self.stores:
            self.coordinator.enroll(name, self.urls[name], TOKENS[name])
        self.coordinator.homes_once()
        self.ask('alpha', 'val')
        self.coordinator.homes_once()
        self.ask('alpha', 'val', 'depart', 'gamma')
        self.ask('gamma', 'val', 'arrive')
        self.coordinator.homes_once()
        self.assertEqual({'val': 'gamma'}, self.coordinator.homes())
        # gamma -> raid world beta, then death there.
        self.ask('gamma', 'val', 'depart', 'beta')
        self.ask('beta', 'val', 'arrive')
        self.coordinator.homes_once()
        self.assertEqual('HOME', self.ask('beta', 'val'))
        self.ask('beta', 'val', 'depart', 'gamma')
        self.coordinator.homes_once()
        self.assertEqual({'val': 'gamma'}, self.coordinator.homes(), 'home, not the mainland')
        self.assertEqual('HOME', self.ask('gamma', 'val'))
        self.assertEqual('ELSEWHERE', self.ask('beta', 'val'))

    def test_bad_requests_are_refused(self):
        store = self.stores['alpha']
        for ckey, op, region in (('Val', 'claim', None), ('', 'claim', None), ('x' * 33, 'claim', None),
                                 ('val', 'steal', None), ('val', 'depart', None), ('val', 'depart', 'alpha')):
            with self.assertRaises(TransferError):
                store.account(ckey, op, region)
        with self.assertRaises(TransferError):
            store.apply_homes('', 1, [], [])


if __name__ == '__main__':
    unittest.main()
