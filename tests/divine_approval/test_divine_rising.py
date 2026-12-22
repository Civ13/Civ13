"""Source contracts: rising to godhood (playable gods expansion step 7). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_rising_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


RISING = read('code/modules/divine/divine_rising.dm')
MENU = read('code/modules/admin/verbs/divine_rising.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivineRisingSources(unittest.TestCase):
    def test_built_and_hidden(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\divine_rising.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\divine_rising.dm"', dme)
        for text in (RISING, MENU):
            self.assertIn('Hidden mechanic: keep it', text)
        self.assertTrue(json.loads(read('config/god_balance.json'))['enabled']['rising'])

    def test_only_staff_approve(self):
        staff = body(MENU, '/client/proc/divine_rising_staff_menu(')
        self.assertEqual(staff.count('check_rights(R_PERMISSIONS)'), 2)
        self.assertLess(staff.rindex('check_rights(R_PERMISSIONS)'), staff.index('divine_rising_approve('))
        self.assertNotIn('divine_rising_approve(', body(MENU, '/client/proc/divine_rising_menu('))
        self.assertIn('if (check_rights(R_PERMISSIONS, FALSE))\n\t\tactions += list("Answer a rising"', read('code/modules/admin/verbs/pantheon.dm'))

    def test_it_gives_no_staff_rights(self):
        for word in ('admin_datums', 'R_ADMIN', 'new /datum/admins'):
            self.assertNotIn(word, RISING)
        self.assertIn('divine_minor_player(who)', read('code/modules/divine/divine_god_role.dm'))

    def test_a_god_never_sees_the_account(self):
        self.assertNotIn('"account"', body(MENU, '/client/proc/divine_rising_menu('))

    def test_the_file_keeps_it(self):
        clean = body(read('code/modules/divine/pantheon.dm'), '/proc/pantheon_clean_god(')
        self.assertIn('.["patron"] = row["patron"]', clean)
        self.assertIn('divine_rising_clean(row["rising"])', clean)


if __name__ == '__main__':
    unittest.main()
