"""Durable, expiring orbital gameplay events, kept apart from best-effort chat.

The source prepares before spending shells and commits afterwards. The target
agent persists receipt and grants one world claim. A world reports scheduling
or rejection; the target agent never grants a second claim, even across a
restart. This is not an atomic transaction with either DreamDaemon save.
"""
import json
import re
import time

from tools.transfer_storage.radio import ID, RadioError, RadioRelay

ACTION_ID = re.compile(r'[0-9a-f]{32}')
FLIGHT_SECONDS = 30
ACK_GRACE = 15
RETENTION = 7 * 86400
CAPACITY = 2048
BATCH = 10
FINAL = frozenset({'scheduled', 'rejected', 'expired', 'uncertain'})


class OrbitalActions:
    def __init__(self, store, clock=time.time):
        self.store = store
        self.clock = clock
        self.db = store.db
        self.db.execute("""CREATE TABLE IF NOT EXISTS orbital_actions (
            direction TEXT NOT NULL, id TEXT NOT NULL, envelope TEXT NOT NULL,
            state TEXT NOT NULL, expires REAL NOT NULL, PRIMARY KEY (direction,id)
        )""")
        self.db.execute("""CREATE INDEX IF NOT EXISTS orbital_actions_state
            ON orbital_actions(direction,state,expires,id)""")

    @staticmethod
    def ident(body):
        ident = body.get('id')
        if not isinstance(ident, str) or not ACTION_ID.fullmatch(ident):
            raise RadioError('invalid orbital action ID')
        return ident

    def _row(self, direction, ident):
        return self.db.execute(
            'SELECT envelope,state,expires FROM orbital_actions WHERE direction=? AND id=?',
            (direction, ident)).fetchone()

    def _update(self, direction, ident, state):
        self.db.execute('UPDATE orbital_actions SET state=? WHERE direction=? AND id=?',
                        (state, direction, ident))

    def _prune(self):
        self.db.execute('DELETE FROM orbital_actions WHERE expires < ?', (self.clock() - RETENTION,))

    def _add(self, direction, ident, envelope, expires, state):
        self._prune()
        count, = self.db.execute('SELECT COUNT(*) FROM orbital_actions WHERE direction=?', (direction,)).fetchone()
        if count >= CAPACITY:
            raise RadioError('orbital action store is full')
        self.db.execute('INSERT INTO orbital_actions VALUES (?,?,?,?,?)',
                        (direction, ident, envelope, state, expires))

    def _state(self, direction, ident, row):
        if row is None:
            return 'unknown'
        _, state, expires = row
        age = self.clock() - expires
        if age >= 0 and state in {'prepared', 'queued', 'received'}:
            state = 'expired'
        elif age >= ACK_GRACE and state in {'offered', 'claimed'}:
            state = 'uncertain'
        if state != row[1]:
            self._update(direction, ident, state)
        return state

    def prepare(self, body):
        ident = self.ident(body)
        value = body.get('envelope')
        if type(value) is not dict:
            raise RadioError('orbital action needs an envelope')
        clean = RadioRelay._strike_fields(value)
        if clean['target'] == self.store.region:
            raise RadioError('orbital action must target another region')
        clean.update(id=ident, source=self.store.region, group=self.store.group)
        encoded = json.dumps(clean, sort_keys=True)
        row = self._row('out', ident)
        if row is not None:
            if row[0] != encoded:
                raise RadioError('orbital action ID already used')
            return {'state': self._state('out', ident, row)}
        self._add('out', ident, encoded, self.clock() + FLIGHT_SECONDS, 'prepared')
        return {'state': 'prepared'}

    def commit(self, body):
        ident = self.ident(body)
        state = self._state('out', ident, self._row('out', ident))
        if state == 'prepared':
            self._update('out', ident, 'queued')
            state = 'queued'
        return {'state': state}

    def status(self, body):
        ident = self.ident(body)
        return {'state': self._state('out', ident, self._row('out', ident))}

    def outbox(self):
        now = self.clock()
        self.db.execute("""UPDATE orbital_actions SET state='expired'
            WHERE direction='out' AND state IN ('prepared','queued') AND expires<=?""", (now,))
        self.db.execute("""UPDATE orbital_actions SET state='uncertain'
            WHERE direction='out' AND state='offered' AND expires<=?""", (now - ACK_GRACE,))
        rows = self.db.execute("""SELECT id,envelope,expires FROM orbital_actions WHERE direction='out'
            AND state IN ('queued','offered') ORDER BY expires,id LIMIT ?""", (BATCH,)).fetchall()
        for ident, _, _ in rows:
            self._update('out', ident, 'offered')
        return {'actions': [dict(json.loads(data), expires=expires) for _, data, expires in rows]}

    def receive(self, body):
        value = body.get('action')
        if type(value) is not dict:
            raise RadioError('orbital action must be an object')
        ident = self.ident(value)
        source, group, expires = value.get('source'), value.get('group'), value.get('expires')
        now = self.clock()
        if (not isinstance(source, str) or not ID.fullmatch(source) or source == self.store.region
                or group != self.store.group or value.get('target') != self.store.region
                or type(expires) not in (int, float) or not now - RETENTION <= expires <= now + FLIGHT_SECONDS):
            raise RadioError('wrong origin, destination or deadline for orbital action')
        clean = RadioRelay._strike_fields(value)
        clean.update(id=ident, source=source, group=group)
        encoded = json.dumps(clean, sort_keys=True)
        row = self._row('in', ident)
        if row is not None:
            if row[0] != encoded or row[2] != expires:
                raise RadioError('orbital action ID already used')
            return {'state': self._state('in', ident, row)}
        if expires <= now:
            return {'state': 'expired'}
        self._add('in', ident, encoded, expires, 'received')
        return {'state': 'received'}

    def inbox(self):
        rows = self.db.execute("""SELECT envelope FROM orbital_actions WHERE direction='in'
            AND state='received' AND expires>? ORDER BY expires,id LIMIT ?""", (self.clock(), BATCH)).fetchall()
        return {'actions': [json.loads(data) for (data,) in rows]}

    def claim(self, body):
        ident = self.ident(body)
        updated = self.db.execute("""UPDATE orbital_actions SET state='claimed'
            WHERE direction='in' AND id=? AND state='received' AND expires>?""",
                                  (ident, self.clock()))
        return {'granted': updated.rowcount == 1}

    def finish(self, body):
        ident = self.ident(body)
        result = body.get('state')
        if result not in ('scheduled', 'rejected'):
            raise RadioError('unknown orbital action result')
        state = self._state('in', ident, self._row('in', ident))
        if state == 'claimed':
            self._update('in', ident, result)
            state = result
        return {'state': state}

    def settle(self, body):
        ident = self.ident(body)
        final = body.get('state')
        if not isinstance(final, str) or final not in FINAL:
            raise RadioError('unknown orbital destination result')
        row = self._row('out', ident)
        if row and row[1] == 'offered':
            self._update('out', ident, final)
        return self.status(body)


def relay_once(regions, group, call):
    """Keep source rows until a matching destination reports a terminal result."""
    def request(peer, route, body=None):
        try:
            answer = call(*peer, route, body, timeout=0.5)
        except (OSError, ValueError):
            return {}
        result = answer.get('result') if isinstance(answer, dict) and answer.get('ok') else None
        return result if isinstance(result, dict) else {}

    unavailable = set()
    for name, origin in regions.items():
        actions = request(origin, '/orbit-actions/outbox').get('actions')
        if not isinstance(actions, list):
            continue
        for action in actions[:BATCH]:
            if not isinstance(action, dict) or action.get('source') != name or action.get('group') != group:
                continue
            target = action.get('target')
            if not isinstance(target, str) or target not in regions or target == name or target in unavailable:
                continue
            answer = request(regions[target], '/orbit-actions/receive', {'action': action})
            if not answer:
                unavailable.add(target)  # at most one slow delivery attempt per target each pass
                continue
            state = answer.get('state')
            if isinstance(state, str) and state in FINAL:
                request(origin, '/orbit-actions/settle', {'id': action.get('id'), 'state': state})
