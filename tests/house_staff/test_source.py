"""Houses admin panel: source contract checks.

    python3 tests/house_staff/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/house_staff/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/admin/house_staff.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class HouseStaffSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = SOURCE.read_text(encoding='utf-8')

    def test_included_and_granted_to_admins(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\admin\\house_staff.dm"\n#include "code\\modules\\admin\\house_staff_view.dm"', dme)
        self.assertIn('/datum/admins/proc/house_staff_panel,', read('code/modules/admin/admin_verbs.dm'))

    def test_every_act_rechecks_rights_and_needs_a_reason(self):
        verb = self.text[self.text.index('/datum/admins/proc/house_staff_panel()'):]
        self.assertGreaterEqual(verb.count('check_rights(R_ADMIN)'), 4)
        self.assertIn('var/reason = house_staff_reason(M, "Houses")\n\tif (!reason', verb)
        self.assertIn('log_admin(', verb)
        self.assertIn('message_admins(', verb)
        self.assertEqual(verb.count('recruitment_audit('), 4)

    def test_moves_keep_the_house_together_without_a_cooldown(self):
        self.assertIn('faction_house_move(house, faction, null, FALSE)', self.text)
        self.assertIn('H.left_factions -= list(entry)', self.text)

    def test_no_eager_globals(self):
        for path in ('code/modules/admin/house_staff.dm', 'code/modules/admin/house_staff_view.dm'):
            self.assertNotIn('var/global', read(path))
            self.assertNotIn('GLOBAL_LIST_INIT', read(path))


if __name__ == '__main__':
    unittest.main()
