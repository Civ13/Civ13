"""Durable vehicle-lock transitions on the coordinator's storage boundary."""
import sqlite3
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path

from tools.transfer_storage.vehicle_lock_custody import VehicleLockLedger, VehicleLockTrip


class VehicleLockCustodyTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / 'locks.db'
        self.db = sqlite3.connect(self.path)
        self.locks = VehicleLockLedger(self.db)
        self.trip = VehicleLockTrip('journey-1', 'a' * 32, 1, 'gaia', 'africa')

    def tearDown(self):
        self.db.close()
        self.tmp.cleanup()

    def enroll(self):
        self.locks.enroll_committed(self.trip.vehicle, 'gaia', 1)

    def reopen(self):
        self.db.close()
        self.db = sqlite3.connect(self.path)
        self.locks = VehicleLockLedger(self.db)

    def ready(self):
        self.locks.reserve(self.trip, 'gaia')
        self.locks.destination_ready(self.trip, 'africa')

    def test_unknown_and_stale_source_are_refused(self):
        with self.assertRaises(ValueError):
            self.locks.reserve(self.trip, 'gaia')
        self.enroll()
        with self.assertRaises(ValueError):
            self.locks.reserve(self.trip, 'africa')
        with self.assertRaises(ValueError):
            self.locks.reserve(replace(self.trip, generation=2), 'gaia')
        with self.assertRaises(ValueError):
            self.locks.enroll_committed(self.trip.vehicle, 'africa', 1)
        self.assertEqual(('gaia', 1), self.locks.owner(self.trip.vehicle))

    def test_same_trip_binding_and_other_active_trip(self):
        self.enroll()
        self.assertEqual('held', self.locks.reserve(self.trip, 'gaia'))
        with self.assertRaises(ValueError):
            self.locks.reserve(replace(self.trip, destination='ocean'), 'gaia')
        with self.assertRaises(ValueError):
            self.locks.reserve(replace(self.trip, trip='journey-2'), 'gaia')
        with self.assertRaises(ValueError):
            self.locks.rekey(self.trip.vehicle, 'gaia', 1)
        self.assertEqual('held', self.locks.reserve(self.trip, 'gaia'))

    def test_destination_decline_leaves_owner_and_can_retry(self):
        self.enroll()
        self.locks.reserve(self.trip, 'gaia')
        with self.assertRaises(ValueError):
            self.locks.seal(self.trip, 'gaia', 'trip:remove')
        with self.assertRaises(ValueError):
            self.locks.destination_ready(self.trip, 'gaia')
        self.locks.cancel(self.trip, 'gaia')
        self.reopen()
        self.assertEqual(('gaia', 1), self.locks.owner(self.trip.vehicle))
        self.assertEqual('cancelled', self.locks.reserve(self.trip, 'gaia'))
        with self.assertRaises(ValueError):
            self.locks.destination_ready(self.trip, 'africa')
        self.assertEqual('held', self.locks.reserve(replace(self.trip, trip='journey-2'), 'gaia'))

    def test_wrong_decision_and_return_preserve_original_owner(self):
        self.enroll()
        self.ready()
        self.locks.seal(self.trip, 'gaia', 'trip:remove')
        self.reopen()
        with self.assertRaises(ValueError):
            self.locks.cancel(self.trip, 'gaia')
        with self.assertRaises(ValueError):
            self.locks.settle(self.trip, 'other:remove', True)
        with self.assertRaises(ValueError):
            self.locks.settle(replace(self.trip, destination='ocean'), 'trip:remove', True)
        self.locks.settle(self.trip, 'trip:remove', False)
        self.locks.settle(self.trip, 'trip:remove', False)
        with self.assertRaises(ValueError):
            self.locks.settle(self.trip, 'trip:remove', True)
        self.assertEqual(('gaia', 1), self.locks.owner(self.trip.vehicle))

    def test_commit_rekey_return_and_late_replay(self):
        self.enroll()
        self.ready()
        self.locks.seal(self.trip, 'gaia', 'trip:remove')
        self.assertEqual(('gaia', 1), self.locks.owner(self.trip.vehicle))
        self.reopen()
        self.locks.settle(self.trip, 'trip:remove', True)
        self.reopen()
        self.assertEqual(('africa', 1), self.locks.owner(self.trip.vehicle))
        with self.assertRaises(ValueError):
            self.locks.rekey(self.trip.vehicle, 'gaia', 1)
        self.locks.rekey(self.trip.vehicle, 'africa', 1)
        home = replace(self.trip, trip='journey-home', source='africa', destination='gaia')
        with self.assertRaises(ValueError):
            self.locks.reserve(home, 'africa')
        home = replace(home, generation=2)
        self.locks.reserve(home, 'africa')
        self.locks.destination_ready(home, 'gaia')
        self.locks.seal(home, 'africa', 'trip-home:remove')
        self.locks.settle(home, 'trip-home:remove', True)
        self.locks.settle(self.trip, 'trip:remove', True)
        self.assertEqual(('gaia', 2), self.locks.owner(self.trip.vehicle))

    def test_one_removal_effect_cannot_seal_two_vehicles(self):
        self.enroll()
        self.ready()
        self.locks.seal(self.trip, 'gaia', 'trip:remove')
        other = replace(self.trip, trip='journey-2', vehicle='b' * 32)
        self.locks.enroll_committed(other.vehicle, 'gaia', 1)
        self.locks.reserve(other, 'gaia')
        self.locks.destination_ready(other, 'africa')
        with self.assertRaises(ValueError):
            self.locks.seal(other, 'gaia', 'trip:remove')
        self.locks.seal(other, 'gaia', 'other:remove')
        self.assertEqual(('gaia', 1), self.locks.owner(other.vehicle))

    def test_outer_escrow_rollback_rolls_back_lock_commit(self):
        self.enroll()
        self.ready()
        self.locks.seal(self.trip, 'gaia', 'trip:remove')
        self.db.execute('BEGIN IMMEDIATE')
        self.locks.settle(self.trip, 'trip:remove', True)
        self.assertEqual(('africa', 1), self.locks.owner(self.trip.vehicle))
        self.db.rollback()
        self.reopen()
        self.assertEqual(('gaia', 1), self.locks.owner(self.trip.vehicle))
        self.locks.settle(self.trip, 'trip:remove', True)
        self.assertEqual(('africa', 1), self.locks.owner(self.trip.vehicle))
