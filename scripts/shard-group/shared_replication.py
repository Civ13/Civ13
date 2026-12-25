"""One-way replication for single-writer shared files in multi-host groups.

Single-writer scopes (legacy 16 MiB base64 bundle mode):
- records: <root>/shared-records/ (written by the coordinator host).
- front_door: <root>/front-door/SQL/{admins.txt,verified-access.json} (written by
  the front-door region's owning host). config.local.txt is intentionally excluded
  so bot webhook credentials never leave the front-door host.

Extended storage sync scopes (rigmesh-storage backend over loopback RM01):
- records, front_door, savestream (gated on save_complete.txt), and builds (.dmb/.rsc).

Multi-writer folders (shared-prefs/ and shared-accounts/) stay host-local until a
shared account route exists (audit Phase 7).
"""
from __future__ import annotations

import base64
import contextlib
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import tempfile
import time

import gaia_host
from gaia_host import Refused
import remote_mesh
import verified_admission

MAX_BUNDLE_BYTES = 16 * 1024 * 1024
FRONT_DOOR_ALLOWLIST = ('admins.txt', 'verified-access.json')
VALID_SCOPES = ('records', 'front_door')
STORAGE_SYNC_SCOPES = ('records', 'front_door', 'savestream', 'builds')
STORAGE_SYNC_DIRECTIONS = ('plan', 'push', 'pull', 'commit', 'verify')
STORAGE_SYNC_BACKENDS = ('auto', 'rigmesh', 'legacy')
STORAGE_SYNC_OP = 'bsm.storage.sync'
SAVESTREAM_REQUIRED_MARKER = 'save_complete.txt'
BUILD_ARTIFACT_SUFFIXES = ('.dmb', '.rsc')
MAX_SAFE_INT64 = (1 << 63) - 1
MARKER_NAME_RE = re.compile(r'^[A-Za-z0-9._-]{1,128}$')
CHECKPOINT_ID_RE = re.compile(r'^[A-Za-z0-9._:-]{1,128}$')
SHA256_HEX_RE = re.compile(r'^[0-9a-f]{64}$')
DRIVE_PREFIX_RE = re.compile(r'^[A-Za-z]:')
PROVENANCE_VALUES = ('measured', 'simulated', 'untested')
HOST_LOCAL_MULTI_WRITER = ('shared-prefs', 'shared-accounts')
STATE_FILE = '.replication-state.json'
GROUP_TOKEN_FILES = (
    'relay-token.txt',
    'operator-token.txt',
    'discordbot-token.txt',
    'panel-token.txt',
    'discordplay-token.txt',
    'tdm-token.txt',
    'event-token.txt',
    'fortress-link-token.txt',
)
TOKEN_VALUE_RE = re.compile(r'[A-Za-z0-9_.-]{8,256}')


def _normalize_scopes(scopes):
    if scopes is None or scopes == 'all' or scopes == ['all'] or scopes == ('all',):
        return list(VALID_SCOPES)
    if isinstance(scopes, str):
        scopes = [scopes]
    result = []
    for scope in scopes:
        if scope not in VALID_SCOPES:
            raise Refused('unknown replication scope: %s' % scope)
        if scope not in result:
            result.append(scope)
    if not result:
        raise Refused('choose at least one replication scope')
    return result


def scope_dir(group, scope):
    root = Path(group['root'])
    if scope == 'records':
        return root / 'shared-records'
    if scope == 'front_door':
        return root / 'front-door' / 'SQL'
    raise Refused('unknown replication scope: %s' % scope)


def scope_owner(sg, group, scope):
    """Host id that owns writes for a single-writer scope."""
    if scope not in VALID_SCOPES:
        raise Refused('unknown replication scope: %s' % scope)
    if not sg.is_multi_host(group):
        return sg.this_host(group)
    if scope == 'records':
        hosts_map = group.get('hosts') or {}
        if isinstance(hosts_map, dict):
            with_role = sorted(
                hid for hid, entry in hosts_map.items()
                if isinstance(entry, dict) and 'coordinator' in (entry.get('roles') or ())
            )
            if with_role:
                return with_role[0]
        primary = sg.primary_host(group)
        if primary:
            return primary
        mainland_id = group.get('mainland')
        mainland = next((r for r in group.get('regions') or () if isinstance(r, dict) and r.get('id') == mainland_id), None)
        return sg.region_owner(group, mainland) if mainland is not None else sg.this_host(group)
    front_id = sg.front_region(group)
    front = next((r for r in group.get('regions') or () if isinstance(r, dict) and r.get('id') == front_id), None)
    return sg.region_owner(group, front) if front is not None else sg.this_host(group)


def owned_scopes(sg, group, host_id=None):
    me = sg.this_host(group) if host_id is None else host_id
    return [scope for scope in VALID_SCOPES if scope_owner(sg, group, scope) == me]


def _check_no_symlink_chain(path, stop_at):
    path = Path(path)
    stop_at = Path(stop_at)
    cur = path
    while True:
        if cur.is_symlink():
            raise Refused('replication refuses symlink path: %s' % cur.name)
        if cur == stop_at:
            break
        parent = cur.parent
        if parent == cur:
            break
        cur = parent


def _safe_relpath(scope, relpath):
    if not isinstance(relpath, str) or not relpath:
        raise Refused('invalid relative path in replication bundle')
    if '\x00' in relpath or '\\' in relpath or relpath.startswith('/'):
        raise Refused('unsafe path in replication bundle: %r' % (relpath,))
    parts = relpath.split('/')
    if any(part in ('', '.', '..') for part in parts):
        raise Refused('path traversal rejected in replication bundle: %r' % (relpath,))
    if scope == 'front_door' and relpath not in FRONT_DOOR_ALLOWLIST:
        raise Refused('file %r is not allowed in front_door replication scope' % (relpath,))
    return '/'.join(parts)


def _iter_scope_files(group, scope):
    base = scope_dir(group, scope)
    root = Path(group['root'])
    if base.is_symlink():
        raise Refused('replication directory is a symlink: %s' % base)
    if not base.exists():
        return {}
    _check_no_symlink_chain(base, root)
    if not base.is_dir():
        raise Refused('replication path is not a directory: %s' % base)
    found = {}
    if scope == 'front_door':
        for name in FRONT_DOOR_ALLOWLIST:
            target = base / name
            if target.is_symlink():
                raise Refused('refusing symlink in front_door scope: %s' % name)
            if target.is_file():
                found[name] = target
        return found
    for dirpath, dirnames, filenames in os.walk(base, followlinks=False):
        dp = Path(dirpath)
        # Do not descend into symlinked subdirectories.
        kept_dirs = []
        for d in sorted(dirnames):
            sub = dp / d
            if sub.is_symlink():
                continue
            kept_dirs.append(d)
        dirnames[:] = kept_dirs
        for name in sorted(filenames):
            if name.endswith('.tmp'):
                continue
            candidate = dp / name
            if candidate.is_symlink():
                continue
            if not candidate.is_file():
                continue
            rel = candidate.relative_to(base).as_posix()
            found[rel] = candidate
    return found


