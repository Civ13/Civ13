"""Cross-region divine & faith state coordinator (mirrors tools/transfer_storage/nations.py).

Handles immutable IDs (god_id g_<8hex>, faith_id f_<8hex>), SQLite-backed
compare-and-swap (CAS) operations for reserves, pantheon governance, holy wars,
council votes, faith schisms, head elections, and relic claims, plus atomic
sharded snapshot publication with string Unix timestamps.
"""
import hashlib
import json
import os
import sqlite3
import tempfile
import time

DIVINE_OPS = (
    'reserve_add',
    'reserve_spend',
    'pantheon_patch',
    'god_adopt_faith',
    'holy_war_declare',
    'holy_war_end',
    'council_vote',
    'faith_schism',
    'faith_head_vote',
    'relic_claim',
)

PRIMORDIAL_SPHERES = ('Tempest', 'Hearth', 'Vitality', 'Umbra', 'Artifice', 'Sovereignty')
PANTHEON_MIN_GODS = 2
PANTHEON_MAX_GODS = 6
CORE_EMBER_FLOOR = 0.30
SURPLUS_DECAY_PER_DAY = 0.05
DAY_SECONDS = 86400


def make_god_id(seed):
    digest = hashlib.md5(f'god:{seed}'.encode('utf-8')).hexdigest()[:8]
    return f'g_{digest}'


def make_faith_id(seed):
    digest = hashlib.md5(f'faith:{seed}'.encode('utf-8')).hexdigest()[:8]
    return f'f_{digest}'


def valid_god_id(value):
    return type(value) is str and len(value) == 10 and value.startswith('g_') and all(c in '0123456789abcdef' for c in value[2:])


def valid_faith_id(value):
    return type(value) is str and len(value) == 10 and value.startswith('f_') and all(c in '0123456789abcdef' for c in value[2:])


