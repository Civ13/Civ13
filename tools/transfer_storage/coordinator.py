"""Small coordinator: a region directory, envelope relay and home-world ledger.

Ordinary item transfers retain custody in the region ledgers. Physical-train
transfers additionally require this coordinator's durable grouped-account lease
and decision. Losing its file holds in-flight trains for reviewed recovery;
re-enrolling the directory does not recreate train commit authority.

The home ledger says which region each account may play in. With a mainland
region, a new account and a player whose character died (with no bed keeping
their home) start in the start region, the mainland unless the host names
another (start_region), and reach the other regions only by travel; without
a mainland, the first claim wins. The mainland stays the group's era source
and land-stage reference either way. Regions queue
account requests in their agents; each pass decides them in a fixed order and
sends every agent the ledger rows it has not seen. The database is durable authority: after loss, restore it rather than
resetting homes. Explicit bootstrap is only for a genuinely new group.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import hmac
import http.client
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import secrets
import socket
import sqlite3
import struct
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request


# Agents are on loopback: never route these requests through a proxy.
_OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))

RADIO_HEARTBEAT_REFRESH_SECONDS = 30.0
RADIO_RETRY_TTL = 30.0
RADIO_RETRY_LIMIT = 200
READ_LANE_BACKOFF_THRESHOLD = 3
READ_LANE_BACKOFF_BASE_SECONDS = 5.0
READ_LANE_BACKOFF_MAX_SECONDS = 15.0


class _PeerBackoff:
    """Thread-safe exponential backoff for unreachable peers in background read lanes."""

    def __init__(self, threshold=READ_LANE_BACKOFF_THRESHOLD,
                 base_seconds=READ_LANE_BACKOFF_BASE_SECONDS,
                 max_seconds=READ_LANE_BACKOFF_MAX_SECONDS,
                 clock=time.monotonic):
        self.threshold = threshold
        self.base_seconds = base_seconds
        self.max_seconds = max_seconds
        self.clock = clock
        self._lock = threading.Lock()
        self._state = {}  # peer -> (consecutive_failures, next_attempt_monotonic)

    def allow(self, peer, now=None):
        now = self.clock() if now is None else now
        with self._lock:
            entry = self._state.get(peer)
            return entry is None or now >= entry[1]

    def record(self, peer, ok, now=None):
        now = self.clock() if now is None else now
        with self._lock:
            if ok:
                self._state.pop(peer, None)
                return
            failures = (self._state[peer][0] + 1) if peer in self._state else 1
            if failures < self.threshold:
                self._state[peer] = (failures, 0.0)
            else:
                delay = min(self.max_seconds, self.base_seconds * (2 ** min(4, failures - self.threshold)))
                self._state[peer] = (failures, now + delay)

TRANSFER_ENVELOPE_OP = 'transfer.envelope'
VALID_TRANSPORTS = ('http', 'rm01', 'auto')
ALLOWED_ENVELOPE_STEPS = frozenset({'ESCROW', 'PREPARE', 'COMMIT', 'IMPORTED', 'ABORT', 'TOMBSTONE', 'FINALIZE', 'ACK'})
MAX_ENVELOPE_BYTES = 1 << 20  # 1 MiB, matching agent.py MAX_BODY
DEFAULT_MESH_TIMEOUT_S = 5.0
MAX_MESH_TIMEOUT_S = 15.0
TRANSFER_ID_RE = re.compile(r'^[0-9a-f]{64}$')
PEER_ID_RE = re.compile(r'^[A-Za-z0-9._-]{1,64}$')
EPOCH_STR_RE = re.compile(r'^[A-Za-z0-9._-]{1,64}$')
TOKEN_RE = re.compile(r'^[0-9a-f]{64}$')

_REMOTE_MESH = None
_REMOTE_MESH_LOCK = threading.Lock()


def _load_remote_mesh():
    """Lazily load scripts/shard-group/remote_mesh.py without mutating sys.path."""
    global _REMOTE_MESH
    if _REMOTE_MESH is not None:
        return _REMOTE_MESH
    with _REMOTE_MESH_LOCK:
        if _REMOTE_MESH is None:
            mesh_path = Path(__file__).resolve().parents[2] / 'scripts' / 'shard-group' / 'remote_mesh.py'
            spec = importlib.util.spec_from_file_location('civ13_remote_mesh', mesh_path)
            if spec is None or spec.loader is None:
                raise RuntimeError('remote_mesh helper unavailable')
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            _REMOTE_MESH = module
    return _REMOTE_MESH


def verify_rm01_token(presented, expected):
    """Constant-time validation for 64-hex RM01 IPC tokens."""
    if not isinstance(presented, str) or not isinstance(expected, str):
        return False
    if not TOKEN_RE.fullmatch(presented) or not TOKEN_RE.fullmatch(expected):
        return False
    return hmac.compare_digest(presented, expected)


def _validate_loopback_http_url(url):
    """Strictly require http://127.0.0.1:<port> with no userinfo, path, query, or fragment."""
    if not isinstance(url, str) or not url or any(ord(c) < 32 for c in url):
        raise ValueError('the pilot coordinator only reaches loopback agents')
    parsed = urllib.parse.urlsplit(url)
    if (parsed.scheme != 'http' or parsed.hostname != '127.0.0.1'
            or parsed.username is not None or parsed.password is not None
            or parsed.query or parsed.fragment or parsed.path not in ('', '/')):
        raise ValueError('the pilot coordinator only reaches loopback agents')
    try:
        port = parsed.port
    except ValueError as exc:
        raise ValueError('the pilot coordinator only reaches loopback agents') from exc
    if type(port) is not int or not (1 <= port <= 65535):
        raise ValueError('the pilot coordinator only reaches loopback agents')
    if parsed.netloc != '127.0.0.1:%d' % port:
        raise ValueError('the pilot coordinator only reaches loopback agents')
    return 'http://127.0.0.1:%d' % port


def _validate_port(port, label='tunnel_port'):
    if type(port) is not int or not (1 <= port <= 65535):
        raise ValueError('%s must be an integer port between 1 and 65535' % label)
    return port


def _validate_peer_id(peer_id):
    if not isinstance(peer_id, str) or not PEER_ID_RE.fullmatch(peer_id):
        raise ValueError('mesh_peer_id must match [A-Za-z0-9._-]{1,64}')
    return peer_id


def _validate_transport(transport):
    if not isinstance(transport, str) or transport not in VALID_TRANSPORTS:
        raise ValueError('transport must be one of: %s' % ', '.join(VALID_TRANSPORTS))
    return transport


def _validate_timeout(timeout):
    if (isinstance(timeout, bool) or not isinstance(timeout, (int, float))
            or not math.isfinite(timeout) or timeout <= 0):
        raise ValueError('timeout must be a positive finite number')
    return min(float(timeout), MAX_MESH_TIMEOUT_S)


def _tunnel_http_url(tunnel_port):
    return 'http://127.0.0.1:%d' % _validate_port(tunnel_port, 'tunnel_port')


def call(url, token, path, body=None, timeout=5):
    safe_url = _validate_loopback_http_url(url)
    port = int(safe_url.rsplit(':', 1)[1])
    data = json.dumps(body or {}).encode('utf-8')
    conn = http.client.HTTPConnection('127.0.0.1', port, timeout=timeout)
    try:
        conn.connect()
        try:
            conn.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        except OSError:
            pass
        conn.request(
            'POST',
            path,
            body=data,
            headers={
                'Content-Type': 'application/json',
                'Content-Length': str(len(data)),
                'Connection': 'close',
                'X-Transfer-Token': token,
            },
        )
        response = conn.getresponse()
        raw = response.read()
        return json.loads(raw or b'{}')
    finally:
        conn.close()


_DEFAULT_CALL = call


if __package__ in (None, ''):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
from tools.transfer_storage.inactive_assignments import apply_inactive_assignment, init_inactive_assignments
from tools.transfer_storage.inactive_dispatch import JOBS, ORDER_COMMANDS, ROUTE_RESULTS, account_for, command_result, valid_command, valid_id
from tools.transfer_storage.lobby import LOOKUP_ID, OWNER_KEY, PARKED_HOME, valid_assignment_request
from tools.transfer_storage.managed_returns import ManagedReturns
from tools.transfer_storage.orbital_actions import relay_once as relay_orbital_actions
from tools.transfer_storage.train_custody import TrainCustody
from tools.transfer_storage.region import LAND_STAGES, account_key_valid, colony_valid, faction_id_valid, land_id_valid
from tools.transfer_storage.world_chart import WorldChart, chart_template, land_home, owner_valid, tile_valid
from tools.transfer_storage.nations import Nations
from tools.transfer_storage.mine_service import MineService
from tools.transfer_storage import records as player_records
from tools.transfer_storage import karma as player_karma
from tools.transfer_storage.inbox import DurableInbox


def _validate_transfer_envelope(envelope, expected_group):
    """Validate envelope bounds, routing IDs, replay fields, and confirmed-only guard."""
    if type(envelope) is not dict:
        raise ValueError('transfer envelope must be an object')
    group = envelope.get('group')
    if not isinstance(group, str) or not group or len(group) > 64 or group != expected_group:
        raise ValueError('transfer envelope group mismatch')
    sender = envelope.get('sender')
    recipient = envelope.get('recipient')
    if not land_id_valid(sender) or not land_id_valid(recipient) or sender == recipient:
        raise ValueError('transfer envelope has invalid sender or recipient region_id')
    step = envelope.get('step')
    if not isinstance(step, str) or step not in ALLOWED_ENVELOPE_STEPS:
        raise ValueError('transfer envelope has invalid step')
    tid = envelope.get('transfer_id')
    if not isinstance(tid, str) or not TRANSFER_ID_RE.fullmatch(tid):
        raise ValueError('transfer envelope has invalid transfer_id')
    seq = envelope.get('seq')
    if type(seq) is not int or seq < 1:
        raise ValueError('transfer envelope seq must be a positive integer')
    # Confirmed-only guard: never emit explicitly tentative / unconfirmed envelopes.
    if 'confirmed' in envelope and envelope['confirmed'] is not True:
        raise ValueError('refusing to relay unconfirmed transfer envelope')
    if 'save_complete' in envelope and envelope['save_complete'] is not True:
        raise ValueError('refusing to relay transfer envelope without save_complete confirmation')
    if 'effect_state' in envelope and envelope['effect_state'] not in ('confirmed', 'journaled'):
        raise ValueError('refusing to relay transfer envelope with unconfirmed effect_state')
    top_epoch = envelope.get('epoch')
    if 'epoch' in envelope and (type(top_epoch) is not int or top_epoch < 1):
        raise ValueError('transfer envelope epoch must be a positive integer')
    manifest = envelope.get('manifest')
    manifest_epoch = None
    if step == 'ESCROW':
        if type(manifest) is not dict:
            raise ValueError('ESCROW envelope requires a manifest object')
        manifest_epoch = manifest.get('epoch')
        if type(manifest_epoch) is not int or manifest_epoch < 1:
            raise ValueError('ESCROW manifest epoch must be a positive integer')
        if manifest.get('seq') != seq:
            raise ValueError('ESCROW manifest seq does not match envelope seq')
        items = manifest.get('items')
        if not isinstance(items, list) or not items or any(type(p) is not str for p in items):
            raise ValueError('ESCROW manifest requires a non-empty list of serialized items')
    elif isinstance(manifest, dict) and 'epoch' in manifest:
        manifest_epoch = manifest.get('epoch')
        if type(manifest_epoch) is not int or manifest_epoch < 1:
            raise ValueError('manifest epoch must be a positive integer')
    if top_epoch is not None and manifest_epoch is not None and top_epoch != manifest_epoch:
        raise ValueError('transfer envelope epoch does not match manifest epoch')
    effective_epoch = top_epoch if top_epoch is not None else manifest_epoch
    custody_epoch = envelope.get('train_custody_epoch')
    if 'train_custody_epoch' in envelope and (not isinstance(custody_epoch, str) or not EPOCH_STR_RE.fullmatch(custody_epoch)):
        raise ValueError('transfer envelope has invalid train_custody_epoch')
    payload_bytes = json.dumps(envelope, sort_keys=True, separators=(',', ':')).encode('utf-8')
    if len(payload_bytes) > MAX_ENVELOPE_BYTES:
        raise ValueError('transfer envelope exceeds maximum payload size (%d bytes)' % MAX_ENVELOPE_BYTES)
    return {
        'group': group,
        'sender': sender,
        'recipient': recipient,
        'step': step,
        'transfer_id': tid,
        'seq': seq,
        'epoch': effective_epoch,
        'payload_bytes': payload_bytes,
        'payload_sha256': hashlib.sha256(payload_bytes).hexdigest(),
    }


def _read_loopback_ipc(state_dir=None):
    """Read and validate local RM01 ipc.json + ipc-token; distinguish missing (OSError) from invalid (ValueError)."""
    rm = _load_remote_mesh()
    folder = Path(state_dir) if state_dir is not None else rm.default_state_dir()
    info_path = folder / 'ipc.json'
    if info_path.is_symlink():
        raise ValueError('mesh node ipc.json must not be a symlink')
    if not info_path.exists():
        raise FileNotFoundError('mesh node ipc.json not found in %s' % folder)
    token_path = folder / 'ipc-token'
    if token_path.is_symlink():
        raise ValueError('mesh node ipc-token must not be a symlink')
    try:
        host, port, token = rm.read_ipc_info(folder)
    except RuntimeError as exc:
        msg = str(exc)
        if 'not found' in msg and not info_path.is_symlink() and not token_path.is_symlink():
            raise FileNotFoundError(msg) from exc
        raise ValueError(msg) from exc
    if host != '127.0.0.1':
        raise ValueError('RM01 IPC only permits 127.0.0.1')
    _validate_port(port, 'ipc.port')
    if not TOKEN_RE.fullmatch(token):
        raise ValueError('mesh node ipc-token is malformed')
    return host, port, token


def _ipc_available(state_dir=None):
    rm = _load_remote_mesh()
    folder = Path(state_dir) if state_dir is not None else rm.default_state_dir()
    info_path = folder / 'ipc.json'
    return info_path.is_file() and not info_path.is_symlink()


def _recv_exact_deadline(sock, count, deadline):
    chunks = []
    remaining = count
    while remaining > 0:
        left = deadline - time.monotonic()
        if left <= 0:
            raise socket.timeout('RM01 transfer relay timed out')
        sock.settimeout(left)
        piece = sock.recv(min(65536, remaining))
        if not piece:
            raise OSError('mesh node closed connection before replying')
        chunks.append(piece)
        remaining -= len(piece)
    return b''.join(chunks)


def _recv_rm01_frame(sock, rm, deadline):
    prefix = _recv_exact_deadline(sock, 12, deadline)
    if prefix[:4] != rm.RM01_MAGIC:
        raise ValueError('RM01 frame magic mismatch')
    header_len, payload_len = struct.unpack('>II', prefix[4:12])
    if not (1 <= header_len <= rm.MAX_HEADER_BYTES):
        raise ValueError('RM01 reply header length out of bounds')
    if payload_len > MAX_ENVELOPE_BYTES:
        raise ValueError('RM01 reply payload length out of bounds')
    head_bytes = _recv_exact_deadline(sock, header_len, deadline)
    payload = _recv_exact_deadline(sock, payload_len, deadline) if payload_len else b''
    parsed = json.loads(head_bytes.decode('utf-8'))
    if parsed == []:
        parsed = {}
    if type(parsed) is not dict:
        raise ValueError('RM01 reply header must be a JSON object')
    return parsed, payload


