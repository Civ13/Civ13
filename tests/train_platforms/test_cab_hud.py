"""Source contracts for the train driver's instrument panel. Never launches BYOND."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_sources import dmi_description  # noqa: E402

HUD = (ROOT / 'code/_onclick/hud/hud_trains.dm').read_text(encoding='utf-8')
CAB = (ROOT / 'code/modules/1713/train_cab_hud.dm').read_text(encoding='utf-8')
TRAINS = (ROOT / 'code/modules/1713/trains.dm').read_text(encoding='utf-8')
LIFE = (ROOT / 'code/game/mob/living/carbon/human/human_life.dm').read_text(encoding='utf-8')
STATES = set(re.findall(r'state = "([^"]*)"', dmi_description(ROOT / 'icons/mob/screen/train.dmi')))


def proc_body(source, header):
    start = source.index(header)
    following = re.search(r'\n/[a-z]', source[start + 1:])
    return source[start:start + 1 + following.start()] if following else source[start:]


class CabHudSources(unittest.TestCase):
    def test_files_are_compiled(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\_onclick\\hud\\hud_trains.dm"', dme)
        self.assertIn('#include "code\\modules\\1713\\train_cab_hud.dm"', dme)

    def test_every_state_the_panel_names_is_drawn(self):
        named = set(re.findall(r'icon_state = "([a-z_0-9]+)"', HUD))
        for pair in re.findall(r'icon_state = [^\n]*\? "([a-z_]+)" : "([a-z_]+)"', HUD):
            named |= set(pair)
        named |= {'inj_on'}
        self.assertGreater(len(named), 15)
        self.assertEqual(named - STATES, set())

    def test_needles_tubes_and_notches_cover_their_range(self):
        needles = int(re.search(r'#define TRAIN_HUD_NEEDLES (\d+)', HUD).group(1))
        levels = int(re.search(r'#define TRAIN_HUD_LEVELS (\d+)', HUD).group(1))
        for i in range(needles + 1):
            self.assertIn('needle_%d' % i, STATES)
        self.assertNotIn('needle_%d' % (needles + 1), STATES)
        for tube in ('glass', 'tank', 'fire'):
            for i in range(levels + 1):
                self.assertIn('%s_%d' % (tube, i), STATES)
            self.assertNotIn('%s_%d' % (tube, levels + 1), STATES)
        notches = int(re.search(r'#define LOCO_NOTCHES (\d+)', TRAINS).group(1))
        for i in range(notches + 1):
            self.assertIn('notch_%d' % i, STATES)
        self.assertIn('clamp(R["throttle"], 0, %d)' % notches, HUD)

    def test_buttons_ask_for_controls_the_engine_has(self):
        asked = {c for c in re.findall(r'\tcontrol = "([A-Z][^"]*)"', HUD) if '[' not in c}
        asked |= set(re.findall(r'"((?:Reverser|Put out|Light the|Injector) [^"]*)"', proc_body(HUD, '/obj/structure/trains/locomotive/proc/cab_control_named(')))
        self.assertGreaterEqual(len(asked), 11)
        for control in asked:
            self.assertTrue('"%s"' % control in TRAINS, control)
        self.assertIn('"Sound the [whistle_name()]"', proc_body(HUD, '/obj/structure/trains/locomotive/proc/cab_control_named('))
        self.assertIn('"Sound the [whistle_name()]"', TRAINS)
        self.assertIn('E.work_control(control, user)', HUD)

    def test_panel_follows_the_engine(self):
        self.assertIn('hud_used.watch_train_stand(src)', proc_body(LIFE, '/mob/living/human/handle_regular_hud_updates()'))
        self.assertIn('cab_take_stand(user)', proc_body(TRAINS, '/obj/structure/trains/locomotive/attack_hand('))
        drive = proc_body(TRAINS, '/obj/structure/trains/locomotive/proc/drive()')
        self.assertIn('cab_hud_poke()', drive)
        self.assertIn('cab_hud_poke(TRUE)', drive)
        self.assertEqual(proc_body(TRAINS, '/obj/structure/trains/locomotive/proc/work_control(').count('cab_hud_poke(TRUE)'), 2)
        self.assertIn('cab_watchers = null', proc_body(TRAINS, '/obj/structure/trains/locomotive/Destroy()'))

    def test_reading_state_is_never_saved(self):
        for name in ('cab_watchers', 'cab_reading', 'cab_read_at', 'cab_poked_at'):
            self.assertIn('var/tmp/list/%s' % name if name in ('cab_watchers', 'cab_reading') else 'var/tmp/%s' % name, CAB)

    def test_cab_sight_matches_the_signals(self):
        signals = (ROOT / 'code/modules/1713/train_signals.dm').read_text(encoding='utf-8')
        self.assertEqual(re.search(r'#define CAB_SIGNAL_SIGHT (\d+)', CAB).group(1),
                         re.search(r'#define SIGNAL_SIGHT (\d+)', signals).group(1))

    def test_fixture_runs_the_cab_checks(self):
        probe = (ROOT / 'tests/train_platforms/probe.dm').read_text(encoding='utf-8')
        runner = (ROOT / 'tests/train_platforms/run.py').read_text(encoding='utf-8')
        self.assertIn('platform_cab_hud_run()', probe)
        self.assertIn('tests/train_platforms/cab_hud.dm', runner)


if __name__ == '__main__':
    unittest.main()
