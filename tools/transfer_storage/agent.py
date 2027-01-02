"""Loopback HTTP agent for one region's RegionStore.

DM reaches it with rustg_http_request_async; the coordinator reaches it to move
envelopes. It listens on 127.0.0.1 only, refuses other client addresses, and
requires the shared token from the region's token file on every request.
Each connection is handled by a fixed pool of worker threads with a socket
timeout, so a client that connects and never sends (or a slow one) cannot stall
the others without spawning a new OS thread per request; the routes still run
one at a time under a lock, so the store sees no concurrency.
"""
import argparse
import errno
import hmac
import json
import os
import queue
import socket
import struct
import sys
import threading
import urllib.parse
from pathlib import Path
from http.server import BaseHTTPRequestHandler, HTTPServer

if __package__ in (None, ''):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
from tools.transfer_storage.inactive_dispatch import DispatchMailbox  # noqa: E402
from tools.transfer_storage.inbox import DurableInbox, InboxError  # noqa: E402
from tools.transfer_storage.lobby import CustodyMailbox, LobbyMailbox  # noqa: E402
from tools.transfer_storage.orbital_actions import OrbitalActions  # noqa: E402
from tools.transfer_storage.radio import RadioError, RadioRelay  # noqa: E402
from tools.transfer_storage.region import FAST_KINDS, RegionHeld, RegionStore, TransferError, payload_kinds  # noqa: E402
from tools.transfer_storage.vehicle_lock_protocol import lock_profile, wire_lock_identity  # noqa: E402

MAX_BODY = 1 << 20  # 1 MiB per request
READ_TIMEOUT = 10  # seconds a connection may take to send its request
WORKER_THREADS = 8
MAX_QUEUED_REQUESTS = 64
REQUEST_QUEUE_SIZE = 64
_DISCONNECT_ERRNOS = frozenset(
    code for code in (
        getattr(errno, 'EPIPE', None),
        getattr(errno, 'ECONNRESET', None),
        getattr(errno, 'ECONNABORTED', None),
        getattr(errno, 'ESHUTDOWN', None),
    ) if code is not None
)
_DISCONNECT_WINERRORS = frozenset((10053, 10054, 10058))


def _is_client_disconnect(exc):
    if isinstance(exc, (BrokenPipeError, ConnectionAbortedError, ConnectionResetError, TimeoutError, socket.timeout)):
        return True
    if isinstance(exc, OSError):
        if exc.errno in _DISCONNECT_ERRNOS or getattr(exc, 'winerror', None) in _DISCONNECT_WINERRORS:
            return True
    return False


def _load(store, body):
    seq = store.reconcile_load(body['generation'], body['effects'], body['ledger_seq'], body.get('fresh') in (True, 1),
                               body.get('world'), body.get('managed_source_deaths'))
    if seq is None:
        # reconcile_load just put the region on hold; say so like other refusals.
        raise RegionHeld(store.status().get('hold_reason') or 'rollback')
    # Journaled effects the loaded save lacks; the world applies them again.
    # settles: a world may name its fast requests and ask /effect/settle about a lost answer.
    return {'ledger_seq': seq, 'replay': store.replay(), 'settles': True}


def _save(store, body):
    if 'managed_source_deaths' in body:
        if set(body) != {'generation', 'ledger_seq', 'managed_source_deaths'}:
            raise TransferError('managed death proof must follow the ordinary save report')
        return {'published': store.publish_saved_managed_deaths(
            body['generation'], body['ledger_seq'], body['managed_source_deaths'])}
    return {'ledger_seq': store.report_save(body['generation'], body['effects'], body['ledger_seq'])}


def _fast(body):
    """DM's json_encode writes TRUE as 1."""
    return body.get('fast') in (True, 1)


def _encode_byond_topic(query):
    raw = query.encode('utf-8')
    return b'\x00\x83' + struct.pack('>H', len(raw) + 6) + b'\x00\x00\x00\x00\x00' + raw + b'\x00'


