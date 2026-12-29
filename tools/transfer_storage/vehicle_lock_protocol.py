"""Region-local outbox for vehicle locks: no authority is inferred from vehicle data."""
import json
from pathlib import Path
import re
import time

from tools.transfer_storage.vehicle_lock_checkpoint import _read_slot, LOCK_ID
from tools.transfer_storage.vehicle_lock_relay import _digest, _lock_identity


def _valid_trip(value):
    return type(value) is str and bool(re.fullmatch(r'[0-9a-f]{32}', value))


def lock_profile(root, vehicle, missing=False):
    if root is None or type(vehicle) is not str or not LOCK_ID.fullmatch(vehicle):
        raise ValueError('vehicle lock service is not configured')
    root = Path(root)
    if root.is_symlink() or not root.is_dir():
        raise ValueError('vehicle lock store is not available')
    directory = root / vehicle
    if not directory.exists() and not directory.is_symlink() and missing:
        return None
    if directory.is_symlink() or not directory.is_dir():
        raise ValueError('vehicle lock checkpoint directory is unavailable')
    a, b = (_read_slot(directory, vehicle, slot) for slot in (0, 1))
    if not (a or b) or a and b and abs(a[0] - b[0]) != 1:
        raise ValueError('vehicle lock checkpoint revisions are inconsistent')
    _, profile = max((slot for slot in (a, b) if slot), key=lambda slot: slot[0])
    key = profile.get('issued_key_id')
    if profile.get('vehicle_key_state') != 'committed' or type(key) is not str or not LOCK_ID.fullmatch(key):
        raise ValueError('vehicle lock profile is not committed')
    return dict(vehicle=vehicle, generation=profile['key_generation'], issued_key=key)


def wire_lock_identity(items):
    """Return None only for transfers that genuinely have no physical vehicle lock."""
    # The surrounding escrow parser still owns malformed envelope errors.
    return _lock_identity(items, optional=True) if isinstance(items, list) else None


