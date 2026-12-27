"""Cross-region radio: the ephemeral ring, the agent routes and the coordinator fan-out."""
from concurrent.futures import ThreadPoolExecutor
import json
import os
import sys
import tempfile
import threading
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, ROOT)
from tools.transfer_storage.agent import make_server  # noqa: E402
from tools.transfer_storage.coordinator import Coordinator, call  # noqa: E402
from tools.transfer_storage.radio import INBOX_CHANNEL_BYTES, MAX_BATCH, MAX_OOC, RING, TTL, RadioError, RadioRelay  # noqa: E402
from tools.transfer_storage.region import RegionStore  # noqa: E402

TOKENS = {'alpha': 'a' * 40, 'beta': 'b' * 40, 'gamma': 'c' * 40}


class Clock:
    def __init__(self):
        self.now = 1000.0

    def __call__(self):
        return self.now


def envelope(**overrides):
    base = {'key': 'village', 'frequency': 150, 'name': 'Ada', 'message': 'hello over there',
            'language': 'Latin', 'verb': 'says', 'relay': 'north mast', 'condition': 80, 'ckey': 'ada'}
    base.update(overrides)
    return base


def strike(**overrides):
    base = {'target': 'beta', 'mode': 'spotter', 'party': 'civ:orbit:Delta', 'station': 'orbital battery',
            'ckey': 'ada', 'x': 40, 'y': 50, 'z': 0, 'shells': 3}
    base.update(overrides)
    return base


def ooc(**overrides):
    base = {'name': 'Ada', 'ckey': 'ada', 'message': 'anyone on the moon?', 'style': 'everyone'}
    base.update(overrides)
    return base


def asay(**overrides):
    base = {'name': 'Val', 'ckey': 'val', 'message': 'check the moon base', 'rank': 'Captain'}
    base.update(overrides)
    return base


def announce(**overrides):
    base = {'name': 'Val', 'ckey': 'val', 'message': 'Server restart in ten minutes.\nFind a bed.'}
    base.update(overrides)
    return base