def _atomic_write_json(path, payload):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(prefix='.tmp_divine_', suffix='.json', dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as handle:
            json.dump(payload, handle, sort_keys=True, separators=(',', ':'))
        os.replace(tmp_path, path)
    except Exception:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        raise


def _soft_decay_reserve(amount, cap, elapsed_seconds):
    if amount <= 0 or cap <= 0 or elapsed_seconds <= 0:
        return amount
    floor = cap * CORE_EMBER_FLOOR
    if amount <= floor:
        return amount
    days = elapsed_seconds / float(DAY_SECONDS)
    surplus = amount - floor
    decayed = surplus * ((1.0 - SURPLUS_DECAY_PER_DAY) ** days)
    return round(floor + max(0.0, decayed), 2)


class DivineFaithStore:
    """SQLite-backed CAS store for linked shard groups."""

    def __init__(self, db_path, now_fn=None):
        self.db_path = db_path
        self._now = now_fn or time.time
        self._conn = sqlite3.connect(db_path)
        self._conn.row_factory = sqlite3.Row
        self._init_schema()

    def close(self):
        self._conn.close()

    def _init_schema(self):
        with self._conn:
            self._conn.executescript('''
                CREATE TABLE IF NOT EXISTS gods (
                    god_id TEXT PRIMARY KEY,
                    name TEXT NOT NULL,
                    version INTEGER NOT NULL DEFAULT 1,
                    reserve REAL NOT NULL DEFAULT 0,
                    reserve_cap REAL NOT NULL DEFAULT 800,
                    reserve_updated_at INTEGER NOT NULL DEFAULT 0,
                    pantheon_id TEXT,
                    sphere TEXT,
                    data_json TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS faiths (
                    faith_id TEXT PRIMARY KEY,
                    name TEXT NOT NULL,
                    version INTEGER NOT NULL DEFAULT 1,
                    god_id TEXT,
                    parent_faith_id TEXT,
                    head_account TEXT,
                    data_json TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS pantheons (
                    pantheon_id TEXT PRIMARY KEY,
                    name TEXT NOT NULL,
                    version INTEGER NOT NULL DEFAULT 1,
                    data_json TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS holy_wars (
                    war_id TEXT PRIMARY KEY,
                    attacker_god_id TEXT NOT NULL,
                    defender_god_id TEXT NOT NULL,
                    state TEXT NOT NULL,
                    started_at INTEGER NOT NULL,
                    ended_at INTEGER
                );
                CREATE TABLE IF NOT EXISTS relics (
                    relic_id TEXT PRIMARY KEY,
                    owner_god_id TEXT,
                    holder_faith_id TEXT,
                    version INTEGER NOT NULL DEFAULT 1,
                    claimed_at INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS applied_ops (
                    op_id TEXT PRIMARY KEY,
                    op TEXT NOT NULL,
                    result_json TEXT NOT NULL,
                    applied_at INTEGER NOT NULL
                );
            ''')

    def ensure_god(self, god_id, name, reserve_cap=800, sphere=None, extra=None):
        if not valid_god_id(god_id):
            raise ValueError(f'invalid god_id: {god_id}')
        now = int(self._now())
        data = dict(extra or {})
        data.setdefault('domains', [])
        with self._conn:
            self._conn.execute(
                '''INSERT OR IGNORE INTO gods (god_id, name, reserve, reserve_cap, reserve_updated_at, sphere, data_json)
                   VALUES (?, ?, 0, ?, ?, ?, ?)''',
                (god_id, name, float(reserve_cap), now, sphere, json.dumps(data, sort_keys=True)),
            )

    def ensure_faith(self, faith_id, name, head_account=None, extra=None):
        if not valid_faith_id(faith_id):
            raise ValueError(f'invalid faith_id: {faith_id}')
        data = dict(extra or {})
        with self._conn:
            self._conn.execute(
                '''INSERT OR IGNORE INTO faiths (faith_id, name, head_account, data_json)
                   VALUES (?, ?, ?, ?)''',
                (faith_id, name, head_account, json.dumps(data, sort_keys=True)),
            )

    def apply_op(self, op_id, op, payload):
        if op not in DIVINE_OPS:
            return {'ok': False, 'error': 'unknown_op'}
        with self._conn:
            prior = self._conn.execute('SELECT result_json FROM applied_ops WHERE op_id = ?', (op_id,)).fetchone()
            if prior is not None:
                return json.loads(prior['result_json'])
            handler = getattr(self, f'_op_{op}')
            result = handler(payload)
            now = int(self._now())
            self._conn.execute(
                'INSERT INTO applied_ops (op_id, op, result_json, applied_at) VALUES (?, ?, ?, ?)',
                (op_id, op, json.dumps(result, sort_keys=True), now),
            )
            return result

    def _op_reserve_add(self, p):
        gid, amount = p['god_id'], float(p['amount'])
        if amount <= 0:
            return {'ok': False, 'error': 'non_positive'}
        row = self._conn.execute('SELECT * FROM gods WHERE god_id = ?', (gid,)).fetchone()
        if not row:
            return {'ok': False, 'error': 'missing_god'}
        now = int(self._now())
        base = _soft_decay_reserve(row['reserve'], row['reserve_cap'], now - row['reserve_updated_at'])
        new_val = min(row['reserve_cap'], round(base + amount, 2))
        self._conn.execute(
            'UPDATE gods SET reserve = ?, reserve_updated_at = ?, version = version + 1 WHERE god_id = ? AND version = ?',
            (new_val, now, gid, row['version']),
        )
        return {'ok': True, 'god_id': gid, 'reserve': new_val}

    def _op_reserve_spend(self, p):
        gid, amount = p['god_id'], float(p['amount'])
        expected_version = p.get('expected_version')
        if amount <= 0:
            return {'ok': False, 'error': 'non_positive'}
        row = self._conn.execute('SELECT * FROM gods WHERE god_id = ?', (gid,)).fetchone()
        if not row:
            return {'ok': False, 'error': 'missing_god'}
        if expected_version is not None and row['version'] != expected_version:
            return {'ok': False, 'error': 'version_conflict', 'version': row['version']}
        now = int(self._now())
        current = _soft_decay_reserve(row['reserve'], row['reserve_cap'], now - row['reserve_updated_at'])
        if current < amount:
            return {'ok': False, 'error': 'insufficient_reserve', 'reserve': current}
        new_val = round(current - amount, 2)
        cur = self._conn.execute(
            'UPDATE gods SET reserve = ?, reserve_updated_at = ?, version = version + 1 WHERE god_id = ? AND version = ?',
            (new_val, now, gid, row['version']),
        )
        if cur.rowcount != 1:
            return {'ok': False, 'error': 'cas_conflict'}
        return {'ok': True, 'god_id': gid, 'reserve': new_val, 'version': row['version'] + 1}

    def _op_pantheon_patch(self, p):
        pid, name = p['pantheon_id'], p['name']
        members = list(p.get('members') or [])
        spheres = dict(p.get('spheres') or {})
        if not (PANTHEON_MIN_GODS <= len(members) <= PANTHEON_MAX_GODS):
            return {'ok': False, 'error': 'pantheon_size'}
        used = set()
        for gid in members:
            sp = spheres.get(gid)
            if sp not in PRIMORDIAL_SPHERES or sp in used:
                return {'ok': False, 'error': 'sphere_conflict'}
            used.add(sp)
        existing = self._conn.execute('SELECT version FROM pantheons WHERE pantheon_id = ?', (pid,)).fetchone()
        data = {'members': members, 'spheres': spheres}
        if existing:
            self._conn.execute(
                'UPDATE pantheons SET name = ?, data_json = ?, version = version + 1 WHERE pantheon_id = ?',
                (name, json.dumps(data, sort_keys=True), pid),
            )
        else:
            self._conn.execute(
                'INSERT INTO pantheons (pantheon_id, name, version, data_json) VALUES (?, ?, 1, ?)',
                (pid, name, json.dumps(data, sort_keys=True)),
            )
        for gid in members:
            self._conn.execute(
                'UPDATE gods SET pantheon_id = ?, sphere = ?, version = version + 1 WHERE god_id = ?',
                (pid, spheres[gid], gid),
            )
        return {'ok': True, 'pantheon_id': pid, 'members': members}

    def _op_god_adopt_faith(self, p):
        gid, fid = p['god_id'], p['faith_id']
        row = self._conn.execute('SELECT version, god_id FROM faiths WHERE faith_id = ?', (fid,)).fetchone()
        if not row:
            return {'ok': False, 'error': 'missing_faith'}
        if row['god_id'] and row['god_id'] != gid:
            return {'ok': False, 'error': 'already_adopted'}
        self._conn.execute(
            'UPDATE faiths SET god_id = ?, version = version + 1 WHERE faith_id = ? AND version = ?',
            (gid, fid, row['version']),
        )
        return {'ok': True, 'god_id': gid, 'faith_id': fid}

    def _op_holy_war_declare(self, p):
        wid, att, dfn = p['war_id'], p['attacker_god_id'], p['defender_god_id']
        if att == dfn:
            return {'ok': False, 'error': 'self_war'}
        active = self._conn.execute(
            '''SELECT war_id FROM holy_wars WHERE state = 'active'
               AND ((attacker_god_id = ? AND defender_god_id = ?) OR (attacker_god_id = ? AND defender_god_id = ?))''',
            (att, dfn, dfn, att),
        ).fetchone()
        if active:
            return {'ok': False, 'error': 'already_at_war'}
        now = int(self._now())
        self._conn.execute(
            '''INSERT INTO holy_wars (war_id, attacker_god_id, defender_god_id, state, started_at)
               VALUES (?, ?, ?, 'active', ?)''',
            (wid, att, dfn, now),
        )
        return {'ok': True, 'war_id': wid, 'state': 'active'}

    def _op_holy_war_end(self, p):
        wid = p['war_id']
        now = int(self._now())
        cur = self._conn.execute(
            "UPDATE holy_wars SET state = 'ended', ended_at = ? WHERE war_id = ? AND state = 'active'",
            (now, wid),
        )
        if cur.rowcount != 1:
            return {'ok': False, 'error': 'not_active'}
        return {'ok': True, 'war_id': wid, 'state': 'ended'}

    def _op_council_vote(self, p):
        pid, voter_gid, choice = p['pantheon_id'], p['god_id'], p['choice']
        row = self._conn.execute('SELECT data_json, version FROM pantheons WHERE pantheon_id = ?', (pid,)).fetchone()
        if not row:
            return {'ok': False, 'error': 'missing_pantheon'}
        data = json.loads(row['data_json'])
        votes = data.setdefault('council_votes', {})
        votes[voter_gid] = choice
        self._conn.execute(
            'UPDATE pantheons SET data_json = ?, version = version + 1 WHERE pantheon_id = ? AND version = ?',
            (json.dumps(data, sort_keys=True), pid, row['version']),
        )
        return {'ok': True, 'pantheon_id': pid, 'votes': votes}

    def _op_faith_schism(self, p):
        parent_fid, new_fid, new_name, head_account = p['parent_faith_id'], p['faith_id'], p['name'], p.get('head_account')
        if not valid_faith_id(new_fid):
            return {'ok': False, 'error': 'invalid_faith_id'}
        parent = self._conn.execute('SELECT faith_id FROM faiths WHERE faith_id = ?', (parent_fid,)).fetchone()
        if not parent:
            return {'ok': False, 'error': 'missing_parent'}
        data = {'schism_at': str(int(self._now()))}
        self._conn.execute(
            '''INSERT INTO faiths (faith_id, name, parent_faith_id, head_account, data_json)
               VALUES (?, ?, ?, ?, ?)''',
            (new_fid, new_name, parent_fid, head_account, json.dumps(data, sort_keys=True)),
        )
        return {'ok': True, 'faith_id': new_fid, 'parent_faith_id': parent_fid}

    def _op_faith_head_vote(self, p):
        fid, voter, candidate = p['faith_id'], p['voter'], p['candidate']
        row = self._conn.execute('SELECT data_json, version FROM faiths WHERE faith_id = ?', (fid,)).fetchone()
        if not row:
            return {'ok': False, 'error': 'missing_faith'}
        data = json.loads(row['data_json'])
        votes = data.setdefault('votes', {})
        votes[voter] = candidate
        counts = {}
        for c in votes.values():
            counts[c] = counts.get(c, 0) + 1
        winner = None
        for c, n in counts.items():
            if n >= 3:
                winner = c
                break
        head_update = None
        if winner:
            head_update = winner
            data['votes'] = {}
        self._conn.execute(
            'UPDATE faiths SET head_account = COALESCE(?, head_account), data_json = ?, version = version + 1 WHERE faith_id = ? AND version = ?',
            (head_update, json.dumps(data, sort_keys=True), fid, row['version']),
        )
        return {'ok': True, 'faith_id': fid, 'winner': winner}

    def _op_relic_claim(self, p):
        rid, gid, fid = p['relic_id'], p.get('god_id'), p.get('faith_id')
        expected = p.get('expected_version')
        now = int(self._now())
        row = self._conn.execute('SELECT version FROM relics WHERE relic_id = ?', (rid,)).fetchone()
        if row:
            if expected is not None and row['version'] != expected:
                return {'ok': False, 'error': 'version_conflict', 'version': row['version']}
            self._conn.execute(
                'UPDATE relics SET owner_god_id = ?, holder_faith_id = ?, claimed_at = ?, version = version + 1 WHERE relic_id = ? AND version = ?',
                (gid, fid, now, rid, row['version']),
            )
            return {'ok': True, 'relic_id': rid, 'version': row['version'] + 1}
        self._conn.execute(
            'INSERT INTO relics (relic_id, owner_god_id, holder_faith_id, version, claimed_at) VALUES (?, ?, ?, 1, ?)',
            (rid, gid, fid, now),
        )
        return {'ok': True, 'relic_id': rid, 'version': 1}

    def export_snapshots(self, out_dir):
        now_s = str(int(self._now()))
        gods = {}
        reserves = {}
        for r in self._conn.execute('SELECT * FROM gods'):
            gods[r['god_id']] = {
                'god_id': r['god_id'],
                'name': r['name'],
                'version': r['version'],
                'pantheon_id': r['pantheon_id'],
                'sphere': r['sphere'],
                'updated_at': str(r['reserve_updated_at']),
            }
            reserves[r['god_id']] = {
                'reserve': r['reserve'],
                'cap': r['reserve_cap'],
                'updated_at': str(r['reserve_updated_at']),
                'version': r['version'],
            }
        pantheons = {}
        for r in self._conn.execute('SELECT * FROM pantheons'):
            pantheons[r['pantheon_id']] = {
                'pantheon_id': r['pantheon_id'],
                'name': r['name'],
                'version': r['version'],
                'data': json.loads(r['data_json']),
            }
        faith_ids = []
        faiths_dir = os.path.join(out_dir, 'faiths')
        for r in self._conn.execute('SELECT * FROM faiths'):
            faith_ids.append(r['faith_id'])
            _atomic_write_json(
                os.path.join(faiths_dir, f"{r['faith_id']}.json"),
                {
                    'faith_id': r['faith_id'],
                    'name': r['name'],
                    'version': r['version'],
                    'god_id': r['god_id'],
                    'parent_faith_id': r['parent_faith_id'],
                    'head_account': r['head_account'],
                    'data': json.loads(r['data_json']),
                    'exported_at': now_s,
                },
            )
        _atomic_write_json(os.path.join(out_dir, 'pantheon.json'), {'gods': gods, 'pantheons': pantheons, 'exported_at': now_s})
        _atomic_write_json(os.path.join(out_dir, 'reserve.json'), {'reserves': reserves, 'exported_at': now_s})
        _atomic_write_json(os.path.join(out_dir, 'index.json'), {'gods': sorted(gods.keys()), 'faiths': sorted(faith_ids), 'exported_at': now_s})
