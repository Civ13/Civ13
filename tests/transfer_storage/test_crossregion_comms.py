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
from tools.transfer_storage.region import RegionStore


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


if __name__ == '__main__':
    unittest.main()
