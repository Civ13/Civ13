"""Bind coordinator vehicle-lock decisions to the authenticated transfer relay."""
import hashlib
import json
import re

from tools.transfer_storage.vehicle_lock_custody import VehicleLockLedger, VehicleLockTrip


def _digest(items):
    if not isinstance(items, list) or not items or any(type(item) is not str for item in items):
        raise ValueError('vehicle lock custody requires an exact escrow manifest')
    return hashlib.sha256(json.dumps(items, separators=(',', ':'), ensure_ascii=True).encode()).hexdigest()


def _lock_identity(items, optional=False):
    """Read a single physical road/air vehicle's identity, not a carried key."""
    identities = []
    for item in items:
        try:
            payload = json.loads(item)
        except (ValueError, TypeError):
            continue
        if type(payload) is not dict or payload.get('kind') != 'character':
            continue
        for field, trip_field in (('vehicle', 'ground_trip'), ('plane', 'flight')):
            vehicle = payload.get(field)
            if type(vehicle) is not dict or not payload.get(trip_field):
                continue
            record = vehicle.get('record')
            nodes = record.get('nodes') if isinstance(record, dict) else None
            axis = nodes[0] if isinstance(nodes, list) and nodes else None
            scalars = axis.get('scalars') if isinstance(axis, dict) else None
            if isinstance(scalars, dict) and scalars.get('keyed_vehicle_id'):
                lock = scalars['keyed_vehicle_id']
                if lock != record.get('id') or lock != axis.get('id'):
                    raise ValueError('vehicle lock identity does not match the transported axis')
                identities.append((lock, scalars.get('key_generation')))
    if optional and not identities:
        return None
    if len(identities) != 1:
        raise ValueError('expected exactly one transported vehicle with a lock')
    return identities[0]


