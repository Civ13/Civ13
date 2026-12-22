"""A land on another build keeps Help: only the reviewed notes its code no longer matches are left out."""
import contextlib
import io
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
import player_help_bridge as bridge  # noqa: E402

CHEMISTRY = 'code/modules/reagents/Chemistry-Reagents.dm'
FURNACE = 'code/game/objects/structures/blacksmithing/refining.dm'


class ReviewedNotesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.temp.cleanup)
        cls.other = Path(cls.temp.name)
        shutil.copytree(ROOT / 'code', cls.other / 'code', ignore=shutil.ignore_patterns('*.json', '*.png', '*.dmi'))

    def load(self, root):
        status = {}
        with tempfile.TemporaryDirectory() as empty:
            return bridge.gameplay_knowledge(root, empty, status), status

    @contextlib.contextmanager
    def changed(self, relative, before, after):
        path = self.other / relative
        original = path.read_bytes()
        self.assertIn(before, original)
        path.write_bytes(original.replace(before, after, 1))
        try:
            yield
        finally:
            path.write_bytes(original)

    def test_every_note_matches_the_current_code(self):
        self.assertNotIn('left_out', self.load(ROOT)[1])

    def test_only_the_notes_with_other_code_are_left_out(self):
        whole, status = self.load(self.other)
        self.assertNotIn('left_out', status)
        with self.changed(CHEMISTRY, b'remove_self(removed)', b'remove_self(0)'):
            corpus, status = self.load(self.other)
        self.assertEqual(['toxin damage'], status['left_out'])
        self.assertFalse(any(entry.get('toxin_mechanics') for entry in corpus))
        self.assertEqual([entry for entry in whole if not entry.get('toxin_mechanics')], corpus)

    def test_a_code_excerpt_or_a_missing_file_is_left_out_the_same_way(self):
        with self.changed(FURNACE, b'/obj/structure/furnace/attackby', b'/obj/structure/furnace/renamed'):
            self.assertEqual(1, len(self.load(self.other)[1]['left_out']))
        path = self.other / CHEMISTRY
        original = path.read_bytes()
        path.unlink()
        try:
            self.assertIn('toxin damage', self.load(self.other)[1]['left_out'])
        finally:
            path.write_bytes(original)

    def test_unsafe_sources_still_stop_the_load(self):
        with mock.patch.object(bridge, 'TOXIN_SOURCE_SECTIONS', (('../outside.dm', 'x', 'y', '0' * 64),)):
            with self.assertRaisesRegex(ValueError, 'Toxin source escaped root'):
                self.load(self.other)

    def test_a_build_without_the_wiki_reads_the_workers_guides(self):
        (self.other / 'UI').mkdir(exist_ok=True)
        for name in ('player-help.json', 'crafting-atlas.json'):
            shutil.copy(ROOT / 'UI' / name, self.other / 'UI' / name)
        corpus, status = bridge.load_corpus(self.other, {})
        self.assertEqual(len(bridge.WIKI_GUIDES), status['loaded_guides'])
        self.assertTrue(any(entry.get('source') == 'wiki' for entry in corpus))

    def test_the_log_names_what_was_left_out(self):
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            bridge.report_left_out('region sea', {'left_out': ['mood', 'toxin damage']})
            bridge.report_left_out('region land', {'configured': True})
        self.assertEqual(1, said.getvalue().count('\n'))
        self.assertIn('region sea: answering without its notes on mood, toxin damage', said.getvalue())


if __name__ == '__main__':
    unittest.main()
