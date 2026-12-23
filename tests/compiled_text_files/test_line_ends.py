"""Text files the game reads from its compiled resources are checked out with LF.

On Windows, file2text('file') on a compiled-in file with CRLF line ends takes
time that grows with the square of its line count: 11.5 s for
UI/crafting-atlas.json, which stopped the world for everyone when the first
player opened a Crafting window. With LF it takes 0.05 s.
"""

import pathlib
import re
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
READS = re.compile(r"file2text\('([^']+)'\)")


def compiled_reads():
    names = set()
    for source in (ROOT / 'code').rglob('*.dm'):
        names.update(READS.findall(source.read_text(encoding='utf-8', errors='replace')))
    return sorted(names)


class LineEnds(unittest.TestCase):
    def test_compiled_text_files_are_checked_out_with_lf(self):
        names = compiled_reads()
        self.assertIn('UI/crafting-atlas.json', names)
        output = subprocess.run(['git', 'check-attr', 'eol', '--', *names], cwd=ROOT,
                                capture_output=True, text=True, check=True).stdout
        wrong = [line for line in output.splitlines() if not line.endswith(': eol: lf')]
        self.assertEqual(wrong, [], 'give these eol=lf in .gitattributes')
        self.assertEqual(len(output.splitlines()), len(names))

    def test_the_committed_atlas_has_no_carriage_returns(self):
        self.assertNotIn(b'\r', (ROOT / 'UI/crafting-atlas.json').read_bytes())


if __name__ == '__main__':
    unittest.main()
