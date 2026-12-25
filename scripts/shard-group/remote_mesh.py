"""Loopback RM01 IPC client and cross-host read-only aggregation helpers (C8).

Connects only to 127.0.0.1 using the local rigmesh node's ipc.json + ipc-token
(schema rigmesh.ipc.v1). Remote invocations are strictly limited to the observe
allowlist (status, diagnose, check-update) and read-only metrics (bsm.metrics);
mutating verbs (heal, kill, unlock, force-unlock) are never dispatched remotely.
"""
from __future__ import annotations

import concurrent.futures
import json
import math
import os
from pathlib import Path
import re
import socket
import struct

IPC_SCHEMA = 'rigmesh.ipc.v1'
RM01_MAGIC = b'RM01'
MAX_HEADER_BYTES = 262_144
MAX_PAYLOAD_BYTES = 16_777_216
MAX_INFO_BYTES = 4096
TOKEN_RE = re.compile(r'^[0-9a-f]{64}$')
PEER_ID_RE = re.compile(r'^[A-Za-z0-9._-]{1,64}$')
SCHEMA_RE = re.compile(r'^[a-z0-9._-]{1,64}$')
OS_ENV_RE = re.compile(r'^[a-z0-9._-]{1,32}$')
ALLOWED_OBSERVE_VERBS = frozenset({'status', 'diagnose', 'check-update'})
METRICS_KEYS = ('schema', 'logical_cores', 'free_memory_mb', 'total_memory_mb', 'free_disk_mb', 'os_env', 'provenance')


def default_state_dir(env=None):
    source = os.environ if env is None else env
    override = source.get('CIV13_MESH_STATE_DIR')
    if isinstance(override, str) and override.strip():
        return Path(override.strip())
    local_app = source.get('LOCALAPPDATA')
    if isinstance(local_app, str) and local_app.strip():
        return Path(local_app.strip()) / 'Civ13' / 'mesh'
    return Path.home() / '.local' / 'share' / 'Civ13' / 'mesh'


def read_ipc_info(state_dir=None):
    """Read and validate (host, port, token) from ipc.json and ipc-token in state_dir."""
    folder = Path(state_dir) if state_dir is not None else default_state_dir()
    info_path = folder / 'ipc.json'
    if info_path.is_symlink() or not info_path.is_file():
        raise RuntimeError('mesh node ipc.json not found in %s' % folder)
    if info_path.stat().st_size > MAX_INFO_BYTES:
        raise RuntimeError('mesh node ipc.json exceeds size limit')
    info = json.loads(info_path.read_text(encoding='utf-8'))
    if not isinstance(info, dict):
        raise RuntimeError('mesh node ipc.json must be an object')
    if info.get('schema') != IPC_SCHEMA:
        raise RuntimeError('mesh node ipc.json has unexpected schema')
    if info.get('host') != '127.0.0.1':
        raise RuntimeError('mesh node ipc.json must specify 127.0.0.1')
    token_name = info.get('token_file')
    if token_name != 'ipc-token':
        raise RuntimeError('mesh node ipc.json names unexpected token file')
    port = info.get('port')
    if type(port) is not int or not (1 <= port <= 65535):
        raise RuntimeError('mesh node ipc.json has invalid port')
    token_path = folder / token_name
    if token_path.is_symlink() or not token_path.is_file():
        raise RuntimeError('mesh node ipc-token not found')
    if token_path.stat().st_size > 256:
        raise RuntimeError('mesh node ipc-token exceeds size limit')
    token = token_path.read_text(encoding='utf-8').strip()
    if not TOKEN_RE.fullmatch(token):
        raise RuntimeError('mesh node ipc-token is malformed')
    return ('127.0.0.1', port, token)


def _recv_exact(sock, count):
    chunks = []
    remaining = count
    while remaining > 0:
        piece = sock.recv(min(65536, remaining))
        if not piece:
            raise RuntimeError('mesh node closed connection before replying')
        chunks.append(piece)
        remaining -= len(piece)
    return b''.join(chunks)