def _rm01_transfer_envelope(meta, peer_id, state_dir=None, timeout=DEFAULT_MESH_TIMEOUT_S):
    """Send one validated transfer.envelope RM01 request over loopback 127.0.0.1."""
    rm = _load_remote_mesh()
    _validate_peer_id(peer_id)
    timeout_s = _validate_timeout(timeout)
    host, port, token = _read_loopback_ipc(state_dir)
    if host != '127.0.0.1':
        raise ValueError('RM01 IPC only permits 127.0.0.1')
    header = {
        'op': TRANSFER_ENVELOPE_OP,
        'token': token,
        'peer': peer_id,
        'group': meta['group'],
        'region': meta['recipient'],
        'sender': meta['sender'],
        'recipient': meta['recipient'],
        'step': meta['step'],
        'transfer_id': meta['transfer_id'],
        'seq': meta['seq'],
        'payload_sha256': meta['payload_sha256'],
        'payload_bytes': len(meta['payload_bytes']),
        'timeout_ms': int(max(1000, timeout_s * 1000)),
    }
    if meta['epoch'] is not None:
        header['epoch'] = meta['epoch']
    frame = rm.rm01_encode(header, meta['payload_bytes'])
    deadline = time.monotonic() + timeout_s
    with socket.create_connection((host, port), timeout=timeout_s) as sock:
        sock.settimeout(max(0.05, deadline - time.monotonic()))
        sock.sendall(frame)
        return _recv_rm01_frame(sock, rm, deadline)


def _validate_reply_envelope(reply, meta):
    if type(reply) is not dict:
        raise ValueError('transfer reply envelope must be an object')
    if (reply.get('group') != meta['group']
            or reply.get('sender') != meta['recipient']
            or reply.get('recipient') != meta['sender']
            or reply.get('transfer_id') != meta['transfer_id']
            or reply.get('seq') != meta['seq']
            or reply.get('step') not in ALLOWED_ENVELOPE_STEPS):
        raise ValueError('transfer reply envelope failed identity validation')
    if len(json.dumps(reply, sort_keys=True, separators=(',', ':')).encode('utf-8')) > MAX_ENVELOPE_BYTES:
        raise ValueError('transfer reply envelope exceeds size limit')
    return reply


def _normalize_relay_response(header, payload, meta, transport):
    if type(header) is not dict:
        return {'ok': False, 'transport': transport, 'error': 'invalid relay response'}
    settled_seq = None
    if 'settled_seq' in header and header['settled_seq'] is not None:
        if type(header['settled_seq']) is not int or header['settled_seq'] < 0:
            return {'ok': False, 'transport': transport, 'error': 'invalid settled_seq in relay response'}
        settled_seq = header['settled_seq']
    if header.get('ok') is not True:
        out = {
            'ok': False,
            'transport': transport,
            'error': str(header.get('error') or 'transfer relay refused')[:200],
        }
        if header.get('held') is True:
            out['held'] = True
        if header.get('stale') is True:
            out['stale'] = True
        if settled_seq is not None:
            out['settled_seq'] = settled_seq
        return out
    result = header.get('result')
    if result is None and payload:
        try:
            decoded = json.loads(payload.decode('utf-8'))
        except ValueError:
            return {'ok': False, 'transport': transport, 'error': 'malformed relay response payload'}
        if type(decoded) is not dict:
            return {'ok': False, 'transport': transport, 'error': 'relay response payload must be an object'}
        result = decoded
    if result is None:
        result = {}
    if type(result) is not dict:
        return {'ok': False, 'transport': transport, 'error': 'relay response result must be an object'}
    if settled_seq is None and 'settled_seq' in result and result['settled_seq'] is not None:
        if type(result['settled_seq']) is not int or result['settled_seq'] < 0:
            return {'ok': False, 'transport': transport, 'error': 'invalid settled_seq in relay result'}
        settled_seq = result['settled_seq']
    clean_result = {}
    if 'duplicate' in result:
        if not isinstance(result['duplicate'], bool):
            return {'ok': False, 'transport': transport, 'error': 'invalid duplicate flag in relay result'}
        clean_result['duplicate'] = result['duplicate']
    if settled_seq is not None:
        clean_result['settled_seq'] = settled_seq
    reply = result.get('reply')
    if reply is None and 'reply' in header:
        reply = header['reply']
    if reply is not None:
        try:
            clean_result['reply'] = _validate_reply_envelope(reply, meta)
        except ValueError as exc:
            return {'ok': False, 'transport': transport, 'error': str(exc)[:200]}
    out = {'ok': True, 'transport': transport, 'result': clean_result}
    if settled_seq is not None:
        out['settled_seq'] = settled_seq
    if clean_result.get('duplicate'):
        out['duplicate'] = True
    return out


_FORWARD_ENVELOPE_STEPS = frozenset({'ESCROW', 'COMMIT', 'ABORT', 'FINALIZE'})


def _channel_fence_key(meta):
    if meta['step'] in _FORWARD_ENVELOPE_STEPS:
        return (meta['sender'], meta['recipient'])
    return (meta['recipient'], meta['sender'])


def _check_channel_fence(fences, meta):
    key = _channel_fence_key(meta)
    fence = fences.get(key)
    if fence is None:
        return None
    if meta['epoch'] is not None and fence['epoch'] is not None and meta['epoch'] < fence['epoch']:
        return 'stale epoch %d below observed epoch %d' % (meta['epoch'], fence['epoch'])
    if meta['seq'] < fence['settled_seq']:
        return 'stale sequence %d below settled_seq %d' % (meta['seq'], fence['settled_seq'])
    if meta['seq'] == fence['last_seq'] and meta['step'] in fence['last_steps']:
        if fence['last_steps'][meta['step']] != (meta['transfer_id'], meta['payload_sha256']):
            return 'conflicting replay for sequence %d step %s' % (meta['seq'], meta['step'])
    return None


def _update_channel_fence(fences, meta, normalized):
    key = _channel_fence_key(meta)
    fence = fences.setdefault(key, {'epoch': None, 'settled_seq': 0, 'last_seq': 0, 'last_steps': {}})
    settled = normalized.get('settled_seq')
    if settled is not None:
        if settled < fence['settled_seq']:
            return 'non-monotonic settled_seq regression (%d < %d)' % (settled, fence['settled_seq'])
        fence['settled_seq'] = settled
    if normalized.get('ok') is True:
        if meta['epoch'] is not None and (fence['epoch'] is None or meta['epoch'] > fence['epoch']):
            fence['epoch'] = meta['epoch']
        if meta['seq'] > fence['last_seq']:
            fence['last_seq'] = meta['seq']
            fence['last_steps'] = {meta['step']: (meta['transfer_id'], meta['payload_sha256'])}
        elif meta['seq'] == fence['last_seq']:
            fence['last_steps'][meta['step']] = (meta['transfer_id'], meta['payload_sha256'])
        reply = (normalized.get('result') or {}).get('reply')
        if meta['step'] == 'FINALIZE' and isinstance(reply, dict) and reply.get('step') == 'ACK':
            if meta['seq'] > fence['settled_seq']:
                fence['settled_seq'] = meta['seq']
                normalized['settled_seq'] = meta['seq']
                normalized['result']['settled_seq'] = meta['seq']
    return None


def relay_envelope_via_mesh(
    group,
    envelope,
    *,
    recipient_url=None,
    recipient_token=None,
    tunnel_port=None,
    mesh_peer_id=None,
    transport='auto',
    state_dir=None,
    timeout=DEFAULT_MESH_TIMEOUT_S,
    _channel_fences=None,
    _held_regions=None,
):
    """Relay one confirmed transfer envelope over loopback R6 tunnel HTTP or RM01 transfer.envelope.

    Holds no custody. Strictly enforces 127.0.0.1 loopback, bounded payload size,
    confirmed-only emission, replay-fence monotonicity, idempotent retransmissions,
    and hold-state propagation.
    """
    _validate_transport(transport)
    timeout_s = _validate_timeout(timeout)
    meta = _validate_transfer_envelope(envelope, group)
    if recipient_url is not None:
        recipient_url = _validate_loopback_http_url(recipient_url)
    if tunnel_port is not None:
        tunnel_port = _validate_port(tunnel_port, 'tunnel_port')
    if mesh_peer_id is not None:
        mesh_peer_id = _validate_peer_id(mesh_peer_id)

    if transport == 'rm01':
        if mesh_peer_id is None:
            raise ValueError('rm01 transport requires a valid mesh_peer_id')
        selected = 'rm01'
        dest_url = None
    elif transport == 'http':
        selected = 'http'
        if tunnel_port is not None:
            dest_url = _tunnel_http_url(tunnel_port)
        elif recipient_url is not None:
            dest_url = recipient_url
        else:
            raise ValueError('http transport requires a loopback recipient URL or tunnel_port')
        if not isinstance(recipient_token, str) or not recipient_token:
            raise ValueError('http transport requires a recipient token')
    else:
        if mesh_peer_id is not None and tunnel_port is None:
            selected = 'rm01'
            dest_url = None
        elif mesh_peer_id is not None and tunnel_port is not None and _ipc_available(state_dir):
            selected = 'rm01'
            dest_url = None
        elif tunnel_port is not None:
            selected = 'http'
            dest_url = _tunnel_http_url(tunnel_port)
            if not isinstance(recipient_token, str) or not recipient_token:
                raise ValueError('http transport requires a recipient token')
        elif recipient_url is not None:
            selected = 'http'
            dest_url = recipient_url
            if not isinstance(recipient_token, str) or not recipient_token:
                raise ValueError('http transport requires a recipient token')
        else:
            raise ValueError('no loopback HTTP URL, tunnel_port, or mesh_peer_id configured for recipient %s' % meta['recipient'])

    if _channel_fences is not None:
        stale_reason = _check_channel_fence(_channel_fences, meta)
        if stale_reason is not None:
            return {'ok': False, 'stale': True, 'transport': selected, 'error': stale_reason}

    if selected == 'rm01':
        try:
            header, payload = _rm01_transfer_envelope(meta, mesh_peer_id, state_dir=state_dir, timeout=timeout_s)
        except (OSError, socket.timeout) as exc:
            return {'ok': False, 'offline': True, 'transport': 'rm01', 'error': str(exc)[:200]}
        normalized = _normalize_relay_response(header, payload, meta, 'rm01')
    else:
        try:
            raw_reply = call(dest_url, recipient_token, '/receive', {'envelope': envelope}, timeout=timeout_s)
        except (OSError, socket.timeout, http.client.HTTPException) as exc:
            return {'ok': False, 'offline': True, 'transport': 'http', 'error': str(exc)[:200]}
        except ValueError as exc:
            return {'ok': False, 'transport': 'http', 'error': str(exc)[:200]}
        normalized = _normalize_relay_response(raw_reply, b'', meta, 'http')

    if _channel_fences is not None:
        regression = _update_channel_fence(_channel_fences, meta, normalized)
        if regression is not None:
            return {'ok': False, 'stale': True, 'transport': selected, 'error': regression}

    if _held_regions is not None:
        if normalized.get('held'):
            _held_regions[meta['recipient']] = normalized.get('error', 'held')
        elif normalized.get('ok'):
            _held_regions.pop(meta['recipient'], None)
    return normalized



# Land readiness (docs/land-stages.md). Placeholder thresholds for Val to tune:
# a land is suggested for OPEN once this many accounts call it home and the
# mainland averages this many players; an OPEN land is suggested for a pause
# when the mainland falls under PAUSE_MAINLAND_AVG or the land holds more
# living characters than the mainland. Suggestions need READY_MIN_HOURS of
# mainland samples in the window, so a quiet restart decides nothing.
READY_WINDOW_HOURS = 7 * 24
READY_MIN_HOURS = 24
OPEN_HOMES = 10
OPEN_MAINLAND_AVG = 20
PAUSE_MAINLAND_AVG = 15
SAMPLE_FRESH_SECONDS = 180  # worlds sample about once a minute
# A colony (a faction planted in another land with a colony charter) moves its
# land to COLONY once it has stood this long with this many living members.
COLONY_MEMBERS = 3
COLONY_SECONDS = 3 * 24 * 3600
# A colony with fewer living members than this for COLONY_QUIET_SECONDS
# pauses its colony start (and its faction hall bonus) until they are back.
COLONY_KEEP_MEMBERS = 2
COLONY_QUIET_SECONDS = 3 * 24 * 3600


def land_rows(db, regions, mainland):
    """Every enrolled land's stage: the mainland is MAINLAND, a land no
    admin has set is CLOSED."""
    rows = {r: (st, p, b, a) for r, st, p, b, a in db.execute('SELECT region, stage, paused, by, at FROM land')}
    result = {}
    for region in regions:
        if region == mainland:
            result[region] = {'stage': 'MAINLAND', 'paused': False, 'by': None, 'at': 0}
            continue
        stage, paused, by, at = rows.get(region, ('CLOSED', 0, None, 0))
        result[region] = {'stage': stage, 'paused': bool(paused), 'by': by, 'at': int(at)}
    return result


def colony_paused(quiet_since, now):
    return quiet_since is not None and now - quiet_since >= COLONY_QUIET_SECONDS


