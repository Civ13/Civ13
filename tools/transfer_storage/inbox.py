"""Durable cross-region SQLite inbox (asleep/cold-safe).

Messages sent to an asleep, stopped, or temporarily unreachable region are
persisted in SQLite without ever waking the target region. When the target
region comes back online and polls, it drains pending rows and acknowledges
them idempotently.
"""
import json
import re
import time

DEFAULT_MAX_PER_REGION = 1000
DEFAULT_TTL_SECONDS = 7 * 86400
MAX_TTL_SECONDS = 30 * 86400
MAX_PAYLOAD_BYTES = 65536
MAX_DRAIN_LIMIT = 200
_ID_RE = re.compile(r'^[a-z0-9_-]{1,64}$')
_KIND_RE = re.compile(r'^[a-z0-9_.-]{1,64}$')

DURABLE_KINDS = frozenset({
    'relay-dm',
    'relay-ticket-resolved',
    'relay-notice',
    'relay-tooc',
    'uplink-mail',
})


class InboxError(ValueError):
    """Raised when an inbox request is malformed or refused."""


def init_inbox(db):
    """Creates the durable inbox table and index if missing."""
    db.execute('''CREATE TABLE IF NOT EXISTS inbox (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        target_region TEXT NOT NULL,
        sender_region TEXT NOT NULL,
        kind TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at REAL NOT NULL,
        expires_at REAL NOT NULL,
        acked_at REAL
    )''')
    db.execute('''CREATE INDEX IF NOT EXISTS idx_inbox_target_pending
        ON inbox(target_region, acked_at, id)''')


def _valid_region(name, label):
    if not isinstance(name, str) or not _ID_RE.match(name):
        raise InboxError(f'invalid {label}')
    return name


def _valid_kind(kind):
    if not isinstance(kind, str) or not _KIND_RE.match(kind):
        raise InboxError('invalid kind')
    return kind


def _encode_payload(payload):
    if isinstance(payload, str):
        raw = payload
        try:
            json.loads(raw)
        except ValueError as exc:
            raise InboxError('payload_json must be valid JSON') from exc
    elif isinstance(payload, (dict, list)):
        raw = json.dumps(payload, separators=(',', ':'), sort_keys=True)
    else:
        raise InboxError('payload must be an object, list, or JSON string')
    if len(raw.encode('utf-8')) > MAX_PAYLOAD_BYTES:
        raise InboxError('payload exceeds maximum size')
    return raw


