"""Source contracts: alliances and the council (playable gods expansion step 6). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_alliances_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


ALLIES = read('code/modules/divine/divine_alliances.dm')
COUNCIL = read('code/modules/divine/divine_council.dm')
MENU = read('code/modules/admin/verbs/divine_alliances.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivineAllianceSources(unittest.TestCase):
    def test_built_and_hidden(self):
        dme = read('civ13.dme')
        for name in ('divine\\divine_alliances', 'divine\\divine_council', 'admin\\verbs\\divine_alliances'):
            self.assertIn('#include "code\\modules\\%s.dm"' % name, dme)
        for text in (ALLIES, COUNCIL, MENU):
            self.assertIn('keep it out of', text)
        balance = json.loads(read('config/god_balance.json'))
        self.assertTrue(balance['enabled']['alliances'] and balance['enabled']['council'])

    def test_help_is_paid_at_every_price(self):
        for path in ('divine_domains.dm', 'divine_rites.dm', 'divine_portents.dm'):
            text = read('code/modules/divine/' + path)
            self.assertIn('divine_means_of(god) <', text)
            self.assertIn('divine_spend_shared(god,', text)

    def test_the_file_keeps_it(self):
        pantheon = read('code/modules/divine/pantheon.dm')
        for needle in ('divine_pledges_clean(row["pledges"])', 'divine_joint_clean(row["joint_asks"])', 'divine_council_clean(raw["council"])'):
            self.assertIn(needle, pantheon)
        self.assertIn('list("with_a", "with_b")', read('code/modules/divine/divine_holy_war.dm'))

    def test_votes_are_by_god(self):
        vote = body(COUNCIL, '/proc/divine_council_vote(')
        self.assertIn('C["votes"][god] = answer', vote)
        window = read('code/modules/divine/god_window.dm')
        self.assertNotIn('ckey', body(window, '/datum/god_window/proc/council_section('))

    def test_menus_check_again_after_each_question(self):
        for proc in MENU.split('/client/proc/')[1:]:
            questions = proc.count('input(src') + proc.count('alert(src')
            self.assertGreaterEqual(proc.count('divine_claim_of(src) != god'), questions + 1, proc[:40])


if __name__ == '__main__':
    unittest.main()