def land_readiness(db, lands, mainland, now):
    """Population numbers for each land over the last week, its colonies, and
    the stage change they suggest (None, 'COLONY', 'OPEN', 'PAUSE' or 'RESUME').
    Adds 'readiness' and 'colonies' entries to each land in lands and returns lands."""
    since = int(now // 3600) - READY_WINDOW_HOURS
    homes = dict(db.execute('SELECT region, COUNT(*) FROM home WHERE region IS NOT NULL GROUP BY region'))
    stats = {}
    for region, hours, avg, peak in db.execute(
            'SELECT region, COUNT(*), AVG(players_sum * 1.0 / samples), MAX(players_peak) FROM land_hour '
            'WHERE hour > ? AND samples > 0 GROUP BY region', (since,)):
        stats[region] = (hours, avg or 0.0, peak or 0)
    living = {r: l for r, l in db.execute(
        'SELECT region, living FROM land_hour h WHERE hour = (SELECT MAX(hour) FROM land_hour WHERE region = h.region)')}
    main_hours, main_avg, _ = stats.get(mainland, (0, 0.0, 0))
    main_living = living.get(mainland, 0)
    colonies = {}
    for region, parent, name, founded, members, quiet in db.execute(
            'SELECT region, parent, name, founded, members, quiet_since FROM colony ORDER BY region, founded, name'):
        colonies.setdefault(region, []).append({'parent': parent, 'name': name, 'founded': founded, 'members': members,
                                                'paused': colony_paused(quiet, now)})
    for region, entry in lands.items():
        hours, avg, peak = stats.get(region, (0, 0.0, 0))
        ready = {'homes': homes.get(region, 0), 'players_avg': round(avg, 1), 'players_peak': peak,
                 'living': living.get(region, 0), 'hours': hours, 'suggest': None}
        entry['colonies'] = colonies.get(region, [])
        settled = any(c['members'] >= COLONY_MEMBERS and now - c['founded'] >= COLONY_SECONDS for c in entry['colonies'])
        if region != mainland and entry['stage'] in ('CLOSED', 'FRONTIER') and settled:
            # A standing colony needs no mainland numbers: people live there.
            ready['suggest'] = 'COLONY'
        elif region != mainland and main_hours >= READY_MIN_HOURS:
            busy = main_avg >= OPEN_MAINLAND_AVG
            outgrown = ready['living'] > main_living
            if entry['stage'] in ('FRONTIER', 'COLONY') and ready['homes'] >= OPEN_HOMES and busy and not outgrown:
                ready['suggest'] = 'OPEN'
            elif entry['stage'] == 'OPEN' and not entry['paused'] and (main_avg < PAUSE_MAINLAND_AVG or outgrown):
                ready['suggest'] = 'PAUSE'
            elif entry['stage'] == 'OPEN' and entry['paused'] and busy and not outgrown:
                ready['suggest'] = 'RESUME'
        entry['readiness'] = ready
    return lands


def read_lands(path, mainland, now=None):
    """The stages and readiness from a coordinator database, read-only (for
    the host tool and launcher while the coordinator runs). {} when the
    database or its land tables do not exist yet."""
    try:
        db = sqlite3.connect('file:%s?mode=ro' % path, uri=True)
    except sqlite3.Error:
        return {}
    try:
        regions = [r for (r,) in db.execute('SELECT region FROM region ORDER BY region')]
        lands = land_rows(db, regions, mainland)
        return land_readiness(db, lands, mainland, time.time() if now is None else now)
    except sqlite3.Error:
        return {}
    finally:
        db.close()


class CoordinatorQueries:
    """Read and forward authority. The custody worker may also write job grants."""

    def close(self):
        pool = getattr(self, '_http_pool', None)
        if pool is not None:
            self._http_pool = None
            pool.shutdown(wait=True)
        self.db.close()

    def _map_peers(self, fn, items):
        items = list(items)
        if len(items) <= 1 or call is not _DEFAULT_CALL or not getattr(self, '_allow_http_pool', False):
            return list(map(fn, items))
        pool = getattr(self, '_http_pool', None)
        if pool is None:
            pool = ThreadPoolExecutor(max_workers=12, thread_name_prefix='coord-http')
            self._http_pool = pool
        return list(pool.map(fn, items))

    def regions(self):
        return {r: (u, t) for r, u, t in self.db.execute('SELECT region, url, token FROM region ORDER BY region')}

    def region_mesh(self):
        try:
            return {
                r: {'tunnel_port': tp, 'mesh_peer_id': mp, 'transport': tr}
                for r, tp, mp, tr in self.db.execute(
                    'SELECT region, tunnel_port, mesh_peer_id, transport FROM region_mesh ORDER BY region'
                )
            }
        except sqlite3.OperationalError:
            return {}

    def _ledger(self, key):
        return self.db.execute('SELECT value FROM ledger WHERE key = ?', (key,)).fetchone()[0]

    def recovery_status(self):
        return {'state': self._ledger('recovery'),
                'roster': json.loads(self._ledger('roster')),
                'bootstrap_requested': self._ledger('bootstrap') == '1'}

    def home(self, ckey):
        row = self.db.execute('SELECT region FROM home WHERE ckey = ?', (ckey,)).fetchone()
        return row[0] if row else None

    def _lobby_snapshot(self, ckey):
        """One read transaction, without holding a DB lock across agent I/O."""
        self.db.execute('BEGIN')
        try:
            recovery = self.recovery_status()
            regions = self.regions()
            if recovery['state'] != 'ready' or not regions or set(recovery['roster']) != regions.keys():
                return None
            return (regions, self._ledger('epoch'), int(self._ledger('rev')), self.home(ckey),
                    bool(self.db.execute('SELECT 1 FROM train_account_lock WHERE ckey = ?', (ckey,)).fetchone()),
                    bool(self.db.execute('SELECT 1 FROM travelling WHERE ckey = ?', (ckey,)).fetchone()))
        finally:
            self.db.execute('ROLLBACK')  # read-only, including early returns

    def _verified_owner_home(self, ckey):
        """Read the explicit home after every enrolled agent has checked escrow."""
        unavailable = {'state': 'UNAVAILABLE'}
        if not account_key_valid(ckey):
            return unavailable
        try:
            snapshot = self._lobby_snapshot(ckey)
        except (sqlite3.Error, ValueError, TypeError, IndexError):
            return unavailable
        if snapshot is None:
            return unavailable
        regions, epoch, rev, home, train_locked, travelling = snapshot
        if train_locked:
            return {'state': 'PENDING'}
        if travelling:
            return {'state': 'TRAVELLING'}
        barriers = set()
        deadline = time.monotonic() + 2

        def probe(item):
            region, (url, token) = item
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                return False
            try:
                answer = call(url, token, '/lobby/account-status', {'ckey': ckey}, timeout=min(1, remaining))
            except (OSError, ValueError, http.client.HTTPException):
                return False
            if type(answer) is not dict or answer.get('ok') is not True:
                return False
            status = answer.get('result')
            if (type(status) is not dict or status.get('region') != region or status.get('group') != self.group
                    or status.get('epoch') != epoch or type(status.get('rev')) is not int or status['rev'] != rev
                    or status.get('state') not in ('CLEAR', 'PENDING', 'TRAVELLING')):
                return False
            return status['state']

        results = self._map_peers(probe, regions.items())
        if any(r is False for r in results):
            return unavailable
        barriers.update(results)
        if time.monotonic() >= deadline:
            return unavailable
        try:
            if self._lobby_snapshot(ckey) != snapshot:
                return unavailable
        except (sqlite3.Error, ValueError, TypeError, IndexError):
            return unavailable
        if 'PENDING' in barriers:
            return {'state': 'PENDING'}
        if 'TRAVELLING' in barriers:
            return {'state': 'TRAVELLING'}
        return {'state': 'CLEAR', 'home': home, 'members': frozenset(regions), 'epoch': epoch, 'rev': rev}

    def lobby_home(self, ckey, include_snapshot=False):
        """Resolve a gateway route without claiming custody or starting a world."""
        verified = self._verified_owner_home(ckey)
        if verified['state'] != 'CLEAR':
            return verified
        home = verified['home']
        region = home if home is not None else self.start_region
        if region in verified['members']:
            answer = {'state': 'HOME' if home is not None else 'NO_HOME', 'region': region}
        else:
            parked = PARKED_HOME.fullmatch(home) if isinstance(home, str) else None
            if not parked:
                return {'state': 'UNAVAILABLE'}
            x, y = map(int, parked.groups())
            tile = chart_template(self.db, x, y) if tile_valid(x, y) else None
            if not tile or not tile.get('parked') or tile.get('state') not in ('LANDED', 'SETTLED', 'CLAIMED'):
                return {'state': 'UNAVAILABLE'}
            answer = {'state': 'PARKED', 'home': home}
        if include_snapshot:
            answer.update(epoch=verified['epoch'], rev=verified['rev'])
        return answer

    def inactive_custody(self, origin, owner):
        """Prove local custody of an existing slot. A start region gives no authority."""
        if not isinstance(owner, str) or not OWNER_KEY.fullmatch(owner):
            return {'state': 'UNAVAILABLE'}
        verified = self._verified_owner_home(owner)
        if verified['state'] != 'CLEAR':
            return verified
        if origin not in verified['members']:
            return {'state': 'UNAVAILABLE'}
        if verified['home'] is None:
            return {'state': 'NO_HOME'}
        if verified['home'] != origin:
            return {'state': 'ELSEWHERE'}
        return {'state': 'LOCAL', 'region': origin, 'epoch': verified['epoch'], 'rev': verified['rev']}

    def inactive_assignment(self, origin, endpoint, owner, grant, operation):
        """Serialize one account across shards after proving the candidate's custody."""
        proof = None if operation == 'release' else self.inactive_custody(origin, owner)
        if proof is not None and proof['state'] != 'LOCAL':
            return proof
        self.db.execute('BEGIN IMMEDIATE')
        try:
            if self.regions().get(origin) != endpoint or (proof is not None and (
                    self._ledger('recovery') != 'ready' or self._ledger('epoch') != proof['epoch'] or
                    int(self._ledger('rev')) != proof['rev'] or self.home(owner) != origin or
                    self.db.execute('SELECT 1 FROM train_account_lock WHERE ckey = ?', (owner,)).fetchone() or
                    self.db.execute('SELECT 1 FROM travelling WHERE ckey = ?', (owner,)).fetchone())):
                return {'state': 'UNAVAILABLE'}
            state = apply_inactive_assignment(self.db, origin, owner, grant, operation)
            self.db.execute('COMMIT')
        finally:
            if self.db.in_transaction:
                self.db.execute('ROLLBACK')
        return dict(proof, operation=operation, grant=grant) if state == 'LOCAL' else {'state': state}

    def inactive_custody_once(self, origin, endpoint, peer_backoff=None):
        """Fulfil one expiring request on an enrolled region's private agent."""
        if peer_backoff is not None and not peer_backoff.allow(origin):
            return False
        url, token = endpoint
        try:
            reply = call(url, token, '/inactive-custody/pending', timeout=1.0)
        except (OSError, http.client.HTTPException):
            if peer_backoff is not None:
                peer_backoff.record(origin, False)
            return False
        except (ValueError, TypeError):
            return False
        if peer_backoff is not None:
            peer_backoff.record(origin, True)
        try:
            result = reply.get('result') if type(reply) is dict and reply.get('ok') is True else None
            requests = result.get('requests') if type(result) is dict else None
            if type(requests) is not list or len(requests) != 1 or type(requests[0]) is not dict:
                return False
            owner, lookup = requests[0].get('owner'), requests[0].get('id')
            operation, grant = requests[0].get('operation'), requests[0].get('grant')
            if (not isinstance(owner, str) or not OWNER_KEY.fullmatch(owner) or
                    not isinstance(lookup, str) or not LOOKUP_ID.fullmatch(lookup) or
                    not valid_assignment_request(operation, grant)):
                return False
            if operation is not None:
                answer = self.inactive_assignment(origin, endpoint, owner, grant, operation)
            else:
                answer = self.inactive_custody(origin, owner) if self.regions().get(origin) == endpoint else {'state': 'UNAVAILABLE'}
            done = call(url, token, '/inactive-custody/result',
                        {'owner': owner, 'id': lookup, 'operation': operation, 'grant': grant, 'answer': answer}, timeout=1.0)
            return (type(done) is dict and done.get('ok') is True and type(done.get('result')) is dict
                    and done['result'].get('accepted') is True)
        except (OSError, ValueError, TypeError, sqlite3.Error, http.client.HTTPException):
            return False

    def _inactive_dispatch_route(self, origin, owner, active, action, command_id):
        if action in JOBS or action in ORDER_COMMANDS:
            source = self.inactive_custody(origin, active)
            if source['state'] != 'LOCAL':
                return {'state': source['state'] if source['state'] in ROUTE_RESULTS else 'UNAVAILABLE'}
        if action not in JOBS:
            row = self.db.execute(
                'SELECT region, grant FROM inactive_assignment '
                'WHERE account = ? AND owner = ? AND retired = 0 AND expires > ?',
                (account_for(owner), owner, time.time())).fetchone()
            return dict(zip(('home', 'grant'), row)) if row else {'state': 'NO_JOB'}

        target = self._verified_owner_home(owner)
        if target['state'] != 'CLEAR':
            return target
        home = target['home']
        if home is None:
            return {'state': 'NO_HOME'}
        if home not in target['members']:
            return {'state': 'OFFLINE'}
        if (source['epoch'], source['rev']) != (target['epoch'], target['rev']):
            return {'state': 'UNAVAILABLE'}
        return {'home': home, 'grant': command_id}

    def inactive_dispatch_once(self, origin, endpoint, peer_backoff=None):
        """Relay only typed Characters commands among enrolled agents."""
        if peer_backoff is not None and not peer_backoff.allow(origin):
            return False

        def agent(peer, path, body=None):
            reply = call(*peer, '/inactive-dispatch/' + path, body, timeout=1.0)
            return reply.get('result', {}) if reply.get('ok') is True else {}

        try:
            pending = agent(endpoint, 'pending')
        except (OSError, http.client.HTTPException):
            if peer_backoff is not None:
                peer_backoff.record(origin, False)
            return False
        except (ValueError, TypeError):
            return False
        if peer_backoff is not None:
            peer_backoff.record(origin, True)
        try:
            command = pending.get('command')
            if (not isinstance(command, dict) or not valid_command(command)
                    or self.regions().get(origin) != endpoint or command['expires'] <= time.time()):
                return False
            cancel_home, cancel_grant = command.get('cancel_home'), command.get('cancel_grant')
            cancel_start = (command['action'] == 'reclaim' and isinstance(cancel_home, str)
                            and valid_id(cancel_grant) and self.regions().get(cancel_home))
            if 'home' not in command:
                route = self._inactive_dispatch_route(origin, command['owner'], command['active'],
                                                      command['action'], command['id'])
                if cancel_start and route.get('state') == 'NO_JOB':
                    route = {'home': cancel_home, 'grant': cancel_grant}
                if not agent(endpoint, 'publish', {**command, **route}).get('accepted'):
                    return False
                if 'state' in route:
                    return True
                command.update(route)
            home = self.regions().get(command['home'])
            if cancel_start:
                self.inactive_assignment(cancel_home, self.regions()[cancel_home], command['owner'], cancel_grant, 'release')
            workshop_grant = (home and command['action'] == 'reclaim' and self.db.execute(
                'SELECT 1 FROM inactive_assignment WHERE grant = ? AND owner = ? AND region = ? AND renewable = 1',
                (command['grant'], command['owner'], command['home'])).fetchone())
            if workshop_grant:
                # Stop new awards and renewals even if the target cannot poll.
                # Do not retire a different grant if this delivery is retried.
                self.inactive_assignment(command['home'], home, command['owner'], command['grant'], 'release')
            reply = agent(home, 'offer', command) if home else {'state': 'OFFLINE'}
            result = command_result(reply, ROUTE_RESULTS)
            if result is not None:
                # After a restart the home has no runtime job to cancel. Report the
                # exact lease retirement even if it happened on an earlier poll.
                if workshop_grant and result['state'] == 'NO_JOB' and self.db.execute(
                        'SELECT 1 FROM inactive_assignment WHERE grant = ? AND retired = 1',
                        (command['grant'],)).fetchone():
                    result = {'state': 'RECLAIMED'}
                return agent(endpoint, 'publish', {**command, **result}).get('accepted') is True
        except (OSError, ValueError, TypeError, KeyError, sqlite3.Error, http.client.HTTPException):
            pass
        return False

    def lobby_once(self, gateway):
        """Process at most one expiring lookup on the designated gateway agent."""
        endpoint = self.regions().get(gateway)
        if not endpoint:
            return False
        url, token = endpoint
        try:
            reply = call(url, token, '/lobby/home-pending', timeout=1.0)
            if type(reply) is not dict or reply.get('ok') is not True or type(reply.get('result')) is not dict:
                return False
            requests = reply['result'].get('requests')
            if type(requests) is not list or len(requests) != 1 or type(requests[0]) is not dict:
                return False
            key, request_id = requests[0].get('owner'), requests[0].get('id')
            if (not isinstance(key, str) or not OWNER_KEY.fullmatch(key) or
                    not isinstance(request_id, str) or len(request_id) != 32 or
                    any(c not in '0123456789abcdef' for c in request_id)):
                return False
            answer = self.lobby_home(key, include_snapshot=True)
            if answer.get('region') == gateway:
                answer = {'state': 'UNAVAILABLE'}
            done = call(url, token, '/lobby/home-result',
                        {'owner': key, 'id': request_id, 'answer': answer}, timeout=1.0)
            return (type(done) is dict and done.get('ok') is True and type(done.get('result')) is dict
                    and done['result'].get('accepted') is True)
        except (OSError, ValueError, TypeError, http.client.HTTPException):
            return False

    def relay_radio_once(self, executor=None, peer_backoff=None):
        """Fan out best-effort messages and relay heartbeats.

        An unavailable agent does not prevent a pass from serving the others.
        Each phase may run concurrently, but the sends keep the existing
        per-source order. Idle empty heartbeat tables and unchanged active
        heartbeats are suppressed between refreshes so quiet region groups emit
        zero /radio/deliver POSTs. Undelivered messages to a temporarily
        unreachable peer stay buffered in memory for up to RADIO_RETRY_TTL so
        transient restarts or timeouts do not drop drained chat/radio lines.
        Returns the number of envelopes handed over.
        """
        regions = self.regions()
        run = executor.map if executor is not None else map
        now = time.monotonic()
        hb_sent = getattr(self, '_radio_hb_sent', None)
        if hb_sent is None:
            hb_sent = {}
            self._radio_hb_sent = hb_sent
        retry_buf = getattr(self, '_radio_retry', None)
        if retry_buf is None:
            retry_buf = {}
            self._radio_retry = retry_buf
        retry_lock = getattr(self, '_radio_retry_lock', None)
        if retry_lock is None:
            retry_lock = threading.Lock()
            self._radio_retry_lock = retry_lock
        channels = ('envelopes', 'ooc', 'strikes', 'asay', 'announce')
        for name in regions:
            hb_sent.setdefault(name, {})
            retry_buf.setdefault(name, {ch: [] for ch in channels})
        if len(hb_sent) > len(regions) * 2:
            for stale in [k for k in hb_sent if k not in regions]:
                hb_sent.pop(stale, None)
                retry_buf.pop(stale, None)

        def entry_origin(env):
            age = env.get('age') if isinstance(env, dict) else None
            if isinstance(age, (int, float)) and not isinstance(age, bool) and age > 0:
                return now - float(age)
            return now

        def materialize(origin_at, env):
            if isinstance(env, dict) and 'age' in env:
                return dict(env, age=round(max(0.0, now - origin_at), 2))
            return env

        def read(peer):
            name, (url, token) = peer
            if peer_backoff is not None and not peer_backoff.allow(name, now):
                return name, None
            try:
                answer = call(url, token, '/radio/outbox', timeout=2)
            except (OSError, http.client.HTTPException):
                if peer_backoff is not None:
                    peer_backoff.record(name, False, now)
                return name, None
            except ValueError:
                return name, None
            if peer_backoff is not None:
                peer_backoff.record(name, True, now)
            result = answer.get('result') if isinstance(answer, dict) and answer.get('ok') else None
            if not isinstance(result, dict):
                return name, None
            return name, tuple(
                (result.get(key) if isinstance(result.get(key), kind) else kind())
                for key, kind in (('envelopes', list), ('heartbeats', dict), ('ooc', list),
                                  ('strikes', list), ('asay', list), ('announce', list)))

        collected = {name: result for name, result in run(read, regions.items()) if result is not None}

        def deliver(peer):
            name, (url, token) = peer
            fresh = {
                'envelopes': [e for source, (batch, _, _, _, _, _) in collected.items() if source != name for e in batch
                              if type(e) is dict and e.get('group') == self.group],
                'ooc': [e for source, (_, _, lines, _, _, _) in collected.items() if source != name for e in lines
                        if type(e) is dict and e.get('group') == self.group],
                'strikes': [e for source, (_, _, _, fired, _, _) in collected.items() if source != name for e in fired
                            if type(e) is dict and e.get('group') == self.group and e.get('target') == name],
                'asay': [e for source, (_, _, _, _, lines, _) in collected.items() if source != name for e in lines
                         if type(e) is dict and e.get('group') == self.group],
                'announce': [e for source, (_, _, _, _, _, lines) in collected.items() if source != name for e in lines
                             if type(e) is dict and e.get('group') == self.group],
            }
            with retry_lock:
                peer_q = retry_buf[name]
                combined_entries = {}
                for ch in channels:
                    kept = [(orig, env) for orig, env in peer_q[ch] if (now - orig) <= RADIO_RETRY_TTL]
                    added = [(entry_origin(env), env) for env in fresh[ch]]
                    merged = kept + added
                    if len(merged) > RADIO_RETRY_LIMIT:
                        merged = merged[-RADIO_RETRY_LIMIT:]
                    combined_entries[ch] = merged
                if peer_backoff is not None and not peer_backoff.allow(name, now):
                    for ch in channels:
                        peer_q[ch] = combined_entries[ch]
                    return 0
                for ch in channels:
                    peer_q[ch] = []

            envelopes = [materialize(orig, env) for orig, env in combined_entries['envelopes']]
            ooc = [materialize(orig, env) for orig, env in combined_entries['ooc']]
            strikes = [materialize(orig, env) for orig, env in combined_entries['strikes']]
            asay = [materialize(orig, env) for orig, env in combined_entries['asay']]
            announce = [materialize(orig, env) for orig, env in combined_entries['announce']]

            peer_hb = hb_sent[name]
            heartbeats = {}
            hb_updates = {}
            for source, (_, beats, _, _, _, _) in collected.items():
                if source == name:
                    continue
                sig = tuple(sorted((k, info.get('condition')) for k, info in beats.items() if type(info) is dict))
                prev = peer_hb.get(source)
                if not sig:
                    # Only transmit an empty map when clearing previously active relays.
                    if prev is not None and prev[0]:
                        heartbeats[source] = {}
                        hb_updates[source] = (sig, now)
                elif prev is None or prev[0] != sig or (now - prev[1]) >= RADIO_HEARTBEAT_REFRESH_SECONDS:
                    heartbeats[source] = beats
                    hb_updates[source] = (sig, now)
            if not envelopes and not heartbeats and not ooc and not strikes and not asay and not announce:
                return 0
            try:
                answer = call(url, token, '/radio/deliver',
                              {'envelopes': envelopes, 'heartbeats': heartbeats, 'ooc': ooc, 'strikes': strikes,
                               'asay': asay, 'announce': announce}, timeout=2)
            except (OSError, ValueError, http.client.HTTPException):
                if peer_backoff is not None:
                    peer_backoff.record(name, False, now)
                with retry_lock:
                    for ch in channels:
                        if combined_entries[ch]:
                            retry_buf[name][ch] = (combined_entries[ch] + retry_buf[name][ch])[-RADIO_RETRY_LIMIT:]
                return None
            result = answer.get('result') if isinstance(answer, dict) and answer.get('ok') else None
            if not isinstance(result, dict):
                if peer_backoff is not None:
                    peer_backoff.record(name, False, now)
                with retry_lock:
                    for ch in channels:
                        if combined_entries[ch]:
                            retry_buf[name][ch] = (combined_entries[ch] + retry_buf[name][ch])[-RADIO_RETRY_LIMIT:]
                return None
            if peer_backoff is not None:
                peer_backoff.record(name, True, now)
            for source, entry in hb_updates.items():
                peer_hb[source] = entry
            return sum(result.get(key, 0) for key in ('queued', 'ooc', 'strikes', 'asay', 'announce')
                             if type(result.get(key, 0)) is int)

        return sum(count for count in run(deliver, regions.items()) if count is not None)


class Coordinator(TrainCustody, CoordinatorQueries, ManagedReturns):
    def __init__(self, path, group, mainland=None, bootstrap_new_group=False, slots=(), expeditions=None, start_region=None,
                 records_dir=None, activity_db=None, mesh_state_dir=None):
        self.group = group
        self.mainland = mainland
        # Where new characters (and fallen ones with no bed keeping their home)
        # start: the mainland unless the host chose another region.
        self.start_region = start_region or mainland
        self.mesh_state_dir = mesh_state_dir
        self._allow_http_pool = True
        # In-memory advisory replay-fence observations and hold status; the
        # coordinator never persists escrow, inventory, or transfer phases.
        self._channel_fences = {}
        self._held_regions = {}
        self.relay_errors_path = os.path.join(os.path.dirname(os.path.abspath(path)), 'relay-errors.jsonl')
        self.db = sqlite3.connect(path, isolation_level=None)
        self.db.execute('PRAGMA journal_mode=WAL')
        self.db.execute('PRAGMA synchronous=FULL')
        init_inactive_assignments(self.db)
        self.db.execute('''CREATE TABLE IF NOT EXISTS region(
            region TEXT PRIMARY KEY, url TEXT NOT NULL, token TEXT NOT NULL)''')
        self.db.execute('''CREATE TABLE IF NOT EXISTS region_mesh(
            region TEXT PRIMARY KEY, tunnel_port INTEGER, mesh_peer_id TEXT, transport TEXT)''')
        self.db.execute('''CREATE TABLE IF NOT EXISTS home(
            ckey TEXT PRIMARY KEY, region TEXT, rev INTEGER NOT NULL)''')
        self.db.execute('CREATE TABLE IF NOT EXISTS ledger(key TEXT PRIMARY KEY, value TEXT NOT NULL)')
        self.init_managed_returns()
        # Land stages (docs/land-stages.md): one row per land an admin has set.
        self.db.execute('''CREATE TABLE IF NOT EXISTS land(
            region TEXT PRIMARY KEY, stage TEXT NOT NULL, paused INTEGER NOT NULL,
            by TEXT, at INTEGER NOT NULL)''')
        # Hourly population per land from the worlds' samples (land readiness).
        self.db.execute('''CREATE TABLE IF NOT EXISTS land_hour(
            region TEXT NOT NULL, hour INTEGER NOT NULL, samples INTEGER NOT NULL,
            players_sum INTEGER NOT NULL, players_peak INTEGER NOT NULL, living INTEGER NOT NULL,
            PRIMARY KEY(region, hour))''')
        # Colonies each land reported in its latest sample (colony charters).
        self.db.execute('''CREATE TABLE IF NOT EXISTS colony(
            region TEXT NOT NULL, parent TEXT NOT NULL, name TEXT NOT NULL, founded INTEGER NOT NULL,
            members INTEGER NOT NULL, PRIMARY KEY(region, name))''')
        if 'quiet_since' not in {r[1] for r in self.db.execute('PRAGMA table_info(colony)')}:
            # Since when the colony has had fewer than COLONY_KEEP_MEMBERS living members.
            self.db.execute('ALTER TABLE colony ADD COLUMN quiet_since INTEGER')
        # Colony starts granted (colony_charter.dm): the account's home moved to
        # region so its next character starts at the colony of faction there.
        self.db.execute('''CREATE TABLE IF NOT EXISTS colony_grant(
            ckey TEXT PRIMARY KEY, region TEXT NOT NULL, faction TEXT NOT NULL)''')
        # Requests already decided but not yet acknowledged by their agent, so a
        # lost acknowledgement never replays an old request over newer ones.
        # Characters a land holds in escrow for another, as each source last
        # reported them: a source that is down keeps its rows.
        self.db.execute('''CREATE TABLE IF NOT EXISTS travelling(
            source TEXT NOT NULL, ckey TEXT NOT NULL, region TEXT NOT NULL, PRIMARY KEY (source, ckey))''')
        self.db.execute('''CREATE TABLE IF NOT EXISTS decided(
            store TEXT NOT NULL, id INTEGER NOT NULL, PRIMARY KEY(store, id))''')
        self.db.execute('''CREATE TABLE IF NOT EXISTS chart_pass_result(
            store TEXT NOT NULL, id INTEGER NOT NULL, applied INTEGER NOT NULL, PRIMARY KEY(store, id))''')
        self.db.execute("INSERT OR IGNORE INTO ledger VALUES ('epoch', ?)", (secrets.token_hex(8),))
        self.db.execute("INSERT OR IGNORE INTO ledger VALUES ('rev', '0')")

        # A database written before recovery tracking existed is the group's
        # original authority, even if it never decided a home (rev 0).
        legacy = self.db.execute("SELECT 1 FROM ledger WHERE key = 'recovery'").fetchone() is None and bool(self.regions())
        self.init_train_custody()
        from tools.transfer_storage.vehicle_lock_relay import VehicleLockRelay
        self.vehicle_lock_relay = VehicleLockRelay(self.db)
        self.db.execute("INSERT OR IGNORE INTO ledger VALUES ('recovery', 'unreconciled')")
        # Migrate established databases from their persisted directory, never
        # infer the old group from peers enrolled into a replacement database.
        established = legacy or self._ledger('recovery') == 'ready' or int(self._ledger('rev')) > 0
        roster = sorted(self.regions()) if established else []
        self.db.execute("INSERT OR IGNORE INTO ledger VALUES ('roster', ?)", (json.dumps(roster),))
        self.db.execute("INSERT OR IGNORE INTO ledger VALUES ('bootstrap', '0')")
        if bootstrap_new_group:
            self.db.execute("UPDATE ledger SET value = '1' WHERE key = 'bootstrap'")
        # The world chart for boat expeditions (docs/world-chart.md).
        self.chart = WorldChart(self.db, mainland, slots, expeditions)
        # Nations (docs/land-stages.md, "Nations"), and the outcome of each
        # leader's request until its agent acknowledges it.
        self.nations = Nations(self.db)
        self.db.execute('''CREATE TABLE IF NOT EXISTS nation_result(
            store TEXT NOT NULL, id INTEGER NOT NULL, text TEXT, PRIMARY KEY(store, id))''')
        # Small mines (docs/multi-depth-mining.md), in the chart's slots, and the
        # outcome of each world's ask until its agent acknowledges it.
        self.mines = MineService(self.db, self.chart)
        self.db.execute('''CREATE TABLE IF NOT EXISTS mine_result(
            store TEXT NOT NULL, id INTEGER NOT NULL, mine TEXT, text TEXT, PRIMARY KEY(store, id))''')
        # Shared player records (records.py): staff records about accounts,
        # written here only, published as files beside the regions.
        player_records.init_group(self.db)
        root = os.path.dirname(os.path.abspath(path))
        self.records = player_records.Snapshots(
            self.db, records_dir or os.path.join(root, player_records.RECORDS_DIR),
            activity_db if activity_db is not None else os.path.join(root, 'player-activity.sqlite'))
        # A new store after a fresh world: accounts keep their accolades, bans and notes.
        self.db.execute('BEGIN IMMEDIATE')
        try:
            kept, reread = player_records.reseed(self.db, self.records.root)
            self.db.execute('COMMIT')
        except Exception:
            self.db.execute('ROLLBACK')
            raise
        self.records.dirty |= reread
        if kept:
            print('player records: took back %d account records from the published files' % kept, flush=True)
        # Hidden karma (karma.py): per-ckey files in shared-records/karma/.
        self.karma = player_karma.KarmaFiles(self.db, self.records.root)
        # Durable cross-region SQLite inbox (asleep/cold-safe, inbox.py).
        self.inbox = DurableInbox(self.db)

    def import_verified_vehicle_locks(self, epoch, checkpoint_locks):
        """One-time internal import of an already-reconciled checkpoint roster.

        Not reachable through the agent or player API. The migration
        caller must freeze transfers and locksmith service, check every
        region's confirmed checkpoint, and reject uncommitted local records
        before calling this method. Never pass raw region or travel payloads.
        """
        from tools.transfer_storage.vehicle_lock_custody import VehicleLockLedger

        if type(checkpoint_locks) is not dict:
            raise ValueError('invalid verified vehicle lock roster')
        self.db.execute('BEGIN IMMEDIATE')
        try:
            recovery = self.recovery_status()
            roster = set(recovery['roster'])
            if (recovery['state'] != 'ready' or epoch != self._ledger('epoch')
                    or not roster or roster != set(self.regions()) or roster != checkpoint_locks.keys()):
                raise ValueError('vehicle lock import needs the full reconciled epoch roster')
            if self.db.execute("SELECT 1 FROM ledger WHERE key='vehicle_lock_imported'").fetchone():
                raise ValueError('vehicle lock migration was already completed')
            locks = VehicleLockLedger(self.db)
            seen = set()
            for region in sorted(roster):
                rows = checkpoint_locks[region]
                if type(rows) is not list:
                    raise ValueError('invalid verified vehicle locks for region')
                for row in rows:
                    if type(row) is not tuple or len(row) != 2 or type(row[0]) is not str:
                        raise ValueError('invalid verified vehicle lock row')
                    vehicle, generation = row
                    if vehicle in seen:
                        raise ValueError('duplicate authority in vehicle checkpoint roster')
                    seen.add(vehicle)
                    locks.enroll_committed(vehicle, region, generation)
            self.db.execute("INSERT INTO ledger VALUES ('vehicle_lock_imported', ?)", (epoch,))
            self.db.execute('COMMIT')
        except BaseException:
            self.db.execute('ROLLBACK')
            raise
        return len(seen)

    def enroll(self, region, url, token, tunnel_port=None, mesh_peer_id=None, transport=None):
        safe_url = _validate_loopback_http_url(url)
        if tunnel_port is not None:
            tunnel_port = _validate_port(tunnel_port, 'tunnel_port')
        if mesh_peer_id is not None:
            mesh_peer_id = _validate_peer_id(mesh_peer_id)
        if transport is not None:
            transport = _validate_transport(transport)
        self.db.execute('BEGIN IMMEDIATE')
        try:
            old = self.regions().get(region)
            roster = json.loads(self._ledger('roster'))
            self.db.execute('INSERT OR REPLACE INTO region VALUES (?, ?, ?)', (region, safe_url, token))
            if tunnel_port is not None or mesh_peer_id is not None or transport is not None:
                self.db.execute(
                    'INSERT OR REPLACE INTO region_mesh(region, tunnel_port, mesh_peer_id, transport) VALUES (?, ?, ?, ?)',
                    (region, tunnel_port, mesh_peer_id, transport),
                )
            if roster and old != (safe_url, token):
                roster = sorted(set(roster) | {region})
                self.db.execute("UPDATE ledger SET value = ? WHERE key = 'roster'", (json.dumps(roster),))
                if self._ledger('recovery') != 'quarantined':
                    self.db.execute("UPDATE ledger SET value = 'unreconciled' WHERE key = 'recovery'")
            self.db.execute('COMMIT')
        except Exception:
            self.db.execute('ROLLBACK')
            raise

    def configure_mesh(self, region, tunnel_port=None, mesh_peer_id=None, transport=None):
        """Configure optional R6 tunnel_port, RM01 mesh_peer_id, or transport for an enrolled region."""
        if region not in self.regions():
            raise ValueError('region %r is not enrolled' % (region,))
        if tunnel_port is not None:
            tunnel_port = _validate_port(tunnel_port, 'tunnel_port')
        if mesh_peer_id is not None:
            mesh_peer_id = _validate_peer_id(mesh_peer_id)
        if transport is not None:
            transport = _validate_transport(transport)
        self.db.execute(
            'INSERT OR REPLACE INTO region_mesh(region, tunnel_port, mesh_peer_id, transport) VALUES (?, ?, ?, ?)',
            (region, tunnel_port, mesh_peer_id, transport),
        )

    def homes(self):
        return {c: r for c, r in self.db.execute('SELECT ckey, region FROM home WHERE region IS NOT NULL ORDER BY ckey')}

    def _set_home(self, ckey, region):
        rev = int(self._ledger('rev')) + 1
        self.db.execute("UPDATE ledger SET value = ? WHERE key = 'rev'", (str(rev),))
        self.db.execute('INSERT OR REPLACE INTO home VALUES (?, ?, ?)', (ckey, region, rev))
        # A colony start belongs to the land it was granted for.
        self.db.execute('DELETE FROM colony_grant WHERE ckey = ? AND region IS NOT ?', (ckey, region))

    def set_land(self, region, stage, paused, by=None, now=None):
        """Set a land's stage and pause. Admins may correct a stage in either
        direction; no home is ever moved by a stage change. Returns False for a
        request that names the mainland, an unknown land or a bad value."""
        if region == self.mainland or region not in self.regions() or not land_id_valid(region):
            return False
        if stage not in LAND_STAGES or paused not in (True, False) or (by is not None and not account_key_valid(by)):
            return False
        self.db.execute('INSERT OR REPLACE INTO land VALUES (?, ?, ?, ?, ?)',
                        (region, stage, 1 if paused else 0, by, int(now if now is not None else time.time())))
        return True

    def lands(self, now=None):
        """Every enrolled land's stage and readiness (land_rows, land_readiness)."""
        lands = land_rows(self.db, self.regions(), self.mainland)
        return land_readiness(self.db, lands, self.mainland, time.time() if now is None else now)

    def record_land_sample(self, region, sample, now=None):
        """Adds one world's population sample to its hourly bucket and forgets
        buckets older than the readiness window."""
        if type(sample) is not dict or type(sample.get('players')) is not int or type(sample.get('living')) is not int:
            return False
        now = time.time() if now is None else now
        # A world that stopped sampling (asleep, stopped) leaves its last
        # sample in the agent; an old one counts for nothing.
        if type(sample.get('at')) is not int or not now - SAMPLE_FRESH_SECONDS <= sample['at'] <= now + 60:
            return False
        players, living = sample['players'], sample['living']
        if not 0 <= players <= 1000 or not 0 <= living <= 10000:
            return False
        if players:
            self.chart.visit(region, now)
        colonies = sample.get('colonies', [])
        if type(colonies) is not list or not all(colony_valid(c) for c in colonies):
            return False
        # The world's own list is the truth: a colony it no longer reports is gone.
        quiet = dict(self.db.execute('SELECT name, quiet_since FROM colony WHERE region = ?', (region,)))
        self.db.execute('DELETE FROM colony WHERE region = ?', (region,))
        for c in colonies:
            since = None if c['members'] >= COLONY_KEEP_MEMBERS else (quiet.get(c['name']) or int(now))
            self.db.execute('INSERT OR REPLACE INTO colony(region, parent, name, founded, members, quiet_since) '
                            'VALUES (?, ?, ?, ?, ?, ?)',
                            (region, c['parent'], c['name'], int(now) - c['age_hours'] * 3600, c['members'], since))
        hour = int(now // 3600)
        self.db.execute('INSERT INTO land_hour VALUES (?, ?, 1, ?, ?, ?) ON CONFLICT(region, hour) DO UPDATE SET '
                        'samples = samples + 1, players_sum = players_sum + excluded.players_sum, '
                        'players_peak = MAX(players_peak, excluded.players_peak), living = excluded.living',
                        (region, hour, players, players, living))
        self.db.execute('DELETE FROM land_hour WHERE hour <= ?', (hour - READY_WINDOW_HOURS - 24,))
        return True

    def chart_request(self, request, origin=None):
        """One request from a world (origin) for the chart: an admin's 'reroll'
        of a charted tile's template or 'reveal' of the tiles round one, a
        ship's 'scout' (what she saw round a tile) or 'course' (she set course
        for a land: see WorldChart.set_course). admin is the account asking.
        Returns True when it changed the chart."""
        x, y, admin = request.get('x'), request.get('y'), request.get('admin')
        if not tile_valid(x, y) or not account_key_valid(admin):
            return False
        op, owner = request.get('op'), request.get('owner')
        if op == 'reroll':
            return self.chart.reroll(x, y, admin) is not None
        if op in ('reveal', 'scout') and owner_valid(owner):
            return bool(self.chart.reveal(owner, x, y))
        if op == 'course' and owner_valid(owner):
            data = request.get('data') or {}
            if type(data) is not dict:
                return False
            return self.chart.set_course(request.get('voyage'), owner, x, y, origin, by=admin, route_seed=data.get('route_seed')) is not None
        if op in ('access', 'pass'):
            # A faction's leader or officers, from any land, for the island it claims at x, y.
            data = request.get('data')
            if type(data) is not dict or self.chart.claims().get(owner) != '%d,%d' % (x, y):
                return False
            incarnation = self.chart.claim_incarnation(owner)
            if not incarnation or data.get('incarnation') != incarnation:
                return False
            if op == 'access':
                return self.chart.change_access(owner, {k: v for k, v in data.items() if k != 'incarnation'}, admin)
            return self.chart.grant_pass(owner, data.get('account'), data.get('hours'), admin)
        if op == 'summon':
            # Somebody whose character is on a parked land came back: only they can wake it.
            return self.home(admin) == land_home(x, y) and self.chart.summon(x, y)
        # A land's own world, for its crew: x and y name the land it holds, as a check.
        found = self.chart.land_in(origin)
        if op not in ('settle', 'claim', 'unclaim', 'abandon') or not found or found[:2] != (x, y):
            return False
        if op == 'settle' and self.chart.settle(origin, admin):
            self.set_land(origin, 'FRONTIER', False)
            return True
        # A player claims only for themself; a faction's claim comes from its charter.
        personal = isinstance(owner, str) and owner.startswith('crew:')
        if personal and owner != 'crew:' + admin:
            return False
        if op == 'claim' and self.chart.claim(origin, owner, admin):
            # A faction's claim makes a colony; a player's own land is frontier, like a settled one.
            self.set_land(origin, 'FRONTIER' if personal else 'COLONY', False)
            return True
        if op == 'unclaim' and self.chart.unclaim(origin, owner, admin):
            self.set_land(origin, 'FRONTIER', False)
            return True
        if op == 'abandon' and self.chart.abandon(origin, admin):
            self.land_lost(origin)
            return True
        return False

    def chart_moves(self):
        """Lands the chart parked or gave a slot again since the last pass: the
        homes there follow the land, and its stage waits with it. A parked
        land is no region, so its residents' home is 'land:x,y' until then."""
        restored, self.chart.restored_now = self.chart.restored_now, []
        parked, self.chart.parked_now = self.chart.parked_now, []
        for slot, x, y, kept in restored:
            for (ckey,) in self.db.execute('SELECT ckey FROM home WHERE region = ?', (land_home(x, y),)).fetchall():
                self._set_home(ckey, slot)
            try:
                kept = json.loads(kept) if kept else {}
            except ValueError:
                kept = {}
            if kept.get('stage') in LAND_STAGES:
                self.set_land(slot, kept['stage'], bool(kept.get('paused')))
        for slot, x, y in parked:
            row = self.db.execute('SELECT stage, paused FROM land WHERE region = ?', (slot,)).fetchone()
            self.chart.keep(x, y, json.dumps({'stage': row[0], 'paused': bool(row[1])}) if row else None)
            for (ckey,) in self.db.execute('SELECT ckey FROM home WHERE region = ?', (slot,)).fetchall():
                self._set_home(ckey, land_home(x, y))
            # The slot's next land starts unexplored; the world reports its colonies again when it is back.
            for table in ('land', 'colony', 'colony_grant', 'land_hour'):
                self.db.execute('DELETE FROM %s WHERE region = ?' % table, (slot,))
        return bool(restored or parked)

    def land_lost(self, region):
        """An abandoned land: whoever was homed there starts in the start region
        again, and the slot's next land starts unexplored."""
        for (ckey,) in self.db.execute('SELECT ckey FROM home WHERE region = ?', (region,)).fetchall():
            self._set_home(ckey, self.start_region)
        self.db.execute('DELETE FROM land WHERE region = ?', (region,))

    def decide(self, source, request, store=None):
        """Apply one account request from region source to the ledger."""
        if self._ledger('recovery') != 'ready':
            return
        ckey, op, region = request['ckey'], request['op'], request['region']
        if not self.train_request_allowed(request):
            return
        home = self.home(ckey)
        if op == 'arrive' and region == source:
            # A recorded trip delivered the character here; custody already decided.
            if home != source:
                self._set_home(ckey, source)
            # It is there now, whatever a source that has since gone quiet last said.
            self.db.execute('DELETE FROM travelling WHERE ckey = ? AND region = ?', (ckey, source))
        elif op == 'depart' and home in (None, source) and region != source:
            self._set_home(ckey, region)
        elif op == 'release' and home == source:
            # A death sends the player back to the start region, not anywhere.
            if home != self.start_region:
                previous_rev, = self.db.execute('SELECT rev FROM home WHERE ckey=?', (ckey,)).fetchone()
                self._set_home(ckey, self.start_region)
                if self.start_region:
                    self.managed_release(source, store, request, previous_rev)
        elif op == 'claim' and home is None and region == source and self.start_region in (None, source):
            self._set_home(ckey, source)
        elif op == 'colony' and home in (None, source) and region != source and self.colony_start_allowed(
                source, region, request.get('faction')):
            # The faction's own land vouches for its member; the colony must
            # stand in a land open to colony starts.
            self._set_home(ckey, region)
            self.db.execute('INSERT OR REPLACE INTO colony_grant VALUES (?, ?, ?)', (ckey, region, request['faction']))
        elif op == 'start' and home == source and region != source and self.wild_start_allowed(region):
            # An open land's wilds, chosen in the lobby of the account's home.
            self._set_home(ckey, region)
        elif op == 'colony_used' and region == source:
            self.db.execute('DELETE FROM colony_grant WHERE ckey = ? AND region = ?', (ckey, source))
        elif op == 'custody' and home is None and region == source:
            # A living character of an unhomed account is here (a lost ledger
            # forgot it); it stays where it lives.
            self._set_home(ckey, source)

    def wild_start_allowed(self, region):
        """New characters may start in region's wilds: an OPEN land, not paused."""
        entry = land_rows(self.db, [region], self.mainland).get(region) if region in self.regions() else None
        return bool(entry) and entry['stage'] == 'OPEN' and not entry['paused']

    def colony_start_allowed(self, source, region, faction, now=None):
        """A member of faction (founded in source) may start at its colony in
        region: the colony stands there and the land takes colony starts."""
        if not faction_id_valid(faction) or faction[4:].partition(':')[0] != source:
            return False
        entry = land_rows(self.db, [region], self.mainland).get(region) if region in self.regions() else None
        # A pause stops wild starts only; colony starts keep working.
        if not entry or entry['stage'] not in ('COLONY', 'OPEN'):
            return False
        # A colony nobody lives in pauses its start until members are back.
        row = self.db.execute('SELECT quiet_since FROM colony WHERE region = ? AND parent = ?', (region, faction)).fetchone()
        return row is not None and not colony_paused(row[0], time.time() if now is None else now)

    def _proven_authority(self, roster, regions, asked, epoch):
        """Whether the agents that answer prove this database is still the
        group's home authority, so a hold (unreconciled after an enrolment, or a
        quarantine from an enrolment racing a pass, before that was fixed) lifts
        by itself. This database has decided homes (rev above 0) and every roster
        member is still enrolled. Each answering agent holds this database's
        epoch with no newer revision, or is a new region that never had a ledger
        or train custody, and at least one holds the epoch. A member that is down
        (a stopped region runs no agent) loses nothing: its accounts' homes are
        in this ledger, and it gets the rows it missed when it answers again."""
        rev = int(self._ledger('rev'))
        if rev <= 0 or not roster or not set(roster) <= set(regions) or not asked:
            return False
        proven = False
        for answer in asked.values():
            if answer.get('epoch') == epoch:
                if int(answer.get('rev') or 0) > rev:
                    return False
                proven = True
            elif answer.get('epoch') or answer.get('train_history') or int(answer.get('rev') or 0):
                return False
        return proven

    def homes_once(self):
        """Decide every queued account request and bring each agent's ledger copy
        up to date. Returns the number of requests decided."""
        # Directory and roster from one snapshot: setup enrols a new region
        # (both tables in one transaction) while this coordinator runs, and a
        # roster read after the slow agent calls below would miss that region.
        self.db.execute('BEGIN')
        try:
            regions = self.regions()
            roster = json.loads(self._ledger('roster'))
        finally:
            self.db.execute('COMMIT')
        epoch = self._ledger('epoch')

        def fetch_accounts(item):
            name, (url, token) = item
            try:
                answer = call(url, token, '/accounts')
            except (OSError, ValueError, http.client.HTTPException):
                return name, None  # down: its requests and rows wait for a later pass
            return (name, answer['result']) if isinstance(answer, dict) and answer.get('ok') else (name, None)

        asked = {name: res for name, res in self._map_peers(fetch_accounts, regions.items()) if res is not None}
        if roster and not set(roster) <= set(regions):
            # A member left the directory: it may still hold bodies or trains.
            self.db.execute("UPDATE ledger SET value = 'quarantined' WHERE key = 'recovery'")
        elif roster and set(roster) != set(regions):
            # An enrolled region the roster lacks only adds a member: wait for it.
            self.db.execute('BEGIN IMMEDIATE')
            try:
                roster = sorted(set(roster) | set(regions))
                self.db.execute("UPDATE ledger SET value = ? WHERE key = 'roster'", (json.dumps(roster),))
                if self._ledger('recovery') != 'quarantined':
                    self.db.execute("UPDATE ledger SET value = 'unreconciled' WHERE key = 'recovery'")
                self.db.execute('COMMIT')
            except Exception:
                self.db.execute('ROLLBACK')
                raise
        if self._ledger('recovery') != 'ready':
            if not self._proven_authority(roster, regions, asked, epoch):
                if self._ledger('recovery') == 'quarantined' or not regions or set(asked) != set(regions):
                    return 0
            # A replacement coordinator must not discard surviving train custody
            # or let a third world create a second body from an empty home map.
            if any(a.get('train_history') and a.get('epoch') != epoch for a in asked.values()):
                self.db.execute("UPDATE ledger SET value = 'quarantined' WHERE key = 'recovery'")
                return 0
            if not roster:
                if self._ledger('bootstrap') != '1':
                    return 0
                # The flag is an operator assertion that no omitted peers exist.
                # Any known previous epoch/history disproves clean bootstrap.
                if any(a.get('epoch') or a.get('train_history') for a in asked.values()):
                    self.db.execute("UPDATE ledger SET value = 'quarantined' WHERE key = 'recovery'")
                    return 0
            self.db.execute('BEGIN IMMEDIATE')
            try:
                if not roster:
                    self.db.execute("UPDATE ledger SET value = ? WHERE key = 'roster'", (json.dumps(sorted(regions)),))
                self.db.execute("UPDATE ledger SET value = 'ready' WHERE key = 'recovery'")
                self.db.execute('COMMIT')
            except Exception:
                self.db.execute('ROLLBACK')
                raise
        # Each region's requests in the order it made them (a refused trip's
        # depart then arrive must not swap). Across regions only claims wait
        # for everything else, so an arrival or a living body beats a new start.
        last_samples = getattr(self, '_last_land_samples', None)
        if last_samples is None:
            last_samples = {}
            self._last_land_samples = last_samples

        def sample_key(sample):
            if type(sample) is not dict:
                return None
            return json.dumps(sample, sort_keys=True, separators=(',', ':'))

        has_db_work = False
        for name, a in asked.items():
            if (a.get('managed_returns_saved') or a.get('managed_source_deaths')
                    or a.get('train_requests') or a.get('requests') or a.get('land_requests')
                    or a.get('chart_requests') or a.get('nation_requests') or a.get('mine_requests')):
                has_db_work = True
                break
            skey = sample_key(a.get('land_sample'))
            if skey is not None and last_samples.get((name, a.get('store'))) != skey:
                has_db_work = True
                break
            expected_travel = sorted(
                (row['ckey'], row['region'])
                for row in (a.get('travelling') or [])
                if type(row) is dict and isinstance(row.get('ckey'), str) and isinstance(row.get('region'), str)
                and row['ckey'] and row['region'] and row['region'] != name
            )
            current_travel = sorted(
                self.db.execute('SELECT ckey, region FROM travelling WHERE source = ?', (name,)).fetchall()
            )
            if expected_travel != current_travel:
                has_db_work = True
                break
            raw_store = str(a.get('store') or '')
            if (self.db.execute('SELECT 1 FROM decided WHERE store IN (?, ?, ?) LIMIT 1',
                                (raw_store, 'land:' + raw_store, 'chart:' + raw_store)).fetchone()
                    or self.db.execute('SELECT 1 FROM chart_pass_result WHERE store = ? LIMIT 1',
                                       ('chart:' + raw_store,)).fetchone()
                    or self.db.execute('SELECT 1 FROM nation_result WHERE store = ? LIMIT 1',
                                       ('nation:' + raw_store,)).fetchone()
                    or self.db.execute('SELECT 1 FROM mine_result WHERE store = ? LIMIT 1',
                                       ('mine:' + raw_store,)).fetchone()):
                has_db_work = True
                break

        if not has_db_work:
            queue = []
            deferred_accounts = {}
            lease_decisions = {name: [] for name in asked}
            land_done = {name: [] for name in asked}
            chart_done = {name: [] for name in asked}
            chart_pass_results = {name: [] for name in asked}
            nation_results = {name: [] for name in asked}
            mine_results = {name: [] for name in asked}
        else:
            pending_samples = {}
            self.db.execute('BEGIN IMMEDIATE')
            try:
                self.consume_managed_returns(asked)
                lease_decisions = {name: [self.decide_train_lease(name, r) for r in a.get('train_requests', [])]
                                   for name, a in asked.items()}
                for name, a in asked.items():
                    self.db.execute('DELETE FROM travelling WHERE source = ?', (name,))
                    for row in a.get('travelling') or []:
                        if type(row) is dict and isinstance(row.get('ckey'), str) and isinstance(row.get('region'), str) \
                                and row['ckey'] and row['region'] and row['region'] != name:
                            self.db.execute('INSERT OR REPLACE INTO travelling VALUES (?, ?, ?)', (name, row['ckey'], row['region']))
                queue = []
                for name, a in asked.items():
                    store, ids = str(a.get('store') or ''), [r['id'] for r in a.get('requests', [])]
                    # Acknowledged requests are gone from the agent; forget them.
                    old = {i for (i,) in self.db.execute('SELECT id FROM decided WHERE store = ?', (store,))}
                    for i in old - set(ids):
                        self.db.execute('DELETE FROM decided WHERE store = ? AND id = ?', (store, i))
                    queue.extend((r.get('op') == 'claim', name, r['id'], store, r)
                                 for r in a.get('requests', []) if r['id'] not in old)
                queue.sort(key=lambda t: t[:3])
                deferred_accounts = {}
                for _, name, request_id, store, request in queue:
                    if request['op'] == 'managed_return':
                        self.managed_return_intent(name, store, request, asked)
                    elif self.managed_return_locked(request['ckey']):
                        deferred_accounts.setdefault(name, set()).add(request_id)
                        continue
                    else:
                        self.decide(name, request, store)
                    self.db.execute('INSERT OR IGNORE INTO decided VALUES (?, ?)', (store, request_id))
                # Admin land stage changes, each region's in its own order. Their
                # ids live in a store of their own so they never meet account ids.
                land_done = {}
                for name, a in asked.items():
                    store = 'land:' + str(a.get('store') or '')
                    requests = [r for r in a.get('land_requests') or [] if type(r) is dict and isinstance(r.get('id'), int)]
                    ids = [r['id'] for r in requests]
                    old = {i for (i,) in self.db.execute('SELECT id FROM decided WHERE store = ?', (store,))}
                    for i in old - set(ids):
                        self.db.execute('DELETE FROM decided WHERE store = ? AND id = ?', (store, i))
                    for r in requests:
                        if r['id'] not in old:
                            self.set_land(r.get('region'), r.get('stage'), r.get('paused'), r.get('admin'))
                            self.db.execute('INSERT OR IGNORE INTO decided VALUES (?, ?)', (store, r['id']))
                    land_done[name] = ids
                    sample = a.get('land_sample')
                    skey = sample_key(sample)
                    if skey is not None and last_samples.get((name, a.get('store'))) != skey:
                        self.record_land_sample(name, sample)
                        pending_samples[(name, a.get('store'))] = skey
                chart_done, chart_pass_results = {}, {}
                for name, a in asked.items():
                    store = 'chart:' + str(a.get('store') or '')
                    requests = [r for r in a.get('chart_requests') or [] if type(r) is dict and isinstance(r.get('id'), int)]
                    ids = [r['id'] for r in requests]
                    old = {i for (i,) in self.db.execute('SELECT id FROM decided WHERE store = ?', (store,))}
                    for i in old - set(ids):
                        self.db.execute('DELETE FROM decided WHERE store = ? AND id = ?', (store, i))
                        self.db.execute('DELETE FROM chart_pass_result WHERE store = ? AND id = ?', (store, i))
                    for r in requests:
                        if r['id'] not in old:
                            applied = self.chart_request(r, name)
                            self.db.execute('INSERT OR IGNORE INTO decided VALUES (?, ?)', (store, r['id']))
                            # Commit the decision alongside its pass mutation. A lost /homes
                            # reply can resend the decision without changing the pass again.
                            if r.get('op') == 'pass':
                                self.db.execute('INSERT INTO chart_pass_result VALUES (?, ?, ?)', (store, r['id'], bool(applied)))
                    chart_done[name] = ids
                    chart_pass_results[name] = [{'id': i, 'applied': bool(applied)} for i, applied in self.db.execute(
                        'SELECT id, applied FROM chart_pass_result WHERE store = ? ORDER BY id', (store,))]
                # Nation requests, each region's in its own order. An outcome is
                # kept until the agent drops the request, so a lost answer is
                # sent again rather than decided twice.
                nation_results = {}
                for name, a in asked.items():
                    store = 'nation:' + str(a.get('store') or '')
                    requests = [r for r in a.get('nation_requests') or [] if type(r) is dict and isinstance(r.get('id'), int)]
                    ids = {r['id'] for r in requests}
                    old = dict(self.db.execute('SELECT id, text FROM nation_result WHERE store = ?', (store,)))
                    for i in set(old) - ids:
                        self.db.execute('DELETE FROM nation_result WHERE store = ? AND id = ?', (store, i))
                    for r in requests:
                        if r['id'] not in old:
                            old[r['id']] = self.nations.decide(name, r)
                            self.db.execute('INSERT INTO nation_result VALUES (?, ?, ?)', (store, r['id'], old[r['id']]))
                    nation_results[name] = [{'id': i, 'text': old[i]} for i in sorted(ids)]
                # Mine asks, the same way: an outcome (the mine, and why it was
                # refused) is kept until the agent drops the ask.
                mine_results = {}
                lands = {r for r in regions if r not in self.chart.slots}
                for name, a in asked.items():
                    store = 'mine:' + str(a.get('store') or '')
                    requests = [r for r in a.get('mine_requests') or [] if type(r) is dict and isinstance(r.get('id'), int)]
                    ids = {r['id'] for r in requests}
                    old = {i: (m, t) for i, m, t in self.db.execute('SELECT id, mine, text FROM mine_result WHERE store = ?', (store,))}
                    for i in set(old) - ids:
                        self.db.execute('DELETE FROM mine_result WHERE store = ? AND id = ?', (store, i))
                    for r in requests:
                        if r['id'] not in old:
                            old[r['id']] = self.mines.decide(name, r, lands)
                            self.db.execute('INSERT INTO mine_result VALUES (?, ?, ?, ?)', (store, r['id']) + old[r['id']])
                    mine_results[name] = [{'id': i, 'mine': old[i][0], 'text': old[i][1]} for i in sorted(ids)]
                self.db.execute('COMMIT')
                last_samples.update(pending_samples)
            except Exception:
                self.db.execute('ROLLBACK')
                raise
        self.reserve_managed_returns(regions, asked, call)
        rev = int(self._ledger('rev'))
        lands = self.lands()
        # Courses whose land the host has opened (or could not) since the last pass,
        # and lands nobody has been to for 7 days.
        self.mines.refresh()
        self.chart.refresh_courses()
        for region in self.chart.expire():
            self.land_lost(region)
        self.chart_moves()
        chart_rev = self.chart.key()
        chart = None
        nations = self.nations.snapshot()
        mines = self.mines.snapshots(list(asked))
        train_locks_snapshot = self.train_locks()
        push_jobs = []
        for name, answer in asked.items():
            url, token = regions[name]
            since = answer.get('rev', 0) if answer.get('epoch') == epoch else 0
            rows = [{'ckey': c, 'region': r} for c, r in self.db.execute(
                'SELECT ckey, region FROM home WHERE rev > ? ORDER BY rev', (since,))]
            body = {'epoch': epoch, 'rev': rev, 'rows': rows, 'reset': since == 0,
                    'mainland': self.mainland, 'start_region': self.start_region, 'train_locks': train_locks_snapshot,
                    'train_decisions': lease_decisions.get(name, []),
                    'lands': lands, 'land_done': land_done.get(name, []),
                    'chart_done': chart_done.get(name, []),
                    'chart_pass_results': chart_pass_results.get(name, []),
                    'nations': nations, 'nation_results': nation_results.get(name, []),
                    'mines': mines.get(name, {}), 'mine_results': mine_results.get(name, []),
                    'colony_grants': [{'ckey': c, 'faction': f} for c, f in self.db.execute(
                        'SELECT ckey, faction FROM colony_grant WHERE region = ? ORDER BY ckey', (name,))],
                    'travelling': dict(self.db.execute(
                        'SELECT ckey, source FROM travelling WHERE region = ? ORDER BY source', (name,))),
                    'done': [r['id'] for r in answer.get('requests', [])
                             if r['id'] not in deferred_accounts.get(name, ())],
                    'managed_returns': self.managed_return_offers(name, answer.get('store'), asked)}
            # The chart only goes to an agent whose copy is older.
            if answer.get('chart_rev') != chart_rev:
                chart = chart or self.chart.snapshot()
                body['chart'] = chart
            # Entrance stores the land's agent lacks go to it first, one part a request.
            stores = self.mines.stores(name)
            body['mine_stores_keep'] = sorted(stores)
            have = answer.get('mine_stores') if type(answer.get('mine_stores')) is dict else {}
            put_parts = []
            for mine_id, held in stores.items():
                store = self.mines.store_parts(mine_id) if have.get(mine_id) != held else None
                for number, items in enumerate(store[1] if store else (), 1):
                    put_parts.append({'mine': mine_id, 'generation': store[0], 'part': number,
                                      'parts': len(store[1]), 'items': items})
            push_jobs.append((url, token, put_parts, body))

        def push_one(job):
            url, token, put_parts, body = job
            try:
                for part in put_parts:
                    call(url, token, '/mine/store/put', part, timeout=20)
                call(url, token, '/homes', body)
            except (OSError, ValueError, http.client.HTTPException):
                # Its requests stay queued; deciding them again changes nothing.
                return

        self._map_peers(push_one, push_jobs)
        return len(queue)

    def relay_gameplay_once(self):
        relay_orbital_actions(self.regions(), self.group, call)

    def inbox_send(self, target_region, sender_region, kind, payload, ttl=None, now=None):
        """Stores one durable message in the coordinator SQLite inbox without waking target_region."""
        return self.inbox.send(target_region, sender_region, kind, payload, ttl=ttl, now=now)

    def inbox_drain(self, target_region, limit=50, kind=None, now=None):
        """Returns unacked, unexpired durable messages waiting for target_region."""
        return self.inbox.drain(target_region, limit=limit, kind=kind, now=now)

    def inbox_ack(self, target_region, ids, now=None):
        """Idempotently acknowledges durable message ids for target_region."""
        return self.inbox.ack(target_region, ids, now=now)

    def relay_inbox_once(self, limit=50):
        """Moves outbound durable inbox rows from answering agents into coordinator SQLite,
        then delivers queued rows to reachable target regions without waking asleep ones."""
        regions = self.regions()
        moved = 0
        # 1. Collect outbound messages from each reachable agent in ONE call per source (O(N), not O(N^2)).
        for source, (url, token) in regions.items():
            try:
                answer = call(url, token, '/inbox/drain', {'exclude_target': source, 'limit': limit}, timeout=2)
            except (OSError, ValueError, http.client.HTTPException):
                continue  # Asleep/unreachable source: move on immediately.
            result = answer.get('result') if isinstance(answer, dict) and answer.get('ok') else None
            messages = result.get('messages') if isinstance(result, dict) else None
            if not isinstance(messages, list) or not messages:
                continue
            acked_by_target = {}
            for msg in messages:
                if not isinstance(msg, dict) or not isinstance(msg.get('id'), int):
                    continue
                target = msg.get('target_region')
                if not target or target == source or target not in regions:
                    continue
                try:
                    payload = msg['payload_json'] if isinstance(msg.get('payload_json'), str) else msg.get('payload', {})
                    self.inbox.send(
                        target,
                        msg.get('sender_region') or source,
                        msg.get('kind') or 'relay-notice',
                        payload,
                    )
                    acked_by_target.setdefault(target, []).append(msg['id'])
                    moved += 1
                except ValueError:
                    continue
            for target, acked_ids in acked_by_target.items():
                try:
                    call(url, token, '/inbox/ack', {'target_region': target, 'ids': acked_ids}, timeout=2)
                except (OSError, ValueError, http.client.HTTPException):
                    break  # Source went down; stop hitting it on this pass.
        # 2. Deliver durable messages to reachable targets; asleep/unreachable targets keep rows in SQLite.
        delivered = 0
        for target in self.inbox.pending_targets():
            endpoint = regions.get(target)
            if not endpoint:
                continue
            url, token = endpoint
            pending = self.inbox.drain(target, limit=limit)
            if not pending:
                continue
            delivered_ids = []
            for msg in pending:
                try:
                    sent = call(url, token, '/inbox/send', {
                        'target_region': target,
                        'sender_region': msg['sender_region'],
                        'kind': msg['kind'],
                        'payload_json': msg['payload_json'],
                    }, timeout=2)
                except (OSError, ValueError, http.client.HTTPException):
                    break  # Target is asleep or unreachable; keep remaining rows durable.
                if isinstance(sent, dict) and sent.get('ok'):
                    delivered_ids.append(msg['id'])
                else:
                    break
            if delivered_ids:
                self.inbox.ack(target, delivered_ids)
                delivered += len(delivered_ids)
        return moved + delivered

    def records_once(self, now=None):
        """Collect queued player records from every agent, store them, then
        acknowledge them and rewrite the shared-records files. Records do not
        depend on the home ledger's recovery state: they hold no custody.
        Returns the number of records stored."""
        stored = 0
        for name, (url, token) in self.regions().items():
            # A world drops a record it sent once its region's pull time is
            # later than the send, so the pull time is taken before the read.
            pulled = int(time.time() if now is None else now)
            try:
                answer = call(url, token, '/records/outbox', timeout=2)
            except (OSError, ValueError):
                continue  # down: its records wait in its own store
            result = answer.get('result') if answer.get('ok') else None
            if type(result) is not dict:
                continue  # an agent too old for /records/outbox
            self.db.execute('BEGIN IMMEDIATE')
            try:
                ids, changed = player_records.store_records(self.db, name, result.get('records'), pulled)
                self.db.execute('COMMIT')
            except Exception:
                self.db.execute('ROLLBACK')
                raise
            stored += len(ids)
            self.records.dirty |= changed
            if any(isinstance(r, dict) and r.get('kind') == 'connection' for r in result.get('records') or []):
                self.records.connections_dirty = True
            if ids:
                try:
                    call(url, token, '/records/ack', {'ids': ids}, timeout=2)
                except (OSError, ValueError):
                    pass  # sent again next pass; storing it twice changes nothing
        self.records.write(now)
        self.karma.write(now, self.records.hours)
        return stored

    def vehicle_lock_reservations(self):
        # Poll existing enrolled agents. Only host config supplies addresses.
        if not self.db.execute("SELECT 1 FROM ledger WHERE key='vehicle_lock_imported' AND value=?",
                               (self._ledger('epoch'),)).fetchone() or self._ledger('recovery') != 'ready':
            return
        regions = self.regions()

        def poll_lock_requests(item):
            source, address = item
            try:
                answer = call(*address, '/vehicle-lock/requests')
                return source, address, (answer.get('result') or {}).get('requests', [])
            except (OSError, ValueError, http.client.HTTPException):
                return source, address, []

        for source, address, requests in self._map_peers(poll_lock_requests, regions.items()):
            for item in requests:
                try:
                    record = item['record']
                    if record.get('source') != source:
                        continue
                    if item['state'] == 'cancelled':
                        if not self.vehicle_lock_relay.cancel_record(record):
                            continue
                        state = 'retired'
                    else:
                        destination = regions.get(record.get('destination'))
                        if not destination:
                            state = 'refused'
                        else:
                            staged = call(*destination, '/vehicle-lock/stage', record)
                            state = 'ready' if staged.get('ok') and staged['result'].get('staged') else 'refused'
                            if state == 'ready':
                                try:
                                    self.vehicle_lock_relay.prepare_record(record)
                                except ValueError:
                                    # Do not prepare a competing reservation before it is retired.
                                    continue
                    call(*address, '/vehicle-lock/reply', {'record': record, 'decision': state})
                except (OSError, KeyError, TypeError, ValueError):
                    continue  # A reply that did not arrive can safely be retried.

    RELAY_ERRORS_MAX = 5 << 20

    def relay_error(self, region, envelope, error, held=False):
        """Keep a relay failure for the stuck report (T9): stderr plus one line
        in relay-errors.jsonl beside the coordinator store (rotated at 5 MB)."""
        print('relay pass failed for %s: %s' % (region, error), file=sys.stderr)
        line = {'ts': int(time.time()), 'region': region, 'error': str(error),
                'kind': type(error).__name__ if isinstance(error, BaseException) else 'refused'}
        if held:
            line['held'] = True
        if envelope:
            line.update({k: envelope.get(k) for k in ('step', 'sender', 'transfer_id', 'seq')})
        try:
            path = self.relay_errors_path
            if os.path.exists(path) and os.path.getsize(path) > self.RELAY_ERRORS_MAX:
                os.replace(path, path + '.1')
            with open(path, 'a', encoding='utf-8') as f:
                f.write(json.dumps(line, sort_keys=True) + '\n')
        except OSError:
            pass  # the log is advisory; the relay carries on

    def relay_envelope_via_mesh(
        self,
        envelope,
        *,
        recipient_url=None,
        recipient_token=None,
        tunnel_port=None,
        mesh_peer_id=None,
        transport=None,
        state_dir=None,
        timeout=DEFAULT_MESH_TIMEOUT_S,
    ):
        """Relay one confirmed envelope via R6 loopback tunnel HTTP or RM01 transfer.envelope."""
        recipient = envelope.get('recipient') if isinstance(envelope, dict) else None
        region_entry = self.regions().get(recipient) if isinstance(recipient, str) else None
        mesh_meta = self.region_mesh().get(recipient, {}) if isinstance(recipient, str) else {}
        if recipient_url is None and region_entry is not None:
            recipient_url = region_entry[0]
        if recipient_token is None and region_entry is not None:
            recipient_token = region_entry[1]
        if tunnel_port is None:
            tunnel_port = mesh_meta.get('tunnel_port')
        if mesh_peer_id is None:
            mesh_peer_id = mesh_meta.get('mesh_peer_id')
        if transport is None:
            transport = mesh_meta.get('transport') or 'auto'
        effective_state_dir = state_dir if state_dir is not None else self.mesh_state_dir
        result = relay_envelope_via_mesh(
            self.group,
            envelope,
            recipient_url=recipient_url,
            recipient_token=recipient_token,
            tunnel_port=tunnel_port,
            mesh_peer_id=mesh_peer_id,
            transport=transport,
            state_dir=effective_state_dir,
            timeout=timeout,
            _channel_fences=self._channel_fences,
            _held_regions=self._held_regions,
        )
        if not result.get('ok'):
            self.relay_error(recipient, envelope, result.get('error'), held=bool(result.get('held')))
        return result

    def _relay_reply(self, reply, url, token, sender_meta, *, transport=None, state_dir=None, timeout=None):
        sender_transport = sender_meta.get('transport') or (
            'auto' if (sender_meta.get('tunnel_port') is not None or sender_meta.get('mesh_peer_id') is not None)
            else ('http' if transport == 'http' else None)
        )
        if transport == 'rm01' and sender_meta.get('mesh_peer_id') is None:
            sender_transport = 'http'
        elif transport is not None and sender_meta.get('mesh_peer_id') is not None:
            sender_transport = transport
        try:
            if sender_transport is not None and (
                sender_meta.get('tunnel_port') is not None
                or sender_meta.get('mesh_peer_id') is not None
                or sender_meta.get('transport') is not None
            ):
                self.relay_envelope_via_mesh(
                    reply,
                    recipient_url=url,
                    recipient_token=token,
                    tunnel_port=sender_meta.get('tunnel_port'),
                    mesh_peer_id=sender_meta.get('mesh_peer_id'),
                    transport=sender_transport,
                    state_dir=state_dir,
                    timeout=timeout if timeout is not None else DEFAULT_MESH_TIMEOUT_S,
                )
            else:
                call(url, token, '/receive', {'envelope': reply})
        except (OSError, ValueError):
            pass  # the sender's agent went down meanwhile; this pass carries on

    def relay_once(self, transport=None, state_dir=None, timeout=None):
        """Deliver every outbox envelope once. Returns the number delivered.
        An agent that is down (restarting, say) only holds up its own envelopes
        and those sent to it: they wait in the durable outboxes for the next pass."""
        if transport is not None:
            _validate_transport(transport)
        if timeout is not None:
            timeout = _validate_timeout(timeout)
        self.vehicle_lock_reservations()
        regions = self.regions()
        mesh_map = self.region_mesh()
        delivered = 0
        for name, (url, token) in regions.items():
            sender_meta = mesh_map.get(name, {})
            outbox_url = _tunnel_http_url(sender_meta['tunnel_port']) if sender_meta.get('tunnel_port') is not None else url
            try:
                if timeout is None:
                    answer = call(outbox_url, token, '/outbox')
                else:
                    answer = call(outbox_url, token, '/outbox', timeout=timeout)
            except (OSError, ValueError) as e:
                self.relay_error(name, None, e)
                continue
            if answer.get('held') is True:
                err = answer.get('error') or 'region held'
                self._held_regions[name] = str(err)[:200]
                self.relay_error(name, None, err, held=True)
                continue
            if answer.get('ok') is True:
                self._held_regions.pop(name, None)
            for envelope in (answer.get('result') or {}).get('envelopes', []):
                recipient = envelope.get('recipient')
                target = regions.get(recipient)
                if target is None or envelope.get('group') != self.group:
                    continue
                if envelope.get('sender') != name:
                    continue
                if ('confirmed' in envelope and envelope['confirmed'] is not True) or (
                    'save_complete' in envelope and envelope['save_complete'] is not True
                ) or ('effect_state' in envelope and envelope['effect_state'] not in ('confirmed', 'journaled')):
                    self.relay_error(recipient, envelope, 'refusing to relay unconfirmed transfer envelope')
                    continue
                try:
                    is_train = self.train_envelope(name, envelope)
                    lock_record = None
                    if not is_train and self.vehicle_lock_relay.check_envelope(name, envelope):
                        lock_record = self.vehicle_lock_relay.forwarded_record(envelope['transfer_id'])
                except ValueError:
                    continue  # unresolved custody stays in the durable outbox
                forwarded = dict(envelope)
                if lock_record and envelope['step'] in ('ESCROW', 'COMMIT', 'ABORT'):
                    forwarded['vehicle_lock'] = lock_record
                if is_train:
                    forwarded['train_custody_epoch'] = self._ledger('epoch')
                target_meta = mesh_map.get(recipient, {})
                use_mesh = (
                    transport is not None
                    or target_meta.get('tunnel_port') is not None
                    or target_meta.get('mesh_peer_id') is not None
                    or target_meta.get('transport') is not None
                )
                if use_mesh:
                    effective_transport = transport or target_meta.get('transport') or 'auto'
                    try:
                        result = self.relay_envelope_via_mesh(
                            forwarded,
                            recipient_url=target[0],
                            recipient_token=target[1],
                            tunnel_port=target_meta.get('tunnel_port'),
                            mesh_peer_id=target_meta.get('mesh_peer_id'),
                            transport=effective_transport,
                            state_dir=state_dir,
                            timeout=timeout if timeout is not None else DEFAULT_MESH_TIMEOUT_S,
                        )
                    except (OSError, ValueError) as e:
                        self.relay_error(recipient, envelope, e)
                        continue
                    if result.get('ok'):
                        delivered += 1
                        reply = (result.get('result') or {}).get('reply')
                        if reply:
                            self._relay_reply(
                                reply,
                                url,
                                token,
                                sender_meta,
                                transport=transport,
                                state_dir=state_dir,
                                timeout=timeout,
                            )
                    continue
                try:
                    if timeout is None:
                        result = call(target[0], target[1], '/receive', {'envelope': forwarded})
                    else:
                        result = call(target[0], target[1], '/receive', {'envelope': forwarded}, timeout=timeout)
                except (OSError, ValueError) as e:
                    self.relay_error(recipient, envelope, e)
                    continue
                if not result.get('ok'):
                    is_held = result.get('held') is True
                    if is_held:
                        self._held_regions[recipient] = str(result.get('error') or 'held')[:200]
                    self.relay_error(recipient, envelope, result.get('error'), held=is_held)
                if result.get('ok'):
                    self._held_regions.pop(recipient, None)
                    delivered += 1
                    reply = result['result'].get('reply')
                    if reply:
                        self._relay_reply(
                            reply,
                            url,
                            token,
                            sender_meta,
                            transport=transport,
                            state_dir=state_dir,
                            timeout=timeout,
                        )
        return delivered

    def relay_until_quiet(self, max_rounds=6, transport=None, state_dir=None, timeout=None):
        """Advance multi-hop custody transfers (ESCROW -> PREPARE -> COMMIT and
        IMPORTED -> FINALIZE -> ACK) to quiescence in a single coordinator pass."""
        total = 0
        for _ in range(max(1, int(max_rounds))):
            moved = self.relay_once(transport=transport, state_dir=state_dir, timeout=timeout)
            total += moved
            if moved <= 0:
                break
        return total


def _xy(parser, text):
    try:
        x, y = (int(v) for v in text.split(','))
    except ValueError:
        parser.error('a tile is X,Y, got %r' % text)
    if not tile_valid(x, y):
        parser.error('tile %r is off the chart' % text)
    return x, y


def chart_cli(parser, chart, args):
    """The --chart options: inspect and adjust the world chart on the host."""
    if args.chart_pin:
        region, _, at = args.chart_pin.partition('=')
        if not chart.pin(region, *_xy(parser, at)):
            parser.error('cannot pin %r: the tile holds a template or another land' % args.chart_pin)
    if args.chart_reveal:
        owner, _, at = args.chart_reveal.partition('=')
        if not owner_valid(owner):
            parser.error('an owner is admin, faction:NAME or crew:CKEY')
        rolled = chart.reveal(owner, *_xy(parser, at))
        print('charted %d new land(s)' % len(rolled))
    if args.chart_reroll:
        if chart.reroll(*_xy(parser, args.chart_reroll), by='host') is None:
            parser.error('only a charted tile with no world can be rerolled')
    if args.chart is not None:
        owner = args.chart or None
        if owner is not None and not owner_valid(owner):
            parser.error('an owner is admin, faction:NAME or crew:CKEY')
        if args.chart_json:
            print(json.dumps(chart.snapshot(owner), sort_keys=True))
        else:
            print('\n'.join(chart.text_rows(owner)))


class CoordinatorReadView(CoordinatorQueries):
    """Worker-thread view of committed authority. Never initialize or write it."""

    def __init__(self, path, group, start_region):
        self.group, self.start_region = group, start_region
        self.db = sqlite3.connect(Path(path).resolve().as_uri() + '?mode=ro',
                                  uri=True, isolation_level=None, timeout=0.2)


class CoordinatorCustodyView(CoordinatorQueries):
    """The inactive-job worker opens the existing database and changes only grants."""

    def __init__(self, path, group, start_region):
        self.group, self.start_region = group, start_region
        self.db = sqlite3.connect(Path(path).resolve().as_uri() + '?mode=rw',
                                  uri=True, isolation_level=None, timeout=0.2,
                                  check_same_thread=False)


def start_read_lane(path, coordinator, stop, interval, gateway, custody=False, dispatch=False):
    group, start_region = coordinator.group, coordinator.start_region
    name = 'inactive-dispatch' if dispatch else ('inactive-custody' if custody else ('gateway' if gateway else 'radio'))

    def loop(poll):
        while not stop.is_set():
            try:
                poll()
            except (sqlite3.Error, OSError, ValueError) as error:
                print('%s pass failed: %s' % (name, error), file=sys.stderr)
            stop.wait(interval)

    def work():
        # Retry opening the reader independently rather than losing the
        # service for the writer's lifetime on a transient open failure.
        while not stop.is_set():
            try:
                view = CoordinatorReadView(path, group, start_region)
                break
            except (sqlite3.Error, OSError, ValueError) as error:
                print('%s lane could not open: %s' % (name, error), file=sys.stderr)
                stop.wait(interval)
        else:
            return
        peer_backoff = _PeerBackoff()
        try:
            if custody or dispatch:
                # Reuse one CoordinatorCustodyView per worker thread instead of opening
                # and closing fresh SQLite connections on every peer poll.
                worker_local = threading.local()
                readers_lock = threading.Lock()
                open_readers = []

                def get_reader():
                    reader = getattr(worker_local, 'reader', None)
                    if reader is None:
                        reader = CoordinatorCustodyView(path, group, start_region)
                        worker_local.reader = reader
                        with readers_lock:
                            open_readers.append(reader)
                    return reader

                def check_peer(peer):
                    origin, endpoint = peer
                    reader = get_reader()
                    try:
                        poll = reader.inactive_dispatch_once if dispatch else reader.inactive_custody_once
                        return poll(origin, endpoint, peer_backoff=peer_backoff)
                    finally:
                        if reader.db.in_transaction:
                            reader.db.execute('ROLLBACK')

                try:
                    with ThreadPoolExecutor(max_workers=12, thread_name_prefix=name) as peers:
                        loop(lambda: list(peers.map(check_peer, view.regions().items())))
                finally:
                    for reader in open_readers:
                        reader.close()
            elif gateway:
                loop(lambda: view.lobby_once(gateway))
            else:
                # One bounded pool, not a new set of threads each tick. Never
                # queue a second sweep before the current one finishes.
                with ThreadPoolExecutor(max_workers=12, thread_name_prefix='region-radio') as peers:
                    loop(lambda: view.relay_radio_once(peers, peer_backoff=peer_backoff))
        finally:
            view.close()

    worker = threading.Thread(target=work, name='coordinator-' + name)
    worker.start()
    return worker


def run_ledger_pass(coordinator, transport=None):
    continuous = bool(getattr(coordinator, '_continuous', False))
    try:
        if continuous:
            if transport is None:
                coordinator.relay_until_quiet()
            else:
                coordinator.relay_until_quiet(transport=transport)
        else:
            if transport is None:
                coordinator.relay_once()
            else:
                coordinator.relay_once(transport=transport)
    except (OSError, ValueError) as e:
        # An agent is down or answered garbage: its outbox waits for the next pass.
        print('relay pass failed: %s' % e, file=sys.stderr)
    # Durable cross-region gameplay actions (orbital_actions.py).
    coordinator.relay_gameplay_once()
    # Homes are decided even when one agent's outbox is unreachable:
    # homes_once skips agents that are down by itself.
    try:
        coordinator.homes_once()
        status = coordinator.recovery_status()
        if status['state'] != 'ready':
            print('Home authority held (%s, roster %s): no answering agent proves this database\'s epoch. '
                  'It lifts once a running agent holds it; otherwise '
                  'restore the original coordinator database. --bootstrap-new-group is only for '
                  'a genuinely new, clean group.' % (status['state'], ', '.join(status['roster']) or 'empty'),
                  file=sys.stderr)
    except (OSError, ValueError) as e:
        print('home pass failed: %s' % e, file=sys.stderr)
    now = time.monotonic()
    run_slow = True
    if continuous:
        next_slow = getattr(coordinator, '_next_slow_ledger_at', 0.0)
        if now < next_slow:
            run_slow = False
        else:
            coordinator._next_slow_ledger_at = now + 1.0
    if run_slow:
        try:
            coordinator.records_once()
        except (OSError, ValueError, sqlite3.Error) as e:
            print('player records pass failed: %s' % e, file=sys.stderr)
        try:
            coordinator.relay_inbox_once()
        except (OSError, ValueError, sqlite3.Error) as e:
            print('durable inbox pass failed: %s' % e, file=sys.stderr)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--db', required=True)
    parser.add_argument('--group', required=True)
    parser.add_argument('--region', action='append', default=[], metavar='NAME=URL=TOKEN_FILE',
                        help='enroll a loopback agent; repeatable')
    parser.add_argument('--region-mesh', action='append', default=[], metavar='NAME=TUNNEL_PORT=PEER_ID[=TRANSPORT]',
                        help='optional cross-host R6 loopback tunnel_port and/or RM01 mesh_peer_id per enrolled region')
    parser.add_argument('--transport', choices=VALID_TRANSPORTS,
                        help='optional cross-host relay transport override (http, rm01, or auto)')
    parser.add_argument('--mesh-state-dir', help='optional state directory holding loopback RM01 ipc.json and ipc-token')
    parser.add_argument('--mainland', help="the group's main region: era source and land-stage reference")
    parser.add_argument('--start-region', help='region where new characters start, and fallen ones with no bed '
                        'keeping their home (default: the mainland)')
    parser.add_argument('--lobby-gateway', help='enrolled non-playable gateway agent with read-only route lookups')
    parser.add_argument('--interval', type=float, default=0.25, help='seconds between relay passes')
    parser.add_argument('--radio-interval', type=float, default=0.25, help='seconds between radio passes')
    parser.add_argument('--bootstrap-new-group', action='store_true',
                        help='explicitly assert a new group with no previous peers, epochs or custody; never use for recovery')
    parser.add_argument('--records-dir', help='where the shared player record files go (default: shared-records beside --db)')
    parser.add_argument('--activity-db', help='the host player activity database (default: player-activity.sqlite beside --db)')
    parser.add_argument('--once', action='store_true', help='relay one pass and exit')
    parser.add_argument('--lands', action='store_true', help='print every land\'s stage as JSON and exit')
    parser.add_argument('--set-land', metavar='REGION=STAGE[,paused]',
                        help='set one land\'s stage (%s), optionally paused, and exit' % ', '.join(LAND_STAGES))
    parser.add_argument('--chart', nargs='?', const='', metavar='OWNER',
                        help='print the world chart (everything, or what OWNER has seen) and exit')
    parser.add_argument('--chart-json', action='store_true', help='with --chart, print JSON instead of text')
    parser.add_argument('--chart-reveal', metavar='OWNER=X,Y', help='chart the tiles round X,Y for OWNER and exit')
    parser.add_argument('--chart-reroll', metavar='X,Y', help='give a charted tile a new template and exit')
    parser.add_argument('--chart-pin', metavar='REGION=X,Y', help='put a mainland region on a fixed tile and exit')
    parser.add_argument('--slots', default='', metavar='A,B,...',
                        help="the group's EXPEDITION regions, which ships' courses may open lands in")
    parser.add_argument('--expeditions', metavar='DIR', help='where the host keeps its expedition slots (<group root>/expeditions)')
    parser.add_argument('--import-frozen-vehicle-locks', metavar='DIR',
                        help='offline only: import frozen, verified lock checkpoints for every enrolled region and exit')
    parser.add_argument('--vehicle-lock-checkpoint-epoch', metavar='EPOCH',
                        help='explicit coordinator epoch for --import-frozen-vehicle-locks')
    args = parser.parse_args(argv)
    if bool(args.import_frozen_vehicle_locks) != bool(args.vehicle_lock_checkpoint_epoch):
        parser.error('vehicle lock migration requires both checkpoint directory and epoch')
    if args.import_frozen_vehicle_locks and (args.region or args.region_mesh or args.bootstrap_new_group or args.once
            or args.lands or args.set_land or args.chart is not None or args.chart_reveal or args.chart_reroll
            or args.chart_pin):
        parser.error('offline vehicle lock migration cannot enroll, bootstrap, relay or change lands')
    if args.import_frozen_vehicle_locks and not os.path.isfile(args.db):
        parser.error('offline vehicle lock migration needs the existing coordinator database')
    enrollments = []
    for item in args.region:
        parts = item.split('=', 2)
        if len(parts) != 3 or not all(parts):
            parser.error('--region takes NAME=URL=TOKEN_FILE, got %r' % item)
        with open(parts[2], encoding='utf-8') as f:
            enrollments.append((parts[0], parts[1], f.read().strip()))
    mesh_configs = []
    for item in args.region_mesh:
        parts = item.split('=')
        if len(parts) not in (3, 4) or not parts[0]:
            parser.error('--region-mesh takes NAME=TUNNEL_PORT=PEER_ID[=TRANSPORT], got %r' % item)
        raw_port = parts[1].strip()
        tunnel_port = None
        if raw_port:
            try:
                tunnel_port = _validate_port(int(raw_port), 'tunnel_port')
            except ValueError:
                parser.error('invalid tunnel_port in --region-mesh: %r' % item)
        mesh_peer_id = parts[2].strip() or None
        mesh_transport = parts[3].strip() if len(parts) == 4 and parts[3].strip() else None
        mesh_configs.append((parts[0].strip(), tunnel_port, mesh_peer_id, mesh_transport))
    if args.lobby_gateway and (args.lobby_gateway not in {region for region, _, _ in enrollments} or
                               args.lobby_gateway in (args.mainland, args.start_region)):
        parser.error('--lobby-gateway must name an enrolled non-playable region')
    coordinator = Coordinator(args.db, args.group, args.mainland, args.bootstrap_new_group,
                              [s for s in args.slots.split(',') if s], args.expeditions, args.start_region,
                              args.records_dir, args.activity_db, mesh_state_dir=args.mesh_state_dir)
    if args.import_frozen_vehicle_locks:
        from tools.transfer_storage.vehicle_lock_checkpoint import read_lock_roster
        try:
            roster = read_lock_roster(args.import_frozen_vehicle_locks, coordinator.regions())
            count = coordinator.import_verified_vehicle_locks(args.vehicle_lock_checkpoint_epoch, roster)
            print(f'Imported {count} vehicle lock records from frozen checkpoints.')
            return
        except (OSError, ValueError) as error:
            parser.error(str(error))
        finally:
            coordinator.close()
    if args.chart is not None or args.chart_reveal or args.chart_reroll or args.chart_pin:
        try:
            chart_cli(parser, coordinator.chart, args)
            return
        finally:
            coordinator.close()
    if args.lands or args.set_land:
        try:
            if args.set_land:
                region, _, rest = args.set_land.partition('=')
                stage, _, flag = rest.partition(',')
                if flag not in ('', 'paused') or not coordinator.set_land(region, stage.upper(), flag == 'paused'):
                    parser.error('cannot set %r: name an enrolled land other than the mainland and one of %s'
                                 % (args.set_land, ', '.join(LAND_STAGES)))
            print(json.dumps(coordinator.lands(), sort_keys=True))
            return
        finally:
            coordinator.close()
    try:
        for name, url, token in enrollments:
            coordinator.enroll(name, url, token)
        for name, tunnel_port, mesh_peer_id, mesh_transport in mesh_configs:
            coordinator.configure_mesh(name, tunnel_port=tunnel_port, mesh_peer_id=mesh_peer_id, transport=mesh_transport)
        if args.once:
            if args.transport is None:
                run_ledger_pass(coordinator)
            else:
                run_ledger_pass(coordinator, transport=args.transport)
            coordinator.relay_radio_once()
            if args.lobby_gateway:
                coordinator.lobby_once(args.lobby_gateway)
            for region, endpoint in coordinator.regions().items():
                coordinator.inactive_custody_once(region, endpoint)
                coordinator.inactive_dispatch_once(region, endpoint)
            return

        coordinator._continuous = True
        radio_interval = max(0.1, min(args.radio_interval, args.interval))
        stop = threading.Event()
        lanes = []
        try:
            lanes.append(start_read_lane(args.db, coordinator, stop, radio_interval, None))
            lanes.append(start_read_lane(args.db, coordinator, stop, max(0.5, radio_interval), None, custody=True))
            lanes.append(start_read_lane(args.db, coordinator, stop, max(0.5, radio_interval), None, dispatch=True))
            if args.lobby_gateway:
                lanes.append(start_read_lane(args.db, coordinator, stop, radio_interval, args.lobby_gateway))
            while not stop.is_set():
                started = time.monotonic()
                if args.transport is None:
                    run_ledger_pass(coordinator)
                else:
                    run_ledger_pass(coordinator, transport=args.transport)
                stop.wait(max(0.05, args.interval - (time.monotonic() - started)))
        finally:
            stop.set()
            for lane in lanes:
                lane.join()
    finally:
        coordinator.close()


if __name__ == '__main__':
    main()
