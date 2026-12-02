"""The host service starts processes for callers that cannot leave their job (spawn_relay.py)."""
from pathlib import Path
import json
import sys
import tempfile
import threading
import time
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/gaia-host'))
import spawn_relay  # noqa: E402


class SpawnRelayTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.folder = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def test_the_service_starts_the_request_and_answers_its_pid(self):
        started = []

        def start(argv, cwd, log):
            started.append((argv, cwd, log))
            return 4242

        def service():
            deadline = time.time() + 5
            while time.time() < deadline and not spawn_relay.serve_once(start, self.folder):
                time.sleep(0.02)
        thread = threading.Thread(target=service)
        thread.start()
        pid = spawn_relay.request(['dd.exe', 'region.dmb', '1714'], cwd='D:/gaia', log='agent.log', folder=self.folder)
        thread.join()
        self.assertEqual(pid, 4242)
        self.assertEqual(started, [(['dd.exe', 'region.dmb', '1714'], 'D:/gaia', 'agent.log')])
        self.assertEqual(list(self.folder.iterdir()), [], 'the spool is left empty')

    def test_with_no_service_the_request_is_withdrawn(self):
        clock = [1000.0]

        def sleep(seconds):
            clock[0] += seconds
        pid = spawn_relay.request(['dd.exe'], folder=self.folder, now=lambda: clock[0], sleep=sleep)
        self.assertIsNone(pid)
        self.assertEqual(list(self.folder.iterdir()), [], 'nothing is left for a later service to start')

    def test_a_failed_start_reaches_the_caller(self):
        def start(argv, cwd, log):
            raise FileNotFoundError(2, 'missing daemon')

        def service():
            deadline = time.time() + 5
            while time.time() < deadline and not spawn_relay.serve_once(start, self.folder):
                time.sleep(0.02)
        thread = threading.Thread(target=service)
        thread.start()
        with self.assertRaises(OSError) as raised:
            spawn_relay.request(['dd.exe'], folder=self.folder)
        thread.join()
        self.assertIn('missing daemon', str(raised.exception))

    def test_stale_and_malformed_requests_are_never_started(self):
        started = []
        (self.folder / 'old.json').write_text(json.dumps({'argv': ['dd.exe'], 'created': 0}), encoding='utf-8')
        (self.folder / 'bad.json').write_text(json.dumps({'argv': 'dd.exe x', 'created': time.time()}), encoding='utf-8')
        self.assertEqual(2, spawn_relay.serve_once(lambda argv, cwd, log: started.append(argv) or 1, self.folder))
        self.assertEqual(started, [])
        for name in ('old', 'bad'):
            self.assertIn('error', json.loads((self.folder / (name + '.done')).read_text(encoding='utf-8')))

    def test_the_spool_belongs_to_the_windows_user(self):
        from unittest import mock
        with mock.patch.dict(spawn_relay.os.environ, {'LOCALAPPDATA': 'C:/Users/someone/AppData/Local'}, clear=False):
            spawn_relay.os.environ.pop('CIV13_SPAWN_SPOOL', None)
            self.assertEqual(spawn_relay.spool(), Path('C:/Users/someone/AppData/Local') / 'Civ13' / 'spawn')


if __name__ == '__main__':
    unittest.main()