def manifest(sg, group, scopes=None):
    """Metadata-only manifest {scope: {relpath: {sha256, size}}} with no file contents."""
    chosen = _normalize_scopes(scopes)
    result = {}
    for scope in chosen:
        entries = {}
        for rel, path in sorted(_iter_scope_files(group, scope).items()):
            data = path.read_bytes()
            entries[rel] = {'sha256': hashlib.sha256(data).hexdigest(), 'size': len(data)}
        result[scope] = entries
    return result


def export_bundle(sg, group, scopes=None, since=None):
    """Export an allowlisted single-writer replication bundle owned by this host."""
    if not sg.is_multi_host(group):
        raise Refused('shared replication is only for multi-host groups')
    me = sg.this_host(group)
    if not me:
        raise Refused('this host has no host_id configured')
    chosen = _normalize_scopes(scopes)
    for scope in chosen:
        owner = scope_owner(sg, group, scope)
        if owner != me:
            raise Refused('scope %s is owned by host %s, not %s' % (scope, owner, me))
    since_map = since if isinstance(since, dict) else None
    files = []
    deleted = []
    total_raw = 0
    for scope in chosen:
        current_files = _iter_scope_files(group, scope)
        prev_scope = since_map.get(scope, {}) if since_map is not None else None
        if prev_scope is not None and not isinstance(prev_scope, dict):
            raise Refused('since manifest entry for scope %s must be an object' % scope)
        for rel, path in sorted(current_files.items()):
            rel = _safe_relpath(scope, rel)
            raw = path.read_bytes()
            digest = hashlib.sha256(raw).hexdigest()
            prev = prev_scope.get(rel) if prev_scope is not None else None
            if isinstance(prev, dict) and prev.get('sha256') == digest and prev.get('size') == len(raw):
                continue
            total_raw += len(raw)
            if total_raw > MAX_BUNDLE_BYTES:
                raise Refused('replication bundle exceeds %d byte budget' % MAX_BUNDLE_BYTES)
            files.append({
                'scope': scope,
                'relpath': rel,
                'sha256': digest,
                'content_b64': base64.b64encode(raw).decode('ascii'),
            })
        if prev_scope is not None:
            for prev_rel in sorted(prev_scope):
                safe_prev = _safe_relpath(scope, prev_rel)
                if safe_prev not in current_files:
                    deleted.append({'scope': scope, 'relpath': safe_prev})
    bundle = {
        'schema': 1,
        'group': group['group'],
        'source_host': me,
        'scopes': chosen,
        'created_at': int(time.time()),
        'files': files,
        'deleted': deleted,
    }
    wire = json.dumps(bundle, separators=(',', ':')).encode('utf-8')
    if len(wire) > MAX_BUNDLE_BYTES:
        raise Refused('replication bundle exceeds %d byte budget' % MAX_BUNDLE_BYTES)
    return bundle


def _state_path(group):
    return Path(group['root']) / STATE_FILE


def _read_state(group):
    path = _state_path(group)
    try:
        if path.is_symlink():
            return {}
        data = json.loads(path.read_text(encoding='utf-8'))
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def _write_file_atomic(target, raw, mode=None):
    target = Path(target)
    if target.is_symlink():
        raise Refused('refusing to write through symlink: %s' % target)
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        dir=target.parent, prefix='.' + target.name + '.', suffix='.tmp', delete=False,
    ) as stream:
        tmp = Path(stream.name)
        try:
            if mode is not None and os.name != 'nt':
                os.fchmod(stream.fileno(), mode)
            stream.write(raw)
            stream.flush()
            os.fsync(stream.fileno())
        except BaseException:
            stream.close()
            tmp.unlink(missing_ok=True)
            raise
    try:
        gaia_host.replace_file(tmp, target)
    except BaseException:
        tmp.unlink(missing_ok=True)
        raise