class VehicleLockRelay(VehicleLockLedger):
    def __init__(self, db):
        super().__init__(db)
        with self._write():
            db.execute('''CREATE TABLE IF NOT EXISTS vehicle_lock_manifest(
                tid TEXT PRIMARY KEY, trip TEXT NOT NULL UNIQUE,
                seq INTEGER NOT NULL, digest TEXT NOT NULL,
                observed TEXT NOT NULL DEFAULT 'sealed', record TEXT)''')

    def seal_manifest(self, binding, source, tid, seq, items):
        """Internal: seal only an already-confirmed destination reservation."""
        if type(tid) is not str or not re.fullmatch('[0-9a-f]{64}', tid) or type(seq) is not int or seq < 1:
            raise ValueError('invalid vehicle lock transfer fence')
        digest = _digest(items)
        vehicle, generation = _lock_identity(items)
        if vehicle != binding.vehicle or type(generation) is not int or generation != binding.generation:
            raise ValueError('escrow manifest does not match the reserved vehicle lock')
        with self._write():
            row = self.db.execute('SELECT trip,seq,digest FROM vehicle_lock_manifest WHERE tid=?', (tid,)).fetchone()
            if row is not None and row != (binding.trip, seq, digest):
                raise ValueError('vehicle lock manifest or channel fence changed')
            self.seal(binding, source, tid + ':remove')
            self.db.execute('INSERT OR IGNORE INTO vehicle_lock_manifest (tid,trip,seq,digest) VALUES (?,?,?,?)',
                            (tid, binding.trip, seq, digest))

    def prepare_record(self, record):
        # Only relay code calls this, after polling an enrolled source agent.
        binding = self.binding(record)
        with self._write():
            owner = self.owner(binding.vehicle)
            if owner is None:
                self.enroll_committed(binding.vehicle, binding.source, binding.generation)
            elif owner[0] == binding.source and owner[1] < binding.generation:
                # Source independently verified its latest committed local journal.
                self._require_idle(binding.vehicle)
                self.db.execute('UPDATE vehicle_lock_owner SET generation=? WHERE vehicle=?',
                                (binding.generation, binding.vehicle))
            state = self.reserve(binding, binding.source)
            if state not in ('held', 'ready'):
                raise ValueError('vehicle lock request is no longer active')
            self.destination_ready(binding, binding.destination)
            tid, seq, digest = record['transfer_id'], record['sequence'], record['digest']
            wire = json.dumps(record, sort_keys=True, separators=(',', ':'))
            self.db.execute('''INSERT OR IGNORE INTO vehicle_lock_manifest
                (tid,trip,seq,digest,observed,record) VALUES (?,?,?,?,?,?)''',
                            (tid, binding.trip, seq, digest, 'waiting', wire))
            row = self.db.execute('SELECT trip,record FROM vehicle_lock_manifest WHERE tid=?', (tid,)).fetchone()
            if row != (binding.trip, wire):
                raise ValueError('transfer channel already has another lock reservation')

    @staticmethod
    def binding(record):
        return VehicleLockTrip(record['trip'], record['vehicle'], record['generation'],
                               record['source'], record['destination'])

    def cancel_record(self, record):
        binding = self.binding(record)
        with self._write():
            row = self._trip(binding)
            if row is None or row[0] == 'cancelled':
                return True
            if row not in (('held', None), ('ready', None)):
                return False
            self.cancel(binding, binding.source)
            self.db.execute('DELETE FROM vehicle_lock_manifest WHERE trip=?', (binding.trip,))
            return True

    def forwarded_record(self, tid):
        row = self.db.execute('SELECT record FROM vehicle_lock_manifest WHERE tid=?', (tid,)).fetchone()
        return json.loads(row[0]) if row and row[0] else None

    def check_envelope(self, sender, envelope):
        """Called only on envelopes polled from authenticated, enrolled agents.

        Ownership settles before forwarding COMMIT or TOMBSTONE. A lost
        reply only repeats the same decision. Region-side code must still
        require the authority witness before granting ignition rights.
        """
        tid = envelope.get('transfer_id')
        if type(tid) is not str:
            return False
        # Do not take a write lock for unrelated ordinary transfers.
        def lookup():
            return self.db.execute('''SELECT m.trip,t.vehicle,t.generation,t.source,t.destination,
                m.seq,m.digest,t.state,t.escrow,m.observed FROM vehicle_lock_manifest m
                JOIN vehicle_lock_trip t ON m.trip=t.trip WHERE m.tid=?''', (tid,)).fetchone()
        if lookup() is None:
            if envelope.get('vehicle_lock') is not None:
                raise ValueError('vehicle lock custody record is missing')
            return False
        with self._write():
            trip, vehicle, generation, source, destination, seq, digest, state, effect, observed = lookup()
            step = envelope.get('step')
            participants = {
                'ESCROW': (source, destination), 'PREPARE': (destination, source),
                'COMMIT': (source, destination), 'IMPORTED': (destination, source),
                'ABORT': (source, destination), 'TOMBSTONE': (destination, source),
                'FINALIZE': (source, destination),
            }
            if (participants.get(step) != (sender, envelope.get('recipient')) or
                    type(envelope.get('seq')) is not int or envelope['seq'] != seq):
                raise ValueError('vehicle lock transfer envelope does not match custody')
            binding = VehicleLockTrip(trip, vehicle, generation, source, destination)
            attestation = self.forwarded_record(tid)
            if step in ('ESCROW', 'ABORT') and attestation and envelope.get('vehicle_lock') != attestation:
                raise ValueError('vehicle lock source did not consume this exact preparation')
            if observed == 'waiting':
                if step not in ('ESCROW', 'ABORT'):
                    raise ValueError('vehicle lock custody is not sealed')
                effect = tid + ':remove'
                self.seal(binding, source, effect)
                observed, state = 'sealed', 'sealed'
            if effect != tid + ':remove':
                raise ValueError('vehicle lock effect no longer matches the transport')
            if step == 'ESCROW':
                manifest = envelope.get('manifest')
                if type(manifest) is not dict or manifest.get('seq') != seq or _digest(manifest.get('items')) != digest:
                    raise ValueError('vehicle lock escrow manifest changed')
                if state not in ('sealed', 'committed'):
                    raise ValueError('vehicle lock escrow no longer active')
                if observed == 'sealed':
                    self.db.execute("UPDATE vehicle_lock_manifest SET observed='escrow' WHERE tid=?", (tid,))
            elif step == 'PREPARE':
                if observed == 'sealed':
                    raise ValueError('vehicle lock preparation precedes escrow')
                if observed == 'escrow':
                    self.db.execute("UPDATE vehicle_lock_manifest SET observed='prepared' WHERE tid=?", (tid,))
            elif step == 'COMMIT':
                if observed != 'prepared' and state != 'returned':
                    raise ValueError('vehicle lock commit lacks the destination preparation')
                self.settle(binding, effect, True)
            elif step == 'ABORT':
                if state not in ('sealed', 'returned'):
                    raise ValueError('vehicle lock envelope does not match the decided outcome')
                self.db.execute("UPDATE vehicle_lock_manifest SET observed='aborted' WHERE tid=?", (tid,))
            elif step == 'TOMBSTONE':
                if observed != 'aborted':
                    raise ValueError('vehicle lock return lacks the source abort')
                self.settle(binding, effect, False)
            elif (step == 'IMPORTED' and state != 'committed' or
                  step == 'FINALIZE' and
                  (state, envelope.get('outcome')) not in (('committed', 'imported'), ('returned', 'returned'))):
                raise ValueError('vehicle lock envelope does not match the decided outcome')
        return True
