"""One-way replication for single-writer shared files in multi-host groups.

Single-writer scopes:
- records: <root>/shared-records/ (written by the coordinator host).
- front_door: <root>/front-door/SQL/{admins.txt,verified-access.json} (written by
  the front-door region's owning host). config.local.txt is intentionally excluded
  so bot webhook credentials never leave the front-door host.

Multi-writer folders (shared-prefs/ and shared-accounts/) stay host-local until a
shared account route exists (audit Phase 7).
"""
from __future__ import annotations

import base64
import contextlib
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile
import time

import gaia_host
from gaia_host import Refused
import verified_admission

MAX_BUNDLE_BYTES = 16 * 1024 * 1024
FRONT_DOOR_ALLOWLIST = ('admins.txt', 'verified-access.json')
VALID_SCOPES = ('records', 'front_door')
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