class _ByondTopicWaker:
    """Coalescing loopback BYOND Topic waker (1 daemon thread, never blocks HTTP)."""

    def __init__(self, port, token, timeout=1.5):
        self._port = int(port)
        self._packet = _encode_byond_topic('?region_inbox=1&token=' + urllib.parse.quote(token, safe=''))
        self._timeout = timeout
        self._event = threading.Event()
        self._stop = False
        self._thread = threading.Thread(target=self._run, name='byond-inbox-waker', daemon=True)
        self._thread.start()

    def wake(self):
        self._event.set()

    def close(self):
        self._stop = True
        self._event.set()

    def _run(self):
        while not self._stop:
            self._event.wait()
            self._event.clear()
            if self._stop:
                break
            try:
                with socket.create_connection(('127.0.0.1', self._port), timeout=self._timeout) as sock:
                    sock.settimeout(self._timeout)
                    sock.sendall(self._packet)
                    try:
                        sock.recv(64)
                    except OSError:
                        pass
            except OSError:
                pass


def _byond_port_from_shard_config(shard_config_path, region):
    if not shard_config_path or not region:
        return None
    try:
        with open(shard_config_path, encoding='utf-8') as f:
            data = json.load(f)
    except (OSError, ValueError):
        return None
    for entry in data.get('regions', ()) if isinstance(data, dict) else ():
        if isinstance(entry, dict) and entry.get('id') == region:
            port = entry.get('port')
            if isinstance(port, int) and 0 < port <= 65535:
                return port
    return None


