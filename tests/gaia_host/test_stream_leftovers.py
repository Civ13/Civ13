"""The host clears stream save leftovers that are over a day old.

Gaia had 806 savestream_template/value files (53 MB) from November in its root
folder on 2026-12-15, left by worlds that stopped mid-save, and stray
<level>.stream.sav.valueN.sav files that every backup copied. A live save uses
these files for seconds, so the host removes only day-old ones before each
handover backup.
"""
import importlib.util
import os
from pathlib import Path
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('gaia_host', ROOT / 'scripts/gaia-host/gaia_host.py')
gaia_host = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(gaia_host)

DAY = 86400


def make(path, age, now):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b'x')
    os.utime(path, (now - age, now - age))


class StreamLeftoverTest(unittest.TestCase):
    def test_only_day_old_leftovers_go(self):
        now = time.time()
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            make(repo / 'savestream_template_21040b90_1.sav', 2 * DAY, now)
            make(repo / 'savestream_value_5_529078.sav', 2 * DAY, now)
            make(repo / 'map_backups/2.stream.sav.value9794.sav', 2 * DAY, now)
            make(repo / 'map_saves/1.stream.sav.value3.sav', 2 * DAY, now)
            fresh = repo / 'savestream_value_6_529078.sav'
            make(fresh, 60, now)
            kept = [repo / 'map_saves/1.sav', repo / 'map_saves/1.stream.sav', repo / 'map_backups/2.stream.sav',
                    repo / 'region.rsc', repo / 'map_saves.rar.sav']
            for path in kept:
                make(path, 2 * DAY, now)
            removed = gaia_host.prune_stream_leftovers(repo, now=now)
            self.assertEqual(removed, ['map_backups/2.stream.sav.value9794.sav', 'map_saves/1.stream.sav.value3.sav',
                                       'savestream_template_21040b90_1.sav', 'savestream_value_5_529078.sav'])
            self.assertTrue(fresh.exists())
            for path in kept:
                self.assertTrue(path.exists(), path)

    def test_missing_folders_are_fine(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(gaia_host.prune_stream_leftovers(Path(tmp)), [])

    def test_every_backup_prunes_first(self):
        host = (ROOT / 'scripts/gaia-host/gaia_host.py').read_text(encoding='utf-8').replace('\r\n', '\n')
        self.assertEqual(host.count("prune_stream_leftovers(self.repo)\n        copy_save(saves, backups / operation)"), 2)
        group = (ROOT / 'scripts/shard-group/shard_group.py').read_text(encoding='utf-8').replace('\r\n', '\n')
        self.assertIn("gaia_host.prune_stream_leftovers(self.repo)\n                gaia_host.copy_save(saves, backups / operation)", group)


if __name__ == '__main__':
    unittest.main()