def apply_bundle(sg, group, bundle, scopes=None):
    """Validate and apply a single-writer replication bundle from its owning host."""
    if not sg.is_multi_host(group):
        raise Refused('shared replication is only for multi-host groups')
    me = sg.this_host(group)
    if not me:
        raise Refused('this host has no host_id configured')
    if not isinstance(bundle, dict):
        raise Refused('replication bundle must be a JSON object')
    if bundle.get('schema') != 1:
        raise Refused('unsupported replication bundle schema')
    if bundle.get('kind') not in (None, 'shared'):
        raise Refused('bundle is not a shared replication bundle')
    if bundle.get('group') != group['group']:
        raise Refused('replication bundle belongs to another group')
    source_host = bundle.get('source_host')
    if not isinstance(source_host, str) or not source_host:
        raise Refused('replication bundle is missing source_host')
    if source_host == me:
        raise Refused('owner host %s will not apply its own replication bundle' % me)
    bundle_scopes = _normalize_scopes(bundle.get('scopes'))
    for scope in bundle_scopes:
        owner = scope_owner(sg, group, scope)
        if source_host != owner:
            raise Refused('source_host %s is not owner %s for scope %s' % (source_host, owner, scope))
    if scopes is None or scopes == 'all' or scopes == ['all'] or scopes == ('all',):
        selected_scopes = list(bundle_scopes)
    else:
        selected_scopes = _normalize_scopes(scopes)
        missing = [scope for scope in selected_scopes if scope not in bundle_scopes]
        if missing:
            raise Refused('requested scope(s) not present in bundle: %s' % ', '.join(missing))

    files = bundle.get('files')
    deleted = bundle.get('deleted') or []
    if not isinstance(files, list) or not isinstance(deleted, list):
        raise Refused('replication bundle files and deleted must be lists')

    root = Path(group['root']).resolve()
    prepared_files = []
    verified_access_entry = None
    total_raw = 0
    for item in files:
        if not isinstance(item, dict):
            raise Refused('invalid file entry in replication bundle')
        scope = item.get('scope')
        if scope not in bundle_scopes:
            raise Refused('file entry scope %r is not declared in bundle scopes' % (scope,))
        rel = _safe_relpath(scope, item.get('relpath'))
        expected_hash = item.get('sha256')
        encoded = item.get('content_b64')
        if not isinstance(expected_hash, str) or len(expected_hash) != 64:
            raise Refused('invalid sha256 for %s/%s' % (scope, rel))
        if not isinstance(encoded, str):
            raise Refused('invalid content_b64 for %s/%s' % (scope, rel))
        try:
            raw = base64.b64decode(encoded.encode('ascii'), validate=True)
        except (ValueError, UnicodeEncodeError):
            raise Refused('malformed base64 content for %s/%s' % (scope, rel))
        total_raw += len(raw)
        if total_raw > MAX_BUNDLE_BYTES:
            raise Refused('replication bundle decoded bytes exceed %d byte budget' % MAX_BUNDLE_BYTES)
        if hashlib.sha256(raw).hexdigest() != expected_hash:
            raise Refused('sha256 mismatch for %s/%s' % (scope, rel))
        base = scope_dir(group, scope)
        if base.is_symlink():
            raise Refused('replication directory is a symlink: %s' % base)
        target = base / rel
        if target.is_symlink():
            raise Refused('refusing to overwrite symlink: %s/%s' % (scope, rel))
        _check_no_symlink_chain(target, Path(group['root']))
        resolved_base = base.resolve()
        resolved_target = target.resolve()
        try:
            resolved_target.relative_to(resolved_base)
        except ValueError:
            raise Refused('path escapes scope directory: %s/%s' % (scope, rel))
        try:
            resolved_base.relative_to(root)
        except ValueError:
            raise Refused('scope directory escapes group root: %s' % scope)
        incoming = None
        if scope == 'front_door' and rel == 'verified-access.json':
            try:
                incoming = json.loads(raw.decode('utf-8'), object_pairs_hook=verified_admission.unique_object)
                verified_admission.validate_bundle(incoming, group['group'])
            except (UnicodeDecodeError, ValueError) as error:
                raise Refused('invalid verified-access.json in replication bundle: %s' % str(error)[:200])
        if scope not in selected_scopes:
            continue
        if scope == 'front_door' and rel == 'verified-access.json':
            if verified_access_entry is not None:
                raise Refused('duplicate verified-access.json entry in replication bundle')
            verified_access_entry = (base, target, raw, incoming)
        prepared_files.append((scope, rel, expected_hash, raw, base, target))

    prepared_deleted = []
    for item in deleted:
        if not isinstance(item, dict):
            raise Refused('invalid delete entry in replication bundle')
        scope = item.get('scope')
        if scope not in bundle_scopes:
            raise Refused('delete entry scope %r is not declared in bundle scopes' % (scope,))
        rel = _safe_relpath(scope, item.get('relpath'))
        base = scope_dir(group, scope)
        if base.is_symlink():
            raise Refused('replication directory is a symlink: %s' % base)
        target = base / rel
        if target.is_symlink():
            raise Refused('refusing to delete symlink: %s/%s' % (scope, rel))
        _check_no_symlink_chain(target, Path(group['root']))
        resolved_base = base.resolve()
        resolved_target = target.resolve()
        try:
            resolved_target.relative_to(resolved_base)
        except ValueError:
            raise Refused('delete path escapes scope directory: %s/%s' % (scope, rel))
        if scope not in selected_scopes:
            continue
        prepared_deleted.append((scope, rel, target))

    written = 0
    unchanged = 0
    removed = 0
    with contextlib.ExitStack() as stack:
        va_write = False
        if verified_access_entry is not None:
            va_base, va_target, _va_raw, va_incoming = verified_access_entry
            va_base.mkdir(parents=True, exist_ok=True)
            stack.enter_context(verified_admission.publisher_lock(va_base / '.verified-access.lock'))
            try:
                current = verified_admission.read_snapshot(va_target, group['group'])
            except ValueError as error:
                raise Refused('existing verified-access.json is invalid: %s' % str(error)[:200])
            if current is not None and va_incoming['revision'] < current['revision']:
                raise Refused('refusing verified-access.json revision downgrade (%d < %d)' % (
                    va_incoming['revision'], current['revision']))
            va_write = not (
                current is not None
                and va_incoming['revision'] == current['revision']
                and va_incoming == current
            )

        for scope, rel, expected_hash, raw, base, target in prepared_files:
            base.mkdir(parents=True, exist_ok=True)
            if scope == 'front_door' and rel == 'verified-access.json':
                if va_write:
                    _write_file_atomic(target, raw, mode=0o640)
                    written += 1
                else:
                    unchanged += 1
                continue
            if target.is_file() and hashlib.sha256(target.read_bytes()).hexdigest() == expected_hash:
                unchanged += 1
                continue
            _write_file_atomic(target, raw, mode=0o640)
            written += 1

        for _scope, _rel, target in prepared_deleted:
            if target.is_file():
                target.unlink()
                removed += 1

        state = _read_state(group)
        applied_at = int(time.time())
        by_scope = state.setdefault('scopes', {})
        for scope in selected_scopes:
            entries = {}
            for rel, path in sorted(_iter_scope_files(group, scope).items()):
                data = path.read_bytes()
                entries[rel] = hashlib.sha256(data).hexdigest()
            by_scope[scope] = {
                'source_host': source_host,
                'applied_at': applied_at,
                'bundle_created_at': bundle.get('created_at'),
                'file_count': len(entries),
                'hashes': entries,
            }
        _write_file_atomic(_state_path(group), (json.dumps(state, indent=1) + '\n').encode('utf-8'))
    return {
        'source_host': source_host,
        'scopes': selected_scopes,
        'written': written,
        'unchanged': unchanged,
        'removed': removed,
        'applied_at': applied_at,
    }


def write_bundle(path, bundle):
    """Write a replication bundle atomically (0600 on POSIX)."""
    target = Path(path)
    if target.is_symlink():
        raise Refused('refusing to write bundle through symlink: %s' % target)
    wire = (json.dumps(bundle, separators=(',', ':')) + '\n').encode('utf-8')
    if len(wire) > MAX_BUNDLE_BYTES:
        raise Refused('replication bundle exceeds %d byte budget' % MAX_BUNDLE_BYTES)
    _write_file_atomic(target, wire, mode=0o600)