def _routes(store, radio, lobby=None, travel_refusal=None, vehicle_lock_root=None, on_inbox_deliver=None):
    custody = CustodyMailbox(store)
    dispatch = DispatchMailbox()
    def travel_problem(peer):
        if not isinstance(peer, str) or not peer:
            raise TransferError('travel needs a destination')
        return travel_refusal(peer) if travel_refusal else None

    def escrow(body):
        fast = _fast(body)
        if body.get('vehicle_lock_trip'):
            identity = wire_lock_identity(body['payloads'])
            if not identity or lock_profile(vehicle_lock_root, identity[0])['generation'] != identity[1]:
                raise TransferError('local vehicle ignition changed before departure')
        if travel_refusal and (fast or any(kind in FAST_KINDS for kind in
                                             payload_kinds(json.dumps({'items': body['payloads']})))):
            problem = travel_problem(body['peer'])
            if problem:
                raise TransferError(problem)
        return dict(zip(('transfer_id', 'effect_id'), store.begin_escrow(
            body['peer'], body['payloads'], fast, body.get('train_lease'), body.get('return_scholars'),
            body.get('vehicle_lock_trip'), body.get('request'))))

    def status(body):
        snapshot = store.status()
        snapshot['pending_vehicle_locks'] = {
            tid: proof for tid in snapshot['pending_transfers'] if (proof := store.committed_vehicle_lock(tid))
        }
        # The world only sends homing pigeons through an agent that says this.
        snapshot['pigeon_route'] = True
        applied = body.get('freight_applied') if isinstance(body, dict) else None
        # Other /status callers receive the usual summary. The world's poll
        # may request one missing receipt, with the current save capture limit.
        if isinstance(applied, list) and len(applied) <= 1024 and all(isinstance(effect, str) for effect in applied):
            snapshot['freight_credit'] = store.pending_freight_credit(applied)
        return snapshot

    def receive_import(body):
        proof = store.committed_vehicle_lock(body['transfer_id'])
        if proof:
            active_lock = lock_profile(vehicle_lock_root, proof['vehicle'], missing=True)
            expected = {field: proof[field] for field in ('vehicle', 'generation', 'issued_key')}
            if active_lock != expected:
                raise TransferError('destination has not installed the committed vehicle ignition lock')
        return dict(zip(('effect_id', 'payloads'), store.begin_import(
            body['transfer_id'], _fast(body), body.get('request'))))

    def _deliver_radio(body):
        result = {
            'queued': radio.deliver(body.get('envelopes', []), body.get('heartbeats')),
            'ooc': radio.deliver_ooc(body.get('ooc', [])),
            'strikes': radio.deliver_strikes(body.get('strikes', [])),
            'asay': radio.deliver_asay(body.get('asay', [])),
            'announce': radio.deliver_announce(body.get('announce', [])),
        }
        if on_inbox_deliver and (result['ooc'] > 0 or result['asay'] > 0 or result['announce'] > 0):
            on_inbox_deliver()
        return result

    orbital = OrbitalActions(store)
    inbox = DurableInbox(store.db)
    routes = {
        # Durable cross-region SQLite inbox (asleep/cold-safe, inbox.py).
        '/inbox/send': lambda body: inbox.send(
            body.get('target_region'),
            body.get('sender_region') or store.region,
            body.get('kind'),
            body['payload_json'] if 'payload_json' in body else body.get('payload', {}),
            body.get('ttl'),
        ),
        '/inbox/drain': lambda body: {'messages': (
            inbox.drain_outbound(body['exclude_target'], body.get('limit', 50))
            if body.get('exclude_target')
            else inbox.drain(body.get('target_region') or store.region, body.get('limit', 50), body.get('kind'))
        )},
        '/inbox/ack': lambda body: inbox.ack(
            body.get('target_region') or store.region,
            body.get('ids', []),
        ),
        # Cross-region radio: ephemeral, never in the ledger (radio.py).
        '/radio/send': lambda body: {'id': radio.send(body.get('envelope'))},
        '/radio/send_batch': lambda body: radio.send_batch(body.get('envelopes')),
        '/radio/heartbeat': lambda body: {'relays': radio.heartbeat(body.get('relays', []))},
        '/radio/inbox': lambda body: {'envelopes': radio.inbox()},
        '/messages/inbox': lambda body: radio.message_inbox(body.get('channels')),
        '/radio/status': lambda body: radio.status(),
        '/radio/sync': lambda body: radio.sync(
            envelopes=body.get('envelopes'),
            channels=body.get('channels'),
            relays=body.get('relays'),
            include_status=bool(body.get('status')),
            ooc_envelopes=body.get('ooc_envelopes'),
            asay_envelopes=body.get('asay_envelopes'),
            announce_envelopes=body.get('announce_envelopes'),
        ),
        '/radio/outbox': lambda body: radio.outbox(),
        '/radio/deliver': lambda body: _deliver_radio(body),
        # Group-wide OOC chat rides the radio agent; no relay station needed.
        '/ooc/send': lambda body: {'id': radio.ooc_send(body.get('envelope'))},
        '/ooc/send_batch': lambda body: radio.ooc_send_batch(body.get('envelopes')),
        '/ooc/inbox': lambda body: {'envelopes': radio.ooc_inbox()},
        # Group-wide admin chat: its own ring, never shown as OOC (region_asay.dm).
        '/asay/send': lambda body: {'id': radio.asay_send(body.get('envelope'))},
        '/asay/send_batch': lambda body: radio.asay_send_batch(body.get('envelopes')),
        '/asay/inbox': lambda body: {'envelopes': radio.asay_inbox()},
        # Admin announcements to every region's players (region_announce.dm).
        '/announce/send': lambda body: {'id': radio.announce_send(body.get('envelope'))},
        '/announce/send_batch': lambda body: radio.announce_send_batch(body.get('envelopes')),
        '/announce/inbox': lambda body: {'envelopes': radio.announce_inbox()},
        # Orbital strikes: a station fires at one named region (orbit_artillery.dm).
        '/strike/send': lambda body: {'id': radio.strike_send(body.get('envelope'))},
        '/strike/inbox': lambda body: {'envelopes': radio.strike_inbox()},
        # Shared player records (records.py): DM queues /record; the coordinator
        # collects /records/outbox and acknowledges what it stored.
        '/record': lambda body: store.add_records(body.get('records')),
        '/records/outbox': lambda body: store.record_outbox(),
        '/records/ack': lambda body: store.ack_records(body.get('ids')),
        '/train/reserve': lambda body: store.reserve_train(body),
        '/train/lease': lambda body: store.train_lease_status(body['journey']),
        '/train/cancel': lambda body: store.cancel_train_lease(body['journey']),
        '/train/lookup': lambda body: store.lookup_train(body['id']),
        '/train/pending': lambda body: {'trains': store.pending_train_admissions()},
        '/train/prepare': lambda body: store.prepare_train(body['transfer_id'], body['manifest_hash'], body['reservation']),
        '/status': status,
        '/outbox': lambda body: {'envelopes': store.outbox()},
        '/receive': lambda body: {'reply': store.receive(body['envelope'])},
        '/vehicle-lock/request': lambda body: store.request_vehicle_lock(
            body['trip'], body['peer'], body['payloads'], vehicle_lock_root),
        '/vehicle-lock/cancel': lambda body: {'cancelled': store.cancel_vehicle_lock(body['trip'])},
        '/vehicle-lock/requests': lambda body: {'requests': store.vehicle_lock_requests()},
        '/vehicle-lock/reply': lambda body: {'accepted': store.reply_vehicle_lock(body['record'], body['decision'])},
        '/vehicle-lock/stage': lambda body: {'staged': store.stage_vehicle_lock(body, vehicle_lock_root)},
        '/vehicle-lock/incoming': lambda body: {'proof': store.committed_vehicle_lock(body['transfer_id'])},
        '/travel/build': lambda body: {'problem': travel_problem(body['peer'])},
        '/escrow': escrow,
        '/freight/safehouse/dispatch': lambda body: {'dispatched': store.dispatch_safehouse_forward(body['effect_id'])},
        '/ship/arrival-footprint': lambda body: {'footprint': store.pending_ship_footprint(body['transfer_id'])},
        # Ship placement can be retried, but only the holder of the exact
        # attempt may resume or release it. No route credits or acknowledges.
        '/ship/import-status': lambda body: {'attempt': store.pending_ship_import_attempt(body['transfer_id'])},
        '/ship/import-claim': lambda body: dict(zip(('effect_id', 'payloads'), store.claim_ship_import(
            body['transfer_id'], body['manifest_hash'], body['attempt'], body['nonce'], body['load_epoch']))),
        '/ship/import-release': lambda body: {'released': store.release_ship_import(
            body['transfer_id'], body['manifest_hash'], body['attempt'], body['nonce'])},
        '/import': receive_import,
        '/return': lambda body: store.return_effect(body['transfer_id'], _fast(body), body.get('request')),
        '/effect/settle': lambda body: {'effect': store.settle_request(body['request'])},
        '/abort': lambda body: store.abort(body['transfer_id']) or {},
        '/save': lambda body: _save(store, body),
        '/load': lambda body: _load(store, body),
        # Home worlds: DM asks /account; the coordinator reads /accounts and answers /homes.
        '/account': lambda body: store.account(body['ckey'], body['op'], body.get('region'),
                                                 body.get('body') in (True, 1), body.get('faction'), body.get('record')),
        # A loopback-only custody barrier for the coordinator, never a claim.
        '/lobby/account-status': lambda body: store.lobby_account_status(body['ckey']),
        # Private commands via enrolled agents. Only an already-running game takes an offer.
        '/inactive-dispatch/submit': dispatch.submit,
        '/inactive-dispatch/status': dispatch.status,
        '/inactive-dispatch/pending': lambda body: dispatch.pending(),
        '/inactive-dispatch/publish': dispatch.publish,
        '/inactive-dispatch/offer': dispatch.offer,
        '/inactive-dispatch/take': lambda body: dispatch.take(),
        '/inactive-dispatch/finish': dispatch.finish,
        '/inactive-custody/lookup': lambda body: custody.ask(body.get('owner'), body.get('id'),
                                                            body.get('operation'), body.get('grant')),
        '/inactive-custody/pending': lambda body: custody.pending(),
        '/inactive-custody/result': lambda body: custody.publish(body.get('owner'), body.get('id'), body.get('answer'),
                                                               body.get('operation'), body.get('grant')),
        '/accounts': lambda body: store.account_requests(),
        '/homes': lambda body: store.apply_homes(body['epoch'], body['rev'], body['rows'], body['done'],
                                                 body.get('reset') in (True, 1), body.get('mainland'), body.get('train_locks'), body.get('train_decisions'),
                                                 body.get('lands'), body.get('land_done'), body.get('chart'),
                                                 body.get('chart_done'), body.get('colony_grants'),
                                                 body.get('nations'), body.get('nation_results'), body.get('start_region'),
                                                 body.get('travelling'), body.get('chart_pass_results'),
                                                 body.get('mines'), body.get('mine_results'), body.get('mine_stores_keep'),
                                                 body.get('managed_returns')),
        # Land stages (docs/land-stages.md): DM reads /lands, admins queue /land/set.
        '/lands': lambda body: store.lands(),
        '/land/sample': lambda body: store.land_sample(body.get('players'), body.get('living'), body.get('colonies')),
        '/land/set': lambda body: store.request_land(body['region'], body['stage'], body.get('paused') in (True, 1),
                                                     body['admin']),
        # Nations (docs/land-stages.md): DM reads /nations, leaders queue
        # /nation/request, and DM drops told outcomes with /nation/seen.
        '/nations': lambda body: store.nations(),
        '/nation/request': lambda body: store.request_nation(body),
        '/nation/seen': lambda body: store.nation_seen(body.get('ids')),
        # The world chart (docs/world-chart.md): DM reads /chart, admins queue /chart/request.
        '/chart': lambda body: store.chart(),
        '/chart/request': lambda body: store.request_chart(body.get('op'), body.get('x'), body.get('y'), body.get('admin'),
                                                           body.get('owner'), body.get('voyage'), body.get('data')),
        # Small mines (docs/multi-depth-mining.md): DM reads /mines, asks with
        # /mine/request, and drops told outcomes with /mine/seen.
        '/mines': lambda body: store.mines(),
        '/mine/request': lambda body: store.request_mine(body),
        '/mine/seen': lambda body: store.mine_seen(body.get('ids')),
        # A collapsed mine's entrance store: the coordinator puts it, the head reads it.
        '/mine/store/put': lambda body: store.put_mine_store(body.get('mine'), body.get('generation'), body.get('part'),
                                                             body.get('parts'), body.get('items')),
        '/mine/store': lambda body: store.mine_store(body.get('mine')),
        '/chart/pass-result': lambda body: store.chart_pass_result(body.get('id'), body.get('actor')),
        '/orbit-actions/prepare': orbital.prepare,
        '/orbit-actions/commit': orbital.commit,
        '/orbit-actions/status': orbital.status,
        '/orbit-actions/outbox': lambda body: orbital.outbox(),
        '/orbit-actions/receive': orbital.receive,
        '/orbit-actions/inbox': lambda body: dict(orbital.inbox(), legacy=radio.strike_inbox()),
        '/orbit-actions/claim': orbital.claim,
        '/orbit-actions/finish': orbital.finish,
        '/orbit-actions/settle': orbital.settle,
        '/enroll': lambda body: _enroll(store, body),
        '/transfer-state': lambda body: _transfer_state(store, body),
    }
    if lobby is not None:
        routes.update({
            '/lobby/home': lambda body: lobby.ask(body['ckey']),
            '/lobby/home-pending': lambda body: lobby.pending(),
            '/lobby/home-result': lambda body: lobby.publish(body['owner'], body['id'], body['answer']),
        })
    return routes


