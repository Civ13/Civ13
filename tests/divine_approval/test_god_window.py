"""Source contracts: the god's window (playable gods expansion step 2). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/god_window_probe.dm 300
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


WINDOW = read('code/modules/divine/god_window.dm')
PATRON = read('code/modules/admin/verbs/divine_patron.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class GodWindowSources(unittest.TestCase):
    def test_built_hidden_and_lazy(self):
        self.assertIn('#include "code\\modules\\divine\\god_window.dm"', read('civ13.dme'))
        self.assertIn('Hidden mechanic: keep it', WINDOW)
        self.assertIn('var/global/list/god_window_prayers = null', WINDOW)
        self.assertNotRegex(WINDOW, r'[^_]input\(|addtimer\(|spawn\(')

    def test_every_tool_is_offered_once_and_handled(self):
        tools = re.findall(r'"([A-Z][^"]+)"', body(WINDOW, '/proc/god_window_tools('))
        act = body(PATRON, '/client/proc/divine_patron_act(')
        handled = set()
        for case in re.findall(r'\n\t\tif \(((?:"[^"]+"(?:, )?)+)\)', act):
            handled |= set(re.findall(r'"([^"]+)"', case))
        # Worked from the Acts and Prayers tabs themselves.
        self.assertEqual(handled - set(tools), {'Rites', 'Domain acts', 'Pending prayers'})
        self.assertEqual(set(tools) - handled, set())

    def test_rights_and_presence_are_checked_again(self):
        press = body(WINDOW, '/datum/god_window/ui_act(')
        self.assertLess(press.index('user.client != viewer || !divine_rights(user)'), press.index('work(action, value)'))
        work = body(WINDOW, '/datum/god_window/proc/work(')
        self.assertIn('if (value in god_window_tools(tab, claim, divine_staff_client(C)))', work)
        does = body(WINDOW, '/datum/god_window/proc/god_work(')
        self.assertIn('in god_window_requests(claim, C.ckey)', does)
        self.assertIn('in god_window_followers(claim)', does)
        self.assertIn('!(value in pantheon_all_gods())', does)
        self.assertNotIn('locate(', does)
        self.assertIn('divine_client_allowed(W.viewer)', body(WINDOW, '/datum/topic_state/god_window/can_use_topic('))

    def test_no_keys_for_god_role(self):
        self.assertIn('return staff ? "[M.real_name] ([M.ckey', body(WINDOW, '/datum/god_window/proc/who('))
        self.assertEqual(WINDOW.count('[M.ckey'), 1)

    def test_redrawn_by_events(self):
        covenant = read('code/modules/divine/covenant.dm')
        self.assertIn('god_window_refresh(', body(covenant, '/proc/divine_alert_operators('))
        self.assertIn('god_window_refresh(', body(covenant, '/proc/divine_finish_request('))
        self.assertIn('god_window_refresh(god)', body(read('code/modules/divine/faith_gods.dm'), '/proc/faith_god_tell('))
        self.assertIn('god_window_prayer_heard(deity, src, msg)', read('code/game/mob/pray.dm'))

    def test_record_keeps_what_the_gods_store(self):
        # Everything written into a god's row must be read back, or a restart loses it.
        clean = body(read('code/modules/divine/pantheon.dm'), '/proc/pantheon_clean_god(')
        written = set()
        for path in sorted((ROOT / 'code/modules/divine').glob('*.dm')):
            source = path.read_text(encoding='utf-8')
            for proc in source.split('\n/')[1:]:
                if 'L["gods"][' in proc:
                    written |= set(re.findall(r'\brow\["(\w+)"\] = ', proc))
        self.assertTrue({'trials', 'champion', 'war_ended', 'war_bonus_until', 'saints', 'blessings'} <= written)
        self.assertEqual({f for f in written if '"%s"' % f not in clean}, set())
        self.assertIn('divine_wars_clean(raw["wars"])', read('code/modules/divine/pantheon.dm'))


if __name__ == '__main__':
    unittest.main()
