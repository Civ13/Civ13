"""Offline unit tests for coordinator cross-host Rigmesh R6 tunnel / RM01 transfer.envelope relay."""
from __future__ import annotations

import contextlib
import hashlib
import hmac
import io
import json
import os
from pathlib import Path
import socket
import struct
import sys
import tempfile
import threading
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from tools.transfer_storage import agent, coordinator  # noqa: E402
from tools.transfer_storage.region import IN, OUT, RegionStore, transfer_id  # noqa: E402

TOKEN_A = 'a' * 40
TOKEN_B = 'b' * 40
IPC_TOKEN = '0123456789abcdef' * 4  # 64 lowercase hex chars


def _rm01_encode(header: dict, payload: bytes = b'') -> bytes:
    head = json.dumps(header, separators=(',', ':')).encode('utf-8')
    return b'RM01' + struct.pack('>II', len(head), len(payload)) + head + payload


def _recv_exact(sock: socket.socket, count: int) -> bytes:
    buf = []
    remaining = count
    while remaining > 0:
        piece = sock.recv(remaining)
        if not piece:
            raise EOFError('unexpected EOF')
        buf.append(piece)
        remaining -= len(piece)
    return b''.join(buf)


def _rm01_read(sock: socket.socket) -> tuple[dict, bytes]:
    prefix = _recv_exact(sock, 12)
    if prefix[:4] != b'RM01':
        raise ValueError('bad magic')
    head_len, payload_len = struct.unpack('>II', prefix[4:12])
    head = json.loads(_recv_exact(sock, head_len).decode('utf-8'))
    payload = _recv_exact(sock, payload_len) if payload_len else b''
    return head, payload


@contextlib.contextmanager
def mock_rm01_server(handler, expected_token: str = IPC_TOKEN):
    """Real loopback 127.0.0.1 mock RM01 server enforcing constant-time token auth."""
    requests = []
    stop = threading.Event()
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(('127.0.0.1', 0))
    srv.listen(8)
    srv.settimeout(0.1)
    port = srv.getsockname()[1]

    def serve():
        while not stop.is_set():
            try:
                conn, _addr = srv.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            with conn:
                conn.settimeout(2.0)
                try:
                    header, payload = _rm01_read(conn)
                except (OSError, ValueError, EOFError):
                    continue
                requests.append((header, payload))
                presented = header.get('token', '')
                if not isinstance(presented, str) or not hmac.compare_digest(presented, expected_token):
                    conn.sendall(_rm01_encode({'ok': False, 'error': 'unauthorized'}))
                    continue
                reply = handler(header, payload)
                if isinstance(reply, bytes):
                    conn.sendall(reply)
                elif isinstance(reply, tuple):
                    conn.sendall(_rm01_encode(reply[0], reply[1]))
                else:
                    conn.sendall(_rm01_encode(reply))

    thread = threading.Thread(target=serve, daemon=True)
    thread.start()
    try:
        yield port, requests
    finally:
        stop.set()
        srv.close()
        thread.join(timeout=2.0)


def _write_ipc_state(folder: Path, port: int, *, host: str = '127.0.0.1', token: str = IPC_TOKEN, schema: str = 'rigmesh.ipc.v1'):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / 'ipc.json').write_text(
        json.dumps({'schema': schema, 'host': host, 'port': port, 'token_file': 'ipc-token'}),
        encoding='utf-8',
    )
    (folder / 'ipc-token').write_text(token + '\n', encoding='utf-8')


def _make_escrow_envelope(group='g', sender='alpha', recipient='beta', epoch=1, seq=1, items=('wood:5',), **extra):
    tid = transfer_id(group, sender, recipient, epoch, seq)
    env = {
        'group': group,
        'sender': sender,
        'recipient': recipient,
        'step': 'ESCROW',
        'transfer_id': tid,
        'seq': seq,
        'manifest': {'epoch': epoch, 'seq': seq, 'items': list(items)},
    }
    env.update(extra)
    return env


def _make_ack(env):
    return {
        'step': 'ACK',
        'group': env['group'],
        'sender': env['recipient'],
        'recipient': env['sender'],
        'transfer_id': env['transfer_id'],
        'seq': env['seq'],
    }


class CoordinatorMeshTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='coord-mesh-test-')
        self.root = Path(self.tmp.name)
        self.ipc_dir = self.root / 'mesh-state'
        self.db_path = str(self.root / 'coordinator.sqlite')
        self.coord = coordinator.Coordinator(self.db_path, 'g', mesh_state_dir=str(self.ipc_dir))

    def tearDown(self):
        self.coord.close()
        self.tmp.cleanup()

    def test_rm01_happy_path_and_no_custody_in_coordinator_db(self):
        env = _make_escrow_envelope(items=('secret_item_marker:42',))
        ack = _make_ack(env)

        def handler(header, payload):
            self.assertEqual('transfer.envelope', header['op'])
            self.assertEqual('peer-beta', header['peer'])
            self.assertEqual('beta', header['region'])
            self.assertEqual('alpha', header['sender'])
            self.assertEqual('beta', header['recipient'])
            self.assertEqual(env['transfer_id'], header['transfer_id'])
            self.assertEqual(1, header['seq'])
            self.assertEqual(1, header['epoch'])
            self.assertEqual(hashlib.sha256(payload).hexdigest(), header['payload_sha256'])
            self.assertEqual(env, json.loads(payload.decode('utf-8')))
            return {'ok': True, 'result': {'reply': ack, 'settled_seq': 0}}

        with mock_rm01_server(handler) as (port, requests):
            _write_ipc_state(self.ipc_dir, port)
            self.coord.enroll('alpha', 'http://127.0.0.1:47201', TOKEN_A)
            self.coord.enroll('beta', 'http://127.0.0.1:47202', TOKEN_B, mesh_peer_id='peer-beta', transport='rm01')
            with contextlib.redirect_stderr(io.StringIO()):
                result = self.coord.relay_envelope_via_mesh(env, transport='rm01')
        self.assertTrue(result['ok'])
        self.assertEqual('rm01', result['transport'])
        self.assertEqual(ack, result['result']['reply'])
        self.assertEqual(1, len(requests))

        # Coordinator DB must never persist escrow payloads or manifests.
        raw_db = Path(self.db_path).read_bytes()
        self.assertNotIn(b'secret_item_marker', raw_db)
        self.assertNotIn(env['transfer_id'].encode('ascii'), raw_db)

    def test_relay_once_end_to_end_sender_agent_to_mock_rm01(self):
        store_a = RegionStore(str(self.root / 'alpha.sqlite'), 'alpha', 'g')
        store_a.enroll('beta', OUT)
        store_a.enroll('beta', IN)
        store_a.reconcile_load('alpha-g0', [], 0)
        srv_a = agent.make_server(store_a, TOKEN_A, port=0)
        port_a = srv_a.server_address[1]
        thread_a = threading.Thread(target=srv_a.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True)
        thread_a.start()
        try:
            def handler(header, payload):
                decoded = json.loads(payload.decode('utf-8'))
                return {'ok': True, 'result': {'reply': _make_ack(decoded)}}

            with mock_rm01_server(handler) as (mesh_port, requests):
                _write_ipc_state(self.ipc_dir, mesh_port)
                self.coord.enroll('alpha', f'http://127.0.0.1:{port_a}', TOKEN_A)
                self.coord.enroll('beta', 'http://127.0.0.1:47299', TOKEN_B, mesh_peer_id='peer-beta')

                # Before save_complete.txt -> report_save, nothing leaves the outbox.
                tid, eff = store_a.begin_escrow('beta', ['wood:3'])
                self.assertEqual(0, self.coord.relay_once(transport='auto'))
                self.assertEqual([], requests)

                # After save_complete.txt -> report_save, confirmed envelope relays over RM01.
                store_a.report_save('alpha-g1', [eff], 1)
                self.assertEqual(1, self.coord.relay_once(transport='auto'))
                self.assertEqual(1, len(requests))
                self.assertEqual('transfer.envelope', requests[0][0]['op'])
                self.assertEqual(tid, requests[0][0]['transfer_id'])

                # Explicit rm01 transport still delivers ACK reply to local alpha HTTP URL.
                self.assertEqual(1, self.coord.relay_once(transport='rm01'))
                self.assertEqual(2, len(requests))
        finally:
            srv_a.shutdown()
            srv_a.server_close()
            thread_a.join(timeout=2.0)
            store_a.close()

    def test_tunnel_port_http_routing_and_auto_selection(self):
        store_b = RegionStore(str(self.root / 'beta.sqlite'), 'beta', 'g')
        store_b.enroll('alpha', IN)
        store_b.enroll('alpha', OUT)
        store_b.reconcile_load('beta-g0', [], 0)
        srv_b = agent.make_server(store_b, TOKEN_B, port=0)
        tunnel_port = srv_b.server_address[1]
        thread_b = threading.Thread(target=srv_b.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True)
        thread_b.start()
        try:
            # Enrolled URL points to an unused port; tunnel_port carries the live R6 loopback tunnel.
            self.coord.enroll('alpha', 'http://127.0.0.1:47201', TOKEN_A)
            self.coord.enroll('beta', 'http://127.0.0.1:1', TOKEN_B, tunnel_port=tunnel_port)
            env = _make_escrow_envelope(items=('stone:2',))
            result = self.coord.relay_envelope_via_mesh(env, transport='auto')
            self.assertTrue(result['ok'], result)
            self.assertEqual('http', result['transport'])
            # Beta prepared the incoming transfer via the tunnel_port agent.
            self.assertEqual(['PREPARE'], [e['step'] for e in store_b.outbox()])

            # With both tunnel_port and mesh_peer_id, auto prefers RM01 when ipc.json exists
            # and falls back to tunnel_port HTTP when ipc.json is absent.
            self.coord.configure_mesh('beta', tunnel_port=tunnel_port, mesh_peer_id='peer-beta')
            fallback_res = self.coord.relay_envelope_via_mesh(env, transport='auto')
            self.assertTrue(fallback_res['ok'])
            self.assertEqual('http', fallback_res['transport'])

            with mock_rm01_server(lambda h, p: {'ok': True, 'result': {'duplicate': True, 'reply': _make_ack(json.loads(p))}}) as (mesh_port, reqs):
                _write_ipc_state(self.ipc_dir, mesh_port)
                mesh_res = self.coord.relay_envelope_via_mesh(env, transport='auto')
                self.assertTrue(mesh_res['ok'])
                self.assertEqual('rm01', mesh_res['transport'])
                self.assertTrue(mesh_res.get('duplicate'))
                self.assertEqual(1, len(reqs))
        finally:
            srv_b.shutdown()
            srv_b.server_close()
            thread_b.join(timeout=2.0)
            store_b.close()

    def test_replay_stale_epoch_regression_and_idempotent_retransmission(self):
        self.coord.enroll('alpha', 'http://127.0.0.1:47201', TOKEN_A)
        self.coord.enroll('beta', 'http://127.0.0.1:47202', TOKEN_B, mesh_peer_id='peer-beta')
        env1 = _make_escrow_envelope(epoch=2, seq=1, items=('wood:1',))
        env2 = _make_escrow_envelope(epoch=2, seq=2, items=('wood:2',))
        env1_conflict = _make_escrow_envelope(epoch=2, seq=1, items=('wood:999',))
        env_old_epoch = _make_escrow_envelope(epoch=1, seq=3, items=('wood:3',))
        mode = {'state': 'ok'}

        def handler(header, payload):
            decoded = json.loads(payload.decode('utf-8'))
            if mode['state'] == 'ok':
                return {'ok': True, 'result': {'reply': _make_ack(decoded), 'settled_seq': header['seq']}}
            if mode['state'] == 'dup':
                return {'ok': True, 'result': {'duplicate': True, 'reply': _make_ack(decoded), 'settled_seq': header['seq']}}
            if mode['state'] == 'stale':
                return {'ok': False, 'stale': True, 'settled_seq': 2, 'error': 'stale sequence'}
            if mode['state'] == 'regress':
                return {'ok': True, 'result': {'settled_seq': 1}}
            raise AssertionError(mode['state'])

        with mock_rm01_server(handler) as (port, requests), contextlib.redirect_stderr(io.StringIO()):
            _write_ipc_state(self.ipc_dir, port)
            r1 = self.coord.relay_envelope_via_mesh(env1, transport='rm01')
            self.assertTrue(r1['ok'])
            self.assertEqual(1, r1['settled_seq'])

            # Exact idempotent retransmission succeeds cleanly.
            mode['state'] = 'dup'
            r1_dup = self.coord.relay_envelope_via_mesh(env1, transport='rm01')
            self.assertTrue(r1_dup['ok'])
            self.assertTrue(r1_dup.get('duplicate'))

            # Conflicting payload for same (seq, step) is rejected locally before sending.
            sent_before = len(requests)
            r_conflict = self.coord.relay_envelope_via_mesh(env1_conflict, transport='rm01')
            self.assertFalse(r_conflict['ok'])
            self.assertTrue(r_conflict.get('stale'))
            self.assertEqual(sent_before, len(requests))

            # Advance settled_seq to 2.
            mode['state'] = 'ok'
            r2 = self.coord.relay_envelope_via_mesh(env2, transport='rm01')
            self.assertTrue(r2['ok'])
            self.assertEqual(2, r2['settled_seq'])

            # Replay of seq=1 (< settled_seq=2) is rejected locally before sending.
            sent_before = len(requests)
            r_replay = self.coord.relay_envelope_via_mesh(env1, transport='rm01')
            self.assertFalse(r_replay['ok'])
            self.assertTrue(r_replay.get('stale'))
            self.assertEqual(sent_before, len(requests))

            # Epoch downgrade (epoch 1 < observed epoch 2) is rejected locally.
            r_epoch = self.coord.relay_envelope_via_mesh(env_old_epoch, transport='rm01')
            self.assertFalse(r_epoch['ok'])
            self.assertTrue(r_epoch.get('stale'))
            self.assertEqual(sent_before, len(requests))

            # Remote stale rejection propagates cleanly.
            mode['state'] = 'stale'
            env3 = _make_escrow_envelope(epoch=2, seq=3, items=('wood:3',))
            r_remote_stale = self.coord.relay_envelope_via_mesh(env3, transport='rm01')
            self.assertFalse(r_remote_stale['ok'])
            self.assertTrue(r_remote_stale.get('stale'))

            # Non-monotonic settled_seq regression in reply is rejected.
            mode['state'] = 'regress'
            r_regress = self.coord.relay_envelope_via_mesh(env3, transport='rm01')
            self.assertFalse(r_regress['ok'])
            self.assertTrue(r_regress.get('stale'))

    def test_confirmed_only_guard_rejects_tentative_envelopes(self):
        self.coord.enroll('alpha', 'http://127.0.0.1:47201', TOKEN_A)
        self.coord.enroll('beta', 'http://127.0.0.1:47202', TOKEN_B, mesh_peer_id='peer-beta')
        for bad_extra in ({'confirmed': False}, {'save_complete': False}, {'effect_state': 'tentative'}):
            env = _make_escrow_envelope(**bad_extra)
            with self.assertRaises(ValueError):
                self.coord.relay_envelope_via_mesh(env, transport='rm01')

    def test_non_loopback_and_ipc_security_refusals(self):
        for bad_url in (
            'http://198.51.100.10:47201',
            'http://localhost:47201',
            'http://[::1]:47201',
            'https://127.0.0.1:47201',
            'http://127.0.0.1:47201@evil.example',
            'http://0177.0.0.1:47201',
            'http://127.0.0.1:0',
            'http://127.0.0.1:70000',
            'http://127.0.0.1:47201/extra',
        ):
            with self.assertRaises(ValueError, msg=bad_url):
                self.coord.enroll('bad', bad_url, TOKEN_A)
            with self.assertRaises(ValueError, msg=bad_url):
                coordinator.call(bad_url, TOKEN_A, '/status')

        env = _make_escrow_envelope()
        with self.assertRaises(ValueError):
            self.coord.relay_envelope_via_mesh(env, recipient_url='http://198.51.100.10:47202', recipient_token=TOKEN_B, transport='http')
        for bad_port in (0, 65536, True, '47202'):
            with self.assertRaises(ValueError):
                self.coord.enroll('badp', 'http://127.0.0.1:47201', TOKEN_A, tunnel_port=bad_port)
        for bad_peer in ('', '../evil', 'a' * 65, 'bad peer'):
            with self.assertRaises(ValueError):
                self.coord.enroll('badm', 'http://127.0.0.1:47201', TOKEN_A, mesh_peer_id=bad_peer)

        self.coord.enroll('beta', 'http://127.0.0.1:47202', TOKEN_B, mesh_peer_id='peer-beta')

        # Non-loopback host in ipc.json rejected.
        _write_ipc_state(self.ipc_dir, 47202, host='198.51.100.10')
        with self.assertRaises(ValueError):
            self.coord.relay_envelope_via_mesh(env, transport='rm01')

        # Symlinked ipc.json rejected.
        real_ipc = self.root / 'real-ipc.json'
        real_ipc.write_text(json.dumps({'schema': 'rigmesh.ipc.v1', 'host': '127.0.0.1', 'port': 47202, 'token_file': 'ipc-token'}))
        (self.ipc_dir / 'ipc.json').unlink()
        os.symlink(real_ipc, self.ipc_dir / 'ipc.json')
        with self.assertRaises(ValueError):
            self.coord.relay_envelope_via_mesh(env, transport='rm01')

        # Symlinked ipc-token rejected.
        (self.ipc_dir / 'ipc.json').unlink()
        _write_ipc_state(self.ipc_dir, 47202)
        real_tok = self.root / 'real-token'
        real_tok.write_text(IPC_TOKEN + '\n')
        (self.ipc_dir / 'ipc-token').unlink()
        os.symlink(real_tok, self.ipc_dir / 'ipc-token')
        with self.assertRaises(ValueError):
            self.coord.relay_envelope_via_mesh(env, transport='rm01')

    def test_hold_propagation_and_recovery_clear(self):
        self.coord.enroll('alpha', 'http://127.0.0.1:47201', TOKEN_A)
        self.coord.enroll('beta', 'http://127.0.0.1:47202', TOKEN_B, mesh_peer_id='peer-beta')
        env = _make_escrow_envelope()
        state = {'held': True}

        def handler(header, payload):
            if state['held']:
                return {'ok': False, 'held': True, 'error': 'rollback: older save'}
            return {'ok': True, 'result': {'reply': _make_ack(json.loads(payload))}}

        with mock_rm01_server(handler) as (port, _reqs), contextlib.redirect_stderr(io.StringIO()):
            _write_ipc_state(self.ipc_dir, port)
            held = self.coord.relay_envelope_via_mesh(env, transport='rm01')
            self.assertFalse(held['ok'])
            self.assertTrue(held.get('held'))
            self.assertIn('beta', self.coord._held_regions)
            log_line = json.loads(Path(self.coord.relay_errors_path).read_text(encoding='utf-8').splitlines()[-1])
            self.assertTrue(log_line.get('held'))
            self.assertEqual('beta', log_line['region'])

            state['held'] = False
            ok = self.coord.relay_envelope_via_mesh(env, transport='rm01')
            self.assertTrue(ok['ok'])
            self.assertNotIn('beta', self.coord._held_regions)

    def test_offline_auth_failure_oversize_and_spoofed_reply(self):
        self.coord.enroll('alpha', 'http://127.0.0.1:47201', TOKEN_A)
        self.coord.enroll('beta', 'http://127.0.0.1:47202', TOKEN_B, mesh_peer_id='peer-beta')
        env = _make_escrow_envelope()

        # Missing ipc.json -> offline error cleanly.
        with contextlib.redirect_stderr(io.StringIO()):
            missing = self.coord.relay_envelope_via_mesh(env, transport='rm01')
        self.assertFalse(missing['ok'])
        self.assertTrue(missing.get('offline'))

        # Closed loopback port -> offline error cleanly.
        sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        sock.bind(('127.0.0.1', 0))
        closed_port = sock.getsockname()[1]
        sock.close()
        _write_ipc_state(self.ipc_dir, closed_port)
        with contextlib.redirect_stderr(io.StringIO()):
            offline = self.coord.relay_envelope_via_mesh(env, transport='rm01')
        self.assertFalse(offline['ok'])
        self.assertTrue(offline.get('offline'))

        # Wrong token fails constant-time auth on mock server.
        with mock_rm01_server(lambda h, p: {'ok': True}, expected_token='f' * 64) as (port, _reqs), \
                contextlib.redirect_stderr(io.StringIO()):
            _write_ipc_state(self.ipc_dir, port, token=IPC_TOKEN)
            bad_auth = self.coord.relay_envelope_via_mesh(env, transport='rm01')
        self.assertFalse(bad_auth['ok'])
        self.assertEqual('unauthorized', bad_auth['error'])

        # Spoofed reply envelope rejected.
        def spoof_handler(header, payload):
            bad_ack = _make_ack(json.loads(payload))
            bad_ack['sender'] = 'gamma'
            return {'ok': True, 'result': {'reply': bad_ack}}

        with mock_rm01_server(spoof_handler) as (port, _reqs), contextlib.redirect_stderr(io.StringIO()):
            _write_ipc_state(self.ipc_dir, port, token=IPC_TOKEN)
            spoofed = self.coord.relay_envelope_via_mesh(env, transport='rm01')
        self.assertFalse(spoofed['ok'])

        # Oversized envelope rejected locally.
        huge = _make_escrow_envelope(items=('x' * (coordinator.MAX_ENVELOPE_BYTES + 10),))
        with self.assertRaises(ValueError):
            self.coord.relay_envelope_via_mesh(huge, transport='rm01')

        # verify_rm01_token constant-time helper checks.
        self.assertTrue(coordinator.verify_rm01_token(IPC_TOKEN, IPC_TOKEN))
        self.assertFalse(coordinator.verify_rm01_token(IPC_TOKEN, 'f' * 64))
        self.assertFalse(coordinator.verify_rm01_token('short', 'short'))
        self.assertFalse(coordinator.verify_rm01_token(None, IPC_TOKEN))

    def test_bidirectional_channel_fences_do_not_collide(self):
        self.coord.enroll('alpha', 'http://127.0.0.1:47201', TOKEN_A, mesh_peer_id='peer-alpha')
        self.coord.enroll('beta', 'http://127.0.0.1:47202', TOKEN_B, mesh_peer_id='peer-beta')

        def make_finalize(sender, recipient, epoch, seq):
            return {
                'group': 'g',
                'sender': sender,
                'recipient': recipient,
                'step': 'FINALIZE',
                'transfer_id': transfer_id('g', sender, recipient, epoch, seq),
                'seq': seq,
                'epoch': epoch,
                'outcome': 'imported',
            }

        def handler(_header, payload):
            decoded = json.loads(payload.decode('utf-8'))
            if decoded['step'] == 'FINALIZE':
                return {'ok': True, 'result': {'reply': _make_ack(decoded)}}
            return {'ok': True, 'result': {}}

        with mock_rm01_server(handler) as (port, _reqs), contextlib.redirect_stderr(io.StringIO()):
            _write_ipc_state(self.ipc_dir, port)
            # Forward alpha -> beta settles seq 1 and seq 2 on channel ('alpha', 'beta').
            for seq in (1, 2):
                env = make_finalize('alpha', 'beta', 1, seq)
                res = self.coord.relay_envelope_via_mesh(env, transport='rm01')
                self.assertTrue(res['ok'], res)
                self.assertEqual(seq, res['settled_seq'])

            # Reverse-direction transfer beta -> alpha seq 1 and its alpha -> beta ACK must not collide.
            rev_escrow = _make_escrow_envelope(sender='beta', recipient='alpha', epoch=1, seq=1, items=('iron:1',))
            self.assertTrue(self.coord.relay_envelope_via_mesh(rev_escrow, transport='rm01')['ok'])
            rev_finalize = make_finalize('beta', 'alpha', 1, 1)
            fin_res = self.coord.relay_envelope_via_mesh(rev_finalize, transport='rm01')
            self.assertTrue(fin_res['ok'], fin_res)
            self.assertEqual(1, fin_res['settled_seq'])
            rev_ack = _make_ack(rev_finalize)
            ack_res = self.coord.relay_envelope_via_mesh(rev_ack, transport='rm01')
            self.assertTrue(ack_res['ok'], ack_res)
            self.assertEqual(2, self.coord._channel_fences[('alpha', 'beta')]['settled_seq'])
            self.assertEqual(1, self.coord._channel_fences[('beta', 'alpha')]['settled_seq'])

    def test_local_recipient_delivers_ack_to_remote_tunnel_port_and_allows_seq_2(self):
        store_a = RegionStore(str(self.root / 'alpha.sqlite'), 'alpha', 'g')
        store_b = RegionStore(str(self.root / 'beta.sqlite'), 'beta', 'g')
        for store, peer in ((store_a, 'beta'), (store_b, 'alpha')):
            store.enroll(peer, OUT)
            store.enroll(peer, IN)
        store_a.reconcile_load('alpha-g0', [], 0)
        store_b.reconcile_load('beta-g0', [], 0)
        srv_a = agent.make_server(store_a, TOKEN_A, port=0)
        srv_b = agent.make_server(store_b, TOKEN_B, port=0)
        port_a = srv_a.server_address[1]
        port_b = srv_b.server_address[1]
        t_a = threading.Thread(target=srv_a.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True)
        t_b = threading.Thread(target=srv_b.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True)
        t_a.start()
        t_b.start()
        try:
            # alpha is local (no mesh metadata); beta is remote via tunnel_port with unreachable direct URL.
            self.coord.enroll('alpha', f'http://127.0.0.1:{port_a}', TOKEN_A)
            self.coord.enroll('beta', 'http://127.0.0.1:1', TOKEN_B, tunnel_port=port_b)

            for seq, owner in ((1, 'pilot1'), (2, 'pilot2')):
                payload = json.dumps({'kind': 'character', 'owner': owner, 'from': 'beta'})
                tid, _eff = store_b.begin_escrow('alpha', [payload], fast=True)
                for _ in range(4):
                    self.coord.relay_once()
                row_a = store_a.db.execute('SELECT phase FROM active WHERE transfer_id = ?', (tid,)).fetchone()
                self.assertEqual(('CommitReceived',), row_a, f'seq {seq} should reach alpha')
                effect_id, payloads = store_a.begin_import(tid, fast=True)
                self.assertEqual([payload], payloads)
                store_a.report_save(f'alpha-g{seq}', [effect_id], seq)
                for _ in range(3):
                    self.coord.relay_once()
                settled = store_b.db.execute('SELECT settled_seq FROM fence WHERE direction = ? AND peer = ?', (OUT, 'alpha')).fetchone()
                self.assertEqual((seq,), settled)
                self.assertEqual([], store_b.outbox())
                self.assertEqual(seq, self.coord._channel_fences[('beta', 'alpha')]['last_seq'])
                self.assertIn('ACK', self.coord._channel_fences[('beta', 'alpha')]['last_steps'])
        finally:
            srv_a.shutdown()
            srv_a.server_close()
            srv_b.shutdown()
            srv_b.server_close()
            t_a.join(timeout=2.0)
            t_b.join(timeout=2.0)
            store_a.close()
            store_b.close()

    def test_coordinator_relay_uses_enrolled_default_transport(self):
        env_http = _make_escrow_envelope(seq=1, items=('clay:1',))
        env_rm01 = _make_escrow_envelope(seq=2, items=('ore:1',))
        store_b = RegionStore(str(self.root / 'beta-default.sqlite'), 'beta', 'g')
        store_b.enroll('alpha', IN)
        store_b.enroll('alpha', OUT)
        store_b.reconcile_load('beta-g0', [], 0)
        srv_b = agent.make_server(store_b, TOKEN_B, port=0)
        tunnel_port = srv_b.server_address[1]
        thread_b = threading.Thread(target=srv_b.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True)
        thread_b.start()
        try:
            with mock_rm01_server(lambda _h, p: {'ok': True, 'result': {'reply': _make_ack(json.loads(p))}}) as (mesh_port, reqs), \
                    contextlib.redirect_stderr(io.StringIO()):
                _write_ipc_state(self.ipc_dir, mesh_port)
                self.coord.enroll('alpha', 'http://127.0.0.1:47201', TOKEN_A)
                self.coord.enroll(
                    'beta',
                    'http://127.0.0.1:1',
                    TOKEN_B,
                    tunnel_port=tunnel_port,
                    mesh_peer_id='peer-beta',
                    transport='http',
                )
                # Even with ipc.json active, enrolled transport='http' is honored when transport is omitted.
                res_http = self.coord.relay_envelope_via_mesh(env_http)
                self.assertTrue(res_http['ok'], res_http)
                self.assertEqual('http', res_http['transport'])
                self.assertEqual([], reqs)

                # Enrolled transport='rm01' is honored when transport is omitted.
                self.coord.configure_mesh('beta', tunnel_port=tunnel_port, mesh_peer_id='peer-beta', transport='rm01')
                res_rm01 = self.coord.relay_envelope_via_mesh(env_rm01)
                self.assertTrue(res_rm01['ok'], res_rm01)
                self.assertEqual('rm01', res_rm01['transport'])
                self.assertEqual(1, len(reqs))
        finally:
            srv_b.shutdown()
            srv_b.server_close()
            thread_b.join(timeout=2.0)
            store_b.close()


if __name__ == '__main__':
    unittest.main()