def _enroll(store, body):
    peer = body.get('peer')
    direction = body.get('direction')
    epoch = body.get('epoch', 1)
    if not isinstance(peer, str) or not peer or len(peer) > 64:
        raise ValueError('peer must be a non-empty string')
    if direction not in ('out', 'in'):
        raise ValueError('direction must be out or in')
    if type(epoch) is not int or epoch < 1:
        raise ValueError('epoch must be a positive integer')
    store.enroll(peer, direction, epoch)
    return {'enrolled': True, 'peer': peer, 'direction': direction}


def _transfer_state(store, body):
    source = body.get('source')
    tid = body.get('transfer_id')
    seq = body.get('seq')
    if not isinstance(source, str) or not source:
        raise ValueError('source must be a non-empty string')
    if not isinstance(tid, str) or not tid:
        raise ValueError('transfer_id must be a non-empty string')
    if type(seq) is not int or seq < 0:
        raise ValueError('seq must be a non-negative integer')
    return {'region': store.region, 'state': store.transfer_state(source, tid, seq)}


_RADIO_ONLY_ROUTES = frozenset({
    '/radio/send', '/radio/send_batch', '/radio/heartbeat', '/radio/inbox',
    '/messages/inbox', '/radio/status', '/radio/sync', '/radio/outbox', '/radio/deliver',
    '/ooc/send', '/ooc/send_batch', '/ooc/inbox',
    '/asay/send', '/asay/send_batch', '/asay/inbox',
    '/announce/send', '/announce/send_batch', '/announce/inbox',
    '/strike/send', '/strike/inbox',
})
_DISPATCH_ONLY_ROUTES = frozenset({
    '/inactive-dispatch/submit', '/inactive-dispatch/status', '/inactive-dispatch/pending',
    '/inactive-dispatch/publish', '/inactive-dispatch/offer', '/inactive-dispatch/take',
    '/inactive-dispatch/finish',
})