def rm01_encode(header, payload=b''):
    head = json.dumps(header, separators=(',', ':')).encode('utf-8')
    if not (1 <= len(head) <= MAX_HEADER_BYTES):
        raise ValueError('RM01 header length out of bounds')
    if len(payload) > MAX_PAYLOAD_BYTES:
        raise ValueError('RM01 payload length out of bounds')
    return RM01_MAGIC + struct.pack('>II', len(head), len(payload)) + head + payload


def rm01_request(host, port, token, op, fields=None, timeout=15):
    """Send one RM01 request to loopback 127.0.0.1 and return decoded (header, payload)."""
    if host != '127.0.0.1':
        raise RuntimeError('RM01 IPC only permits 127.0.0.1')
    header = {}
    if isinstance(fields, dict):
        for key, value in fields.items():
            if key not in ('op', 'token'):
                header[key] = value
    header['op'] = op
    header['token'] = token
    frame = rm01_encode(header)
    with socket.create_connection((host, port), timeout=timeout) as sock:
        sock.settimeout(timeout)
        sock.sendall(frame)
        prefix = _recv_exact(sock, 12)
        if prefix[:4] != RM01_MAGIC:
            raise RuntimeError('RM01 frame magic mismatch')
        header_len, payload_len = struct.unpack('>II', prefix[4:12])
        if not (1 <= header_len <= MAX_HEADER_BYTES):
            raise RuntimeError('RM01 reply header length out of bounds')
        if payload_len > MAX_PAYLOAD_BYTES:
            raise RuntimeError('RM01 reply payload length out of bounds')
        head_bytes = _recv_exact(sock, header_len)
        payload = _recv_exact(sock, payload_len) if payload_len else b''
    parsed = json.loads(head_bytes.decode('utf-8'))
    if parsed == []:
        parsed = {}
    if not isinstance(parsed, dict):
        raise RuntimeError('RM01 reply header must be a JSON object')
    return parsed, payload


def _parse_control_line(text):
    if not isinstance(text, str):
        return None
    for line in reversed(text.splitlines()):
        stripped = line.strip()
        if stripped.startswith('{'):
            try:
                value = json.loads(stripped)
            except ValueError:
                continue
            if isinstance(value, dict):
                return value
    return None


def invoke_shard_group(group, host_id, args, region=None, state_dir=None, timeout=15, send=None):
    """Invoke a read-only shard_group verb on a remote host via bsm.invoke."""
    if not isinstance(args, (list, tuple)) or not args:
        raise RuntimeError('remote invoke requires non-empty args')
    verb = args[0]
    if verb not in ALLOWED_OBSERVE_VERBS:
        raise RuntimeError('verb %r is not allowed for remote mesh aggregation' % (verb,))
    hosts_map = group.get('hosts') or {}
    entry = hosts_map.get(host_id) if isinstance(hosts_map, dict) else None
    peer_id = entry.get('peer_id') if isinstance(entry, dict) else None
    if not isinstance(peer_id, str) or not peer_id:
        raise RuntimeError('host %s has no peer_id configured' % host_id)
    fields = {
        'peer': peer_id,
        'host': host_id,
        'group': group['group'],
        'script': 'shard_group',
        'args': list(args),
        'timeout_ms': int(max(1000, timeout * 1000)),
    }
    if region is not None:
        fields['region'] = region
    if send is None:
        host, port, token = read_ipc_info(state_dir)
        header, payload = rm01_request(host, port, token, 'bsm.invoke', fields, timeout=timeout)
    else:
        reply = send('bsm.invoke', fields, timeout=timeout)
        if isinstance(reply, tuple) and len(reply) == 2:
            header, payload = reply
        else:
            header, payload = reply, b''
    if not isinstance(header, dict) or header.get('ok') is not True:
        reason = header.get('error') if isinstance(header, dict) else None
        raise RuntimeError(str(reason or 'remote mesh invoke failed')[:200])
    exit_code = header.get('exit')
    if type(exit_code) is int and exit_code != 0:
        err = header.get('stderr') or header.get('error') or ('exit %d' % exit_code)
        raise RuntimeError(str(err)[:200])
    for key in ('control_line', 'stdout', 'output', 'result'):
        val = header.get(key)
        if isinstance(val, dict):
            return val
        if isinstance(val, str):
            parsed = _parse_control_line(val)
            if parsed is not None:
                return parsed
    if payload:
        parsed = _parse_control_line(payload.decode('utf-8', errors='replace'))
        if parsed is not None:
            return parsed
    raise RuntimeError('remote mesh reply contained no JSON control line')


