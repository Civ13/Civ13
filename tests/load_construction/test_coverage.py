"""Reject missing, duplicated or mismatched native sweep evidence."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import run


class CoverageTest(unittest.TestCase):
    types = ['/datum/a', '/datum/b', '/datum/c', '/datum/d', '/datum/e']

    def write_evidence(self, root, types, visits, result=None):
        (root / 'construction_roster.txt').write_text('\n'.join(types) + '\n')
        (root / 'construction_executed.txt').write_text('\n'.join(visits) + '\n')
        (root / 'construction_result.txt').write_text(
            result or f'PASS: swept {len(visits)} types; 0 synchronous failures; 0 async runtime errors'
        )

    def test_exact_partitions_cover_odd_roster(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_evidence(root, self.types, ['1\t/datum/a', '2\t/datum/b'])
            first = run.check_sweep(root, 0, 2, None, 0)
            self.write_evidence(root, self.types, ['3\t/datum/c', '4\t/datum/d', '5\t/datum/e'])
            last = run.check_sweep(root, 1, 2, None, 0)
        with patch.object(run, 'listed', return_value=set()):
            self.assertEqual(run.merge_outcomes([(first, []), (last, [])], None), [])

    def test_wrong_path_missing_and_repeated_type_all_fail(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for visits in (
                ['1\t/datum/a', '2\t/datum/c'],
                ['1\t/datum/a'],
                ['1\t/datum/a', '1\t/datum/a'],
            ):
                with self.subTest(visits=visits):
                    self.write_evidence(root, self.types, visits)
                    with self.assertRaisesRegex(ValueError, 'did not complete exactly'):
                        run.check_sweep(root, 0, 2, None, 0)
            self.write_evidence(root, [*self.types, '/datum/a'], ['1\t/datum/a'])
            with self.assertRaisesRegex(ValueError, 'duplicate compiled'):
                run.check_sweep(root, 0, 2, None, 0)

    def test_inconsistent_completion_record_or_unexpected_exit_fails(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_evidence(root, self.types, ['1\t/datum/a', '2\t/datum/b'],
                                'PASS: swept 3 types; 0 synchronous failures; 0 async runtime errors')
            with self.assertRaisesRegex(ValueError, 'completion counters'):
                run.check_sweep(root, 0, 2, None, 0)
            with self.assertRaisesRegex(ValueError, 'daemon exited'):
                run.check_sweep(root, 0, 2, None, 5)

    def test_zero_timer_stall_must_reach_the_exact_canary_before_timeout(self):
        focus = run.ZERO_TIMER_CANARY
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            marker = root / 'construction_canary_entered.txt'
            self.assertTrue(run.canary_timeout_reason(root, focus, 60).startswith('canary not reached:'))
            marker.write_text('/obj/effect/spawner/mobspawner\n')
            self.assertTrue(run.canary_timeout_reason(root, focus, 60).startswith('canary not reached:'))
            marker.write_text(focus + '\n')
            self.assertTrue(run.canary_timeout_reason(root, focus, 60).startswith('stalled: reached canary'))
            (root / 'construction_result.txt').touch()
            self.assertTrue(run.canary_timeout_reason(root, focus, 60).startswith('canary completed'))

    def test_fixed_zero_timer_canary_requires_completion_of_only_its_type(self):
        focus = run.ZERO_TIMER_CANARY
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            roster = [self.types[0], focus, self.types[1]]
            self.write_evidence(root, roster, [f'2	{focus}'])
            with self.assertRaisesRegex(ValueError, 'was not reached'):
                run.check_sweep(root, 0, 1, None, 0, focus)
            (root / 'construction_canary_entered.txt').write_text(focus + '\n')
            self.assertEqual(run.check_sweep(root, 0, 1, None, 0, focus)[1], {focus})
            self.write_evidence(root, roster, [f'2	{focus}', '3	/datum/b'])
            with self.assertRaisesRegex(ValueError, 'did not complete exactly'):
                run.check_sweep(root, 0, 1, None, 0, focus)

    def test_out_of_shard_drift_fails(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_evidence(root, self.types, ['1\t/datum/a', '2\t/datum/b'])
            (root / 'construction_drift.txt').write_text('DRIFT\t/datum/c\tcolor\n')
            with self.assertRaisesRegex(ValueError, 'out-of-shard evidence'):
                run.check_sweep(root, 0, 2, None, 0)

    def test_union_cannot_drop_or_duplicate_types_or_roster_versions(self):
        first = (self.types, set(self.types[:2]), set(), set())
        for last, message in (
            ((self.types, set(self.types[3:]), set(), set()), 'incomplete combined roster'),
            ((self.types, set(self.types[1:]), set(), set()), 'overlapping shard'),
            ((list(reversed(self.types)), set(self.types[2:]), set(), set()), 'conflicting compiled rosters'),
        ):
            with self.subTest(message=message):
                self.assertIn(message, run.merge_outcomes([(first, []), (last, [])], None)[0])

    def test_failure_and_drift_allowlists_checked_across_the_union(self):
        failures = {'/datum/a', '/datum/c'}
        drift = {'/datum/a foo', '/datum/d bar'}
        first = (self.types, set(self.types[:2]), {'/datum/a'}, {'/datum/a foo'})
        last = (self.types, set(self.types[2:]), {'/datum/c'}, {'/datum/d bar'})
        known = {'known_failures.txt': failures, 'known_drift.txt': drift}
        with patch.object(run, 'listed', side_effect=known.__getitem__):
            self.assertEqual(run.merge_outcomes([(first, []), (last, [])], None), [])
            changed = (last[0], last[1], {'/datum/d'}, {'/datum/e qux'})
            problems = run.merge_outcomes([(first, []), (changed, [])], None)
            self.assertEqual(len(problems), 4)
            self.assertTrue(any('new failure: /datum/d' in line for line in problems))
            self.assertTrue(any('new drift: /datum/e qux' in line for line in problems))
            self.assertTrue(any('constructs cleanly now: /datum/c' in line for line in problems))
            self.assertTrue(any('no longer drifts: /datum/d bar' in line for line in problems))


if __name__ == '__main__':
    unittest.main()