def read_bundle(path):
    """Read a replication bundle safely (no symlinks, size capped)."""
    target = Path(path)
    if target.is_symlink():
        raise Refused('refusing to read bundle from symlink: %s' % target)
    if not target.is_file():
        raise Refused('replication bundle file not found: %s' % target)
    if target.stat().st_size > MAX_BUNDLE_BYTES:
        raise Refused('replication bundle exceeds %d byte budget' % MAX_BUNDLE_BYTES)
    raw = target.read_bytes()
    if len(raw) > MAX_BUNDLE_BYTES:
        raise Refused('replication bundle exceeds %d byte budget' % MAX_BUNDLE_BYTES)
    try:
        data = json.loads(raw.decode('utf-8'))
    except (UnicodeDecodeError, ValueError) as error:
        raise Refused('malformed replication bundle JSON: %s' % str(error)[:200])
    if not isinstance(data, dict):
        raise Refused('replication bundle must be a JSON object')
    return data


def status(sg, group):
    """Metadata-only replication status (never includes file contents)."""
    multi = sg.is_multi_host(group)
    me = sg.this_host(group)
    state = _read_state(group).get('scopes') or {}
    scopes_info = {}
    for scope in VALID_SCOPES:
        owner = scope_owner(sg, group, scope)
        entry = {'owner': owner, 'is_owner': owner == me if multi else True}
        applied = state.get(scope)
        if isinstance(applied, dict):
            entry['applied'] = {
                'source_host': applied.get('source_host'),
                'applied_at': applied.get('applied_at'),
                'file_count': applied.get('file_count'),
            }
        scopes_info[scope] = entry
    return {
        'multi_host': multi,
        'host': me,
        'scopes': scopes_info,
        'host_local_multi_writer': list(HOST_LOCAL_MULTI_WRITER),
    }


def _read_token_file(path, root, label):
    path = Path(path)
    if path.is_symlink():
        raise Refused('refusing symlink token file: %s' % label)
    _check_no_symlink_chain(path, root)
    if not path.is_file():
        raise Refused('token path is not a file: %s' % label)
    if path.stat().st_size > 4096:
        raise Refused('token file is too large: %s' % label)
    try:
        value = path.read_text(encoding='utf-8').strip()
    except (OSError, UnicodeDecodeError):
        raise Refused('could not read token file: %s' % label)
    if not TOKEN_VALUE_RE.fullmatch(value):
        raise Refused('invalid token value in %s' % label)
    return value


def export_tokens_bundle(sg, group):
    """Export allowlisted group tokens (primary only) and local transfer tokens for multi-host sync."""
    if not sg.is_multi_host(group):
        raise Refused('token sync is only for multi-host groups')
    me = sg.this_host(group)
    if not me:
        raise Refused('this host has no host_id configured')
    root = Path(group['root'])
    group_tokens = {}
    if me == sg.primary_host(group):
        for name in GROUP_TOKEN_FILES:
            path = root / name
            if path.is_symlink():
                raise Refused('refusing symlink group token: %s' % name)
            if path.exists():
                group_tokens[name] = _read_token_file(path, root, name)
    transfer_tokens = {}
    for region in group.get('regions') or ():
        if not isinstance(region, dict) or not isinstance(region.get('id'), str):
            continue
        if sg.is_remote_region(group, region, me):
            continue
        if sg.region_owner(group, region, me) != me:
            continue
        rid = region['id']
        path = sg.region_dir(group, rid) / 'config' / 'transfer-token.txt'
        if path.is_symlink():
            raise Refused('refusing symlink transfer token for %s' % rid)
        if path.exists():
            transfer_tokens[rid] = _read_token_file(path, root, '%s/config/transfer-token.txt' % rid)
    bundle = {
        'schema': 1,
        'kind': 'tokens',
        'group': group['group'],
        'source_host': me,
        'created_at': int(time.time()),
        'group_tokens': group_tokens,
        'transfer_tokens': transfer_tokens,
    }
    wire = json.dumps(bundle, separators=(',', ':')).encode('utf-8')
    if len(wire) > MAX_BUNDLE_BYTES:
        raise Refused('token bundle exceeds %d byte budget' % MAX_BUNDLE_BYTES)
    return bundle


def apply_tokens_bundle(sg, group, bundle):
    """Validate and apply a multi-host token bundle (0600 on POSIX), returning counts only."""
    if not sg.is_multi_host(group):
        raise Refused('token sync is only for multi-host groups')
    me = sg.this_host(group)
    if not me:
        raise Refused('this host has no host_id configured')
    if not isinstance(bundle, dict):
        raise Refused('token bundle must be a JSON object')
    if bundle.get('schema') != 1:
        raise Refused('unsupported token bundle schema')
    if bundle.get('kind') != 'tokens':
        raise Refused('bundle is not a token sync bundle')
    if bundle.get('group') != group['group']:
        raise Refused('token bundle belongs to another group')
    source_host = bundle.get('source_host')
    if not isinstance(source_host, str) or not source_host:
        raise Refused('token bundle is missing source_host')
    if source_host == me:
        raise Refused('host %s will not apply its own token bundle' % me)
    hosts_map = group.get('hosts')
    if isinstance(hosts_map, dict) and hosts_map and source_host not in hosts_map:
        raise Refused('unknown source_host %s' % source_host)
    group_tokens = bundle.get('group_tokens')
    transfer_tokens = bundle.get('transfer_tokens')
    if not isinstance(group_tokens, dict) or not isinstance(transfer_tokens, dict):
        raise Refused('token bundle group_tokens and transfer_tokens must be objects')

    root = Path(group['root'])
    resolved_root = root.resolve()
    primary = sg.primary_host(group)

    prepared_group = []
    if group_tokens:
        if not primary or source_host != primary:
            raise Refused('group tokens may only come from primary host %s, not %s' % (primary or '(unset)', source_host))
    for name, value in sorted(group_tokens.items()):
        if name not in GROUP_TOKEN_FILES:
            raise Refused('disallowed group token file: %r' % (name,))
        if not isinstance(value, str) or not TOKEN_VALUE_RE.fullmatch(value):
            raise Refused('invalid token value for %s' % name)
        target = root / name
        if target.is_symlink():
            raise Refused('refusing to overwrite symlink group token: %s' % name)
        _check_no_symlink_chain(target, root)
        if target.exists() and not target.is_file():
            raise Refused('group token target is not a file: %s' % name)
        try:
            target.resolve().relative_to(resolved_root)
        except ValueError:
            raise Refused('group token path escapes group root: %s' % name)
        prepared_group.append((name, target, (value + '\n').encode('utf-8')))

    regions_by_id = {
        r['id']: r for r in group.get('regions') or ()
        if isinstance(r, dict) and isinstance(r.get('id'), str)
    }
    prepared_transfer = []
    for rid, value in sorted(transfer_tokens.items()):
        region = regions_by_id.get(rid)
        if region is None:
            raise Refused('unknown region %r in token bundle' % (rid,))
        if not sg.is_remote_region(group, region, me):
            raise Refused('refusing to overwrite local region %s transfer token from bundle' % rid)
        owner = sg.region_owner(group, region, me)
        if source_host != owner:
            raise Refused('source_host %s is not owner %s for region %s' % (source_host, owner, rid))
        if not isinstance(value, str) or not TOKEN_VALUE_RE.fullmatch(value):
            raise Refused('invalid transfer token value for region %s' % rid)
        target = sg.remote_transfer_token_path(group, rid)
        if target.is_symlink() or target.parent.is_symlink():
            raise Refused('refusing symlink path for remote transfer token: %s' % rid)
        _check_no_symlink_chain(target, root)
        if target.exists() and not target.is_file():
            raise Refused('transfer token target is not a file: %s' % rid)
        try:
            target.resolve().relative_to(resolved_root)
        except ValueError:
            raise Refused('transfer token path escapes group root: %s' % rid)
        prepared_transfer.append((rid, target, (value + '\n').encode('utf-8')))

    group_written = 0
    group_unchanged = 0
    for _name, target, raw in prepared_group:
        if target.is_file() and target.read_bytes() == raw:
            group_unchanged += 1
            continue
        _write_file_atomic(target, raw, mode=0o600)
        group_written += 1

    transfer_written = 0
    transfer_unchanged = 0
    for _rid, target, raw in prepared_transfer:
        if target.is_file() and target.read_bytes() == raw:
            transfer_unchanged += 1
            continue
        _write_file_atomic(target, raw, mode=0o600)
        transfer_written += 1

    return {
        'source_host': source_host,
        'group_tokens_written': group_written,
        'group_tokens_unchanged': group_unchanged,
        'transfer_tokens_written': transfer_written,
        'transfer_tokens_unchanged': transfer_unchanged,
    }


