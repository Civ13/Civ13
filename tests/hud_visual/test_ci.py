import re
import unittest

import ci
import run


class HudRunnerTests(unittest.TestCase):
    def test_changed_hud_behaviour_is_refused(self):
        def reader(path, old, new):
            def read(name):
                text = (run.ROOT / name).read_text(encoding='utf-8')
                if name == path:
                    self.assertIn(old, text)
                    text = text.replace(old, new)
                return text
            return read
        run.check_inputs()
        screen = 'code/_onclick/hud/base_screen_objects.dm'
        human = 'code/game/mob/living/carbon/human/'
        for path, old, new, message in (
                (screen, '\tUpdateHealthState()\n\n\tunderlays.Cut()\n\tUpdateVisionState()\n',
                 '\tunderlays.Cut()\n\tUpdateVisionState()\n\tUpdateHealthState()\n', 'update_icon'),
                (screen, 'if (parentmob.eye_blind)', 'if (parentmob.eye_blind || parentmob.stat)', 'UpdateVisionState'),
                (screen, 'H.damageoverlaytemp = FALSE', 'H.oxyloss = FALSE', 'damageoverlaytemp'),
                (screen, '"blackimageoverlay"', '"passage1"', 'blindness image'),
                (human + 'human_life.dm', '\t\tH.process()\n', '\t\tH.update_icon()\n', 'processing loop'),
                (human + 'human_hud.dm', '\t\tif (HUD.process_flag)\n', '\t\tif (HUD.icon)\n', 'registration')):
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                run.check_inputs(reader(path, old, new))

    def test_every_client_entry_is_isolated(self):
        included = re.findall(r'^#include "(code[^"]+\.dm)"', (run.ROOT / 'civ13.dme').read_text(encoding='utf-8'), re.M)
        entries = [name for name in (path.replace('\\', '/') for path in included)
                   if re.search(r'^/client/New\(', (run.ROOT / name).read_text(encoding='utf-8', errors='replace'), re.M)]
        self.assertEqual(sorted(entries), sorted(ci.CLIENT_ENTRIES))

    def test_generated_sources_execute_actual_probe(self):
        generated = ci.sources()
        self.assertIn('#include "tests/hud_visual/probe.dm"', generated[ci.PREFIX + '.dme'])
        self.assertIn('#define HUD_PINNED_BYOND_BUILD ' + run.PINNED_BYOND.split('.')[1] + '\n', generated[ci.PREFIX + '.dme'])
        self.assertNotIn('/world/New()', generated[ci.PREFIX + '_world.dm'])
        self.assertNotIn('/world/Topic(', generated[ci.PREFIX + '_world.dm'])
        self.assertIn('/client/New(TopicData)\n\treturn FALSE', generated[ci.PREFIX + '_world.dm'])
        for index in range(len(ci.CLIENT_ENTRIES)):
            self.assertNotIn('/client/New(', generated[ci.PREFIX + '_client_' + str(index) + '.dm'])
        self.assertNotIn('.dmm"', generated[ci.PREFIX + '.dme'])

    def test_verdict_rejects_missing_partial_failed_and_diagnostic_runs(self):
        cases = [{'assertion': 'unrelated appearance observed', 'pass': 1}] * 200
        result = 'PASS assertions=200 tagged_faults=3 headless_only=1\n'
        ci.verify(result, cases, '')
        for bad_result, bad_cases, logs in [('', cases, ''), (result, cases[:-1], ''),
                (result, cases, 'runtime error'), (result, cases, 'Bad ref'),
                (result, [{'assertion': 'other', 'pass': 1}] * 200, ''),
                (result, cases[:-1] + [{'pass': 0}], '')]:
            with self.assertRaises(ValueError):
                ci.verify(bad_result, bad_cases, logs)


if __name__ == '__main__':
    unittest.main()