class VehicleLockQueue:
    def init_vehicle_locks(self):
        self.db.execute('''CREATE TABLE IF NOT EXISTS vehicle_lock_outbound (
            trip TEXT PRIMARY KEY, peer TEXT NOT NULL, tid TEXT NOT NULL,
            record TEXT NOT NULL, state TEXT NOT NULL, expires INTEGER NOT NULL)''')
        self.db.execute('''CREATE UNIQUE INDEX IF NOT EXISTS vehicle_lock_active_channel
            ON vehicle_lock_outbound(peer) WHERE state IN ('pending','ready','used')''')
        self.db.execute('''CREATE TABLE IF NOT EXISTS vehicle_lock_inbound (
            trip TEXT PRIMARY KEY, tid TEXT NOT NULL, record TEXT NOT NULL,
            state TEXT NOT NULL)''')

    @staticmethod
    def _wire_lock_json(record):
        return json.dumps(record, sort_keys=True, separators=(',', ':'))

    def request_vehicle_lock(self, trip, peer, items, root):
        from tools.transfer_storage.region import OUT, transfer_id
        if not _valid_trip(trip):
            raise ValueError('invalid vehicle lock request identity')
        identity = wire_lock_identity(items)
        if identity is None:
            raise ValueError('lock reservation has no keyed vehicle')
        live = lock_profile(root, identity[0])
        if live['generation'] != identity[1]:
            raise ValueError('vehicle lock generation changed')
        with self._tx():
            self._require_open()
            if self._active(OUT, peer) or self.db.execute(
                    'SELECT 1 FROM outbox WHERE direction=? AND peer=?', (OUT, peer)).fetchone():
                raise ValueError('the previous transfer is still active')
            epoch, settled = self._fence(OUT, peer)
            sequence = settled + 1
            tid = transfer_id(self.group, self.region, peer, epoch, sequence)
            body = dict(live, trip=trip, source=self.region, destination=peer, transfer_id=tid,
                        sequence=sequence, channel_epoch=epoch, digest=_digest(items))
            record = self._wire_lock_json(body)
            row = self.db.execute('SELECT record,state FROM vehicle_lock_outbound WHERE trip=?', (trip,)).fetchone()
            if row and row[0] != record:
                raise ValueError('vehicle lock reservation changed')
            if not row:
                busy = self.db.execute('''SELECT 1 FROM vehicle_lock_outbound WHERE peer=?
                    AND state IN ('pending','ready','used','cancelled','refused')''', (peer,)).fetchone()
                if busy:
                    raise ValueError('another vehicle lock reservation is active')
                self.db.execute('INSERT INTO vehicle_lock_outbound VALUES (?,?,?,?,?,?)',
                                (trip, peer, tid, record, 'pending', int(time.time()) + 45))
            return {'state': row[1] if row else 'pending'}

    def vehicle_lock_requests(self):
        with self._tx():
            # Safe expiry: an escrow that accepted the grant has state 'used'
            # in the same transaction as its tentative source effect.
            self.db.execute("""UPDATE vehicle_lock_outbound SET state='cancelled'
                WHERE state IN ('pending','ready','refused') AND expires <= ?""", (int(time.time()),))
            return [dict(record=json.loads(record), state=state) for record, state in self.db.execute(
                """SELECT record,state FROM vehicle_lock_outbound WHERE state IN ('pending','cancelled')
                   ORDER BY state, rowid LIMIT 16""")]

    def reply_vehicle_lock(self, record, decision):
        if decision not in ('ready', 'refused', 'retired'):
            raise ValueError('invalid vehicle lock reservation decision')
        with self._tx():
            row = self.db.execute('SELECT record,state FROM vehicle_lock_outbound WHERE trip=?',
                                  (record['trip'],)).fetchone()
            if not row or self._wire_lock_json(record) != row[0]:
                raise ValueError('vehicle lock reply no longer matches its request')
            valid = {'ready': ('pending', 'ready'), 'refused': ('pending', 'refused'),
                     'retired': ('cancelled', 'retired')}
            if row[1] not in valid[decision]:
                return False
            self.db.execute('UPDATE vehicle_lock_outbound SET state=? WHERE trip=?',
                            (decision, record['trip']))
            return True

    def cancel_vehicle_lock(self, trip):
        from tools.transfer_storage.region import REMOVE, REQUESTED, TENTATIVE
        if not _valid_trip(trip):
            raise ValueError('invalid vehicle lock request identity')
        with self._tx():
            row = self.db.execute('SELECT tid,state FROM vehicle_lock_outbound WHERE trip=?', (trip,)).fetchone()
            if not row:
                # An abandoned HTTP request must not create the intent later.
                self.db.execute('INSERT INTO vehicle_lock_outbound VALUES (?,?,?,?,?,?)', (trip, '', '', '{}', 'retired', 0))
                return True
            tid, state = row
            if state == 'used':
                active = self._active_by_id(tid)
                effect_id = tid + ':' + REMOVE
                effect = self.db.execute('SELECT state FROM effect WHERE effect_id=?', (effect_id,)).fetchone()
                if active is None or active[4] != REQUESTED or effect != (TENTATIVE,):
                    return False
                self._void(effect_id, tid, REMOVE)
            self.db.execute("""UPDATE vehicle_lock_outbound SET state='cancelled' WHERE trip=?
                               AND state IN ('pending','ready','used','refused')""", (trip,))
            return True

    def cancel_abandoned_vehicle_locks(self):
        self.db.execute("""UPDATE vehicle_lock_outbound SET state='cancelled'
                           WHERE state IN ('pending','ready','refused')""")

    def use_vehicle_lock(self, trip, tid, items):
        row = self.db.execute('SELECT record,state,expires FROM vehicle_lock_outbound WHERE trip=? AND tid=?',
                              (trip, tid)).fetchone()
        if not row or row[1] != 'ready' or row[2] <= int(time.time()) or json.loads(row[0])['digest'] != _digest(items):
            raise ValueError('vehicle lock needs exact destination readiness before escrow')
        self.db.execute("UPDATE vehicle_lock_outbound SET state='used' WHERE trip=?", (trip,))

    def outbound_vehicle_lock(self, tid):
        row = self.db.execute('SELECT record FROM vehicle_lock_outbound WHERE tid=? AND state=\'used\'',
                              (tid,)).fetchone()
        return json.loads(row[0]) if row else None

    def stage_vehicle_lock(self, record, root):
        from tools.transfer_storage.region import IN, transfer_id
        with self._tx():
            self._require_open()
            if not _valid_trip(record.get('trip')) or record.get('destination') != self.region:
                raise ValueError('vehicle lock preparation does not name this region')
            peer = record['source']
            epoch, seq = self._fence(IN, peer)
            tid = transfer_id(self.group, peer, self.region, epoch, seq + 1)
            if (record.get('transfer_id'), record.get('channel_epoch'), record.get('sequence')) != (tid, epoch, seq + 1):
                raise ValueError('vehicle lock preparation does not match the incoming channel')
            local = lock_profile(root, record['vehicle'], missing=True)
            if local and local['generation'] > record['generation']:
                raise ValueError('destination lock checkpoint is newer than the proposal')
            wire = self._wire_lock_json(record)
            row = self.db.execute('SELECT record FROM vehicle_lock_inbound WHERE trip=?', (record['trip'],)).fetchone()
            if row and row[0] != wire:
                raise ValueError('vehicle lock preparation changed after staging')
            active = self._active(IN, peer)
            if active and active[1] != tid:
                raise ValueError('another inbound transfer is active')
            self.db.execute('INSERT OR IGNORE INTO vehicle_lock_inbound VALUES (?,?,?,?)',
                            (record['trip'], tid, wire, 'staged'))
            return True

    def receive_vehicle_lock(self, record, tid, peer, step, payloads):
        if type(record) is not dict or record.get('transfer_id') != tid or record.get('source') != peer:
            raise ValueError('missing vehicle lock custody witness')
        wire = self._wire_lock_json(record)
        row = self.db.execute('SELECT record,state FROM vehicle_lock_inbound WHERE trip=? AND tid=?',
                              (record['trip'], tid)).fetchone()
        if not row or row[0] != wire:
            raise ValueError('vehicle lock custody does not match the destination preparation')
        if payloads is not None and record['digest'] != _digest(payloads):
            raise ValueError('vehicle lock custody does not match the imported vehicle')
        if step == 'COMMIT':
            self.db.execute("UPDATE vehicle_lock_inbound SET state='committed' WHERE trip=?", (record['trip'],))
        elif step == 'ABORT':
            self.db.execute("UPDATE vehicle_lock_inbound SET state='aborted' WHERE trip=? AND state='staged'",
                            (record['trip'],))

    def committed_vehicle_lock(self, tid):
        from tools.transfer_storage.region import COMMIT_RECEIVED, IMPORTED, IN
        active = self._active_by_id(tid)
        if not active or active[0] != IN or active[4] not in (COMMIT_RECEIVED, IMPORTED):
            return None
        row = self.db.execute("SELECT record FROM vehicle_lock_inbound WHERE tid=? AND state='committed'", (tid,)).fetchone()
        if row:
            record = json.loads(row[0])
            items = json.loads(active[3])['items']
            if record['digest'] != _digest(items):
                raise ValueError('vehicle lock proof no longer matches the held transfer')
            return record
        return None