def _remote_hosts_for(sg, group, only=None):
    if not sg.is_multi_host(group):
        return {}
    me = sg.this_host(group)
    selected = [r for r in group['regions'] if only in (None, r['id'])]
    targets = {}
    for region in selected:
        if sg.is_remote_region(group, region, me):
            owner = sg.region_owner(group, region, me)
            targets.setdefault(owner, []).append(region)
    return targets


def _call_remote(invoke_fn, group, targets, verb, only=None):
    def one(host_id):
        args = [verb] if only is None else [verb, '--region', only]
        try:
            return host_id, invoke_fn(group, host_id, args, region=only), None
        except Exception as error:  # noqa: BLE001 - fail closed per remote host
            return host_id, None, str(error)[:200]

    ordered = sorted(targets)
    if len(ordered) > 1:
        with concurrent.futures.ThreadPoolExecutor(max_workers=min(8, len(ordered))) as pool:
            return list(pool.map(one, ordered))
    return [one(hid) for hid in ordered]


def _group_mismatch(group, payload):
    remote_group = payload.get('group') if isinstance(payload, dict) else None
    expected = group.get('group')
    if remote_group is not None and expected is not None and remote_group != expected:
        return 'remote reply group %r does not match %r' % (remote_group, expected)
    return None


def aggregate_status(sg, group, only=None, view=None, platform=None, observations=None, remote=None):
    """Run local group_status and merge read-only status from remote hosts."""
    kwargs = {'only': only, 'platform': platform, 'observations': observations}
    if view is not None:
        kwargs['view'] = view
    result = sg.group_status(group, **kwargs)
    targets = _remote_hosts_for(sg, group, only)
    if not targets:
        return result
    invoke_fn = remote or invoke_shard_group
    remote_hosts = {}
    report = result.setdefault('regions', {})
    for host_id, payload, err in _call_remote(invoke_fn, group, targets, 'status', only):
        mismatch = _group_mismatch(group, payload)
        if err is not None or mismatch is not None or not isinstance(payload, dict) or payload.get('ok') is False:
            reason = err or mismatch or (payload.get('refused') or payload.get('error') if isinstance(payload, dict) else 'invalid reply')
            remote_hosts[host_id] = {'ok': False, 'error': str(reason)[:200]}
            for region in targets[host_id]:
                report[region['id']] = {
                    'port': region['port'],
                    'state': 'unreachable',
                    'host': host_id,
                    'kind': region['kind'],
                    'name': region['name'],
                    'error': str(reason)[:200],
                }
            continue
        remote_regions = payload.get('regions')
        if not isinstance(remote_regions, dict):
            reason = 'remote status reply missing regions'
            remote_hosts[host_id] = {'ok': False, 'error': reason}
            for region in targets[host_id]:
                report[region['id']] = {
                    'port': region['port'],
                    'state': 'unreachable',
                    'host': host_id,
                    'kind': region['kind'],
                    'name': region['name'],
                    'error': reason,
                }
            continue
        remote_hosts[host_id] = {'ok': True}
        for region in targets[host_id]:
            rid = region['id']
            entry = remote_regions.get(rid)
            if isinstance(entry, dict):
                stamped = dict(entry)
                stamped['host'] = host_id
                report[rid] = stamped
            else:
                report[rid] = {
                    'port': region['port'],
                    'state': 'unreachable',
                    'host': host_id,
                    'kind': region['kind'],
                    'name': region['name'],
                    'error': 'missing from remote host status reply',
                }
    result['remote_hosts'] = remote_hosts
    return result


