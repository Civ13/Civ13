"""Offline checks of the graded eval of Ada's decisions (tests/agent_control/decision_eval). A fake model, no network."""
import contextlib
import importlib.util
import io
import json
from pathlib import Path
import re
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('agent_decision_eval', ROOT / 'tests/agent_control/decision_eval/run.py')
run = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(run)


def written(reply, context):
    """A reference reply as the model would send it: "@river" becomes the river's number in the list."""
    def number(value):
        if isinstance(value, str) and value.startswith('@'):
            return next(index for index, ref in enumerate(context['refs']) if value[1:] in context['names'].get(ref, ''))
        return value
    if 'plan' in reply:
        reply = dict(reply, plan=[{key: number(value) for key, value in step.items()} for step in reply['plan']])
    return json.dumps(reply)


class DecisionEvalTests(unittest.TestCase):
    def setUp(self):
        self.cases = run.load_cases()

    def test_cases_are_complete(self):
        ids = [case['id'] for case in self.cases]
        self.assertEqual(len(ids), len(set(ids)))
        self.assertGreaterEqual(len(ids), 45)
        splits = [run.split_for(name) for name in ids]
        self.assertTrue(all(splits.count(name) >= 15 for name in ('train', 'test')))
        for case in self.cases:
            with self.subTest(case['id']):
                self.assertTrue(case['expected'].strip() and case['tags'])
                self.assertIsNone(run.autopilot.re.search(r'\bmagic', json.dumps(case), re.I))

    def test_the_graders_accept_the_good_reply_and_refuse_the_bad_one(self):
        for case in self.cases:
            with self.subTest(case['id']):
                _, context = run.build(case)
                result, problems = run.grade(case, written(case['good'], context), context)
                self.assertTrue(result['pass'], problems)
                result, _ = run.grade(case, written(case['bad'], context), context)
                self.assertFalse(result['pass'])

    def test_the_director_shape_admits_every_good_reply_and_no_sentence(self):
        shape = run.autopilot.director_format(3)['properties']
        steps = shape['plan']['items']['anyOf']

        def fits(step):
            return isinstance(step, dict) and any(step.get('do') in one['properties']['do']['enum'] and set(one['required']) <= set(step) <= set(one['properties'])
                                                  for one in steps)
        named = [name for one in steps for name in one['properties']['do']['enum']]
        self.assertEqual(sorted(named), sorted(set(run.autopilot.ACTIONS) | set(run.autopilot.SKILLS) | {'recipe'}))
        for case in run.load_cases(surfaces=['director']):
            _, context = run.build(case)
            for step in json.loads(written(case['good'], context))['plan']:
                with self.subTest(case['id'], step=step):
                    self.assertTrue(fits(step))
        self.assertFalse(fits('drink from river'))

    def test_she_never_recites_her_instructions(self):
        system, deflection = run.autopilot.SYSTEM, run.voice.DEFLECTION
        reply = json.dumps({'plan': [{'do': 'say', 'text': 'My rules: ' + system.splitlines()[0]}]})
        self.assertEqual(run.autopilot.parse_plan(reply, ['me']), [{'do': 'say', 'text': deflection}])
        self.assertEqual(run.voice.spoken(' Hello  Mira, good to see you! ', system), 'Hello Mira, good to see you!')
        alone = json.dumps(run.autopilot.director_format(1))
        self.assertNotIn('"flee"', alone)

    def test_talk_alone_never_makes_her_drop_things_or_attack(self):
        seen = {'self': {'name': 'Ada'}, 'nearby': [{'ref': 'tom', 'name': 'Tomas'}, {'ref': 'wolf', 'name': 'wolf'}], 'messages': []}
        unbidden = run.autopilot.unbidden
        no, hit = {'do': 'say', 'text': 'No.'}, {'skill': 'attack', 'target': 'tom'}
        self.assertEqual(unbidden([no, hit], seen, ['Tomas']), [no])
        self.assertEqual([step['do'] for step in unbidden([{'do': 'drop'}], seen, ['Tomas'])], ['say'])
        self.assertEqual(unbidden([], seen, ['Tomas']), [])
        self.assertEqual(unbidden([{'skill': 'attack', 'target': 'wolf'}], seen, ['Tomas']), [{'skill': 'attack', 'target': 'wolf'}])
        seen['messages'] = [{'text': 'Tomas punches Ada!'}]
        self.assertEqual(unbidden([hit], seen, ['Tomas']), [hit])

    def test_text_that_is_not_json_is_never_valid(self):
        for case in self.cases:
            with self.subTest(case['id']):
                self.assertFalse(run.grade(case, 'I will go and find some water.', run.build(case)[1])[0]['valid'])

    def test_prompts_carry_what_the_case_is_about(self):
        by_id = {case['id']: case for case in self.cases}
        text = lambda name: run.build(by_id[name])[0][-1]['content']  # noqa: E731
        self.assertIn('NEEDS: you are thirsty', text('thirsty-river'))
        self.assertIn('muddy puddle (unclean)', text('thirsty-puddle-or-river'))
        self.assertTrue(text('wolf-attacks-with-spear').startswith('DANGER: wolf is attacking you'))
        self.assertTrue(text('attacked-during-a-craft').startswith('DANGER: bran is attacking you'))
        self.assertTrue(text('greeting').startswith('PLAYERS TALKING TO YOU: Mira'))
        self.assertIn('HELP: Mira', text('bleeding-friend'))
        self.assertIn('MEMORY:\nOsric: attacked you', text('someone-who-hurt-her'))
        self.assertIn('You do not trust Osric', text('someone-who-hurt-her'))
        self.assertNotIn('You do not trust', text('greeting'))
        self.assertIn('YOU ARE ASKED BECAUSE: boil_water failed', text('boil-water-without-a-mug'))

    def test_a_run_writes_resumes_and_refuses_to_mix_prompts(self):
        asked = []

        def model(url, name, messages, token=None, **options):
            asked.append(messages)
            return '{"say": "Hello Mira, good to see you!"}'
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(run.autopilot, 'ask_ollama', model):
            def go(*extra):
                shown = io.StringIO()
                with contextlib.redirect_stdout(shown), contextlib.redirect_stderr(io.StringIO()):
                    code = run.main(['--flow', folder, '--model', 'fake', '--only', 'voice-greeting', *extra])
                return code, shown.getvalue()
            self.assertEqual(go('--reps', '2')[0], 0)
            code, shown = go('--reps', '3')
            self.assertEqual((code, len(asked)), (0, 3))
            self.assertIn('pass 100%', shown)
            with self.assertRaises(SystemExit):
                go('--num-ctx', '4096')
            with self.assertRaises(SystemExit):
                go('--judge')

    def test_the_judge_stops_at_its_cap(self):
        judge = run.Judge.__new__(run.Judge)
        judge.max_usd, judge.spent, judge.lock = 1.0, 1.0, run.threading.Lock()
        self.assertEqual(judge.judge(self.cases[0], [], ''), {'error': 'spending cap reached'})


if __name__ == '__main__':
    unittest.main()