class RingTests(unittest.TestCase):
    def setUp(self):
        self.clock = Clock()
        self.relay = RadioRelay('alpha', 'g', self.clock)

    def test_batched_inbox_drops_expired_lines_even_behind_newer_ones(self):
        fresh = RadioRelay('beta', 'g', self.clock)
        older = RadioRelay('gamma', 'g', self.clock)
        older.ooc_send(ooc(message='expires soon'))
        self.clock.now += TTL - 1
        fresh.ooc_send(ooc(message='still fresh'))
        for source in (fresh, older):
            self.relay.deliver_ooc(source.outbox()['ooc'])
        self.clock.now += 2
        self.assertEqual(['still fresh'], [row['message'] for row in self.relay.message_inbox(['ooc'])['ooc']])
        self.assertEqual(1, self.relay.status()['dropped'])

    def test_send_validates_and_queues(self):
        ident = self.relay.send(envelope())
        out = self.relay.outbox()
        self.assertEqual(1, len(out['envelopes']))
        sent = out['envelopes'][0]
        self.assertEqual(ident, sent['id'])
        self.assertEqual(('g', 'alpha', 'village', 150, 'hello over there'),
                         (sent['group'], sent['source'], sent['key'], sent['frequency'], sent['message']))
        self.assertEqual([], self.relay.outbox()['envelopes'])  # handed out once
        for bad in (envelope(key='Village'), envelope(key=''), envelope(key='x' * 17),
                    envelope(frequency=0), envelope(frequency=3000001), envelope(frequency=150.5), envelope(frequency=True),
                    envelope(message=''), envelope(message='m' * 257), envelope(name=''),
                    envelope(condition=101), envelope(condition='fine'), 'not an object'):
            with self.assertRaises(RadioError):
                self.relay.send(bad)
        self.assertEqual(150, self.relay.send(envelope(frequency=150.0)) and 150)
        for band_freq in (1, 1000, 7100, 40000, 446000, 3000000):
            self.assertTrue(self.relay.send(envelope(frequency=band_freq)))
        self.relay.send(envelope(frequency='Red (private)'))  # named faction channels pass as text

    def test_send_batch_checks_each_envelope(self):
        result = self.relay.send_batch([envelope(message='one'), envelope(key='NOPE'), 'junk',
                                        envelope(message='two')])
        self.assertEqual(4, len(result['ids']))
        self.assertIsNone(result['ids'][1])
        self.assertIsNone(result['ids'][2])
        self.assertEqual([1, 2], [e['index'] for e in result['errors']])
        self.assertIn('key', result['errors'][0]['error'])
        sent = self.relay.outbox()['envelopes']
        self.assertEqual(['one', 'two'], [e['message'] for e in sent])
        self.assertEqual([result['ids'][0], result['ids'][3]], [e['id'] for e in sent])
        self.assertEqual({'ids': [], 'errors': []}, self.relay.send_batch([]))
        for bad in (None, {'envelope': envelope()}, [envelope()] * (MAX_BATCH + 1)):
            with self.assertRaises(RadioError):
                self.relay.send_batch(bad)
        self.assertEqual([], self.relay.outbox()['envelopes'])

    def test_deliver_filters_duplicates_wrong_group_self_and_stale(self):
        sender = RadioRelay('beta', 'g', self.clock)
        sender.send(envelope())
        batch = sender.outbox()['envelopes']
        self.assertEqual(1, self.relay.deliver(batch))
        self.assertEqual(0, self.relay.deliver(batch))  # same id again
        self.assertEqual(1, len(self.relay.inbox()))
        self.assertEqual([], self.relay.inbox())
        self.assertEqual(0, self.relay.deliver([dict(batch[0], id='other1', group='h')]))
        self.assertEqual(0, self.relay.deliver([dict(batch[0], id='other2', source='alpha')]))
        self.assertEqual(0, self.relay.deliver([dict(batch[0], id='other3', age=TTL + 1)]))
        self.assertEqual(0, self.relay.deliver([dict(batch[0], id='other4', message='')]))
        self.assertEqual(0, self.relay.deliver(['garbage', 7]))
        with self.assertRaises(RadioError):
            self.relay.deliver('not a list')
        self.assertEqual(7, self.relay.status()['dropped'])

    def test_rings_are_bounded_and_expire(self):
        for i in range(RING + 20):
            self.relay.send(envelope(message='line %d' % i))
        out = self.relay.outbox()['envelopes']
        self.assertEqual(RING, len(out))
        self.assertEqual('line 20', out[0]['message'])
        sender = RadioRelay('beta', 'g', self.clock)
        sender.send(envelope())
        self.relay.deliver(sender.outbox()['envelopes'])
        self.clock.now += TTL + 1
        self.assertEqual([], self.relay.inbox())
        self.assertGreaterEqual(self.relay.status()['dropped'], 1)

    def test_heartbeats_show_peer_links_with_age(self):
        self.assertEqual(2, self.relay.heartbeat([{'key': 'village', 'condition': 70},
                                                  {'key': 'village', 'condition': 90}, {'key': 'raiders', 'condition': 5}]))
        beats = self.relay.outbox()['heartbeats']
        self.assertEqual({'village': {'condition': 90, 'age': 0}, 'raiders': {'condition': 5, 'age': 0}}, beats)
        other = RadioRelay('beta', 'g', self.clock)
        other.deliver([], {'alpha': beats, 'beta': {'village': {'condition': 1, 'age': 0}}, 'BAD KEY': {}})
        status = other.status()
        self.assertEqual({'alpha': {'village': {'condition': 90, 'age': 0}, 'raiders': {'condition': 5, 'age': 0}}},
                         status['peers'])
        self.clock.now += 200
        self.assertEqual({'alpha': {}}, other.status()['peers'])  # stale heartbeats stop counting as links
        with self.assertRaises(RadioError):
            self.relay.heartbeat([{'key': 'Bad Key'}])
        with self.assertRaises(RadioError):
            self.relay.heartbeat('x')