def aggregate_diagnose(sg, group, only=None, platform=None, per_region=None, stuck=None, versions=None, remote=None):
    """Run local diagnose_group and merge read-only findings from remote hosts."""
    kwargs = {'only': only, 'platform': platform}
    if per_region is not None:
        kwargs['per_region'] = per_region
    if stuck is not None:
        kwargs['stuck'] = stuck
    if versions is not None:
        kwargs['versions'] = versions
    result = sg.diagnose_group(group, **kwargs)
    targets = _remote_hosts_for(sg, group, only)
    if not targets:
        return result
    invoke_fn = remote or invoke_shard_group
    me = sg.this_host(group)
    findings = []
    seen_l6 = set()
    for item in result.get('findings') or ():
        if isinstance(item, dict):
            stamped = dict(item)
            if me and 'host' not in stamped:
                stamped['host'] = me
            if stamped.get('id') == 'L6':
                key = (stamped.get('host'), (stamped.get('evidence') or {}).get('slot'))
                if key in seen_l6:
                    continue
                seen_l6.add(key)
            findings.append(stamped)
    remote_hosts = {}
    for host_id, payload, err in _call_remote(invoke_fn, group, targets, 'diagnose', only):
        mismatch = _group_mismatch(group, payload)
        if err is not None or mismatch is not None or not isinstance(payload, dict) or payload.get('ok') is False or not isinstance(payload.get('findings'), list):
            reason = err or mismatch or (payload.get('refused') or payload.get('error') if isinstance(payload, dict) else 'invalid diagnose reply')
            remote_hosts[host_id] = {'ok': False, 'error': str(reason)[:200]}
            findings.append({
                'id': 'P17',
                'region': targets[host_id][0]['id'],
                'host': host_id,
                'class': 'bounded_retry',
                'detail': 'remote host %s diagnose failed: %s' % (host_id, str(reason)[:200]),
                'evidence': {'host': host_id, 'players': 'unknown'},
                'heal': None,
                'step': 'Check mesh connectivity and launcher on host %s' % host_id,
            })
            continue
        remote_hosts[host_id] = {'ok': True}
        for item in payload['findings']:
            if not isinstance(item, dict):
                continue
            stamped = dict(item)
            stamped['host'] = host_id
            if stamped.get('id') == 'L6':
                key = (host_id, (stamped.get('evidence') or {}).get('slot'))
                if key in seen_l6:
                    continue
                seen_l6.add(key)
            findings.append(stamped)
    result['findings'] = findings
    result['remote_hosts'] = remote_hosts
    return result


def aggregate_check_update(sg, group, only=None, platform=None, remote=None):
    """Run local group_check_update and merge read-only update checks from remote hosts."""
    targets = _remote_hosts_for(sg, group, only)
    if only is not None and targets:
        result = {'regions': {}}
    else:
        result = sg.group_check_update(group, only=only, platform=platform)
    if not targets:
        return result
    invoke_fn = remote or invoke_shard_group
    regions = dict(result.get('regions') or {})
    remote_hosts = {}
    unreachable = []
    for host_id, payload, err in _call_remote(invoke_fn, group, targets, 'check-update', only):
        mismatch = _group_mismatch(group, payload)
        if err is not None or mismatch is not None or not isinstance(payload, dict) or payload.get('ok') is False or not isinstance(payload.get('regions'), dict):
            reason = err or mismatch or (payload.get('refused') or payload.get('error') if isinstance(payload, dict) else 'invalid check-update reply')
            remote_hosts[host_id] = {'ok': False, 'error': str(reason)[:200]}
            unreachable.append('%s (%s)' % (host_id, str(reason)[:120]))
            continue
        remote_hosts[host_id] = {'ok': True}
        for region in targets[host_id]:
            rid = region['id']
            entry = payload['regions'].get(rid)
            if isinstance(entry, dict):
                stamped = dict(entry)
                stamped['host'] = host_id
                regions[rid] = stamped
            else:
                unreachable.append('%s (missing %s)' % (host_id, rid))
    if regions:
        worst = max(regions.values(), key=lambda answer: (answer.get('behind') or 0, answer.get('reason') != 'up to date'))
        behind = worst.get('behind') or 0
        current = worst.get('current')
        available = worst.get('available')
        reasons = sorted({
            answer['reason'] for answer in regions.values()
            if answer.get('reason') and (answer.get('behind') or (not behind and answer['reason'] != 'up to date'))
        })
    else:
        behind, current, available, reasons = 0, None, None, []
    if unreachable:
        reasons.append('unreachable remote host(s): ' + ', '.join(unreachable))
        can_update = False
    else:
        can_update = bool(behind) and not reasons
    return {
        'component': 'server',
        'current': current,
        'available': available,
        'behind': behind,
        'can_update': can_update,
        'reason': None if behind and not reasons else ('; '.join(reasons) or 'up to date'),
        'regions': regions,
        'remote_hosts': remote_hosts,
    }


