"""Tests for Stage 3 Phase 2 cross-region messaging, relay and browser parity fixes."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import tempfile
import threading
import time
import unittest
from unittest.mock import patch

from tools.transfer_storage import coordinator
from tools.transfer_storage.agent import make_server
from tools.transfer_storage.coordinator import Coordinator, _PeerBackoff, call
from tools.transfer_storage.region import IN, OUT, RegionStore


ROOT = Path(__file__).resolve().parents[2]
TOKENS = {'alpha': 'a' * 32, 'beta': 'b' * 32, 'gamma': 'c' * 32}


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig').replace('\r\n', '\n')


def proc(source, name):
    start = source.index('\n' + name + '(') + 1
    end = re.search(r'\n(?=[^\s#])', source[start + 1:])
    return source[start:start + 1 + end.start()] if end else source[start:]


class CoordinatorOptimizationTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        self.servers = {}
        self.urls = {}
        self.coordinator = Coordinator(str(self.base / 'coord.sqlite'), 'earth', 'alpha')
        for name, token in TOKENS.items():
            store = RegionStore(str(self.base / f'{name}.sqlite'), name, 'earth')
            server = make_server(store, token)
            threading.Thread(target=server.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True).start()
            self.servers[name] = (server, store)
            self.urls[name] = f'http://127.0.0.1:{server.server_address[1]}'
            self.coordinator.enroll(name, self.urls[name], token)

    def tearDown(self):
        for server, store in self.servers.values():
            server.shutdown()
            server.server_close()
            store.close()
        self.coordinator.close()
        self.tmp.cleanup()

    def post(self, region, path, body=None):
        return call(self.urls[region], TOKENS[region], path, body)

    def test_idle_regions_emit_zero_radio_deliver_posts(self):
        real_call = coordinator.call
        deliver_calls = []

        def spy_call(url, token, path, body=None, timeout=5):
            if path == '/radio/deliver':
                deliver_calls.append((url, body))
            return real_call(url, token, path, body, timeout)

        with patch.object(coordinator, 'call', side_effect=spy_call):
            with ThreadPoolExecutor(max_workers=3) as pool:
                self.assertEqual(0, self.coordinator.relay_radio_once(pool))
                self.assertEqual(0, self.coordinator.relay_radio_once(pool))
        self.assertEqual([], deliver_calls)

    def test_heartbeats_deliver_on_change_suppress_repeats_and_clear_once_off_air(self):
        real_call = coordinator.call
        deliver_calls = []

        def spy_call(url, token, path, body=None, timeout=5):
            if path == '/radio/deliver':
                deliver_calls.append((url, body))
            return real_call(url, token, path, body, timeout)

        self.post('alpha', '/radio/heartbeat', {'relays': [{'key': 'village', 'condition': 85}]})
        with patch.object(coordinator, 'call', side_effect=spy_call):
            # First pass delivers alpha's new relay to beta and gamma.
            self.assertEqual(0, self.coordinator.relay_radio_once())
            self.assertEqual(2, len(deliver_calls))
            for _, body in deliver_calls:
                self.assertIn('alpha', body['heartbeats'])
                self.assertEqual(85, body['heartbeats']['alpha']['village']['condition'])

            # Second pass with unchanged relay emits zero /radio/deliver POSTs.
            deliver_calls.clear()
            self.assertEqual(0, self.coordinator.relay_radio_once())
            self.assertEqual([], deliver_calls)

            # Condition change delivers immediately.
            self.post('alpha', '/radio/heartbeat', {'relays': [{'key': 'village', 'condition': 60}]})
            self.assertEqual(0, self.coordinator.relay_radio_once())
            self.assertEqual(2, len(deliver_calls))
            for _, body in deliver_calls:
                self.assertEqual(60, body['heartbeats']['alpha']['village']['condition'])

            # Going off-air sends empty {} ONCE to clear peer status, then returns to 0 POSTs.
            deliver_calls.clear()
            self.post('alpha', '/radio/heartbeat', {'relays': []})
            self.assertEqual(0, self.coordinator.relay_radio_once())
            self.assertEqual(2, len(deliver_calls))
            for _, body in deliver_calls:
                self.assertEqual({'alpha': {}}, body['heartbeats'])
            self.assertEqual({}, self.post('beta', '/radio/status')['result']['peers'].get('alpha', {}))

            deliver_calls.clear()
            self.assertEqual(0, self.coordinator.relay_radio_once())
            self.assertEqual([], deliver_calls)

    def test_peer_backoff_skips_unreachable_peers_and_recovers(self):
        now = [100.0]
        backoff = _PeerBackoff(threshold=3, base_seconds=5.0, max_seconds=15.0, clock=lambda: now[0])
        self.assertTrue(backoff.allow('down'))
        backoff.record('down', False)
        backoff.record('down', False)
        self.assertTrue(backoff.allow('down'))  # below threshold
        backoff.record('down', False)
        self.assertFalse(backoff.allow('down'))  # backed off for 5s
        now[0] += 4.9
        self.assertFalse(backoff.allow('down'))
        now[0] += 0.2
        self.assertTrue(backoff.allow('down'))
        # 4th consecutive failure doubles to 10s.
        backoff.record('down', False)
        now[0] += 9.5
        self.assertFalse(backoff.allow('down'))
        now[0] += 1.0
        self.assertTrue(backoff.allow('down'))
        # Recovery clears backoff immediately.
        backoff.record('down', True)
        self.assertTrue(backoff.allow('down'))
        backoff.record('down', False)
        self.assertTrue(backoff.allow('down'))

    def test_read_lane_custody_reuses_thread_local_connections_and_closes_on_stop(self):
        opened = []
        closed = []
        poll_count = [0]
        enough = threading.Event()
        real_cls = coordinator.CoordinatorCustodyView

        class CountingCustodyView(real_cls):
            def __init__(self, path, group, start_region):
                super().__init__(path, group, start_region)
                opened.append(self)

            def inactive_custody_once(self, origin, endpoint, peer_backoff=None):
                poll_count[0] += 1
                if poll_count[0] >= 12:
                    enough.set()
                return False

            def close(self):
                closed.append(self)
                super().close()

        stop = threading.Event()
        with patch.object(coordinator, 'CoordinatorCustodyView', CountingCustodyView):
            worker = coordinator.start_read_lane(
                str(self.base / 'coord.sqlite'), self.coordinator, stop, 0.02, None, custody=True
            )
            self.assertTrue(enough.wait(4), 'custody lane did not run multiple sweeps')
            stop.set()
            worker.join(4)
        self.assertFalse(worker.is_alive())
        # Multiple sweeps across 3 regions reused at most 3 worker connections (far fewer than poll_count).
        self.assertGreaterEqual(poll_count[0], 12)
        self.assertLessEqual(len(opened), 3)
        self.assertEqual(len(opened), len(closed))

    def test_tagged_relay_envelopes_traverse_asay_ring_between_regions(self):
        # Simulate gaia (alpha) sending a non-webhook relay-ahelp -> gateway (beta) -> Discord close -> gaia.
        sent_ahelp = self.post('alpha', '/asay/send', {'envelope': {
            'name': 'Alice',
            'ckey': 'alice',
            'message': 'stuck in cave',
            'rank': 'relay-ahelp',
            'posted': False,
            'discord': False,
        }})
        self.assertTrue(sent_ahelp['ok'], sent_ahelp)
        self.assertEqual(2, self.coordinator.relay_radio_once())
        beta_in = self.post('beta', '/asay/inbox')['result']['envelopes']
        self.assertEqual(1, len(beta_in))
        self.assertEqual('relay-ahelp', beta_in[0]['rank'])
        self.assertFalse(beta_in[0]['posted'])
        self.assertEqual('alpha', beta_in[0]['source'])
        self.assertEqual('alice', beta_in[0]['ckey'])

        # Gateway (beta) closes gateway-1 locally for offline player alice and relays close back to gaia (alpha).
        sent_close = self.post('beta', '/asay/send', {'envelope': {
            'name': 'Mod',
            'ckey': 'alice',
            'message': 'gateway-1',
            'rank': 'relay-ticket-resolved',
            'posted': True,
            'discord': True,
        }})
        self.assertTrue(sent_close['ok'], sent_close)
        self.assertEqual(2, self.coordinator.relay_radio_once())
        alpha_in = self.post('alpha', '/asay/inbox')['result']['envelopes']
        self.assertEqual(1, len(alpha_in))
        self.assertEqual('relay-ticket-resolved', alpha_in[0]['rank'])
        self.assertTrue(alpha_in[0]['posted'])
        self.assertTrue(alpha_in[0]['discord'])
        self.assertEqual('gateway-1', alpha_in[0]['message'])
        self.assertEqual('alice', alpha_in[0]['ckey'])

    def test_relay_until_quiet_completes_multihop_transfer_in_single_pass(self):
        import json as _json
        _, alpha_store = self.servers['alpha']
        _, beta_store = self.servers['beta']
        alpha_store.enroll('beta', OUT)
        alpha_store.enroll('beta', IN)
        beta_store.enroll('alpha', OUT)
        beta_store.enroll('alpha', IN)
        alpha_store.reconcile_load('alpha-gen-1', [], 0)
        beta_store.reconcile_load('beta-gen-1', [], 0)

        payload = _json.dumps({'v': 1, 'kind': 'character', 'owner': 'alice', 'name': 'Alice'})
        esc = self.post('alpha', '/escrow', {'peer': 'beta', 'payloads': [payload], 'fast': 1})
        self.assertTrue(esc['ok'], esc)
        tid = esc['result']['transfer_id']

        # Single relay_until_quiet() pass advances ESCROW -> PREPARE -> COMMIT to beta.
        self.assertGreaterEqual(self.coordinator.relay_until_quiet(), 2)
        beta_status = self.post('beta', '/status')['result']
        self.assertIn(tid, beta_status['pending_transfers'])

        imp = self.post('beta', '/import', {'transfer_id': tid, 'fast': 1})
        self.assertTrue(imp['ok'], imp)
        # Single relay_until_quiet() pass settles IMPORTED -> FINALIZE -> ACK on both sides.
        self.assertGreaterEqual(self.coordinator.relay_until_quiet(), 1)
        self.assertEqual([], self.post('alpha', '/status')['result']['active'])
        self.assertEqual([], self.post('beta', '/status')['result']['active'])

    def test_radio_retry_buffer_recovers_drained_messages_after_transient_peer_outage(self):
        self.assertTrue(self.post('alpha', '/radio/send', {'envelope': {
            'key': 'global', 'frequency': 1450, 'name': 'Alice', 'message': 'hello over air', 'ckey': 'alice',
        }})['ok'])
        self.assertTrue(self.post('alpha', '/ooc/send', {'envelope': {
            'name': 'Alice', 'ckey': 'alice', 'message': 'hello ooc', 'style': 'everyone',
        }})['ok'])
        self.assertTrue(self.post('alpha', '/asay/send', {'envelope': {
            'name': 'Mod', 'ckey': 'mod', 'message': 'hello staff', 'rank': 'Admin',
        }})['ok'])
        self.assertTrue(self.post('alpha', '/announce/send', {'envelope': {
            'name': 'Host', 'ckey': 'host', 'message': 'event starting',
        }})['ok'])

        real_call = coordinator.call
        fail_beta = [True]

        def flaky_call(url, token, path, body=None, timeout=5):
            if fail_beta[0] and url == self.urls['beta'] and path == '/radio/deliver':
                raise OSError('beta temporarily unreachable')
            return real_call(url, token, path, body, timeout)

        backoff = _PeerBackoff(threshold=2, base_seconds=5.0, max_seconds=15.0)
        with patch.object(coordinator, 'call', side_effect=flaky_call):
            # Pass 1 drains alpha, delivers to gamma (4 messages), and buffers beta's 4 messages.
            self.assertEqual(4, self.coordinator.relay_radio_once(peer_backoff=backoff))
            gamma_in = self.post('gamma', '/radio/sync', {'channels': ['radio', 'ooc', 'asay', 'announce']})['result']['inboxes']
            self.assertEqual(1, len(gamma_in['radio']))
            self.assertEqual(1, len(gamma_in['ooc']))
            self.assertEqual(1, len(gamma_in['asay']))
            self.assertEqual(1, len(gamma_in['announce']))
            self.assertEqual([], self.post('beta', '/ooc/inbox')['result']['envelopes'])

            # Pass 2 while beta is still down keeps beta's 4 messages buffered without re-sending to gamma.
            self.assertEqual(0, self.coordinator.relay_radio_once(peer_backoff=backoff))

            # Beta recovers within TTL: buffered messages are delivered in order, gamma gets zero duplicates.
            fail_beta[0] = False
            backoff.record('beta', True)
            self.assertEqual(4, self.coordinator.relay_radio_once(peer_backoff=backoff))

        beta_in = self.post('beta', '/radio/sync', {'channels': ['radio', 'ooc', 'asay', 'announce']})['result']['inboxes']
        self.assertEqual('hello over air', beta_in['radio'][0]['message'])
        self.assertEqual('hello ooc', beta_in['ooc'][0]['message'])
        self.assertEqual('hello staff', beta_in['asay'][0]['message'])
        self.assertEqual('event starting', beta_in['announce'][0]['message'])
        gamma_again = self.post('gamma', '/radio/sync', {'channels': ['radio', 'ooc', 'asay', 'announce']})['result']['inboxes']
        self.assertEqual({'radio': [], 'ooc': [], 'asay': [], 'announce': []}, gamma_again)

    def test_batch_ooc_asay_announce_routes_and_radio_lock_isolation(self):
        self.assertEqual(2, len(self.post('alpha', '/ooc/send_batch', {'envelopes': [
            {'name': 'A', 'ckey': 'a', 'message': 'one'},
            {'name': 'B', 'ckey': 'b', 'message': 'two'},
        ]})['result']['ids']))
        self.assertEqual(2, len(self.post('alpha', '/asay/send_batch', {'envelopes': [
            {'name': 'A', 'ckey': 'a', 'message': 's1'},
            {'name': 'B', 'ckey': 'b', 'message': 's2'},
        ]})['result']['ids']))
        self.assertEqual(1, len(self.post('alpha', '/announce/send_batch', {'envelopes': [
            {'name': 'A', 'ckey': 'a', 'message': 'ann1'},
        ]})['result']['ids']))
        self.assertEqual(10, self.coordinator.relay_radio_once())
        beta_in = self.post('beta', '/radio/sync', {'channels': ['ooc', 'asay', 'announce']})['result']['inboxes']
        self.assertEqual(['one', 'two'], [e['message'] for e in beta_in['ooc']])
        self.assertEqual(['s1', 's2'], [e['message'] for e in beta_in['asay']])
        self.assertEqual(['ann1'], [e['message'] for e in beta_in['announce']])

        # Verify radio_lock stays responsive while store_lock is blocked.
        store_entered = threading.Event()
        store_release = threading.Event()
        extra_store = RegionStore(str(self.base / 'locked.sqlite'), 'locked', 'earth')

        def slow_refusal(_peer):
            store_entered.set()
            store_release.wait(4)
            return None

        locked_server = make_server(extra_store, 'd' * 32, travel_refusal=slow_refusal)
        threading.Thread(target=locked_server.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True).start()
        locked_url = f'http://127.0.0.1:{locked_server.server_address[1]}'

        blocker = threading.Thread(
            target=lambda: call(locked_url, 'd' * 32, '/travel/build', {'peer': 'alpha'}),
            daemon=True,
        )
        blocker.start()
        try:
            self.assertTrue(store_entered.wait(2))
            t0 = time.monotonic()
            sync_ans = call(locked_url, 'd' * 32, '/radio/sync', {
                'ooc_envelopes': [{'name': 'Fast', 'ckey': 'fast', 'message': 'no store block'}],
                'channels': ['ooc'],
            })
            self.assertTrue(sync_ans['ok'], sync_ans)
            self.assertLess(time.monotonic() - t0, 1.0)
        finally:
            store_release.set()
            blocker.join(2)
            locked_server.shutdown()
            locked_server.server_close()
            extra_store.close()

    def test_idle_homes_fast_path_and_account_arrive_depart_dedup(self):
        self.coordinator.db.execute("UPDATE ledger SET value='1' WHERE key='bootstrap'")
        self.assertEqual(0, self.coordinator.homes_once())
        self.assertEqual('ready', self.coordinator.recovery_status()['state'])

        # Consecutive duplicate arrive/depart requests for the same target collapse to 1 row.
        self.post('beta', '/account', {'ckey': 'traveller', 'op': 'arrive'})
        self.post('beta', '/account', {'ckey': 'traveller', 'op': 'arrive'})
        self.assertEqual(1, len(self.post('beta', '/accounts')['result']['requests']))
        self.assertEqual(1, self.coordinator.homes_once())

        # Subsequent idle homes_once() refreshes home_ttl without advancing rev.
        rev_before = self.post('beta', '/lobby/account-status', {'ckey': 'traveller'})['result']['rev']
        self.assertEqual(0, self.coordinator.homes_once())
        status_after = self.post('beta', '/lobby/account-status', {'ckey': 'traveller'})['result']
        self.assertEqual(rev_before, status_after['rev'])
        self.assertGreater(status_after['home_ttl'], 0)


class CrossRegionCommsSourceContracts(unittest.TestCase):
    def test_transfer_bridge_handles_midnight_wrap(self):
        bridge = read('code/modules/persistence/transfer_bridge.dm')
        req = proc(bridge, '/datum/transfer_bridge/proc/request')
        self.assertIn('var/started = world.timeofday', req)
        self.assertIn('elapsed += 864000', req)
        self.assertIn('if(elapsed >= 50)', req)
        self.assertNotIn('deadline - 100', req)

    def test_region_event_uses_refresh_peer_not_poll_peer(self):
        event = read('code/modules/persistence/region_event.dm')
        self.assertNotIn('shard_group.poll_peer(', event)
        self.assertIn('shard_group.refresh_peer(id)', proc(event, '/datum/region_event/proc/tell'))
        self.assertIn('shard_group.refresh_peer(event_id)', proc(event, '/proc/region_event_send'))

    def test_region_queues_preserve_head_on_send_failure_with_identity_cut(self):
        for path, fn, queue in (
            ('code/modules/persistence/region_ooc.dm', '/proc/region_ooc_exchange', 'region_ooc_outbound_queue'),
            ('code/modules/persistence/region_asay.dm', '/proc/region_asay_exchange', 'region_asay_outbound_queue'),
            ('code/modules/persistence/region_announce.dm', '/proc/region_announce_exchange', 'region_announce_outbound_queue'),
        ):
            body = proc(read(path), fn)
            send_idx = body.index('transfer_bridge.request(')
            cut_guard = f'if ({queue}.len && {queue}[1] == queued)'
            self.assertIn(cut_guard, body)
            self.assertLess(send_idx, body.index(cut_guard), path)

    def test_browser_players_receive_ooc_dm_tickets_tooc_divine_and_nations(self):
        ooc = read('code/modules/persistence/region_ooc.dm')
        for fn in ('/proc/agent_ooc_say', '/proc/discord_ooc_show', '/proc/region_ooc_receive'):
            self.assertIn('discord_players_hear(', proc(ooc, fn), fn)

        records = read('code/modules/webhooks/discord_records.dm')
        self.assertIn('/proc/discord_play_mob_for_account(account)', records)
        self.assertIn('discord_play_mob_for_account(player)', proc(records, '/proc/discord_dm_deliver_local'))

        tickets = read('code/modules/admin/verbs/ahelp_tickets.dm')
        self.assertIn('discord_play_mob_for_account(ckey)', proc(tickets, '/datum/discord_tickets/civ13/notify_player'))

        tooc = read('code/modules/client/team_ooc.dm')
        self.assertIn('discord_play_session(M)', proc(tooc, '/proc/team_ooc_show'))
        self.assertIn('discord_play_session(M)', proc(tooc, '/proc/team_ooc_notice'))
        self.assertIn('discord_play_mob_for_account(sender_ckey)', proc(tooc, '/proc/team_ooc_deliver_discord_local'))

        divine = read('code/modules/divine/divine_voice.dm')
        self.assertIn('(!H.client && !discord_play_session(H))', proc(divine, '/proc/divine_voice_deliver'))

        nation = read('code/game/mob/groups/nation.dm')
        self.assertIn('return discord_play_mob_for_account(actor)', proc(nation, '/proc/nation_actor_mob'))

    def test_cross_region_staff_dm_ticket_notice_and_tooc_relay(self):
        asay = read('code/modules/persistence/region_asay.dm')
        recv = proc(asay, '/proc/region_asay_receive')
        self.assertIn('if (region_staff_relay_envelope(envelope))', recv)
        self.assertLess(recv.index('region_staff_relay_envelope(envelope)'), recv.index('discord_asay_log('))
        self.assertLess(recv.index('region_staff_relay_envelope(envelope)'), recv.index('log_admin("ASAY:'))

        ahelp = read('code/modules/admin/verbs/adminhelp.dm')
        self.assertIn('region_staff_relay_ahelp(key_name(src), ckey, msg, holder ? TRUE : FALSE)',
                      proc(ahelp, '/client/verb/adminhelp'))
        self.assertIn('region_staff_relay_ahelp(speaker_label, speaker_ckey, msg, FALSE)',
                      proc(ahelp, '/proc/discord_adminhelp_send'))

        records = read('code/modules/webhooks/discord_records.dm')
        self.assertIn('region_staff_relay_dm(sender, player, text)', proc(records, '/proc/discord_record_dm'))
        relay_recv = proc(records, '/proc/region_staff_relay_receive')
        for tag in ('"relay-ahelp"', '"relay-dm"', '"relay-ticket-resolved"', '"relay-notice"',
                    '"relay-tooc-in"', '"relay-tooc-notice"', '"relay-tooc-out"'):
            self.assertIn(tag, relay_recv)
        self.assertIn('shard_group.region != shard_group.discord_region()', relay_recv)

        tickets = read('code/modules/admin/verbs/ahelp_tickets.dm')
        local_close = proc(tickets, '/datum/discord_tickets/civ13/close_from_discord')
        self.assertIn('region_staff_relay_ticket_close(', local_close)
        # Non-webhook region (gaia) -> gateway ticket -> Discord close on gateway must still
        # relay when the player is not online on gateway, while blocking stale local buttons.
        self.assertIn('if (region_ooc_linked() && !player_online_here(clean_account))', local_close)
        self.assertIn('findtext(clean_id, "[round_id()]-") == 1', local_close)
        remote_close = proc(tickets, '/datum/discord_tickets/civ13/proc/close_from_discord_remote')
        self.assertNotIn('region_staff_relay_ticket_close', remote_close)
        # Non-webhook region closes its local mirror even though gateway assigned gateway-N,
        # and an online player without a local mirror still receives the close notification.
        self.assertIn('(T.id == ticket_id || !webhook_enabled())', remote_close)
        self.assertIn('if (!T && player_online_here(account))', remote_close)
        self.assertIn('notify_player(account, "[closer] (Discord) marked your admin help as [how].', remote_close)

        notices = read('code/modules/webhooks/discord_notices.dm')
        self.assertIn('region_staff_relay_notice(query)', proc(notices, '/proc/discord_notice'))
        self.assertIn('!region_ooc_linked()', proc(notices, '/proc/discord_notice_planned_shutdown'))

    def test_team_ooc_strips_crlf_and_guards_locked_record_file(self):
        tooc = read('code/modules/client/team_ooc.dm')
        self.assertIn('ascii2text(13)', proc(tooc, '/proc/team_ooc_from_discord'))
        poll = proc(tooc, '/proc/team_ooc_poll_discord')
        self.assertIn('if (!istext(raw))', poll)
        self.assertIn('ascii2text(13)', poll)
        self.assertIn('team_ooc_stuck_prefix', poll)
        self.assertIn('region_staff_relay_tooc_out(', proc(tooc, '/proc/webhook_send_team'))

    def test_radio_relay_defers_queue_dequeue_and_vehicles_enable_fast_escrow(self):
        relay = read('code/modules/1713/radio_relay.dm')
        fire = proc(relay, '/process/civ_radio_relay/fire')
        self.assertLess(fire.index('transfer_bridge.request("/radio/sync"'), fire.index('civ_relay_dequeue_sent(batch)'))
        self.assertNotIn('civ_relay_outbound_queue.Cut(1, take + 1)', fire)

        for path, fn in (
            ('code/modules/1713/machinery/modular_vehicles/ground_crossing.dm',
             '/obj/structure/region_gate/ground_crossing/departure_fast_escrow'),
            ('code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_crossing.dm',
             '/obj/structure/region_gate/air_crossing/departure_fast_escrow'),
            ('code/modules/persistence/train_edge_crossing.dm',
             '/obj/structure/region_gate/rail_edge/departure_fast_escrow'),
            ('code/modules/naval/airship_voyage.dm',
             '/obj/structure/region_gate/airship_voyage/departure_fast_escrow'),
        ):
            self.assertIn('return TRUE', proc(read(path), fn), path)

        replay = proc(read('code/modules/persistence/region_travel.dm'), '/proc/region_travel_replay_departure')
        for hook in ('ground_crossing_replayed(', 'air_crossing_replayed(', 'train_edge_replayed(', 'airship_voyage_replayed('):
            self.assertIn(hook, replay)


if __name__ == '__main__':
    unittest.main()
