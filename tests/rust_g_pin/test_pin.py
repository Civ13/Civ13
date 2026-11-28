"""rust_g.dll, its DM bindings and the Linux runner downloads match tools/rust_g/version.json."""
import importlib.util
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('update_rust_g', ROOT / 'scripts' / 'update_rust_g.py')
UPDATER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(UPDATER)


class RustGPin(unittest.TestCase):
    def test_repository_matches_pin(self):
        self.assertEqual([], UPDATER.problems())

    def test_pinned_dll_is_32_bit(self):
        UPDATER.check_dll((ROOT / 'rust_g.dll').read_bytes())
        with self.assertRaises(SystemExit):
            UPDATER.check_dll(b'MZ' + b'\0' * 0x3a + (0x40).to_bytes(4, 'little') + b'PE\0\0' + (0x8664).to_bytes(2, 'little'))

    def test_pin_shape(self):
        pin = json.loads((ROOT / 'tools' / 'rust_g' / 'version.json').read_text(encoding='utf-8'))
        self.assertEqual('tgstation/rust-g', pin['repository'])
        self.assertRegex(pin['version'], r'^\d+\.\d+\.\d+$')
        self.assertEqual({'rust_g.dll', 'librust_g.so', 'rust_g.dm'}, set(pin['sha256']))

    def test_version_order(self):
        self.assertTrue(UPDATER.newer('7.10.0', '7.9.1'))
        self.assertFalse(UPDATER.newer('7.1.0', '7.1.0'))

    def test_bindings_have_no_eager_globals(self):
        # The world's global initialiser is at BYOND's size limit (civ13-global-init-limit).
        text = (ROOT / 'code' / '__defines' / '_rust_g.dm').read_text(encoding='utf-8')
        for line in text.splitlines():
            stripped = line.strip()
            if stripped.startswith(('var/global/', '/var/')) or 'var/static/' in stripped:
                self.assertNotIn('=', stripped.split('//')[0], line)

    def test_workflow_uses_the_updater(self):
        workflow = (ROOT / '.github' / 'workflows' / 'rust-g-update.yml').read_text(encoding='utf-8')
        self.assertIn('scripts/update_rust_g.py --latest', workflow)
        self.assertIn('scripts/update_rust_g.py --apply', workflow)
        self.assertIn('schedule:', workflow)


if __name__ == '__main__':
    unittest.main()