def _validate_storage_scope(scope):
    if not isinstance(scope, str) or scope not in STORAGE_SYNC_SCOPES:
        raise Refused('unknown storage sync scope: %r' % (scope,))
    return scope


def _validate_storage_direction(direction):
    if not isinstance(direction, str) or direction not in STORAGE_SYNC_DIRECTIONS:
        raise Refused('unknown storage sync direction: %r' % (direction,))
    return direction


def _resolve_required_marker(scope, required_marker):
    if scope == 'savestream':
        if required_marker is None:
            return SAVESTREAM_REQUIRED_MARKER
        if required_marker != SAVESTREAM_REQUIRED_MARKER:
            raise Refused('savestream scope requires marker %s' % SAVESTREAM_REQUIRED_MARKER)
        return SAVESTREAM_REQUIRED_MARKER
    if required_marker is None:
        return None
    if (
        not isinstance(required_marker, str)
        or required_marker in ('.', '..')
        or not MARKER_NAME_RE.fullmatch(required_marker)
    ):
        raise Refused('invalid required_marker: %r' % (required_marker,))
    return required_marker


def _validate_storage_relpath(scope, rel_path, source_dir=None):
    if not isinstance(rel_path, str) or not rel_path:
        raise Refused('invalid relative path for storage sync')
    if '\x00' in rel_path or '\\' in rel_path or rel_path.startswith('/') or DRIVE_PREFIX_RE.match(rel_path):
        raise Refused('unsafe path in storage sync: %r' % (rel_path,))
    parts = rel_path.split('/')
    if any(part in ('', '.', '..') for part in parts):
        raise Refused('path traversal rejected in storage sync: %r' % (rel_path,))
    normalized = '/'.join(parts)
    if scope == 'front_door' and normalized not in FRONT_DOOR_ALLOWLIST:
        raise Refused('file %r is not allowed in front_door replication scope' % (normalized,))
    if scope == 'builds':
        is_existing_dir = False
        if source_dir is not None:
            try:
                is_existing_dir = (Path(source_dir) / normalized).is_dir()
            except OSError:
                is_existing_dir = False
        if not is_existing_dir:
            suffix = PurePosixPath(normalized).suffix.lower()
            if suffix and suffix not in BUILD_ARTIFACT_SUFFIXES:
                raise Refused('file %r is not an allowed build artifact (.dmb/.rsc)' % (normalized,))
    return normalized


def _check_dir_no_symlinks(base, label):
    for dirpath, dirnames, filenames in os.walk(base, followlinks=False):
        dp = Path(dirpath)
        for name in sorted(dirnames):
            if (dp / name).is_symlink():
                raise Refused('replication refuses symlink directory in %s: %s' % (label, name))
        for name in sorted(filenames):
            if (dp / name).is_symlink():
                raise Refused('replication refuses symlink file in %s: %s' % (label, name))


def _check_path_value(raw_path, label):
    raw_str = os.fspath(raw_path)
    if isinstance(raw_str, bytes):
        if b'\x00' in raw_str:
            raise Refused('invalid NUL byte in %s' % label)
        raw_str = raw_str.decode('utf-8', errors='surrogateescape')
    elif '\x00' in raw_str:
        raise Refused('invalid NUL byte in %s' % label)
    path = Path(raw_str)
    if '..' in path.parts:
        raise Refused('path traversal rejected in %s: %r' % (label, raw_str))
    return path