class DurableInbox:
    """Bounded, TTL-enforced SQLite inbox keyed by target_region."""

    def __init__(self, db, max_per_region=DEFAULT_MAX_PER_REGION, default_ttl=DEFAULT_TTL_SECONDS):
        self.db = db
        self.max_per_region = max(1, int(max_per_region))
        self.default_ttl = max(1, min(MAX_TTL_SECONDS, int(default_ttl)))
        init_inbox(self.db)

    def prune(self, target_region=None, now=None):
        """Removes expired unacked rows and old acked rows."""
        ts = time.time() if now is None else float(now)
        if target_region is not None:
            cur = self.db.execute(
                'DELETE FROM inbox WHERE target_region = ? AND (expires_at <= ? OR acked_at IS NOT NULL)',
                (target_region, ts),
            )
        else:
            cur = self.db.execute(
                'DELETE FROM inbox WHERE expires_at <= ? OR (acked_at IS NOT NULL AND acked_at <= ?)',
                (ts, ts - 3600),
            )
        return cur.rowcount or 0

    def send(self, target_region, sender_region, kind, payload, ttl=None, now=None):
        """Persist one message durably without waking target_region."""
        target = _valid_region(target_region, 'target_region')
        sender = _valid_region(sender_region, 'sender_region')
        clean_kind = _valid_kind(kind)
        payload_json = _encode_payload(payload)
        ts = time.time() if now is None else float(now)
        if ttl is None:
            ttl_sec = self.default_ttl
        else:
            if not isinstance(ttl, (int, float)) or ttl <= 0:
                raise InboxError('ttl must be positive seconds')
            ttl_sec = min(MAX_TTL_SECONDS, float(ttl))
        expires_at = ts + ttl_sec

        dropped = 0
        self.db.execute('BEGIN IMMEDIATE')
        try:
            self.db.execute(
                'DELETE FROM inbox WHERE target_region = ? AND expires_at <= ?',
                (target, ts),
            )
            pending = self.db.execute(
                'SELECT COUNT(*) FROM inbox WHERE target_region = ? AND acked_at IS NULL',
                (target,),
            ).fetchone()[0]
            if pending >= self.max_per_region:
                excess = pending - self.max_per_region + 1
                cur = self.db.execute(
                    '''DELETE FROM inbox WHERE id IN (
                        SELECT id FROM inbox
                        WHERE target_region = ? AND acked_at IS NULL
                        ORDER BY id ASC LIMIT ?
                    )''',
                    (target, excess),
                )
                dropped = cur.rowcount or 0
            cur = self.db.execute(
                '''INSERT INTO inbox
                   (target_region, sender_region, kind, payload_json, created_at, expires_at, acked_at)
                   VALUES (?, ?, ?, ?, ?, ?, NULL)''',
                (target, sender, clean_kind, payload_json, ts, expires_at),
            )
            row_id = cur.lastrowid
            self.db.execute('COMMIT')
        except BaseException:
            if self.db.in_transaction:
                self.db.execute('ROLLBACK')
            raise
        return {
            'id': row_id,
            'target_region': target,
            'sender_region': sender,
            'kind': clean_kind,
            'created_at': ts,
            'expires_at': expires_at,
            'dropped': dropped,
        }

    def drain(self, target_region, limit=50, kind=None, now=None):
        """Returns up to limit unacked, unexpired messages for target_region (oldest first)."""
        target = _valid_region(target_region, 'target_region')
        clean_kind = _valid_kind(kind) if kind is not None else None
        if not isinstance(limit, int) or limit < 1:
            limit = 50
        limit = min(MAX_DRAIN_LIMIT, limit)
        ts = time.time() if now is None else float(now)
        if self.db.execute(
            'SELECT 1 FROM inbox WHERE target_region = ? AND expires_at <= ? LIMIT 1',
            (target, ts),
        ).fetchone():
            self.db.execute(
                'DELETE FROM inbox WHERE target_region = ? AND expires_at <= ?',
                (target, ts),
            )
        if clean_kind is not None:
            rows = self.db.execute(
                '''SELECT id, target_region, sender_region, kind, payload_json, created_at, expires_at
                   FROM inbox
                   WHERE target_region = ? AND acked_at IS NULL AND kind = ? AND expires_at > ?
                   ORDER BY id ASC LIMIT ?''',
                (target, clean_kind, ts, limit),
            ).fetchall()
        else:
            rows = self.db.execute(
                '''SELECT id, target_region, sender_region, kind, payload_json, created_at, expires_at
                   FROM inbox
                   WHERE target_region = ? AND acked_at IS NULL AND expires_at > ?
                   ORDER BY id ASC LIMIT ?''',
                (target, ts, limit),
            ).fetchall()
        messages = []
        for row_id, tgt, snd, knd, payload_json, created_at, expires_at in rows:
            try:
                decoded = json.loads(payload_json)
            except ValueError:
                decoded = None
            messages.append({
                'id': row_id,
                'target_region': tgt,
                'sender_region': snd,
                'kind': knd,
                'payload_json': payload_json,
                'payload': decoded,
                'created_at': created_at,
                'expires_at': expires_at,
            })
        return messages

    def drain_outbound(self, exclude_target, limit=50, now=None):
        """Returns up to limit unacked, unexpired messages NOT targeting exclude_target (1 query)."""
        excluded = _valid_region(exclude_target, 'exclude_target')
        if not isinstance(limit, int) or limit < 1:
            limit = 50
        limit = min(MAX_DRAIN_LIMIT, limit)
        ts = time.time() if now is None else float(now)
        if self.db.execute(
            'SELECT 1 FROM inbox WHERE target_region != ? AND expires_at <= ? LIMIT 1',
            (excluded, ts),
        ).fetchone():
            self.db.execute(
                'DELETE FROM inbox WHERE target_region != ? AND expires_at <= ?',
                (excluded, ts),
            )
        rows = self.db.execute(
            '''SELECT id, target_region, sender_region, kind, payload_json, created_at, expires_at
               FROM inbox
               WHERE target_region != ? AND acked_at IS NULL AND expires_at > ?
               ORDER BY id ASC LIMIT ?''',
            (excluded, ts, limit),
        ).fetchall()
        messages = []
        for row_id, tgt, snd, knd, payload_json, created_at, expires_at in rows:
            try:
                decoded = json.loads(payload_json)
            except ValueError:
                decoded = None
            messages.append({
                'id': row_id,
                'target_region': tgt,
                'sender_region': snd,
                'kind': knd,
                'payload_json': payload_json,
                'payload': decoded,
                'created_at': created_at,
                'expires_at': expires_at,
            })
        return messages

    def ack(self, target_region, ids, now=None):
        """Idempotently acknowledges message ids belonging to target_region."""
        target = _valid_region(target_region, 'target_region')
        if not isinstance(ids, list):
            raise InboxError('ids must be a list of integers')
        clean_ids = []
        for raw_id in ids[:MAX_DRAIN_LIMIT]:
            if isinstance(raw_id, int) and not isinstance(raw_id, bool) and raw_id > 0:
                clean_ids.append(raw_id)
        if not clean_ids:
            return {'acked': 0, 'ids': []}
        ts = time.time() if now is None else float(now)
        placeholders = ','.join('?' for _ in clean_ids)
        params = [ts, target, *clean_ids]
        self.db.execute('BEGIN IMMEDIATE')
        try:
            cur = self.db.execute(
                f'''UPDATE inbox SET acked_at = ?
                    WHERE target_region = ? AND acked_at IS NULL AND id IN ({placeholders})''',
                params,
            )
            acked = cur.rowcount or 0
            self.db.execute('COMMIT')
        except BaseException:
            if self.db.in_transaction:
                self.db.execute('ROLLBACK')
            raise
        return {'acked': acked, 'ids': clean_ids}

    def depth(self, target_region, now=None):
        """Returns the count of unacked, unexpired messages for target_region."""
        target = _valid_region(target_region, 'target_region')
        ts = time.time() if now is None else float(now)
        row = self.db.execute(
            'SELECT COUNT(*) FROM inbox WHERE target_region = ? AND acked_at IS NULL AND expires_at > ?',
            (target, ts),
        ).fetchone()
        return int(row[0]) if row else 0

    def pending_targets(self, exclude_region=None, now=None):
        """Returns distinct target regions with unacked, unexpired messages."""
        ts = time.time() if now is None else float(now)
        if exclude_region is not None:
            rows = self.db.execute(
                '''SELECT DISTINCT target_region FROM inbox
                   WHERE acked_at IS NULL AND expires_at > ? AND target_region != ?
                   ORDER BY target_region ASC''',
                (ts, exclude_region),
            ).fetchall()
        else:
            rows = self.db.execute(
                '''SELECT DISTINCT target_region FROM inbox
                   WHERE acked_at IS NULL AND expires_at > ?
                   ORDER BY target_region ASC''',
                (ts,),
            ).fetchall()
        return [r[0] for r in rows]
