"""Fortress slots for a Pocket Stronghold 13 group (Fortress Mode).

The PS13 lobby (kind PS13_LOBBY) keeps the fortress store: data/fortresses/<id>/
fortress.json for each fortress, queued first come first served when a party embarks
or someone wants a sleeping fortress back. Each PS13_FORT region without a fixed "site"
is a slot the host lends to one fortress at a time. Every host service pass
(shard_group.supervise) runs serve():

1. Ask the lobby for its store (the fortresses lifecycle action), telling it how many
   fortresses would fit in free memory (recommended).
2. A slot that is loading reports running once its world is ready; one that does not
   come up in LOAD_MINUTES gives its fortress back to the queue.
3. A running slot that has been empty for PARK_EMPTY_MINUTES (or that sleeps) is asked
   to stop, which saves it. Once it is down its world save is copied back beside the
   fortress record (data/fortresses/<id>/save/), the lobby hears "parked" and the slot
   is free again.
4. While fewer fortresses run than the lobby's limit, the first fortress in the queue
   gets a free slot: the slot's cfg/fortress.json from what the lobby wrote for it
   (slot.json beside the record: site, first wagon, home civilization, neighbours and
   so on) with the roster, public and lobby port, its save copied in, the slot started, and the lobby told
   "loading" with the port. Lowering the limit never stops a running fortress.

Slot records: <root>/fortress-slots/<region>.json
  {"fortress": "a1b2c3d4", "phase": "loading|running|stopping", "since": t, "empty_since": t|null}
"""
from __future__ import annotations

import json
import re
import shutil
import time
from pathlib import Path

SLOTS_FOLDER = 'fortress-slots'
STORE = Path('data') / 'fortresses'
WORLD_SAVE = Path('data') / 'world_save' / 'current'
PARK_EMPTY_MINUTES = 10
LOAD_MINUTES = 20
FORTRESS_MB = 180  # compacted running fortress world + active-play headroom (~123 MB fresh boot, measured 2026-12-26)
FORTRESS_ID = re.compile(r'^[0-9a-f]{8}$')
SLOT_CONFIG = 'slot.json'  # the lobby's own cfg/fortress.json for the slot, beside the record


def slots_dir(group):
    return Path(group['root']) / SLOTS_FOLDER


def is_slot(region):
    """A PS13_FORT region the host lends to lobby fortresses (one with a fixed site is not)."""
    return region['kind'] == 'PS13_FORT' and not region.get('site')


