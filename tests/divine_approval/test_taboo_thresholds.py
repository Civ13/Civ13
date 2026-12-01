"""Offline source contract for taboo thresholds, titles and faith stances; does not execute DM."""
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


TEXT = read('code/modules/divine/taboo_thresholds.dm')
CORE = read('code/modules/divine/taboo_core.dm')
ADMIN = read('code/modules/admin/verbs/taboo_admin.dm')
BALANCE = json.loads(read('config/taboo_balance.json'))


def body(text, header):
    return text.split(header, 1)[1].split('\n/', 1)[0]


class TabooThresholdsSource(unittest.TestCase):
    def test_included_after_core(self):
        dme = read('civ13.dme')
        self.assertGreater(dme.index('#include "code\\modules\\divine\\taboo_thresholds.dm"'),
                           dme.index('#include "code\\modules\\divine\\taboo_core.dm"'))

    def test_thresholds_follow_the_balance_file(self):
        rows = BALANCE['thresholds']
        self.assertEqual([r['name'] for r in rows], ['Glimpse', 'Grasp', 'Dominion'])
        ready = body(TEXT, '/mob/living/human/proc/taboo_tier_ready(')
        for needle in ('taboo_follower()', 'taboo_path_acts(path, acts) < acts', 'taboo_path_distinct(path)',
                       'magic_skill() <', 'wait * 864000'):
            self.assertIn(needle, ready)

    def test_waking_never_prompts(self):
        rested = body(TEXT, '/mob/living/human/proc/taboo_rested()')
        self.assertNotIn('WWinput', rested)
        self.assertNotIn('input(', rested)
        self.assertIn('taboo_rested()', read('code/modules/divine/covenant.dm'))
        self.assertIn('taboo_offer_thresholds()', body(CORE, '/mob/living/human/proc/taboo_look_inward()'))

    def test_accepting(self):
        accept = body(TEXT, '/mob/living/human/proc/taboo_accept_threshold(')
        for needle in ('taboo_nodes += id', 'taboo_add_stain(stain)', 'taboo_grant_title("t[tier]_[path]")',
                       'taboo_journal(label', 'divine_online_operators(divine_patron)', 'taboo_threshold_accepted(path, tier)'):
            self.assertIn(needle, accept)
        self.assertIn('if (taboo_my_stance(path) == "forbidden")', accept)

    def test_threshold_titles_exist(self):
        for tier, name in ((1, 'Glimpse'), (2, 'Grasp'), (3, 'Dominion')):
            for path in ('severed', 'grave', 'vow', 'hunger', 'fire'):
                self.assertIn(f'"t{tier}_{path}" = "{name} of ', CORE)

    def test_stances(self):
        self.assertIn('data/taboo_stances.json', TEXT)
        self.assertIn('return istext(stance) ? stance : "forbidden"', TEXT)
        stain = body(TEXT, '/mob/living/human/proc/taboo_stance_stain(')
        self.assertIn('taboo_stance_exempt(act)', stain)
        self.assertIn('round(amount / 2)', stain)
        self.assertIn('H.taboo_stance_stain(path, taboo_act_stain(act), act)', CORE)
        self.assertIn('ward_refill(O, magic_era_power(TABOO_SANCTIONED_FEED), "devotion", src)', TEXT)
        self.assertIn('/client/proc/taboo_edit_stances(claim)', ADMIN)
        self.assertIn('"Taboo stances"', read('code/modules/admin/verbs/divine_patron.dm'))

    def test_joining_reveals_titles(self):
        self.assertIn('taboo_on_joined()', read('code/modules/divine/divine_permissions.dm'))

    def test_file_local_defines_undefined(self):
        for name in ('TABOO_STANCES_FILE', 'TABOO_SANCTIONED_FEED'):
            self.assertIn('#undef ' + name, TEXT)


if __name__ == '__main__':
    unittest.main()
