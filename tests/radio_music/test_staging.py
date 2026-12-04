"""Check the local-only package format without media tools or network access."""

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools" / "radio_music"))
from stage_track import stage_track  # noqa: E402


class Staging(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.source = self.root / "private-original.mp3"
        self.source.write_bytes(b"fixture audio bytes")

    def stage(self, **changes):
        args = dict(source=self.source, staging_dir=self.root, track_id="my-tone",
                    owner="alice12", title="Private submission", rights="CC0",
                    approval="review-42")
        args.update(changes)
        return stage_track(**args)

    @patch("stage_track.track_seconds", return_value=17)
    def test_stages_one_immutable_id_with_owner_and_approval(self, _probe):
        out = self.stage()
        self.assertEqual((out / "my-tone.mp3").read_bytes(), self.source.read_bytes())
        entry = json.loads((out / "catalogue-entry.json").read_text())
        self.assertEqual(entry, {"my-tone": {
            "title": "Private submission", "seconds": 17, "rights": "CC0",
            "jukebox_owner": "alice12", "approval": "review-42",
        }})
        with self.assertRaises(FileExistsError):
            self.stage()
        self.assertEqual(len(list(out.iterdir())), 2)

    @patch("stage_track.track_seconds")
    def test_rejects_missing_approval_invalid_owner_and_path_like_id(self, probe):
        for change in (dict(approval=" "), dict(owner="Ali_Ce"), dict(track_id="../other")):
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.stage(**change)
        self.assertEqual(list(self.root.iterdir()), [self.source])
        probe.assert_not_called()

    @patch("stage_track.MAX_BYTES", new=2)
    @patch("stage_track.track_seconds")
    def test_rejects_oversized_file_before_invoking_decoder(self, probe):
        with self.assertRaises(ValueError):
            self.stage()
        probe.assert_not_called()


if __name__ == "__main__":
    unittest.main()