class OocRingTests(unittest.TestCase):
    def setUp(self):
        self.clock = Clock()
        self.alpha = RadioRelay('alpha', 'g', self.clock)
        self.beta = RadioRelay('beta', 'g', self.clock)

    def test_ooc_validates_and_leaves_in_its_own_list(self):
        ident = self.alpha.ooc_send(ooc(rank='Host', fakekey=''))
        out = self.alpha.outbox()
        self.assertEqual([], out['envelopes'])
        self.assertEqual([ident], [e['id'] for e in out['ooc']])
        self.assertEqual(('alpha', 'Host', ''), (out['ooc'][0]['source'], out['ooc'][0]['rank'], out['ooc'][0]['fakekey']))
        self.assertEqual([], self.alpha.outbox()['ooc'])
        for bad in (ooc(message=''), ooc(message='m' * (MAX_OOC + 1)), ooc(name=''), ooc(ckey=None),
                    ooc(style='rainbow'), ooc(rank='r' * 33), 'not an object'):
            with self.assertRaises(RadioError):
                self.alpha.ooc_send(bad)

    def test_ooc_deliver_filters_duplicates_wrong_group_self_and_stale(self):
        self.alpha.ooc_send(ooc())
        lines = self.alpha.outbox()['ooc']
        self.assertEqual(1, self.beta.deliver_ooc(lines))
        self.assertEqual(0, self.beta.deliver_ooc(lines))  # duplicate id
        self.assertEqual(0, self.alpha.deliver_ooc(lines))  # own line
        self.assertEqual(0, self.beta.deliver_ooc([dict(lines[0], id='other', group='h')]))
        self.assertEqual(0, self.beta.deliver_ooc([dict(lines[0], id='late', age=TTL + 1)]))
        got = self.beta.ooc_inbox()
        self.assertEqual(['anyone on the moon?'], [e['message'] for e in got])
        self.assertNotIn('at', got[0])
        self.assertEqual([], self.beta.ooc_inbox())
        # Radio and OOC never mix.
        self.assertEqual([], self.beta.inbox())

    def test_ooc_posted_flag_reaches_the_other_regions(self):
        # The mainland posts a line to Discord only when its region did not (region_ooc.dm).
        for sent, expected in ((1, True), (True, True), (0, False), (None, False), ('yes', False)):
            self.alpha.ooc_send(ooc(posted=sent))
            self.beta.deliver_ooc(self.alpha.outbox()['ooc'])
            self.assertEqual([expected], [e['posted'] for e in self.beta.ooc_inbox()])

    def test_ooc_discord_lines_are_never_posted_back(self):
        self.alpha.ooc_send(ooc(name='Val (Discord)', ckey='discord', discord=1, posted=0))
        self.alpha.ooc_send(ooc())
        self.beta.deliver_ooc(self.alpha.outbox()['ooc'])
        got = self.beta.ooc_inbox()
        self.assertEqual([(True, True), (False, False)], [(e['discord'], e['posted']) for e in got])

    def test_ooc_rings_are_bounded_and_expire(self):
        for i in range(RING + 5):
            self.alpha.ooc_send(ooc(message='line %d' % i))
        self.assertEqual(RING, len(self.alpha.outbox()['ooc']))
        self.alpha.ooc_send(ooc())
        self.clock.now += TTL + 1
        self.assertEqual([], self.alpha.outbox()['ooc'])

    def test_asay_has_its_own_ring_never_the_ooc_one(self):
        # Admin chat must never reach a world as OOC (region_asay.dm).
        ident = self.alpha.asay_send(asay())
        out = self.alpha.outbox()
        self.assertEqual(([], []), (out['envelopes'], out['ooc']))
        self.assertEqual([ident], [e['id'] for e in out['asay']])
        self.assertEqual(('alpha', 'Captain', False, False),
                         (out['asay'][0]['source'], out['asay'][0]['rank'], out['asay'][0]['posted'], out['asay'][0]['discord']))
        for bad in (asay(message=''), asay(message='m' * (MAX_OOC + 1)), asay(name=''), asay(ckey=None),
                    asay(rank='r' * 65), 'not an object'):
            with self.assertRaises(RadioError):
                self.alpha.asay_send(bad)
        self.assertEqual(1, self.beta.deliver_asay(out['asay']))
        self.assertEqual(0, self.beta.deliver_asay(out['asay']))  # duplicate id
        self.assertEqual(0, self.alpha.deliver_asay(out['asay']))  # own line
        self.assertEqual(0, self.beta.deliver_asay([dict(out['asay'][0], id='other', group='h')]))
        self.assertEqual(0, self.beta.deliver_asay([dict(out['asay'][0], id='late', age=TTL + 1)]))
        self.assertEqual([], self.beta.ooc_inbox())
        got = self.beta.asay_inbox()
        self.assertEqual(['check the moon base'], [e['message'] for e in got])
        self.assertNotIn('at', got[0])
        self.assertEqual([], self.beta.asay_inbox())
        self.alpha.asay_send(asay(name='Mod (Discord)', ckey='discord', discord=1, posted=0))
        self.beta.deliver_asay(self.alpha.outbox()['asay'])
        self.assertEqual([(True, True)], [(e['discord'], e['posted']) for e in self.beta.asay_inbox()])
        with self.assertRaises(RadioError):
            self.beta.deliver_asay('nope')

    def test_asay_rings_are_bounded_and_expire(self):
        for i in range(RING + 5):
            self.alpha.asay_send(asay(message='line %d' % i))
        self.assertEqual(RING, len(self.alpha.outbox()['asay']))
        self.alpha.asay_send(asay())
        self.clock.now += TTL + 1
        self.assertEqual([], self.alpha.outbox()['asay'])

    def test_announcements_have_their_own_ring(self):
        # Announce (All Regions): never admin chat, never OOC (region_announce.dm).
        ident = self.alpha.announce_send(announce())
        out = self.alpha.outbox()
        self.assertEqual(([], [], []), (out['envelopes'], out['ooc'], out['asay']))
        self.assertEqual([ident], [e['id'] for e in out['announce']])
        self.assertEqual(('alpha', 'val'), (out['announce'][0]['source'], out['announce'][0]['ckey']))
        for bad in (announce(message=''), announce(message='m' * (MAX_OOC + 1)), announce(name=''),
                    announce(ckey=None), 'not an object'):
            with self.assertRaises(RadioError):
                self.alpha.announce_send(bad)
        self.assertEqual(1, self.beta.deliver_announce(out['announce']))
        self.assertEqual(0, self.beta.deliver_announce(out['announce']))  # duplicate id
        self.assertEqual(0, self.alpha.deliver_announce(out['announce']))  # own announcement
        self.assertEqual(0, self.beta.deliver_announce([dict(out['announce'][0], id='other', group='h')]))
        self.assertEqual(0, self.beta.deliver_announce([dict(out['announce'][0], id='late', age=TTL + 1)]))
        self.assertEqual(([], []), (self.beta.ooc_inbox(), self.beta.asay_inbox()))
        got = self.beta.announce_inbox()
        self.assertEqual(['Server restart in ten minutes.\nFind a bed.'], [e['message'] for e in got])
        self.assertNotIn('at', got[0])
        self.assertEqual([], self.beta.announce_inbox())
        with self.assertRaises(RadioError):
            self.beta.deliver_announce('nope')
        for i in range(RING + 5):
            self.alpha.announce_send(announce(message='line %d' % i))
        self.assertEqual(RING, len(self.alpha.outbox()['announce']))
        self.alpha.announce_send(announce())
        self.clock.now += TTL + 1
        self.assertEqual([], self.alpha.outbox()['announce'])
        self.assertIn('announce_out', self.alpha.status())

    def test_strikes_validate_and_leave_in_their_own_list(self):
        ident = self.alpha.strike_send(strike())
        out = self.alpha.outbox()
        self.assertEqual([ident], [e['id'] for e in out['strikes']])
        self.assertEqual(('alpha', 'beta', 'spotter', 40, 50, 0, 3),
                         tuple(out['strikes'][0][k] for k in ('source', 'target', 'mode', 'x', 'y', 'z', 'shells')))
        self.assertEqual([], out['envelopes'])
        self.assertEqual([], self.alpha.outbox()['strikes'])
        for bad in (strike(target='alpha'), strike(target='Beta!'), strike(mode='nuke'), strike(party=''),
                    strike(x=0), strike(y=1001), strike(z=-1), strike(shells=7), strike(shells=True),
                    strike(x=1.5), 'not an object'):
            with self.assertRaises(RadioError):
                self.alpha.strike_send(bad)

    def test_strikes_reach_only_their_target_once(self):
        gamma = RadioRelay('gamma', 'g', self.clock)
        self.alpha.strike_send(strike())
        fired = self.alpha.outbox()['strikes']
        self.assertEqual(0, gamma.deliver_strikes(fired))  # not aimed at gamma
        self.assertEqual(1, self.beta.deliver_strikes(fired))
        self.assertEqual(0, self.beta.deliver_strikes(fired))  # duplicate id
        self.assertEqual(0, self.beta.deliver_strikes([dict(fired[0], id='other', group='h')]))
        self.assertEqual(0, self.beta.deliver_strikes([dict(fired[0], id='late', age=TTL + 1)]))
        got = self.beta.strike_inbox()
        self.assertEqual([('alpha', 'civ:orbit:Delta')], [(e['source'], e['party']) for e in got])
        self.assertNotIn('at', got[0])
        self.assertEqual([], self.beta.strike_inbox())


    def test_sync_consolidates_send_heartbeat_inbox_and_status(self):
        self.alpha.ooc_send(ooc(message='sync check'))
        self.beta.deliver_ooc(self.alpha.outbox()['ooc'])
        res = self.beta.sync(
            envelopes=[envelope(message='batched via sync'), envelope(key='BAD')],
            channels=['ooc', 'radio'],
            relays=[{'key': 'village', 'condition': 85}],
            include_status=True,
        )
        self.assertEqual(2, len(res['sent']['ids']))
        self.assertIsNotNone(res['sent']['ids'][0])
        self.assertIsNone(res['sent']['ids'][1])
        self.assertEqual(1, res['relays'])
        self.assertEqual(['sync check'], [e['message'] for e in res['inboxes']['ooc']])
        self.assertEqual([], res['inboxes']['radio'])
        self.assertEqual(['village'], res['status']['local'])
        self.assertEqual(['batched via sync'], [e['message'] for e in self.beta.outbox()['envelopes']])


class AgentRadioTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.stores, self.servers, self.urls = {}, {}, {}
        for name, token in TOKENS.items():
            store = RegionStore(os.path.join(self.tmp.name, name + '.sqlite'), name, 'g')
            server = make_server(store, token)
            threading.Thread(target=server.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True).start()
            self.stores[name], self.servers[name] = store, server
            self.urls[name] = 'http://127.0.0.1:%d' % server.server_address[1]
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'coordinator.sqlite'), 'g')
        for name in TOKENS:
            self.coordinator.enroll(name, self.urls[name], TOKENS[name])

    def tearDown(self):
        for name in self.servers:
            self.servers[name].shutdown()
            self.servers[name].server_close()
            self.stores[name].close()
        self.coordinator.close()
        self.tmp.cleanup()

    def post(self, region, path, body=None):
        return call(self.urls[region], TOKENS[region], path, body)

    def test_selected_inboxes_stay_separate_and_burst_survives_next_poll(self):
        def deliver():
            for index in range(55):
                self.post('alpha', '/radio/send', {'envelope': envelope(message=f'radio {index}')})
                self.post('alpha', '/ooc/send', {'envelope': ooc(message=f'ooc {index}')})
                self.post('alpha', '/asay/send', {'envelope': asay(message=f'asay {index}')})
                self.post('alpha', '/announce/send', {'envelope': announce(message=f'announce {index}')})
            self.post('alpha', '/strike/send', {'envelope': strike()})
            self.coordinator.relay_radio_once()

        deliver()
        path = '/messages/inbox'
        invalid = [['ooc', 'strike'], ['asay', 'asay'], [], [{}], 'ooc']
        for channels in invalid:
            self.assertFalse(self.post('beta', path, {'channels': channels})['ok'], channels)
        self.assertEqual('bad token', call(self.urls['beta'], TOKENS['alpha'], path)['error'])
        # No radio relay: do not request or consume radio. Staff never appears as OOC.
        first = self.post('beta', path, {'channels': ['ooc', 'announce', 'asay']})['result']
        for channel, limit in (('ooc', 50), ('asay', 50), ('announce', 20)):
            self.assertEqual([f'{channel} {i}' for i in range(limit)], [row['message'] for row in first[channel]])
        self.assertNotIn('radio', first)
        later = self.post('beta', path, {'channels': ['radio', 'ooc', 'asay', 'announce']})['result']
        self.assertEqual([f'radio {i}' for i in range(50)], [row['message'] for row in later['radio']])
        self.assertEqual([f'ooc {i}' for i in range(50, 55)], [row['message'] for row in later['ooc']])
        self.assertEqual([f'asay {i}' for i in range(50, 55)], [row['message'] for row in later['asay']])
        self.assertEqual([f'announce {i}' for i in range(20, 40)], [row['message'] for row in later['announce']])
        # Legacy wire shape still works, with the same safe prefix behavior.
        self.assertEqual([f'radio {i}' for i in range(50, 55)],
                         [row['message'] for row in self.post('beta', '/radio/inbox')['result']['envelopes']])
        first_legacy = self.post('gamma', '/radio/inbox')['result']['envelopes']
        next_legacy = self.post('gamma', '/radio/inbox')['result']['envelopes']
        self.assertEqual([f'radio {i}' for i in range(55)],
                         [row['message'] for row in first_legacy + next_legacy])
        self.assertEqual((50, 5), (len(first_legacy), len(next_legacy)))
        self.assertEqual(1, len(self.post('beta', '/strike/inbox')['result']['envelopes']))

    def test_inbox_budget_counts_escaped_utf8_and_keeps_fifo_remainder(self):
        # Each legal line grows to >64 KiB when the HTTP JSON encoder escapes it.
        cases = ['🧪' * (MAX_OOC - 1) + suffix for suffix in 'abc']
        for message in cases:
            self.post('alpha', '/asay/send', {'envelope': asay(message=message)})
        self.coordinator.relay_radio_once()
        received = []
        for _ in cases:
            reply = self.post('beta', '/messages/inbox', {'channels': ['asay', 'ooc']})['result']
            self.assertLessEqual(len(json.dumps(reply['asay']).encode('utf-8')), INBOX_CHANNEL_BYTES)
            self.assertEqual([], reply['ooc'])
            self.assertEqual(1, len(reply['asay']))
            received.append(reply['asay'][0]['message'])
        self.assertEqual(cases, received)

    def test_message_reaches_every_other_region_once(self):
        self.post('alpha', '/radio/heartbeat', {'relays': [{'key': 'village', 'condition': 77}]})
        sent = self.post('alpha', '/radio/send', {'envelope': envelope()})
        self.assertTrue(sent['ok'], sent)
        with ThreadPoolExecutor(max_workers=2) as peers:
            self.assertEqual(2, self.coordinator.relay_radio_once(peers))
            self.assertEqual(0, self.coordinator.relay_radio_once(peers))
        self.assertEqual([], self.post('alpha', '/radio/inbox')['result']['envelopes'])
        for region in ('beta', 'gamma'):
            got = self.post(region, '/radio/inbox')['result']['envelopes']
            self.assertEqual(1, len(got), region)
            self.assertEqual(('alpha', 'hello over there', 'ada'), (got[0]['source'], got[0]['message'], got[0]['ckey']))
            self.assertNotIn('at', got[0])
            self.assertEqual([], self.post(region, '/radio/inbox')['result']['envelopes'])
            peers = self.post(region, '/radio/status')['result']['peers']
            self.assertEqual(77, peers['alpha']['village']['condition'])
        # Nothing reached the durable ledger.
        for region in TOKENS:
            status = self.post(region, '/status')['result']
            self.assertEqual([], status['active'])
            self.assertEqual([], self.post(region, '/outbox')['result']['envelopes'])

    def test_batched_send_reaches_every_other_region(self):
        sent = self.post('alpha', '/radio/send_batch',
                         {'envelopes': [envelope(message='first'), envelope(message=''), envelope(message='second')]})
        self.assertTrue(sent['ok'], sent)
        self.assertEqual([1], [e['index'] for e in sent['result']['errors']])
        self.assertEqual(4, self.coordinator.relay_radio_once())
        for region in ('beta', 'gamma'):
            got = self.post(region, '/radio/inbox')['result']['envelopes']
            self.assertEqual(['first', 'second'], [e['message'] for e in got], region)
        too_many = self.post('alpha', '/radio/send_batch', {'envelopes': [envelope()] * (MAX_BATCH + 1)})
        self.assertFalse(too_many['ok'])
        self.assertFalse(self.post('alpha', '/radio/send_batch', {})['ok'])

    def test_ooc_reaches_every_other_region_without_a_relay(self):
        sent = self.post('alpha', '/ooc/send', {'envelope': ooc(fakekey='Ghost')})
        self.assertTrue(sent['ok'], sent)
        self.assertEqual(2, self.coordinator.relay_radio_once())
        self.assertEqual(0, self.coordinator.relay_radio_once())
        self.assertEqual([], self.post('alpha', '/ooc/inbox')['result']['envelopes'])
        for region in ('beta', 'gamma'):
            got = self.post(region, '/ooc/inbox')['result']['envelopes']
            self.assertEqual([('alpha', 'Ada', 'Ghost', 'anyone on the moon?')],
                             [(e['source'], e['name'], e['fakekey'], e['message']) for e in got], region)
            self.assertEqual([], self.post(region, '/radio/inbox')['result']['envelopes'])
        self.assertFalse(self.post('alpha', '/ooc/send', {'envelope': ooc(style='rainbow')})['ok'])

    def test_asay_reaches_every_other_region_and_never_as_ooc(self):
        sent = self.post('alpha', '/asay/send', {'envelope': asay(posted=1)})
        self.assertTrue(sent['ok'], sent)
        self.assertEqual(2, self.coordinator.relay_radio_once())
        self.assertEqual(0, self.coordinator.relay_radio_once())
        self.assertEqual([], self.post('alpha', '/asay/inbox')['result']['envelopes'])
        for region in ('beta', 'gamma'):
            got = self.post(region, '/asay/inbox')['result']['envelopes']
            self.assertEqual([('alpha', 'Val', 'Captain', 'check the moon base', True)],
                             [(e['source'], e['name'], e['rank'], e['message'], e['posted']) for e in got], region)
            self.assertEqual([], self.post(region, '/ooc/inbox')['result']['envelopes'])
            self.assertEqual([], self.post(region, '/radio/inbox')['result']['envelopes'])
        self.assertFalse(self.post('alpha', '/asay/send', {'envelope': asay(message='')})['ok'])

    def test_announcement_reaches_every_live_region_and_skips_a_down_one(self):
        # gamma's agent is down (its world asleep or stopped): the pass still serves beta.
        self.servers['gamma'].shutdown()
        self.servers['gamma'].server_close()
        sent = self.post('alpha', '/announce/send', {'envelope': announce()})
        self.assertTrue(sent['ok'], sent)
        self.assertEqual(1, self.coordinator.relay_radio_once())
        self.assertEqual(0, self.coordinator.relay_radio_once())
        self.assertEqual([], self.post('alpha', '/announce/inbox')['result']['envelopes'])
        got = self.post('beta', '/announce/inbox')['result']['envelopes']
        self.assertEqual([('alpha', 'Val', 'Server restart in ten minutes.\nFind a bed.')],
                         [(e['source'], e['name'], e['message']) for e in got])
        for path in ('/asay/inbox', '/ooc/inbox', '/radio/inbox'):
            self.assertEqual([], self.post('beta', path)['result']['envelopes'], path)
        self.assertFalse(self.post('alpha', '/announce/send', {'envelope': announce(message='')})['ok'])

    def test_strike_reaches_only_the_region_it_names(self):
        sent = self.post('alpha', '/strike/send', {'envelope': strike(target='gamma', mode='imagery')})
        self.assertTrue(sent['ok'], sent)
        self.assertEqual(1, self.coordinator.relay_radio_once())
        self.assertEqual([], self.post('beta', '/strike/inbox')['result']['envelopes'])
        got = self.post('gamma', '/strike/inbox')['result']['envelopes']
        self.assertEqual([('alpha', 'imagery')], [(e['source'], e['mode']) for e in got])
        self.assertFalse(self.post('alpha', '/strike/send', {'envelope': strike(target='alpha')})['ok'])

    def test_refusals(self):
        bad = self.post('alpha', '/radio/send', {'envelope': envelope(key='NOPE')})
        self.assertFalse(bad['ok'])
        self.assertIn('key', bad['error'])
        self.assertEqual('bad token', call(self.urls['alpha'], TOKENS['beta'], '/radio/inbox')['error'])
        self.assertEqual(0, self.coordinator.relay_radio_once())

    def test_a_dead_agent_does_not_stop_the_others(self):
        self.post('alpha', '/radio/send', {'envelope': envelope()})
        self.servers['gamma'].shutdown()
        self.servers['gamma'].server_close()
        self.assertEqual(1, self.coordinator.relay_radio_once())
        self.assertEqual(1, len(self.post('beta', '/radio/inbox')['result']['envelopes']))


if __name__ == '__main__':
    unittest.main()
