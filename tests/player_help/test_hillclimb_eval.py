"""Offline checks of the graded Ask for Help eval (tests/player_help/wiki_eval/hillclimb.py)."""
import importlib.util
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/player_help/wiki_eval'))
SPEC = importlib.util.spec_from_file_location('wiki_eval_hillclimb', ROOT / 'tests/player_help/wiki_eval/hillclimb.py')
hillclimb = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(hillclimb)


class HardQuestionTests(unittest.TestCase):
    def setUp(self):
        self.cases = hillclimb.load_cases(['wiki', 'hard'], None)
        self.hard = json.loads(hillclimb.SETS['hard'].read_text(encoding='utf-8'))

    def test_ids_are_unique_across_sets(self):
        ids = [case['id'] for case in self.cases]
        self.assertEqual(len(ids), len(set(ids)))

    def test_hard_questions_are_complete(self):
        for case in self.hard:
            with self.subTest(case['id']):
                self.assertTrue(case['question'].strip() and case['expected'].strip() and case['tags'])
                for pattern in case['answer'] + case.get('forbid', []):
                    re.compile(pattern)

    def test_player_snapshots_reach_the_model_unchanged(self):
        # A snapshot field the bridge drops would grade the model on context it never saw.
        bridge = hillclimb.wiki_eval.load_bridge(ROOT / 'scripts/player_help_bridge.py')
        for case in self.hard:
            if not case.get('player'):
                continue
            with self.subTest(case['id']):
                seen = bridge.public_game_context({'game_context': dict(hillclimb.wiki_eval.GAME_CONTEXT, player=case['player'])})['player']
                for key in case['player']:
                    self.assertIn(key, seen)
                for row in case['player'].get('body_damage', []):
                    self.assertIn(row, seen['body_damage'])

    def test_split_is_stable(self):
        self.assertEqual({hillclimb.split_for('make-soap')}, {hillclimb.split_for('make-soap') for _ in range(3)})
        splits = [hillclimb.split_for(case['id']) for case in self.cases]
        self.assertTrue(all(splits.count(name) >= 15 for name in ('train', 'val', 'test')))


if __name__ == '__main__':
    unittest.main()
