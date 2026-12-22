"""Offline: supervised map swaps build, install and stop without root or relaunch."""
import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))


def load(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


server_paths = load("server_paths")
mapswap = load("mapswap")

LEGACY = "////comment\nmdir:/home/1713/\ncdir:civ13/\nport:1714"


class ServerPathsTests(unittest.TestCase):
    def test_legacy_file_keeps_historical_layout(self):
        paths = server_paths.parse_paths(LEGACY)
        self.assertEqual(paths["gitpath"], os.path.join("/home/1713/", "civ13-git"))
        self.assertEqual(paths["livepath"], os.path.join("/home/1713/", "civ13/"))
        self.assertEqual((paths["port"], paths["supervisor"]), ("1714", ""))

    def test_optional_keys(self):
        paths = server_paths.parse_paths(LEGACY + "\ngitdir:civ13-tdm-src\nsupervisor:systemd\n")
        self.assertEqual(paths["gitpath"], os.path.join("/home/1713/", "civ13-tdm-src"))
        self.assertEqual(paths["supervisor"], "systemd")
        absolute = server_paths.parse_paths(LEGACY + "\ngitdir:/srv/build\n")
        self.assertEqual(absolute["gitpath"], "/srv/build")

    def test_rejects_bad_values(self):
        for extra in ("\nsupervisor:cron", "\ngitdir:a;rm"):
            with self.assertRaises(ValueError):
                server_paths.parse_paths(LEGACY + extra)
        with self.assertRaises(ValueError):
            server_paths.parse_paths("////\nmdir:/x/\nport:1\ncdir:y/")


class SupervisedSwapTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        root = Path(self.temporary.name)
        self.git = root / "src"
        self.live = root / "live"
        (self.git / "maps" / "1013").mkdir(parents=True)
        (self.live / "scripts").mkdir(parents=True)
        (self.git / "maps" / "1013" / "karak.dmm").write_text("")
        (self.git / "civ13.dme").write_text('// BEGIN_SELECTED_MAP\n#include "maps\\old.dmm"\n// END_SELECTED_MAP\n')
        (self.live / "civ13.dmb").write_text("old")
        self.paths = {"gitpath": str(self.git), "livepath": str(self.live), "port": "1714"}
        self.addCleanup(self.temporary.cleanup)
        self.cwd = os.getcwd()
        self.addCleanup(os.chdir, self.cwd)

    def run_swap(self, build_code, submodule_code=0):
        calls = []

        def fake_run(command, check=False, cwd=None, timeout=None):
            calls.append(command)
            code = build_code if command[0] == "DreamMaker" else submodule_code if "submodule" in command else 0
            if command[0] == "DreamMaker" and not code:
                (self.git / "civ13.dmb").write_text("new")
                (self.git / "civ13.rsc").write_text("rsc")
            return mock.Mock(returncode=code)

        with mock.patch.object(mapswap.subprocess, "run", side_effect=fake_run), \
                mock.patch.object(mapswap.time, "sleep"), \
                mock.patch.object(mapswap, "server_pids", return_value=[4242]), \
                mock.patch.object(mapswap.os, "kill") as kill, \
                mock.patch.object(mapswap.os, "system") as system:
            result = mapswap.supervised_swap(self.paths, str(self.git / "maps" / "1013" / "karak.dmm"))
        return result, calls, kill, system

    def test_success_installs_then_stops_for_the_supervisor(self):
        result, calls, kill, system = self.run_swap(0)
        self.assertEqual(result, 0)
        self.assertIn("karak.dmm", (self.git / "civ13.dme").read_text())
        self.assertEqual((self.live / "civ13.dmb").read_text(), "new")
        self.assertEqual((self.live / "civ13.rsc").read_text(), "rsc")
        kill.assert_called_once_with(4242, mapswap.signal.SIGTERM)
        system.assert_not_called()
        self.assertFalse(any("sudo" in part for command in calls for part in command))
        self.assertFalse(any("DreamDaemon" in part for command in calls for part in command))

    def test_failed_build_leaves_the_running_world(self):
        result, calls, kill, system = self.run_swap(1)
        self.assertEqual(result, 1)
        self.assertEqual((self.live / "civ13.dmb").read_text(), "old")
        kill.assert_not_called()
        self.assertFalse(any("copyconfigfiles" in part for command in calls for part in command))


    def test_submodules_are_filled_before_the_build(self):
        result, calls, _, _ = self.run_swap(0)
        self.assertFalse(any("submodule" in command for command in calls), "no .gitmodules, no command")
        (self.git / ".gitmodules").write_text('[submodule "core"]\n')
        result, calls, _, _ = self.run_swap(0)
        self.assertEqual(result, 0)
        names = [command[1] if command[0] == "git" else command[0] for command in calls]
        self.assertEqual(names[:4], ["fetch", "reset", "submodule", "DreamMaker"])

    def test_an_unreachable_submodule_leaves_the_running_world(self):
        (self.git / ".gitmodules").write_text('[submodule "core"]\n')
        result, calls, kill, _ = self.run_swap(0, submodule_code=1)
        self.assertEqual(result, 1)
        self.assertEqual(3, sum("submodule" in command for command in calls))
        self.assertFalse(any(command[0] == "DreamMaker" for command in calls))
        self.assertEqual((self.live / "civ13.dmb").read_text(), "old")
        kill.assert_not_called()


@unittest.skipIf(os.name == "nt", "the Linux scripts run through sudo and sh")
class LegacyUpdateScriptTests(unittest.TestCase):
    """The unsupervised scripts, run whole with stand-ins for sudo, git, the compiler and the server."""
    def run_script(self, name, submodules, reachable=True):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            git, live, programs = root / "civ13-git", root / "live", root / "bin"
            for path in (git, live / "scripts", programs):
                path.mkdir(parents=True)
            if submodules:
                (git / ".gitmodules").write_text('[submodule "core"]\n')
            shutil.copy(ROOT / "scripts" / name, live / "scripts" / "update.py")
            (live / "scripts" / "paths.txt").write_text("//\nmdir:%s/\ncdir:live/\nport:1714\nbyond_dir:%s\n" % (root, root))
            (git / "scripts").mkdir()
            (git / "scripts" / "build-crafting-atlas.py").write_text("")
            log = root / "log"
            (programs / "sudo").write_text(
                '#!/bin/sh\necho "$*" >> "%s"\ncase "$*" in\n*submodule*) exit %d;;\n'
                '*DreamMaker*) echo new > civ13.dmb; echo new > civ13.rsc;;\nesac\n' % (log, 0 if reachable else 1))
            (programs / "sudo").chmod(0o755)
            for path in ("civ13.dmb", "civ13.rsc"):
                (live / path).write_text("old\n")
            done = subprocess.run([sys.executable, "-B", str(live / "scripts" / "update.py")], capture_output=True, text=True,
                                  env=dict(os.environ, PATH=str(programs) + os.pathsep + os.environ["PATH"]), timeout=60)
            return done.returncode, log.read_text(), (live / "civ13.dmb").read_text().strip(), done.stdout + done.stderr

    def test_no_submodules_no_command(self):
        for name in ("launch.py", "updateserver.py", "updateserverabspaths.py"):
            with self.subTest(name):
                code, log, build, output = self.run_script(name, submodules=False)
                self.assertEqual((code, build), (0, "new"), output)
                self.assertNotIn("submodule", log)

    def test_filled_between_the_pull_and_the_compile(self):
        for name in ("launch.py", "updateserver.py", "updateserverabspaths.py"):
            with self.subTest(name):
                code, log, build, output = self.run_script(name, submodules=True)
                self.assertEqual((code, build), (0, "new"), output)
                self.assertLess(log.index("git reset"), log.index("git submodule update --init"))
                self.assertLess(log.index("git submodule update --init"), log.index("DreamMaker"))

    def test_unreachable_keeps_the_installed_build(self):
        for name in ("launch.py", "updateserver.py", "updateserverabspaths.py"):
            with self.subTest(name):
                code, log, build, output = self.run_script(name, submodules=True, reachable=False)
                self.assertEqual(build, "old")
                self.assertNotIn("DreamMaker", log)
                self.assertIn("not building", output)
                # A machine that boots without a network still gets its server, on the last build.
                self.assertEqual(name == "launch.py", code == 0)
                self.assertEqual(name == "launch.py", "DreamDaemon" in output + log or "Started server" in output)


class ScriptRunnerSourceTests(unittest.TestCase):
    def test_unprivileged_scripts_option_is_wired(self):
        python = (ROOT / "code/processes/python.dm").read_text()
        config = (ROOT / "code/datums/configuration.dm").read_text()
        self.assertIn('shell("[unix_runner()] [getScriptDir()]/[command]")', python)
        self.assertIn('config.unprivileged_scripts) ? "python3" : "sudo python3"', python)
        self.assertIn('if ("unprivileged_scripts")\n\t\t\t\t\tunprivileged_scripts = TRUE', config)
        copied = (ROOT / "scripts/copiedconfigpaths.txt").read_text().split()
        self.assertIn("scripts/server_paths.py", copied)
        self.assertIn("scripts/map_environment.py", copied)


if __name__ == "__main__":
    unittest.main()