def make_server(store, token, port=0, radio=None, lobby_gateway=False, travel_refusal=None, vehicle_lock_root=None,
                byond_port=None):
    if not isinstance(token, str) or len(token) < 32:
        raise ValueError('the agent token must be at least 32 characters')
    waker = _ByondTopicWaker(byond_port, token) if (isinstance(byond_port, int) and 0 < byond_port <= 65535) else None
    routes = _routes(store, radio or RadioRelay(store.region, store.group),
                     LobbyMailbox(store) if lobby_gateway else None, travel_refusal, vehicle_lock_root,
                     on_inbox_deliver=waker.wake if waker else None)
    store_lock = threading.Lock()
    radio_lock = threading.Lock()
    dispatch_lock = threading.Lock()

    class Handler(BaseHTTPRequestHandler):
        server_version = 'civ13-transfer-agent/1'
        timeout = READ_TIMEOUT

        def log_message(self, fmt, *args):
            pass  # no request bodies or items in logs

        def _answer(self, status, payload):
            data = json.dumps(payload, sort_keys=True).encode('utf-8')
            try:
                self.send_response(status)
                self.send_header('Content-Type', 'application/json')
                self.send_header('Content-Length', str(len(data)))
                self.end_headers()
                self.wfile.write(data)
            except OSError as exc:
                if _is_client_disconnect(exc):
                    self.close_connection = True
                    return
                raise

        def do_POST(self):
            if self.client_address[0] != '127.0.0.1':
                return self._answer(403, {'error': 'loopback only'})
            if not hmac.compare_digest(self.headers.get('X-Transfer-Token', ''), token):
                return self._answer(403, {'error': 'bad token'})
            route = routes.get(self.path)
            if route is None:
                return self._answer(404, {'error': 'unknown path'})
            try:
                length = int(self.headers.get('Content-Length', '0'))
            except ValueError:
                return self._answer(400, {'error': 'bad length'})
            if not 0 <= length <= MAX_BODY:
                return self._answer(413, {'error': 'body too large'})
            try:
                raw_body = self.rfile.read(length) if length else b''
                body = json.loads(raw_body or b'{}')
                if type(body) is not dict:
                    raise ValueError('body must be an object')
                if self.path in _RADIO_ONLY_ROUTES:
                    with radio_lock:
                        result = route(body)
                elif self.path in _DISPATCH_ONLY_ROUTES:
                    with dispatch_lock:
                        result = route(body)
                elif self.path == '/orbit-actions/inbox':
                    with store_lock, radio_lock:
                        result = route(body)
                else:
                    with store_lock:
                        result = route(body)
                return self._answer(200, {'ok': True, 'result': result})
            # A refusal is a 200 with ok false: rust_g 4.0+ drops the body of
            # any 4xx/5xx answer, and the world needs the reason and the hold.
            except RegionHeld as e:
                return self._answer(200, {'ok': False, 'held': True, 'error': str(e)})
            except (TransferError, RadioError, InboxError, KeyError, TypeError, ValueError) as e:
                return self._answer(200, {'ok': False, 'error': str(e)})

        def do_GET(self):
            self._answer(405, {'error': 'use POST'})

    server = AgentServer(('127.0.0.1', port), Handler)
    server.daemon_threads = True
    server._byond_waker = waker
    return server


