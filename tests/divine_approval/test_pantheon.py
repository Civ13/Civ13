"""Source contracts: the pantheon and divine log (staff gods plan PR 1). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/pantheon_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


PANTHEON = read('code/modules/divine/pantheon.dm')
MENU = read('code/modules/admin/verbs/pantheon.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class PantheonSources(unittest.TestCase):
    def test_built_and_hidden(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\pantheon.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\pantheon.dm"', dme)
        self.assertIn('Hidden mechanic: keep it out', PANTHEON)
        self.assertIn('Hidden mechanic: keep it out', MENU)
        for name in ('pantheon_data', 'divine_log_data', 'god_balance_cache'):
            self.assertIn(f'var/global/list/{name} = null', PANTHEON)  # lazy, never eager

    def test_shared_files_outside_world_saves(self):
        self.assertIn('account_shared_whole_file("pantheon.json"', PANTHEON)
        self.assertIn('account_shared_whole_file("divine_log.json"', PANTHEON)
        self.assertIn('try', body(PANTHEON, '/proc/pantheon_load('))
        self.assertIn('try', body(PANTHEON, '/proc/divine_log_load('))

    def test_fixed_lists_only(self):
        for proc in ('pantheon_domains()', 'pantheon_ethos_list()', 'pantheon_colours()', 'pantheon_sigils()'):
            self.assertIn(f'/proc/{proc}', PANTHEON)
        setter = body(PANTHEON, '/proc/pantheon_set(')
        self.assertIn('in pantheon_ethos_list()', setter)
        self.assertIn('in pantheon_colours()', setter)
        self.assertIn('divine_log_add(', setter)

    def test_balance_file_and_kill_switches(self):
        balance = json.loads(read('config/god_balance.json'))
        self.assertEqual(balance['sleep_days'], 30)
        for feature in ('voice', 'favour', 'avatar', 'trials', 'holy_war'):
            self.assertIs(balance['enabled'][feature], True)
        self.assertIn('F[feature] == TRUE', body(PANTHEON, '/proc/god_feature_enabled('))

    def test_hooks(self):
        self.assertIn('pantheon_god_fallen(key)', read('code/modules/divine/identity.dm'))
        self.assertIn('pantheon_label_suffix(key)', read('code/modules/divine/identity.dm'))
        self.assertIn('pantheon_player(name)', read('code/modules/divine/identity.dm'))
        gods = read('code/modules/divine/faith_gods.dm')
        self.assertIn('pantheon_god_fallen(god)', body(gods, '/proc/faith_god_missing('))
        self.assertIn('pantheon_god_fallen(divine_patron)', body(gods, '/mob/living/human/proc/faith_god_dormant()'))
        self.assertIn('pantheon_rested()', body(read('code/modules/divine/covenant.dm'), '/mob/living/human/proc/divine_rested()'))
        patron = read('code/modules/admin/verbs/divine_patron.dm')
        self.assertIn('pantheon_touch(claim, ckey)', patron)
        self.assertIn('pantheon_menu()', patron)
        self.assertIn('pantheon_touch(entry["name"], ckey)', read('code/modules/divine/divine_sight.dm'))

    def test_staff_rights(self):
        self.assertIn('divine_rights()', body(MENU, '/client/proc/pantheon_menu()'))
        self.assertIn('check_rights(R_PERMISSIONS, FALSE)', MENU)
        self.assertIn('check_rights(R_PERMISSIONS) && pantheon_restore(', MENU)

    def test_public_lines_never_name_players(self):
        public = body(PANTHEON, '/proc/pantheon_public_lines()')
        self.assertNotIn('player', public)
        self.assertNotIn('directory[', public)
        self.assertIn('pantheon_god_fallen(key)', public)

    def test_probe_registered(self):
        select = read('scripts/select-ci.py')
        self.assertIn("'tests/divine_approval/pantheon_probe.dm'", select)
        self.assertIn("'tests/divine_approval/test_pantheon.py'", select)

    def test_fall_cleans_up_blessings_avatars_and_wars(self):
        fall = body(PANTHEON, '/proc/pantheon_fall(')
        self.assertIn('row -= "blessings"', fall)
        self.assertIn('divine_blessings_load()', fall)
        self.assertIn('divine_avatar_of(key)', fall)
        self.assertIn('V.divine_avatar_end("fallen")', fall)
        self.assertIn('divine_war_of(key)', fall)
        self.assertIn('divine_war_end(W["id"], key', fall)
        self.assertIn('divine_war_drop_ally(W["id"], key)', fall)


if __name__ == '__main__':
    unittest.main()