def validate_sync_paths(scope, source_dir=None, target_dir=None, rel_path=None, required_marker=None, root_dir=None):
    """Pre-flight symlink and path-confinement validation before storage sync."""
    _validate_storage_scope(scope)
    effective_marker = _resolve_required_marker(scope, required_marker)

    root_path = None
    if root_dir is not None:
        root_path = _check_path_value(root_dir, 'root_dir')
        if root_path.is_symlink():
            raise Refused('replication root_dir is a symlink: %s' % root_path)

    checked_dirs = {}
    for label, raw_dir in (('source_dir', source_dir), ('target_dir', target_dir)):
        if raw_dir is None:
            continue
        base = _check_path_value(raw_dir, label)
        if base.is_symlink():
            raise Refused('replication %s is a symlink: %s' % (label, base))
        if root_path is not None:
            abs_base = Path(os.path.abspath(base))
            abs_root = Path(os.path.abspath(root_path))
            try:
                abs_base.relative_to(abs_root)
            except ValueError:
                raise Refused('%s escapes root_dir: %s' % (label, base))
            _check_no_symlink_chain(abs_base, abs_root)
            try:
                base.resolve().relative_to(root_path.resolve())
            except ValueError:
                raise Refused('%s resolves outside root_dir: %s' % (label, base))
        if base.exists() and not base.is_dir():
            raise Refused('replication %s is not a directory: %s' % (label, base))
        checked_dirs[label] = base

    safe_rel_path = None
    if rel_path is not None:
        safe_rel_path = _validate_storage_relpath(scope, rel_path, source_dir=checked_dirs.get('source_dir'))

    for label, base in checked_dirs.items():
        if safe_rel_path is not None:
            candidate = base / safe_rel_path
            _check_no_symlink_chain(candidate, base)
            try:
                candidate.resolve().relative_to(base.resolve())
            except ValueError:
                raise Refused('rel_path escapes %s: %r' % (label, safe_rel_path))
            if (
                label == 'source_dir'
                and scope == 'builds'
                and candidate.exists()
                and candidate.is_file()
                and not candidate.name.lower().endswith(BUILD_ARTIFACT_SUFFIXES)
            ):
                raise Refused('file %r is not an allowed build artifact (.dmb/.rsc)' % (safe_rel_path,))
        if base.exists():
            if effective_marker is not None:
                marker_path = base / effective_marker
                _check_no_symlink_chain(marker_path, base)
                try:
                    marker_path.resolve().relative_to(base.resolve())
                except ValueError:
                    raise Refused('required_marker escapes %s: %r' % (label, effective_marker))
            _check_dir_no_symlinks(base, label)

    return safe_rel_path, effective_marker, checked_dirs


def _sanitize_safe_int64(value, field_name):
    if type(value) is not int or value < 0 or value > MAX_SAFE_INT64:
        raise Refused('invalid %s in storage sync reply' % field_name)
    return value


def _extract_storage_sync_dict(header, payload):
    if not isinstance(header, dict) or header.get('ok') is not True:
        reason = header.get('error') if isinstance(header, dict) else None
        raise Refused(str(reason or 'storage sync failed')[:200])
    exit_code = header.get('exit')
    if type(exit_code) is int and exit_code != 0:
        err = header.get('stderr') or header.get('error') or ('exit %d' % exit_code)
        raise Refused(str(err)[:200])
    for key in ('sync', 'storage_sync', 'result'):
        if key in header:
            val = header[key]
            if isinstance(val, dict):
                return val
            raise Refused('storage sync reply field %r must be an object' % (key,))
    sync_keys = (
        'files_count', 'total_bytes', 'bytes_transferred', 'deduped_bytes',
        'ready', 'marker_present', 'chunks', 'chunks_count', 'chunked',
        'chunk_size', 'provenance',
    )
    if any(key in header for key in sync_keys):
        return header
    if payload:
        parsed = remote_mesh._parse_control_line(payload.decode('utf-8', errors='replace'))
        if parsed is not None:
            return parsed
    raise Refused('storage sync reply contained no sync manifest object')


def _sanitize_chunks_summary(raw_chunks):
    if not isinstance(raw_chunks, list):
        raise Refused('storage sync reply chunks must be a list')
    summary = []
    for item in raw_chunks:
        if not isinstance(item, dict):
            raise Refused('storage sync chunk entry must be an object')
        clean = {}
        for key in ('index', 'offset', 'size'):
            if key in item and item[key] is not None:
                clean[key] = _sanitize_safe_int64(item[key], 'chunk.%s' % key)
        if 'sha256' in item and item['sha256'] is not None:
            digest = item['sha256']
            if not isinstance(digest, str) or not SHA256_HEX_RE.fullmatch(digest):
                raise Refused('invalid chunk.sha256 in storage sync reply')
            clean['sha256'] = digest
        summary.append(clean)
    return summary


def _sanitize_storage_sync_reply(
    raw,
    scope,
    direction,
    effective_marker,
    target_peer,
    safe_rel_path,
    checkpoint_id,
    local_marker_present=None,
):
    files_count = _sanitize_safe_int64(raw.get('files_count', 0), 'files_count')
    total_bytes = _sanitize_safe_int64(raw.get('total_bytes', 0), 'total_bytes')
    bytes_transferred = _sanitize_safe_int64(raw.get('bytes_transferred', 0), 'bytes_transferred')
    deduped_bytes = _sanitize_safe_int64(raw.get('deduped_bytes', 0), 'deduped_bytes')

    chunk_size = None
    if 'chunk_size' in raw and raw['chunk_size'] is not None:
        chunk_size = _sanitize_safe_int64(raw['chunk_size'], 'chunk_size')

    chunks_summary = None
    if 'chunks' in raw and raw['chunks'] is not None:
        chunks_summary = _sanitize_chunks_summary(raw['chunks'])

    if 'chunks_count' in raw and raw['chunks_count'] is not None:
        chunks_count = _sanitize_safe_int64(raw['chunks_count'], 'chunks_count')
    elif chunks_summary is not None:
        chunks_count = len(chunks_summary)
    else:
        chunks_count = 0

    raw_chunked = raw.get('chunked')
    if raw_chunked is not None and not isinstance(raw_chunked, bool):
        raise Refused('invalid chunked flag in storage sync reply')
    if raw_chunked is not None:
        chunked = raw_chunked
    else:
        chunked = chunks_count > 0 or (chunk_size is not None and chunk_size > 0)

    raw_marker_present = raw.get('marker_present')
    if raw_marker_present is not None and not isinstance(raw_marker_present, bool):
        raise Refused('invalid marker_present in storage sync reply')
    raw_ready = raw.get('ready')
    if raw_ready is not None and not isinstance(raw_ready, bool):
        raise Refused('invalid ready in storage sync reply')

    marker_present = raw_marker_present
    if effective_marker is not None:
        if raw_marker_present is False or raw_ready is False:
            ready = False
            if direction in ('push', 'pull', 'commit', 'verify'):
                raise Refused('required marker %s missing; refusing %s for %s' % (effective_marker, direction, scope))
        elif raw_ready is True:
            ready = True
        elif raw_marker_present is True:
            ready = True
        elif local_marker_present is True:
            marker_present = True
            ready = True
        else:
            ready = False
            if direction in ('push', 'pull', 'commit', 'verify'):
                raise Refused('required marker %s not confirmed; refusing %s for %s' % (effective_marker, direction, scope))
    else:
        ready = True if raw_ready is None else raw_ready

    raw_provenance = raw.get('provenance')
    provenance = raw_provenance if raw_provenance in PROVENANCE_VALUES else 'unknown'

    result = {
        'ok': True,
        'backend': 'rigmesh-storage',
        'op': STORAGE_SYNC_OP,
        'scope': scope,
        'direction': direction,
        'ready': ready,
        'required_marker': effective_marker,
        'marker_present': marker_present,
        'target_peer': target_peer,
        'rel_path': safe_rel_path,
        'checkpoint_id': checkpoint_id,
        'files_count': files_count,
        'total_bytes': total_bytes,
        'bytes_transferred': bytes_transferred,
        'deduped_bytes': deduped_bytes,
        'chunked': chunked,
        'chunks_count': chunks_count,
        'provenance': provenance,
    }
    if chunk_size is not None:
        result['chunk_size'] = chunk_size
    if chunks_summary is not None:
        result['chunks'] = chunks_summary
    return result