class AgentServer(HTTPServer):
    """One agent per port, served by a fixed pool of daemon worker threads.

    Spawning a new OS thread per HTTP request eventually hit MemoryError inside
    Thread._bootstrap on busy Windows hosts, leaving serve_forever() deadlocked
    waiting for Thread._started while still holding the listening socket.
    On Windows SO_REUSEADDR lets a second agent bind a port that one already
    listens on, and either may answer (Rail Yard had four on 1725, 2026-11-08),
    so it is off there and the port is held exclusively."""
    allow_reuse_address = os.name != 'nt'
    request_queue_size = REQUEST_QUEUE_SIZE
    daemon_threads = True

    def __init__(self, server_address, RequestHandlerClass, bind_and_activate=True,
                 workers=WORKER_THREADS, max_queue=MAX_QUEUED_REQUESTS):
        self._work_queue = queue.Queue(maxsize=max_queue)
        self._workers_stop = threading.Event()
        self._workers = []
        super().__init__(server_address, RequestHandlerClass, bind_and_activate=bind_and_activate)
        for index in range(workers):
            worker = threading.Thread(target=self._worker_loop, name='transfer-agent-%d' % index, daemon=True)
            worker.start()
            self._workers.append(worker)

    def server_bind(self):
        if os.name == 'nt' and hasattr(socket, 'SO_EXCLUSIVEADDRUSE'):
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()

    def _worker_loop(self):
        while True:
            item = self._work_queue.get()
            if item is None:
                return
            request, client_address = item
            try:
                try:
                    request.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                except OSError:
                    pass
                self.finish_request(request, client_address)
            except Exception:
                self.handle_error(request, client_address)
            finally:
                self.shutdown_request(request)

    def process_request(self, request, client_address):
        try:
            self._work_queue.put_nowait((request, client_address))
        except queue.Full:
            self.shutdown_request(request)

    def handle_error(self, request, client_address):
        exc = sys.exc_info()[1]
        if _is_client_disconnect(exc):
            return
        super().handle_error(request, client_address)

    def server_close(self):
        super().server_close()
        if not self._workers_stop.is_set():
            self._workers_stop.set()
            while True:
                try:
                    item = self._work_queue.get_nowait()
                except queue.Empty:
                    break
                if item is not None:
                    self.shutdown_request(item[0])
            for _ in self._workers:
                while True:
                    try:
                        self._work_queue.put(None, timeout=0.1)
                        break
                    except queue.Full:
                        try:
                            dropped = self._work_queue.get_nowait()
                        except queue.Empty:
                            continue
                        if dropped is not None:
                            self.shutdown_request(dropped[0])
            for worker in self._workers:
                worker.join(timeout=1.0)


