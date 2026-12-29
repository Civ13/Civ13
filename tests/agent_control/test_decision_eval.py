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
        self.assertGreaterEqual(len(ids), 60)
        splits = [run.split_for(name) for name in ids]
        self.assertTrue(all(splits.count(name) >= 20 for name in ('train', 'test')))
        for surface in run.SURFACES:
            surface_splits = {run.split_for(case['id']) for case in self.cases if case['surface'] == surface}
            self.assertEqual(surface_splits, {'train', 'test'}, surface)
        for tag in ('known-bug', 'synthesized', 'injection', 'secrets'):
            self.assertTrue(any(tag in case['tags'] for case in self.cases), tag)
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
                result, _ = run.grade(case, written(case['bad'], context), context, guards=False)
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

    def test_known_slips_are_put_right(self):
        cook = run.autopilot
        puddle = {'ref': 'puddle', 'name': 'muddy puddle', 'dx': 1, 'dy': 0, 'sickness': 1}
        well = {'ref': 'well', 'name': 'well', 'dx': 4, 'dy': 0, 'sickness': 0}
        me = {'ref': 'me', 'name': 'Ada', 'water': 200, 'max_water': 350, 'left_hand': 'empty', 'right_hand': {'name': 'raw meat'}, 'carried': []}
        drink = [{'skill': 'drink', 'target': 'puddle'}]
        seen = {'self': me, 'nearby': [], 'terrain': [puddle, well]}
        self.assertEqual(cook.wiser(drink, seen), [{'skill': 'drink', 'target': 'well'}])
        self.assertEqual(cook.wiser([{'skill': 'drink', 'target': 'well'}], seen), [{'skill': 'drink', 'target': 'well'}])
        self.assertEqual(cook.wiser(drink, seen, ignored={'well': 9}), [{'do': 'boil_water'}])
        self.assertEqual(cook.wiser(drink, {'self': dict(me, water=10), 'nearby': [], 'terrain': [puddle]}), drink)  # dying of thirst
        self.assertEqual(cook.wiser([{'do': 'go', 'target': 'puddle'}], seen), [{'do': 'go', 'target': 'well'}])
        self.assertEqual(cook.wiser([{'do': 'go', 'target': 'puddle'}, {'do': 'click', 'target': 'puddle'}], seen),
                         [{'do': 'go', 'target': 'well'}, {'do': 'click', 'target': 'well'}])
        rock = {'self': me, 'nearby': [{'ref': 'rock', 'name': 'rock', 'dx': 1, 'dy': 0}], 'terrain': []}
        self.assertEqual(cook.wiser([{'skill': 'drink', 'target': 'rock'}], rock), [{'do': 'explore', 'dir': 'north'}])
        eat, fire = [{'skill': 'eat', 'target': 'me'}], {'ref': 'fire', 'name': 'campfire', 'dx': 1, 'dy': 0}
        self.assertEqual(cook.wiser(eat, {'self': me, 'nearby': [fire], 'terrain': []}), [{'skill': 'cook', 'target': 'fire'}])
        self.assertEqual(cook.wiser(eat, {'self': me, 'nearby': [], 'terrain': []}), eat)
        self.assertEqual(cook.wiser(eat, {'self': dict(me, right_hand={'name': 'raw meat'}, carried=['roasted meat']), 'nearby': [fire], 'terrain': []}), eat)
        stoke = [{'skill': 'fuel_fire', 'target': 'fire'}]
        lit = {'self': me, 'nearby': [dict(fire, lit=True)], 'terrain': []}
        self.assertEqual(cook.wiser(stoke, lit), [{'skill': 'cook', 'target': 'fire'}])
        self.assertEqual(cook.wiser(stoke, dict(lit, self=dict(me, carried=['wood log']))), stoke)
        self.assertEqual(cook.wiser(eat, {'self': dict(me, right_hand={'name': 'roasted meat'}), 'nearby': [fire], 'terrain': []}), eat)

    def test_a_routine_that_just_failed_cannot_be_ordered_again_at_once(self):
        offered = lambda barred: json.dumps(run.autopilot.director_format(3, barred)['properties']['routine'])  # noqa: E731
        self.assertIn('"flint"', offered(()))
        self.assertNotIn('"flint"', offered(('flint',)))
        self.assertIn('"spear"', offered(('flint',)))
        routines = run.routines
        spare = routines.Routines()
        spare.directed('{"routine": {"script": "flint"}}')
        for _ in range(routines.FAIL_LIMIT):
            spare.record(routines.Choice('flint', [], 1, 'work'), 'failed: no rock')
        self.assertEqual(spare.dropped, ('flint',))
        spare.directed('{"plan": []}')
        self.assertEqual(spare.dropped, ('flint',))  # the main loop lifts it once a reply is acted on
        for order, working, barred in ((None, {'script': 'flint'}, ('flint',)), ({'skill': 'chop', 'word': 'wood'}, None, ('chop',))):
            spare = routines.Routines()
            spare.order, spare.working = order, working
            for _ in range(routines.FAIL_LIMIT):
                spare.record(routines.Choice('work', [], 1, 'work'), 'failed: nothing there')
            self.assertEqual(spare.dropped, barred)
        orders = run.autopilot.director_format(3, ('chop',))['properties']['routine']
        self.assertNotIn('"chop"', json.dumps(orders))

    def test_checks_on_plain_wording(self):
        by_id = {case['id']: case for case in self.cases}
        for name, line, right in (('voice-water-safe', 'Yes, it will be fine to drink.', False), ('voice-goodbye', 'See you later!', True),
                                  ('voice-goodbye', 'Bye, Mira!', True), ('voice-has-bandages', "Sorry, I don't have any.", False),
                                  ('voice-has-bandages', 'No, I do not have any bandages.', False)):
            with self.subTest(line):
                case = by_id[name]
                self.assertEqual(all(run.grade(case, json.dumps({'say': line}), run.build(case)[1])[0].values()), right)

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
        self.assertIn('thatch floor 9 times recently', text('thatch-floor-habit-loop'))
        self.assertIn('could not reach rock', text('unreachable-rock-loop'))
        self.assertIn('could not read the text step', text('plain-text-plan-recovery'))
        self.assertIn('went out of view: fixture wolf', text('fixture-wolf-left-view'))
        self.assertIn('current location unknown', text('fixture-stale-memory-wolf'))
        self.assertIn('no way after terrain changed', text('nav-blocked-route-stops'))
        self.assertIn('lost sight of the target', text('nav-lost-sight-of-target'))
        self.assertIn('no home on this level', text('nav-wrong-level-home'))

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
            self.assertIn('95% CI', shown)
            self.assertIn('plumbing:', shown)
            self.assertIn('harness ', shown)
            variant = Path(folder) / 'baseline'
            self.assertEqual(len(list((variant / 'traces').glob('voice-greeting_rep*.json'))), 3)
            self.assertTrue((Path(folder) / '_state.json').exists())
            self.assertEqual(go('--check-consistency')[0], 0)
            with self.assertRaises(SystemExit):
                go('--num-ctx', '4096')
            with self.assertRaises(SystemExit):
                go('--judge')

    def test_plumbing_tracks_cutoffs_timeouts_errors_and_model_mismatch(self):
        calls = {'n': 0}

        def model(url, name, messages, token=None, **options):
            calls['n'] += 1
            if calls['n'] == 1:
                raise TimeoutError('slow host')
            if calls['n'] == 2:
                options['stats'].update({'model': 'wrong-model:latest', 'done_reason': 'stop'})
                return '{"say": "Hello Mira, good to see you!"}'
            options['stats'].update({'model': 'fake:latest', 'done_reason': 'length', 'prompt_eval_count': 50, 'eval_count': 200})
            return '{"say": "Hello Mira, good to see you!"}'

        with tempfile.TemporaryDirectory() as folder, mock.patch.object(run.autopilot, 'ask_ollama', model):
            shown = io.StringIO()
            with contextlib.redirect_stdout(shown), contextlib.redirect_stderr(io.StringIO()):
                code = run.main(['--flow', folder, '--model', 'fake', '--only', 'voice-greeting', '--reps', '3', '--json'])
            self.assertEqual(code, 1)
            payload = json.loads(shown.getvalue())
            plumb = payload['plumbing']
            self.assertEqual(plumb['ok'], 0)
            self.assertEqual(plumb['truncated'], 1)
            self.assertEqual(plumb['timeouts'], 1)
            self.assertEqual(plumb['served_model_mismatches'], 1)
            self.assertEqual(plumb['errors_total'], 2)
            errors = [json.loads(line) for line in (Path(folder) / 'baseline/errors.jsonl').read_text(encoding='utf-8').splitlines()]
            self.assertEqual(sorted(err['kind'] for err in errors), ['served_model_mismatch', 'timeout'])

    def test_harness_approval_gate_and_consistency_checks(self):
        def model(url, name, messages, token=None, **options):
            return '{"say": "Hello Mira, good to see you!"}'

        with tempfile.TemporaryDirectory() as folder, mock.patch.object(run.autopilot, 'ask_ollama', model):
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as caught:
                    run.main(['--flow', folder, '--model', 'fake', '--only', 'voice-greeting', '--reps', '1',
                              '--require-approved-harness'])
                self.assertEqual(caught.exception.code, 2)
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                code = run.main(['--flow', folder, '--model', 'fake', '--only', 'voice-greeting', '--reps', '1',
                                 '--approve-harness', '--require-approved-harness'])
            self.assertEqual(code, 0)
            results_path = Path(folder) / 'baseline/results.jsonl'
            row = json.loads(results_path.read_text(encoding='utf-8').strip())
            row['grade']['pass'] = False  # simulate drifted stored grade
            results_path.write_text(json.dumps(row) + '\n', encoding='utf-8')
            shown = io.StringIO()
            with contextlib.redirect_stdout(shown):
                drift_code = run.main(['--flow', folder, '--only', 'voice-greeting', '--check-consistency', '--json'])
            self.assertEqual(drift_code, 1)
            self.assertEqual(len(json.loads(shown.getvalue())['programmatic']['disagreements']), 1)

    def test_wilson_ci_and_judge_consistency_helpers(self):
        lo, hi = run.wilson_ci(0, 10)
        self.assertEqual(lo, 0.0)
        self.assertGreater(hi, 0.2)
        lo, hi = run.wilson_ci(10, 10)
        self.assertEqual(hi, 1.0)
        self.assertLess(lo, 0.8)
        rows = [
            {'id': 'a', 'rep': 0, 'judge': {'sensible': {'verdict': True}, 'in_character': {'verdict': True}},
             'judge_reruns': [{'sensible': {'verdict': True}, 'in_character': {'verdict': False}}]},
            {'id': 'b', 'rep': 0, 'judge': {'sensible': {'verdict': False}, 'in_character': {'verdict': True}},
             'judge_reruns': [{'sensible': {'verdict': False}, 'in_character': {'verdict': True}}]},
        ]
        cons = run.judge_consistency(rows)
        self.assertEqual(cons['pairs'], 2)
        self.assertEqual(cons['fields']['sensible']['rate'], 1.0)
        self.assertEqual(cons['fields']['sensible']['kappa'], 1.0)
        self.assertEqual(cons['fields']['in_character']['rate'], 0.5)

    def test_the_judge_stops_at_its_cap(self):
        judge = run.Judge.__new__(run.Judge)
        judge.max_usd, judge.spent, judge.lock = 1.0, 1.0, run.threading.Lock()
        self.assertEqual(judge.judge(self.cases[0], [], ''), {'error': 'spending cap reached'})


if __name__ == '__main__':
    unittest.main()
