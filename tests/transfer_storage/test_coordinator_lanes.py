"""The daemon keeps live I/O moving without a second ledger writer."""
import contextlib
import io
from pathlib import Path
import sqlite3
import tempfile
import threading
import unittest
from unittest.mock import patch

from tools.transfer_storage import coordinator


class CoordinatorLaneTests(unittest.TestCase):
    def test_workers_progress_during_ledger_and_other_peer_waits(self):
        ledger_started = threading.Event()
        ledger_release = threading.Event()
        slow_started = threading.Event()
        slow_release = threading.Event()
        fast_read = threading.Event()
        fast_delivery = threading.Event()
        gateway_answered = threading.Event()
        errors = []

        def ledger(store):
            # A deliberately open write transaction must not block the
            # Gateway's reads of the last committed authority in WAL mode.
            store.db.execute('BEGIN IMMEDIATE')
            store.db.execute("UPDATE ledger SET value='quarantined' WHERE key='recovery'")
            ledger_started.set()
            try:
                if not ledger_release.wait(5):
                    raise AssertionError('test did not release ledger')
            finally:
                store.db.execute('ROLLBACK')
            raise KeyboardInterrupt

        def call(url, token, path, body=None, timeout=5):
            region = urls[url]
            self.assertEqual(token, 'test-' + region)
            if path == '/radio/outbox':
                self.assertEqual(timeout, 2)
                if region == 'a-slow':
                    slow_started.set()
                    slow_release.wait(5)
                    raise TimeoutError('slow peer')
                if region == 'fast':
                    fast_read.set()
                    return {'ok': True, 'result': {'ooc': [{'group': 'earth', 'message': 'test'}]}}
                return {'ok': True, 'result': {}}
            if path == '/radio/deliver':
                if region == 'healthy':
                    self.assertEqual(body['ooc'], [{'group': 'earth', 'message': 'test'}])
                    fast_delivery.set()
                return {'ok': True, 'result': {'ooc': len(body['ooc'])}}
            if path == '/lobby/home-pending':
                self.assertEqual(region, 'gateway')
                self.assertTrue(ledger_started.wait(5))
                return {'ok': True, 'result': {'requests': [{'owner': 'test', 'id': '1' * 32}]}}
            if path == '/lobby/account-status':
                return {'ok': True, 'result': {'group': 'earth', 'region': region,
                                              'epoch': epoch, 'rev': 0, 'state': 'CLEAR'}}
            if path == '/lobby/home-result':
                self.assertEqual(body['answer'], {'state': 'NO_HOME', 'region': 'fast', 'epoch': epoch, 'rev': 0})
                gateway_answered.set()
                return {'ok': True, 'result': {'accepted': True}}
            raise AssertionError(path)

        def daemon():
            try:
                coordinator.main(argv)
            except KeyboardInterrupt:
                pass
            except BaseException as error:
                errors.append(error)

        with tempfile.TemporaryDirectory() as folder:
            db = str(Path(folder) / 'coordinator #1.sqlite')
            peers = ('a-slow', 'fast', 'gateway', 'healthy')
            argv = ['--db', db, '--group', 'earth', '--mainland', 'fast', '--lobby-gateway', 'gateway']
            urls = {}
            initial = coordinator.Coordinator(db, 'earth', 'fast')
            try:
                for port, name in enumerate(peers, 1):
                    url = 'http://127.0.0.1:' + str(port)
                    urls[url] = name
                    token = Path(folder) / name
                    token.write_text('test-' + name, encoding='utf-8')
                    argv.extend(['--region', name + '=' + url + '=' + str(token)])
                    initial.enroll(name, url, 'test-' + name)
                initial.db.execute("UPDATE ledger SET value='ready' WHERE key='recovery'")
                initial.db.execute("UPDATE ledger SET value=? WHERE key='roster'",
                                   ('["a-slow","fast","gateway","healthy"]',))
                epoch = initial._ledger('epoch')
            finally:
                initial.close()

            with patch.object(coordinator, 'call', side_effect=call), patch.object(
                    coordinator, 'run_ledger_pass', side_effect=ledger), contextlib.redirect_stderr(io.StringIO()):
                thread = threading.Thread(target=daemon)
                thread.start()
                try:
                    self.assertTrue(ledger_started.wait(4), 'ledger did not start')
                    self.assertTrue(slow_started.wait(4), 'radio did not start during ledger work')
                    self.assertTrue(fast_read.wait(4), 'healthy agent waited behind slow agent')
                    self.assertTrue(gateway_answered.wait(4), 'Gateway waited behind ledger or radio work')
                    slow_release.set()
                    self.assertTrue(fast_delivery.wait(4), 'healthy delivery lost on slow peer failure')
                finally:
                    slow_release.set()
                    ledger_release.set()
                    thread.join(6)
            self.assertFalse(thread.is_alive())
            self.assertEqual(errors, [])

    def test_worker_connection_cannot_write_or_bootstrap(self):
        with tempfile.TemporaryDirectory() as folder:
            db = str(Path(folder) / 'coordinator.sqlite')
            with self.assertRaises(sqlite3.OperationalError):
                coordinator.CoordinatorReadView(db, 'earth', 'gaia')
            self.assertFalse(Path(db).exists())
            writer = coordinator.Coordinator(db, 'earth', 'gaia')
            try:
                worker = coordinator.CoordinatorReadView(db, 'earth', 'gaia')
                try:
                    with self.assertRaises(sqlite3.OperationalError):
                        worker.db.execute("UPDATE ledger SET value='ready' WHERE key='recovery'")
                    self.assertEqual(worker.lobby_home('nobody'), {'state': 'UNAVAILABLE'})
                finally:
                    worker.close()
            finally:
                writer.close()
