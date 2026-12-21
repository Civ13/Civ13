#!/usr/bin/env python3
"""Offline tests for ci_review.py (no network)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ci_review as cr  # noqa: E402

HEAD = 'a' * 40
DIFF = '''diff --git a/code/lever.dm b/code/lever.dm
index 1..2 100644
--- a/code/lever.dm
+++ b/code/lever.dm
@@ -2 +2 @@
-	var/obj/door/door = null
+	LAZY_VAR(/obj/door, door)
@@ -9,2 +9,2 @@
-	door = D
-	src.door = D
+	SET_LAZY(door, D)
+	SET_LAZY(door, D)
'''
CHECK = {'problems': [
    {'file': 'code/lever.dm', 'line': 2, 'key': '/obj/lever.door', 'message': 'door points straight at /obj/door'},
    {'file': 'code/crate.dm', 'line': 4, 'key': '/obj/crate.door', 'message': 'crate points straight at /obj/door'},
    {'file': None, 'line': None, 'key': '/obj/gone.x', 'message': '/obj/gone.x is no longer raw'},
]}
FIX = {'manual': ['code/lever.dm:20: write to door inside an expression; rewrite it by hand']}
FILES = [{'filename': 'code/lever.dm', 'patch': '@@ -1,3 +1,12 @@\n /obj/lever\n+\tvar/obj/door/door = null\n' + ''.join('+x\n' for _ in range(10))}]


class CiReviewTest(unittest.TestCase):
    def test_suggestions_follow_head_lines(self):
        items = cr.suggestions_from_diff(DIFF)
        self.assertEqual([(i['path'], i.get('start_line', 0), i['line']) for i in items], [('code/lever.dm', 0, 2), ('code/lever.dm', 9, 10)])
        self.assertIn('```suggestion\n\tLAZY_VAR(/obj/door, door)\n```', items[0]['body'])

    def test_review_places_comments_on_changed_lines_only(self):
        report = cr.validate(cr.build_report(CHECK, FIX, DIFF, 7, HEAD, reason='this pull request comes from a fork'))
        review = cr.build_review(report, FILES)
        placed = sorted(((c['path'], c.get('start_line', 0), c['line']) for c in review['comments']))
        self.assertEqual(placed, [('code/lever.dm', 0, 2), ('code/lever.dm', 9, 10)])
        self.assertIn('comes from a fork', review['body'])
        self.assertIn('code/crate.dm:4: crate points straight', review['body'])
        self.assertIn('By hand: code/lever.dm:20:', review['body'])
        self.assertEqual(review['commit_id'], HEAD)

    def test_pushed_report_keeps_manual_items_only(self):
        report = cr.build_report(CHECK, FIX, DIFF, 7, HEAD, pushed='b' * 40)
        review = cr.build_review(report, FILES)
        self.assertIn('Pushed ' + 'b' * 40, review['body'])
        self.assertNotIn('crate points', review['body'])
        self.assertIn('By hand', review['body'])

    def test_storey_report_uses_its_own_words(self):
        report = cr.validate(cr.build_report(CHECK, FIX, DIFF, 7, HEAD, reason='a fork', kind='storeys'))
        review = cr.build_review(report, FILES)
        self.assertIn('see every storey of a tile', review['body'])
        self.assertIn('check_storey_lookups.py fix --new', review['body'])
        self.assertTrue(review['body'].endswith(cr.CHECKS['storeys']['footer']))
        self.assertIn('Ask about one storey', review['comments'][0]['body'])
        with self.assertRaises(ValueError):
            cr.validate(dict(report, kind='other'))

    def test_validate_refuses_bad_reports(self):
        for bad in ({'schema': 2}, {'schema': 1, 'pr': '7', 'head': HEAD}, {'schema': 1, 'pr': 7, 'head': 'nope'},
                    {'schema': 1, 'pr': 7, 'head': HEAD, 'problems': 'x'}):
            with self.assertRaises(ValueError):
                cr.validate(bad)


if __name__ == '__main__':
    unittest.main()