def _open_store(path):
    """Open an existing store for the stuck/abort-stale commands; never creates one."""
    import sqlite3
    if not os.path.isfile(path):
        raise SystemExit('no transfer store at %s' % path)
    probe = sqlite3.connect(Path(path).resolve().as_uri() + '?mode=ro', uri=True)
    try:
        meta = dict(probe.execute("SELECT key, value FROM meta WHERE key IN ('region', 'group')"))
    finally:
        probe.close()
    return RegionStore(path, meta['region'], meta['group'])


class _ReadOnlyStore:
    """The store as `stuck` reads it: a read-only connection that never migrates or
    takes the write lock, so the report answers while the live agent is writing.
    Opening a RegionStore here ran BEGIN IMMEDIATE and failed with "database is
    locked" whenever the agent held a write, which the manager reported as T9."""

    def __init__(self, path):
        import sqlite3
        if not os.path.isfile(path):
            raise SystemExit('no transfer store at %s' % path)
        self.db = sqlite3.connect(Path(path).resolve().as_uri() + '?mode=ro', uri=True, timeout=15)

    def _meta(self, key):
        row = self.db.execute('SELECT value FROM meta WHERE key = ?', (key,)).fetchone()
        return row[0] if row else ''

    def close(self):
        self.db.close()


def maintenance(argv):
    """`stuck --store DB --older-than S` and
    `abort-stale --store DB --transfer ID --min-age S [--peer-store PEER_DB | --peer-url URL --peer-token-file PATH]`.
    abort-stale checks the destination's store (read only) or authenticated loopback
    agent to confirm it has not prepared; without readable peer evidence it refuses.
    Print one JSON line; abort-stale exits 0 even when it refuses (see "refused")."""
    import time
    from tools.transfer_storage.region import abort_stale, stuck
    parser = argparse.ArgumentParser(prog='agent.py ' + argv[0])
    parser.add_argument('--store', required=True)
    if argv[0] == 'stuck':
        parser.add_argument('--older-than', type=int, default=0)
    else:
        parser.add_argument('--transfer', required=True)
        parser.add_argument('--min-age', type=int, required=True)
        parser.add_argument('--peer-store')
        parser.add_argument('--peer-url')
        parser.add_argument('--peer-token-file')
    args = parser.parse_args(argv[1:])
    store = _ReadOnlyStore(args.store) if argv[0] == 'stuck' else _open_store(args.store)
    try:
        now = time.time()
        if argv[0] == 'stuck':
            result = {'ok': True, 'rows': stuck(store, now, args.older_than)}
        else:
            peer_token = None
            if args.peer_token_file:
                try:
                    with open(args.peer_token_file, encoding='utf-8') as f:
                        peer_token = f.read().strip()
                except OSError:
                    peer_token = None
            result = abort_stale(store, args.transfer, args.min_age, now, args.peer_store,
                                 peer_url=args.peer_url, peer_token=peer_token)
    finally:
        store.close()
    print(json.dumps(result, sort_keys=True))
    return 0


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if argv and argv[0] in ('stuck', 'abort-stale'):
        return maintenance(argv)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--db', required=True)
    parser.add_argument('--region', required=True)
    parser.add_argument('--group', required=True)
    parser.add_argument('--port', type=int, required=True)
    parser.add_argument('--token-file', required=True)
    parser.add_argument('--shard-config', help='group config for directional travel build checks')
    parser.add_argument('--lobby-gateway', action='store_true', help='enable read-only home query mailbox')
    parser.add_argument('--enroll', action='append', default=[], metavar='PEER:DIRECTION',
                        help='permit one direction (out or in) with a peer; repeatable, kept in the store')
    parser.add_argument('--vehicle-lock-root', help='read-only lookup of this region’s vehicle-key service journal')
    parser.add_argument('--byond-port', type=int, help='loopback BYOND port for event-driven region_inbox Topic wakes')
    args = parser.parse_args(argv)
    enrollments = []
    for item in args.enroll:
        peer, _, direction = item.partition(':')
        if not peer or direction not in ('out', 'in'):
            parser.error('--enroll takes PEER:out or PEER:in, got %r' % item)
        enrollments.append((peer, direction))
    with open(args.token_file, encoding='utf-8') as f:
        token = f.read().strip()
    store = RegionStore(args.db, args.region, args.group)
    for peer, direction in enrollments:
        store.enroll(peer, direction)
    travel_refusal = None
    if args.shard_config:
        # Load only on managed hosts; standalone agents retain their own policy.
        scripts = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
                               'scripts', 'shard-group')
        sys.path.insert(0, scripts)
        from shard_group import travel_build_refusal
        travel_refusal = lambda destination: travel_build_refusal(args.shard_config, args.region, destination)
    byond_port = args.byond_port or _byond_port_from_shard_config(args.shard_config, args.region)
    server = make_server(store, token, args.port, lobby_gateway=args.lobby_gateway, travel_refusal=travel_refusal,
                         vehicle_lock_root=args.vehicle_lock_root, byond_port=byond_port)
    try:
        server.serve_forever()
    finally:
        if getattr(server, '_byond_waker', None):
            server._byond_waker.close()
        server.server_close()
        store.close()


if __name__ == '__main__':
    main()