def sync_via_rigmesh(
    scope,
    direction='plan',
    state_dir=None,
    target_peer=None,
    rel_path=None,
    required_marker=None,
    checkpoint_id=None,
    timeout=15.0,
    send=None,
    *,
    source_dir=None,
    target_dir=None,
    root_dir=None,
):
    """Sync a scope via rigmesh-storage over strict loopback 127.0.0.1 RM01 (bsm.storage.sync).

    Uses chunked manifest summaries rather than 16 MiB base64 JSON bundles, automatically
    enforces ``save_complete.txt`` gating for ``savestream``, and validates local
    source/target confinement before sending the RM01 request.
    """
    _validate_storage_scope(scope)
    _validate_storage_direction(direction)
    timeout_s = remote_mesh._validate_timeout(timeout)

    if target_peer is not None:
        if not isinstance(target_peer, str) or not remote_mesh.PEER_ID_RE.fullmatch(target_peer):
            raise Refused('invalid target_peer for storage sync')
    if checkpoint_id is not None:
        if not isinstance(checkpoint_id, str) or not CHECKPOINT_ID_RE.fullmatch(checkpoint_id):
            raise Refused('invalid checkpoint_id for storage sync')

    safe_rel_path, effective_marker, checked_dirs = validate_sync_paths(
        scope,
        source_dir=source_dir,
        target_dir=target_dir,
        rel_path=rel_path,
        required_marker=required_marker,
        root_dir=root_dir,
    )

    local_marker_present = None
    src_path = checked_dirs.get('source_dir')
    if effective_marker is not None and src_path is not None:
        marker_file = src_path / effective_marker
        local_marker_present = marker_file.is_file()
        if not local_marker_present:
            if direction in ('push', 'commit', 'verify'):
                raise Refused('required marker %s missing in %s scope' % (effective_marker, scope))
            if direction == 'plan':
                return {
                    'ok': True,
                    'backend': 'rigmesh-storage',
                    'op': STORAGE_SYNC_OP,
                    'scope': scope,
                    'direction': direction,
                    'ready': False,
                    'required_marker': effective_marker,
                    'marker_present': False,
                    'reason': 'missing required marker: %s' % effective_marker,
                    'target_peer': target_peer,
                    'rel_path': safe_rel_path,
                    'checkpoint_id': checkpoint_id,
                    'files_count': 0,
                    'total_bytes': 0,
                    'bytes_transferred': 0,
                    'deduped_bytes': 0,
                    'chunked': False,
                    'chunks_count': 0,
                    'provenance': 'measured',
                }

    fields = {
        'scope': scope,
        'direction': direction,
        'timeout_ms': int(max(1000, timeout_s * 1000)),
    }
    if target_peer is not None:
        fields['peer'] = target_peer
    if safe_rel_path is not None:
        fields['rel_path'] = safe_rel_path
    if effective_marker is not None:
        fields['required_marker'] = effective_marker
    if checkpoint_id is not None:
        fields['checkpoint_id'] = checkpoint_id
    if scope == 'builds':
        fields['allowed_suffixes'] = list(BUILD_ARTIFACT_SUFFIXES)

    if send is None:
        try:
            host, port, token = remote_mesh.read_ipc_info(state_dir)
            header, payload = remote_mesh.rm01_request(host, port, token, STORAGE_SYNC_OP, fields, timeout=timeout_s)
        except ValueError as error:
            raise Refused('invalid RM01 storage sync reply: %s' % str(error)[:200])
    else:
        reply = send(STORAGE_SYNC_OP, fields, timeout=timeout_s)
        if isinstance(reply, tuple) and len(reply) == 2:
            header, payload = reply
        else:
            header, payload = reply, b''

    raw = _extract_storage_sync_dict(header, payload)
    return _sanitize_storage_sync_reply(
        raw,
        scope=scope,
        direction=direction,
        effective_marker=effective_marker,
        target_peer=target_peer,
        safe_rel_path=safe_rel_path,
        checkpoint_id=checkpoint_id,
        local_marker_present=local_marker_present,
    )


def _storage_scope_dir(group, scope):
    root = Path(group['root'])
    if scope == 'records':
        return root / 'shared-records'
    if scope == 'front_door':
        return root / 'front-door' / 'SQL'
    if scope == 'savestream':
        return root / 'map_saves'
    if scope == 'builds':
        return root / 'builds'
    raise Refused('unknown storage sync scope: %r' % (scope,))


def _probe_loopback_ipc(state_dir=None):
    folder = Path(state_dir) if state_dir is not None else remote_mesh.default_state_dir()
    info_path = folder / 'ipc.json'
    if info_path.is_symlink():
        raise Refused('mesh node ipc.json is a symlink')
    if not info_path.exists():
        return False
    token_path = folder / 'ipc-token'
    if not token_path.exists() and not token_path.is_symlink():
        return False
    try:
        remote_mesh.read_ipc_info(folder)
    except (RuntimeError, ValueError, OSError) as error:
        raise Refused('invalid mesh node IPC config: %s' % str(error)[:200])
    return True