def read_slot(group, region_id):
    try:
        record = json.loads((slots_dir(group) / (region_id + '.json')).read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return {}
    return record if isinstance(record, dict) and FORTRESS_ID.match(str(record.get('fortress', ''))) else {}


def write_slot(group, region_id, record):
    folder = slots_dir(group)
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / (region_id + '.json')
    if not record:
        path.unlink(missing_ok=True)
        return
    temporary = path.with_name(path.name + '.tmp')
    temporary.write_text(json.dumps(record, indent=1) + '\n', encoding='utf-8')
    temporary.replace(path)


def read_fortress(store, fortress_id):
    """The lobby's record of a fortress, or None."""
    if not FORTRESS_ID.match(fortress_id or ''):
        return None
    try:
        record = json.loads((store / fortress_id / 'fortress.json').read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return None
    return record if isinstance(record, dict) and record.get('id') == fortress_id else None


def read_slot_config(store, fortress_id):
    """What the lobby wrote for the slot (PS13's slot_config), or None from an older lobby."""
    try:
        config = json.loads((store / fortress_id / SLOT_CONFIG).read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return None
    return config if isinstance(config, dict) and config.get('fortress_id') == fortress_id else None


def slot_config(record, lobby_port, allow_private, written=None):
    """cfg/fortress.json for the slot: the site plus who may come in.

    PS13 owns the format. Everything the lobby wrote in slot.json, or in the record's site
    when there is none, goes through as it is: the slot checks it and ignores what it does
    not know. Only who may come in and the lobby's port are set here."""
    if written is not None:
        config = dict(written)
    else:
        config = dict(record['site']) if isinstance(record.get('site'), dict) else {}
        if isinstance(record.get('embark'), dict):
            config['embark'] = record['embark']
        config['banned'] = [key for key in record.get('banned') or [] if isinstance(key, str)]
        for key in ('ai_work', 'ai_rest'):
            if record.get(key) is not None:
                config[key] = record[key]
    owner = record.get('owner')
    roster = []
    for key in [owner] + list(record.get('members') or []) + list(record.get('whitelist') or []):
        if isinstance(key, str) and key and key not in roster:
            roster.append(key)
    config.update({'fortress_id': record['id'], 'fortress_name': str(record.get('name', ''))[:64], 'owner': owner,
                   'roster': roster, 'public': bool(record.get('public', True)) or not allow_private,
                   'lobby_port': lobby_port})
    return config


def replace_tree(source, target):
    """Copy the folder source over target whole: a copy beside it first, then a swap."""
    target = Path(target)
    fresh = target.with_name(target.name + '.new')
    old = target.with_name(target.name + '.old')
    shutil.rmtree(fresh, ignore_errors=True)
    shutil.rmtree(old, ignore_errors=True)
    shutil.copytree(source, fresh)
    if target.exists():
        target.replace(old)
    fresh.replace(target)
    shutil.rmtree(old, ignore_errors=True)


def recommended(free_mb, running):
    """How many fortresses could run at once: those running plus what fits in free memory."""
    if free_mb is None:
        return None
    return max(0, min(64, running + int(free_mb) // FORTRESS_MB))


class Lobby:
    """The lobby's lifecycle actions, through its region host."""

    def __init__(self, host):
        self.host = host

    def call(self, action, extra=None):
        token = self.host.token()
        if not token or not self.host.platform.listening(self.host.config['port']):
            return None
        return self.host.platform.query(self.host.config['port'], token, action, extra=extra)

    def fortresses(self, recommend=None):
        return self.call('fortresses', {'recommended': str(recommend)} if recommend is not None else None)

    def report(self, fortress_id, state, port=None):
        extra = {'id': fortress_id, 'state': state}
        if port:
            extra['port'] = str(port)
        return self.call('fortress_slot', extra)


def world_down(host):
    return not host.lock.exists() and not host.frozen() and not host.platform.listening(host.config['port'])


def due(group, hosts):
    """What the fortress slots should not wait half a minute for, read from disk alone:
    'loading' while a slot starts up, 'queued' while a fortress waits and a slot is free,
    or None."""
    if group.get('game') != 'ps13':
        return None
    lobby = next((h for r, h in hosts if r['kind'] == 'PS13_LOBBY'), None)
    slots = [r for r, _ in hosts if is_slot(r)]
    if lobby is None or not slots:
        return None
    held = [read_slot(group, r['id']) for r in slots]
    if any(record.get('phase') == 'loading' for record in held):
        return 'loading'
    if all(held):
        return None
    store = Path(lobby.repo) / STORE
    try:
        ids = [folder.name for folder in store.iterdir()]
    except OSError:
        return None
    return 'queued' if any((read_fortress(store, i) or {}).get('state') == 'queued' for i in ids) else None


def failed(done):
    """Whether a serve() pass hit something that trying again at once won't mend."""
    return 'lobby_error' in done or any(isinstance(slot, dict) and ('error' in slot or 'start_error' in slot)
                                        for slot in done.values())


def serve(group, hosts, now=None):
    """One pass over the group's fortress slots. hosts: (region, host) pairs.
    Returns what it did, by slot (empty when nothing changed)."""
    if group.get('game') != 'ps13':
        return {}
    now = time.time() if now is None else now
    lobby_pair = next(((r, h) for r, h in hosts if r['kind'] == 'PS13_LOBBY'), None)
    slots = [(r, h) for r, h in hosts if is_slot(r)]
    if lobby_pair is None or not slots:
        return {}
    lobby_region, lobby_host = lobby_pair
    lobby = Lobby(lobby_host)
    store = Path(lobby_host.repo) / STORE
    held = {r['id']: read_slot(group, r['id']) for r, _ in slots}
    running = sum(1 for record in held.values() if record)
    try:
        free_mb = lobby_host.platform.free_memory_mb()
    except (OSError, ValueError, AttributeError):
        free_mb = None
    try:
        snapshot = lobby.fortresses(recommended(free_mb, running))
    except (OSError, RuntimeError, ValueError) as error:
        return {'lobby_error': str(error)[:200]}
    if not snapshot:
        return {}  # the lobby is down: nothing moves until it is back
    done = {}
    retry_later = set()
    reported = set()

    def report(fortress_id, state, port=None):
        reported.add(fortress_id)
        try:
            lobby.report(fortress_id, state, port)
        except (OSError, RuntimeError, ValueError) as error:
            done.setdefault('report_errors', []).append('%s %s: %s' % (fortress_id, state, str(error)[:120]))

    for region, host in slots:
        name = region['id']
        record = held[name]
        if not record:
            continue
        fortress_id = record['fortress']
        port = host.config['port']
        try:
            if record['phase'] == 'loading':
                world = host.world() or {}
                if world.get('ready'):
                    record.update(phase='running', since=now, empty_since=None if world.get('clients') else now)
                    write_slot(group, name, record)
                    report(fortress_id, 'running', port)
                    done[name] = {'running': fortress_id}
                elif now - record.get('since', now) > LOAD_MINUTES * 60 or (world_down(host) and now - record.get('since', now) > 120):
                    record.update(phase='stopping', since=now, failed=True)
                    write_slot(group, name, record)
                    done[name] = {'load_timed_out': fortress_id}
                continue
            if record['phase'] == 'running':
                if world_down(host):
                    record.update(phase='stopping', since=now)  # it stopped on its own: park what it saved
                elif host.frozen():
                    done[name] = {'stopping': host.request('stop'), 'fortress': fortress_id}
                    record.update(phase='stopping', since=now)
                else:
                    world = host.world() or {}
                    if world.get('clients'):
                        record['empty_since'] = None
                    elif world.get('ready') and not world.get('busy'):
                        record['empty_since'] = record.get('empty_since') or now
                        if now - record['empty_since'] >= PARK_EMPTY_MINUTES * 60 and not host.lock.exists():
                            done[name] = {'stopping': host.request('stop'), 'fortress': fortress_id}
                            record.update(phase='stopping', since=now)
                write_slot(group, name, record)
                if record['phase'] != 'stopping':
                    continue
            # stopping: wait for the world to save and exit, then park the fortress.
            if not world_down(host):
                if not host.lock.exists() and (host.frozen() or host.platform.listening(port)):
                    done[name] = {'stopping': host.request('stop'), 'fortress': fortress_id}
                continue
            saved = Path(host.repo) / WORLD_SAVE
            if (saved / 'complete.txt').is_file() and (store / fortress_id).is_dir():
                replace_tree(saved, store / fortress_id / 'save')
            shutil.rmtree(saved, ignore_errors=True)
            (Path(host.repo) / 'cfg' / 'fortress.json').unlink(missing_ok=True)
            write_slot(group, name, {})
            held[name] = {}
            running -= 1
            state = 'queued' if record.get('failed') else 'parked'
            report(fortress_id, state)
            if record.get('failed'):
                retry_later.add(fortress_id)  # not straight back into a slot in the same pass
            done[name] = {state: fortress_id}
        except Exception as error:  # one slot's trouble never stops the others
            done[name] = {'error': str(error)[:200]}

    # A free slot that is up anyway (someone connected straight to its port): stop it
    # once it is empty, so it is free for the next fortress.
    for region, host in slots:
        if held[region['id']] or host.lock.exists() or world_down(host):
            continue
        world = {} if host.frozen() else (host.world() or {})
        if not world.get('clients') and not world.get('busy'):
            try:
                done[region['id']] = {'stopping_unheld': host.request('stop')}
            except Exception as error:
                done[region['id']] = {'error': str(error)[:200]}

    # Fortresses the lobby thinks are running that no slot holds (a lost start): asleep.
    holding = {record['fortress'] for record in held.values() if record}
    for entry in snapshot.get('fortresses') or []:
        if (isinstance(entry, dict) and entry.get('state') in ('loading', 'running') and entry.get('id') not in holding
                and entry.get('id') not in reported):
            report(entry['id'], 'parked')
            done.setdefault('reconciled', []).append(entry['id'])

    limit = snapshot.get('max_running')
    limit = limit if isinstance(limit, int) and limit >= 0 else 1
    allow_private = bool(snapshot.get('allow_private'))
    for fortress_id in snapshot.get('queue') or []:
        if running >= limit:
            break
        if fortress_id in holding or fortress_id in retry_later:
            continue
        free = next(((r, h) for r, h in slots if not held[r['id']] and world_down(h)), None)
        if free is None:
            break
        region, host = free
        record = read_fortress(store, fortress_id)
        if record is None:
            done.setdefault('unknown', []).append(fortress_id)
            continue
        name = region['id']
        try:
            repo = Path(host.repo)
            site = repo / 'cfg' / 'fortress.json'
            site.parent.mkdir(parents=True, exist_ok=True)
            site.write_text(json.dumps(slot_config(record, lobby_region['port'], allow_private, read_slot_config(store, fortress_id)), indent=2) + '\n', encoding='utf-8')
            saved = repo / WORLD_SAVE
            shutil.rmtree(saved, ignore_errors=True)
            if (store / fortress_id / 'save' / 'complete.txt').is_file():
                saved.parent.mkdir(parents=True, exist_ok=True)
                shutil.copytree(store / fortress_id / 'save', saved)
            write_slot(group, name, {'fortress': fortress_id, 'phase': 'loading', 'since': now, 'empty_since': None})
            held[name] = read_slot(group, name)
            started = host.request('start')
        except Exception as error:
            write_slot(group, name, {})
            held[name] = {}
            done.setdefault(name, {}).update(start_error=str(error)[:200], fortress=fortress_id)
            continue
        running += 1
        holding.add(fortress_id)
        report(fortress_id, 'loading', host.config['port'])
        done.setdefault(name, {}).update(loading=fortress_id, start=started)  # beside a park in this pass
    return done
