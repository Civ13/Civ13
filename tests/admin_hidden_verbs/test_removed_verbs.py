"""Regression check ensuring removed hidden admin-escalation verbs stay absent from code/."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
CODE_ROOT = ROOT / 'code'

REMOVED_VERB_PATTERNS = (
    ('a55af5 (#10498)', re.compile(r'\ba55af5\b', re.IGNORECASE)),
    ('fixdbhost (#10499)', re.compile(r'\bfixdbhost\b', re.IGNORECASE)),
)


def find_removed_verb_hits(code_root=CODE_ROOT):
    hits = []
    for path in sorted(code_root.rglob('*.dm')):
        text = path.read_text(encoding='utf-8', errors='replace')
        for label, pattern in REMOVED_VERB_PATTERNS:
            for match in pattern.finditer(text):
                line_no = text.count('\n', 0, match.start()) + 1
                rel = path.relative_to(code_root).as_posix()
                hits.append(f'{label}: code/{rel}:{line_no}')
    return hits


class RemovedHiddenAdminVerbsTests(unittest.TestCase):
    def test_no_removed_admin_escalation_verbs_in_code(self):
        self.assertEqual(find_removed_verb_hits(), [])

    def test_pattern_helper_detects_both_removed_verbs(self):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            (tmp_path / 'sample.dm').write_text(
                '/client/verb/a55af5()\n/client/verb/fixdbhost()\n',
                encoding='utf-8',
            )
            hits = find_removed_verb_hits(tmp_path)
        self.assertEqual(hits, [
            'a55af5 (#10498): code/sample.dm:1',
            'fixdbhost (#10499): code/sample.dm:2',
        ])

    def test_original_files_exist_without_escalation_code(self):
        staffsay = (CODE_ROOT / 'modules/admin/verbs/staffsay.dm').read_text(encoding='utf-8')
        client_procs = (CODE_ROOT / 'modules/client/client_procs.dm').read_text(encoding='utf-8')
        self.assertNotIn('65535|||', staffsay)
        self.assertNotIn('new("HHost"', client_procs)


if __name__ == '__main__':
    unittest.main()