def _validate_timeout(timeout):
    if isinstance(timeout, bool) or not isinstance(timeout, (int, float)) or not math.isfinite(timeout) or timeout <= 0:
        raise ValueError('timeout must be a positive finite number')
    return float(timeout)


def _sanitize_positive_int(value):
    return value if type(value) is int and value > 0 else None


def _sanitize_nonneg_float(value):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    if not math.isfinite(value) or value < 0:
        return None
    return float(value)


def _sanitize_token(value, pattern):
    return value if isinstance(value, str) and pattern.fullmatch(value) else None


def _extract_metrics_dict(header, payload):
    if not isinstance(header, dict) or header.get('ok') is not True:
        reason = header.get('error') if isinstance(header, dict) else None
        raise RuntimeError(str(reason or 'mesh metrics request failed')[:200])
    exit_code = header.get('exit')
    if type(exit_code) is int and exit_code != 0:
        err = header.get('stderr') or header.get('error') or ('exit %d' % exit_code)
        raise RuntimeError(str(err)[:200])
    for key in ('metrics', 'host_metrics', 'result'):
        if key in header:
            val = header[key]
            if isinstance(val, dict):
                return val
            raise RuntimeError('mesh metrics reply field %r must be an object' % (key,))
    if 'control_line' in header:
        val = header['control_line']
        if isinstance(val, dict):
            return val
        if isinstance(val, str):
            parsed = _parse_control_line(val)
            if parsed is not None:
                return parsed
        raise RuntimeError('mesh metrics reply control_line is malformed')
    if any(key in header for key in METRICS_KEYS):
        return header
    if payload:
        parsed = _parse_control_line(payload.decode('utf-8', errors='replace'))
        if parsed is not None:
            return parsed
    raise RuntimeError('mesh metrics reply contained no metrics object')


def _sanitize_metrics_payload(raw, peer_id=None):
    schema = _sanitize_token(raw.get('schema'), SCHEMA_RE)
    logical_cores = _sanitize_positive_int(raw.get('logical_cores'))
    free_memory_mb = _sanitize_nonneg_float(raw.get('free_memory_mb'))
    total_memory_mb = _sanitize_nonneg_float(raw.get('total_memory_mb'))
    free_disk_mb = _sanitize_nonneg_float(raw.get('free_disk_mb'))
    os_env = _sanitize_token(raw.get('os_env'), OS_ENV_RE)
    has_measurement = any(
        value is not None for value in (logical_cores, free_memory_mb, total_memory_mb, free_disk_mb)
    )
    raw_provenance = raw.get('provenance')
    if raw_provenance == 'measured' and has_measurement:
        provenance = 'measured'
    elif raw_provenance in ('simulated', 'untested'):
        provenance = raw_provenance
    else:
        provenance = 'unknown'
    return {
        'ok': True,
        'peer_id': peer_id,
        'schema': schema,
        'logical_cores': logical_cores,
        'free_memory_mb': free_memory_mb,
        'total_memory_mb': total_memory_mb,
        'free_disk_mb': free_disk_mb,
        'os_env': os_env,
        'provenance': provenance,
    }


def _unknown_host_metrics(host_id, local, peer_id, error):
    safe_peer = peer_id if isinstance(peer_id, str) and PEER_ID_RE.fullmatch(peer_id) else None
    return {
        'ok': False,
        'host': host_id,
        'local': local,
        'peer_id': safe_peer,
        'schema': None,
        'logical_cores': None,
        'free_memory_mb': None,
        'total_memory_mb': None,
        'free_disk_mb': None,
        'os_env': None,
        'provenance': 'unknown',
        'error': str(error)[:200],
    }


