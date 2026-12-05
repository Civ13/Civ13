"""Coordinator-side vehicle lock ledger, not connected to live transfers yet.

Callers must obtain actor identity and escrow decisions from authenticated
coordinator state, never from a character, vehicle or key payload. This
ledger moves authority; it does not create an ignition key or key profile.
"""
import re
from contextlib import contextmanager
from dataclasses import dataclass


def _id(value, pattern=r'[a-z0-9][a-z0-9_.:@-]{0,99}'):
    return type(value) is str and re.fullmatch(pattern, value) is not None


def _generation(value):
    return type(value) is int and 1 <= value <= 1_000_000


@dataclass(frozen=True)
class VehicleLockTrip:
    trip: str
    vehicle: str
    generation: int
    source: str
    destination: str

    def __post_init__(self):
        if not (_id(self.trip) and _id(self.vehicle, r'[a-z0-9]{32}')
                and _generation(self.generation) and _id(self.source)
                and _id(self.destination) and self.source != self.destination):
            raise ValueError('invalid vehicle lock trip')


class VehicleLockLedger:
    def __init__(self, db):
        self.db = db
        with self._write():
            db.execute('''CREATE TABLE IF NOT EXISTS vehicle_lock_owner (
                vehicle TEXT PRIMARY KEY, region TEXT NOT NULL, generation INTEGER NOT NULL)''')
            db.execute('''CREATE TABLE IF NOT EXISTS vehicle_lock_trip (
                trip TEXT PRIMARY KEY, vehicle TEXT NOT NULL, generation INTEGER NOT NULL,
                source TEXT NOT NULL, destination TEXT NOT NULL, state TEXT NOT NULL,
                escrow TEXT UNIQUE)''')
            db.execute('''CREATE UNIQUE INDEX IF NOT EXISTS vehicle_lock_active
                ON vehicle_lock_trip(vehicle) WHERE state IN ('held', 'ready', 'sealed')''')

    @contextmanager
    def _write(self):
        # Join an already-open coordinator transaction without committing
        # its escrow decision separately. Otherwise reserve the write lock
        # before looking up ownership or active trips.
        if self.db.in_transaction:
            self.db.execute('SAVEPOINT vehicle_lock_write')
            try:
                yield
            except BaseException:
                self.db.execute('ROLLBACK TO vehicle_lock_write')
                raise
            finally:
                self.db.execute('RELEASE vehicle_lock_write')
            return
        self.db.execute('BEGIN IMMEDIATE')
        try:
            yield
            self.db.commit()
        except BaseException:
            self.db.rollback()
            raise

    def owner(self, vehicle):
        """Committed authority only; a reservation never transfers it."""
        return self.db.execute(
            'SELECT region,generation FROM vehicle_lock_owner WHERE vehicle=?', (vehicle,)
        ).fetchone()

    def _require_owner(self, vehicle, actor, generation):
        if self.owner(vehicle) != (actor, generation):
            raise ValueError('vehicle lock is not committed to this region and generation')

    def _require_idle(self, vehicle):
        if self.db.execute("""SELECT 1 FROM vehicle_lock_trip WHERE vehicle=?
                AND state IN ('held', 'ready', 'sealed')""", (vehicle,)).fetchone():
            raise ValueError('vehicle lock already has an active trip')

    def enroll_committed(self, vehicle, region, generation):
        """Internal bootstrap from a trusted, reconciled local lock record."""
        if not (_id(vehicle, r'[a-z0-9]{32}') and _id(region) and _generation(generation)):
            raise ValueError('invalid committed vehicle lock')
        with self._write():
            self.db.execute('INSERT OR IGNORE INTO vehicle_lock_owner VALUES (?,?,?)',
                            (vehicle, region, generation))
            self._require_owner(vehicle, region, generation)

    def rekey(self, vehicle, actor, generation):
        """Advance a committed generation after a trusted owner rekey."""
        if not _generation(generation) or generation == 1_000_000:
            raise ValueError('invalid prior vehicle generation')
        with self._write():
            self._require_owner(vehicle, actor, generation)
            self._require_idle(vehicle)
            self.db.execute('UPDATE vehicle_lock_owner SET generation=? WHERE vehicle=?',
                            (generation + 1, vehicle))

    @staticmethod
    def _binding(binding):
        if type(binding) is not VehicleLockTrip:
            raise ValueError('expected a validated vehicle lock trip')
        return (binding.vehicle, binding.generation, binding.source, binding.destination)

    def _trip(self, binding):
        original = self._binding(binding)
        row = self.db.execute('''SELECT vehicle,generation,source,destination,state,escrow
            FROM vehicle_lock_trip WHERE trip=?''', (binding.trip,)).fetchone()
        if row is not None and tuple(row[:4]) != original:
            raise ValueError('vehicle lock trip binding changed')
        return tuple(row[4:]) if row is not None else None

    def reserve(self, binding, actor):
        self._binding(binding)
        if actor != binding.source:
            raise ValueError('only the source may reserve a vehicle lock trip')
        with self._write():
            row = self._trip(binding)
            if row is not None:
                return row[0]
            self._require_owner(binding.vehicle, actor, binding.generation)
            self._require_idle(binding.vehicle)
            self.db.execute('INSERT INTO vehicle_lock_trip VALUES (?,?,?,?,?,?,NULL)',
                            (binding.trip, *self._binding(binding), 'held'))
            return 'held'

    def destination_ready(self, binding, actor):
        self._binding(binding)
        if actor != binding.destination:
            raise ValueError('only the destination may confirm readiness')
        with self._write():
            row = self._trip(binding)
            if row == ('held', None):
                self.db.execute("UPDATE vehicle_lock_trip SET state='ready' WHERE trip=?", (binding.trip,))
            elif row != ('ready', None):
                raise ValueError('vehicle lock trip is not waiting for readiness')

    def seal(self, binding, actor, escrow):
        """Reserve the exact removal effect; this must precede source removal."""
        self._binding(binding)
        if actor != binding.source or not _id(escrow, r'[a-z0-9][a-z0-9_.:@-]{0,159}'):
            raise ValueError('invalid vehicle lock escrow or source')
        with self._write():
            row = self._trip(binding)
            if row == ('sealed', escrow):
                return
            if row != ('ready', None):
                raise ValueError('vehicle lock trip lacks destination readiness')
            self._require_owner(binding.vehicle, actor, binding.generation)
            if self.db.execute('SELECT 1 FROM vehicle_lock_trip WHERE escrow=?', (escrow,)).fetchone():
                raise ValueError('removal effect already belongs to a vehicle lock trip')
            self.db.execute("UPDATE vehicle_lock_trip SET state='sealed',escrow=? WHERE trip=?",
                            (escrow, binding.trip))

    def cancel(self, binding, actor):
        """Release a trip before a removal effect is sealed."""
        self._binding(binding)
        if actor != binding.source:
            raise ValueError('only the source may cancel a vehicle lock reservation')
        with self._write():
            row = self._trip(binding)
            if row not in (('held', None), ('ready', None), ('cancelled', None)):
                raise ValueError('only an unsealed vehicle lock trip may be cancelled')
            self.db.execute("UPDATE vehicle_lock_trip SET state='cancelled' WHERE trip=?", (binding.trip,))

    def settle(self, binding, escrow, committed):
        """Apply the coordinator's durable, exact escrow decision; not an RPC."""
        if type(committed) is not bool or escrow is None:
            raise ValueError('expected a durable vehicle lock escrow decision')
        end_state = 'committed' if committed else 'returned'
        with self._write():
            row = self._trip(binding)
            if row == (end_state, escrow):
                return
            if row != ('sealed', escrow):
                raise ValueError('vehicle lock decision does not match the sealed escrow')
            self._require_owner(binding.vehicle, binding.source, binding.generation)
            if committed:
                self.db.execute('UPDATE vehicle_lock_owner SET region=? WHERE vehicle=?',
                                (binding.destination, binding.vehicle))
            self.db.execute('UPDATE vehicle_lock_trip SET state=? WHERE trip=?', (end_state, binding.trip))