def _legacy_bundle_replicate(scope, sg, group, direction, bundle=None, since=None, fallback=False, fallback_reason=None):
    if scope not in VALID_SCOPES:
        raise Refused('scope %s requires rigmesh-storage backend' % scope)
    if sg is None or group is None:
        raise Refused('legacy-bundle mode for scope %s requires sg and group' % scope)

    if direction == 'plan':
        entries = manifest(sg, group, scopes=[scope]).get(scope) or {}
        total_bytes = sum(item['size'] for item in entries.values())
        result = {
            'ok': True,
            'backend': 'legacy-bundle',
            'scope': scope,
            'direction': direction,
            'ready': True,
            'files_count': len(entries),
            'total_bytes': total_bytes,
            'bytes_transferred': 0,
            'deduped_bytes': 0,
            'bundle_limit_bytes': MAX_BUNDLE_BYTES,
            'within_bundle_budget': total_bytes <= MAX_BUNDLE_BYTES,
            'fallback': fallback,
            'provenance': 'measured',
        }
    elif direction in ('push', 'commit'):
        exported = export_bundle(sg, group, scopes=[scope], since=since)
        total_bytes = sum(len(base64.b64decode(item['content_b64'])) for item in exported['files'])
        result = {
            'ok': True,
            'backend': 'legacy-bundle',
            'scope': scope,
            'direction': direction,
            'ready': True,
            'files_count': len(exported['files']),
            'deleted_count': len(exported['deleted']),
            'total_bytes': total_bytes,
            'bytes_transferred': total_bytes,
            'deduped_bytes': 0,
            'bundle_limit_bytes': MAX_BUNDLE_BYTES,
            'within_bundle_budget': True,
            'bundle': exported,
            'fallback': fallback,
            'provenance': 'measured',
        }
    elif direction == 'pull':
        if bundle is None:
            raise Refused('legacy-bundle pull requires bundle')
        applied = apply_bundle(sg, group, bundle, scopes=[scope])
        result = {
            'ok': True,
            'backend': 'legacy-bundle',
            'scope': scope,
            'direction': direction,
            'ready': True,
            'source_host': applied['source_host'],
            'written': applied['written'],
            'unchanged': applied['unchanged'],
            'removed': applied['removed'],
            'applied_at': applied['applied_at'],
            'bundle_limit_bytes': MAX_BUNDLE_BYTES,
            'fallback': fallback,
            'provenance': 'measured',
        }
    elif direction == 'verify':
        st = status(sg, group)['scopes'][scope]
        entries = manifest(sg, group, scopes=[scope]).get(scope) or {}
        total_bytes = sum(item['size'] for item in entries.values())
        result = {
            'ok': True,
            'backend': 'legacy-bundle',
            'scope': scope,
            'direction': direction,
            'ready': True,
            'files_count': len(entries),
            'total_bytes': total_bytes,
            'bytes_transferred': 0,
            'deduped_bytes': 0,
            'status': st,
            'bundle_limit_bytes': MAX_BUNDLE_BYTES,
            'fallback': fallback,
            'provenance': 'measured',
        }
    else:
        raise Refused('unknown storage sync direction: %r' % (direction,))

    if fallback_reason is not None:
        result['fallback_reason'] = fallback_reason
    return result


def replicate_with_backend(
    scope,
    sg=None,
    group=None,
    *,
    direction='plan',
    backend='auto',
    state_dir=None,
    target_peer=None,
    rel_path=None,
    required_marker=None,
    checkpoint_id=None,
    timeout=15.0,
    send=None,
    source_dir=None,
    target_dir=None,
    bundle=None,
    since=None,
):
    """Replicate ``scope`` via ``rigmesh-storage`` when active, falling back to legacy bundles.

    - ``backend='rigmesh'`` requires rigmesh-storage (fails closed with ``Refused`` if unavailable).
    - ``backend='legacy'`` runs legacy 16 MiB base64 bundle mode (``records``/``front_door`` only).
    - ``backend='auto'`` uses rigmesh-storage when ``send`` is given or loopback ``ipc.json`` is active;
      when unavailable, falls back to legacy bundle mode for ``records``/``front_door`` and fails closed
      with ``Refused`` for ``savestream``/``builds``.
    """
    _validate_storage_scope(scope)
    _validate_storage_direction(direction)
    if backend not in STORAGE_SYNC_BACKENDS:
        raise Refused('unknown replication backend: %r' % (backend,))

    root_dir = group.get('root') if isinstance(group, dict) and group.get('root') is not None else None
    eff_source_dir = source_dir
    eff_target_dir = target_dir
    if root_dir is not None and eff_source_dir is None and eff_target_dir is None:
        default_dir = _storage_scope_dir(group, scope)
        if direction == 'pull':
            eff_target_dir = default_dir
        else:
            eff_source_dir = default_dir

    validate_sync_paths(
        scope,
        source_dir=eff_source_dir,
        target_dir=eff_target_dir,
        rel_path=rel_path,
        required_marker=required_marker,
        root_dir=root_dir,
    )

    if backend == 'legacy':
        return _legacy_bundle_replicate(scope, sg, group, direction, bundle=bundle, since=since, fallback=False)

    if backend == 'rigmesh':
        try:
            result = sync_via_rigmesh(
                scope,
                direction=direction,
                state_dir=state_dir,
                target_peer=target_peer,
                rel_path=rel_path,
                required_marker=required_marker,
                checkpoint_id=checkpoint_id,
                timeout=timeout,
                send=send,
                source_dir=eff_source_dir,
                target_dir=eff_target_dir,
                root_dir=root_dir,
            )
        except (OSError, RuntimeError) as error:
            raise Refused('rigmesh-storage unavailable for scope %s: %s' % (scope, str(error)[:200]))
        result['fallback'] = False
        return result

    # backend == 'auto'
    if send is None:
        ipc_ready = _probe_loopback_ipc(state_dir)
        if not ipc_ready:
            if scope not in VALID_SCOPES:
                raise Refused('rigmesh-storage is unavailable for scope %s (no running loopback mesh node)' % scope)
            return _legacy_bundle_replicate(
                scope, sg, group, direction, bundle=bundle, since=since,
                fallback=True, fallback_reason='mesh node ipc.json not found',
            )

    try:
        result = sync_via_rigmesh(
            scope,
            direction=direction,
            state_dir=state_dir,
            target_peer=target_peer,
            rel_path=rel_path,
            required_marker=required_marker,
            checkpoint_id=checkpoint_id,
            timeout=timeout,
            send=send,
            source_dir=eff_source_dir,
            target_dir=eff_target_dir,
            root_dir=root_dir,
        )
    except OSError:
        if scope not in VALID_SCOPES:
            raise Refused('rigmesh-storage is unavailable for scope %s (loopback mesh node is not running)' % scope)
        return _legacy_bundle_replicate(
            scope, sg, group, direction, bundle=bundle, since=since,
            fallback=True, fallback_reason='loopback mesh node is not running',
        )
    except RuntimeError as error:
        message = str(error).lower()
        if 'not found' not in message and 'closed connection' not in message:
            raise Refused('rigmesh-storage error for scope %s: %s' % (scope, str(error)[:200]))
        if scope not in VALID_SCOPES:
            raise Refused('rigmesh-storage is unavailable for scope %s (loopback mesh node is not running)' % scope)
        return _legacy_bundle_replicate(
            scope, sg, group, direction, bundle=bundle, since=since,
            fallback=True, fallback_reason='loopback mesh node is not running',
        )
    result['fallback'] = False
    return result