def fetch_peer_metrics(peer_id=None, state_dir=None, timeout=5.0, send=None):
    """Fetch read-only sanitized host headroom metrics over loopback 127.0.0.1 RM01.

    Uses op ``bsm.metrics`` (observe scope only, no mutating verbs or filesystem paths).
    Queries the local node when ``peer_id`` is None, or targets a validated peer id
    when ``peer_id`` is provided.
    """
    timeout_s = _validate_timeout(timeout)
    if peer_id is not None:
        if not isinstance(peer_id, str) or not PEER_ID_RE.fullmatch(peer_id):
            raise RuntimeError('invalid peer_id for mesh metrics')
        fields = {
            'peer': peer_id,
            'timeout_ms': int(max(1000, timeout_s * 1000)),
        }
    else:
        fields = {}
    if send is None:
        host, port, token = read_ipc_info(state_dir)
        header, payload = rm01_request(host, port, token, 'bsm.metrics', fields, timeout=timeout_s)
    else:
        reply = send('bsm.metrics', fields, timeout=timeout_s)
        if isinstance(reply, tuple) and len(reply) == 2:
            header, payload = reply
        else:
            header, payload = reply, b''
    raw = _extract_metrics_dict(header, payload)
    return _sanitize_metrics_payload(raw, peer_id=peer_id)


def aggregate_host_metrics(group, state_dir=None, timeout=5.0, send=None):
    """Aggregate read-only sanitized host headroom metrics across hosts in a group.

    Fails closed per host with ``provenance: 'unknown'`` when a host is offline,
    times out, lacks a valid ``peer_id``, or returns a malformed response.
    """
    if not isinstance(group, dict):
        raise ValueError('group must be an object')
    timeout_s = _validate_timeout(timeout)
    env_host = os.environ.get('CIV13_HOST_ID')
    if isinstance(env_host, str) and env_host.strip():
        me = env_host.strip()
    else:
        raw_host = group.get('host_id')
        me = raw_host.strip() if isinstance(raw_host, str) and raw_host.strip() else None

    hosts_map = group.get('hosts')
    jobs = []
    if isinstance(hosts_map, dict) and hosts_map:
        for host_id in sorted(hosts_map):
            entry = hosts_map[host_id]
            if me is not None and host_id == me:
                jobs.append((host_id, None, None))
            elif me is None and isinstance(entry, dict) and entry.get('primary') is True and not entry.get('peer_id'):
                jobs.append((host_id, None, None))
            else:
                peer_id = entry.get('peer_id') if isinstance(entry, dict) else None
                if not isinstance(peer_id, str) or not PEER_ID_RE.fullmatch(peer_id):
                    jobs.append((host_id, None, 'host has no valid peer_id configured'))
                else:
                    jobs.append((host_id, peer_id, None))
    else:
        jobs.append((me or 'local', None, None))

    def one(job):
        host_id, peer_id, pre_error = job
        is_local = peer_id is None and pre_error is None
        if pre_error is not None:
            return host_id, _unknown_host_metrics(host_id, False, None, pre_error)
        try:
            metrics = fetch_peer_metrics(peer_id=peer_id, state_dir=state_dir, timeout=timeout_s, send=send)
            entry = dict(metrics)
            entry['host'] = host_id
            entry['local'] = is_local
            return host_id, entry
        except Exception as error:  # noqa: BLE001 - fail closed per host
            return host_id, _unknown_host_metrics(host_id, is_local, peer_id, error)

    if len(jobs) > 1:
        with concurrent.futures.ThreadPoolExecutor(max_workers=min(8, len(jobs))) as pool:
            results = list(pool.map(one, jobs))
    else:
        results = [one(job) for job in jobs]

    hosts_out = dict(results)
    all_ok = bool(hosts_out) and all(item['ok'] for item in hosts_out.values())
    provenances = {item['provenance'] for item in hosts_out.values()}
    if all_ok and provenances == {'measured'}:
        overall_provenance = 'measured'
    elif len(provenances) == 1:
        overall_provenance = next(iter(provenances))
    else:
        overall_provenance = 'unknown'
    return {
        'ok': all_ok,
        'group': group.get('group'),
        'provenance': overall_provenance,
        'hosts': hosts_out,
    }
