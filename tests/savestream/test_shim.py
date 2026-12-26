"""Offline tests for the parts of the savestream shim that keep a slow disk from stopping the world.

The shim is built for this machine and called the way Dream Daemon calls it. A
named pipe nobody writes to stands in for a disk that does not answer, and
slow_helper.py for a helper stuck behind one. No BYOND install is needed.

    python3 -m unittest tests/savestream/test_shim.py
"""
import ctypes
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parents[1] / "core/tools/savestream/src/savestream_shim.c"
PROMPT = 0.2  # seconds a call may take and still not hold up the world


@unittest.skipIf(os.name == "nt", "builds the Linux shim")
class Shim(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        folder = tempfile.TemporaryDirectory(prefix="savestream-shim-")
        cls.addClassCleanup(folder.cleanup)
        cls.tmp = Path(folder.name)
        library = cls.tmp / "libshim.so"
        subprocess.run([os.environ.get("CC", "cc"), "-O1", "-Wall", "-Wextra", "-Werror", "-std=c99", "-D_DEFAULT_SOURCE",
                        "-D_GNU_SOURCE", "-shared", "-fPIC", "-o", str(library), str(SOURCE), "-ldl", "-pthread"], check=True)
        cls.library = ctypes.CDLL(str(library))

    def call(self, name, *arguments, within=PROMPT):
        function = getattr(self.library, "savestream_" + name)
        function.restype = ctypes.c_char_p
        values = [str(value).encode() for value in arguments]
        started = time.monotonic()
        answer = function(len(values), (ctypes.c_char_p * (len(values) + 1))(*values)).decode()
        self.assertLess(time.monotonic() - started, within, f"{name} held its caller")
        return answer

    def result(self, job, seconds=10):
        self.assertNotIn("ERR:", job)
        end = time.monotonic() + seconds
        while (answer := self.call("file_result", job)) == "WAIT":
            self.assertLess(time.monotonic(), end, "the job never ended")
            time.sleep(0.01)
        return answer

    def test_version_names_the_file_jobs(self):
        version = self.call("version")
        self.assertIn("files=1", version)
        self.assertIn("preflight=1", version)
        self.assertIn("blobseed=1", version)

    def test_read_returns_the_text_once_per_change(self):
        path = self.tmp / "bans.json"
        path.write_text('{"a": "é"}\nsecond line\n', encoding="utf-8")
        head, text = self.result(self.call("file_read", path, "")).split("\n", 1)
        self.assertEqual(text, '{"a": "é"}\nsecond line\n')
        self.assertTrue(head.startswith("DATA"))
        stamp = head[4:]
        self.assertEqual(self.result(self.call("file_read", path, stamp)), "SAME")
        # Published the way the agent does it: a new file moved over the old one, same size.
        new = self.tmp / "bans.json.new"
        new.write_text('{"b": "é"}\nsecond line\n', encoding="utf-8")
        os.utime(new, ns=(path.stat().st_atime_ns, path.stat().st_mtime_ns))
        new.replace(path)
        self.assertIn('{"b"', self.result(self.call("file_read", path, stamp)))

    def test_read_of_an_empty_and_a_missing_file(self):
        (self.tmp / "empty").write_text("")
        self.assertRegex(self.result(self.call("file_read", self.tmp / "empty", "")), r"^DATA\S+\n$")
        self.assertEqual(self.result(self.call("file_read", self.tmp / "none", "")), "NONE")
        self.assertTrue(self.result(self.call("file_read", self.tmp, "")).startswith("ERR:"))

    def test_copy_replaces_the_target_and_makes_its_folder(self):
        source, target = self.tmp / "1.stream.sav", self.tmp / "map_backups/1.stream.sav"
        source.write_bytes(os.urandom(3_000_001))
        self.assertEqual(self.result(self.call("file_copy", source, target)), "OK")
        self.assertEqual(target.read_bytes(), source.read_bytes())
        source.write_bytes(b"shorter")
        self.assertEqual(self.result(self.call("file_copy", source, target)), "OK")
        self.assertEqual(target.read_bytes(), b"shorter")
        self.assertTrue(self.result(self.call("file_copy", self.tmp / "none", target)).startswith("ERR:"))

    def test_a_disk_that_does_not_answer_holds_only_its_job(self):
        stuck = self.tmp / "stuck"
        os.mkfifo(stuck)
        read, copy = self.call("file_read", stuck, ""), self.call("file_copy", stuck, self.tmp / "copy")
        (self.tmp / "fine").write_text("fine")
        self.assertTrue(self.result(self.call("file_read", self.tmp / "fine", "")).endswith("\nfine"))
        self.assertEqual((self.call("file_result", read), self.call("file_result", copy)), ("WAIT", "WAIT"))
        # Opening it for reading and writing lets both waiting opens through.
        pipe = os.open(stuck, os.O_RDWR)
        self.assertTrue(self.result(read).startswith("DATA"))
        os.write(pipe, b"late")
        time.sleep(0.1)
        os.close(pipe)
        self.assertEqual(self.result(copy), "OK")
        self.assertEqual((self.tmp / "copy").read_bytes(), b"late")

    def test_jobs_run_out_and_a_restarted_world_drops_the_old_ones(self):
        stuck = self.tmp / "stuck-many"
        os.mkfifo(stuck)
        jobs = [self.call("file_read", stuck, "") for _ in range(17)]
        self.assertEqual([job for job in jobs if job.startswith("ERR:")], ["ERR:too many file jobs"])
        self.assertEqual(self.call("file_reset"), "OK")
        self.assertEqual(self.call("file_result", jobs[0]), "ERR:no such job")
        os.close(os.open(stuck, os.O_RDWR))
        end = time.monotonic() + 10
        while (job := self.call("file_read", self.tmp / "none", "")).startswith("ERR:"):
            self.assertLess(time.monotonic(), end, "dropped jobs were never freed")
            time.sleep(0.01)
        self.assertNotEqual(job, jobs[0])
        self.assertEqual(self.result(job), "NONE")

    def open_slow(self, delay):
        session = self.call("open", "write", self.tmp / f"level.delay-{delay}", HERE / "slow_helper.py", within=10)
        self.assertNotIn("ERR:", session)
        return session

    def wait(self, session):
        waits = 0
        while self.call("waiting", session) == "1":
            waits += 1
            time.sleep(0.01)
        return waits

    def test_waiting_tells_when_the_helper_has_answered(self):
        session = self.open_slow(0.5)
        self.assertEqual(self.call("waiting", session), "0")
        for _ in range(2):
            self.assertEqual(self.call("write", session, "W1:aN"), "OK")
            self.assertGreater(self.wait(session), 5)
        self.assertEqual(self.call("finish_begin", session, "0"), "OK")
        self.assertGreater(self.wait(session), 5)
        self.assertEqual(self.call("finish_result", session), '{"published":1}')
        self.assertEqual(self.call("close", session, within=5), "OK")

    def test_abort_ends_a_stuck_helper(self):
        session = self.open_slow("stuck")
        self.assertEqual(self.call("write", session, "W1:aN"), "OK")
        self.assertEqual(self.call("waiting", session), "1")
        self.assertEqual(self.call("abort", session, within=2), "OK")
        self.assertEqual(self.call("write", session, "W1:aN"), "ERR:bad session")


if __name__ == "__main__":
    unittest.main()
