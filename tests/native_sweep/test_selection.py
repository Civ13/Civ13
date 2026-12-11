"""A filtered native sweep must account for every requested runner."""
from pathlib import Path
import subprocess
import sys
import unittest


ROOT = Path(__file__).resolve().parents[2]


class SelectionTests(unittest.TestCase):
    def list_runners(self, *filters):
        return subprocess.run(
            [sys.executable, 'scripts/native_runner_sweep.py', '--byond-bin', '.',
             '--list', *filters],
            cwd=ROOT, capture_output=True, text=True,
        )

    def test_absent_filter_lists_all_but_empty_filter_is_an_error(self):
        self.assertIn('tests/process_replacement/run.py', self.list_runners().stdout)
        for args in (('--only',), ('--only', '')):
            with self.subTest(args=args):
                result = self.list_runners(*args)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(result.stdout, '')

    def test_unmatched_filter_fails_even_alongside_a_valid_filter(self):
        for valid in ((), ('process_replacement',)):
            with self.subTest(valid=valid):
                result = self.list_runners('--only', *valid, 'process_replacment')
                self.assertEqual(result.returncode, 2)
                self.assertIn('process_replacment', result.stderr)
                self.assertEqual(result.stdout, '')

    def test_repeated_options_keep_the_earlier_filter(self):
        result = self.list_runners('--only', 'process_replacment', '--only', 'process_replacement')
        self.assertEqual(result.returncode, 2)
        self.assertIn('process_replacment', result.stderr)
        self.assertEqual(result.stdout, '')

    def test_matching_filters_list_their_union_once(self):
        result = self.list_runners('--only', 'process_replacement', 'replacement/run.py',
                                   '--only', 'tests/process_snapshot_ownership/run.py')
        self.assertEqual(result.returncode, 0, result.stderr)
        names = [line.split()[0] for line in result.stdout.splitlines()]
        self.assertEqual(names, ['tests/process_replacement/run.py',
                                 'tests/process_snapshot_ownership/run.py'])


if __name__ == '__main__':
    unittest.main()
