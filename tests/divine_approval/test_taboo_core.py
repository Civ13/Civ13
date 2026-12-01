"""Offline source contract for the taboo magic core; does not execute DM."""
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


TEXT = read('code/modules/divine/taboo_core.dm')
ADMIN = read('code/modules/admin/verbs/taboo_admin.dm')
COVENANT = read('code/modules/divine/covenant.dm')
PATRON = read('code/modules/admin/verbs/divine_patron.dm')
BALANCE = json.loads(read('config/taboo_balance.json'))


def body(text, header):
    return text.split(header, 1)[1].split('\n/', 1)[0]


class TabooCoreSource(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\taboo_core.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\taboo_admin.dm"', dme)

    def test_globals_are_lazy(self):
        for line in TEXT.splitlines():
            if line.startswith('var/global'):
                self.assertTrue(line.split('//')[0].rstrip().endswith('= null'), line)

    def test_balance_has_kill_switch_and_plan_numbers(self):
        self.assertIs(BALANCE['enabled'], True)
        self.assertEqual(set(BALANCE['paths']), {'severed', 'grave', 'vow', 'hunger', 'fire'})
        self.assertEqual([t['magic'] for t in BALANCE['thresholds']], [20, 40, 60])
        self.assertEqual(BALANCE['daily_cap'], 2)
        self.assertEqual(BALANCE['pair_days'], 7)
        self.assertEqual(BALANCE['victim_hours'], 5)
        enabled = body(TEXT, '/proc/taboo_enabled(')
        self.assertIn('taboo_balance("enabled") != TRUE', enabled)
        self.assertIn('magic_whitelist_applies()', enabled)

    def test_every_act_has_a_known_path(self):
        table = body(TEXT, '/proc/taboo_acts_table()')
        for path in BALANCE['paths']:
            self.assertIn('"%s"' % path, table)
        self.assertIn('"ritual_sacrifice" = list("severed", "sacrifice"', table)

    def test_record_act_gates(self):
        record = body(TEXT, '/proc/taboo_record_act(')
        for gate in ('taboo_enabled(path)', 'verified_discord_id(H.ckey)', 'H.client',
                     'taboo_day_count >= taboo_balance_num("daily_cap", 2)',
                     'taboo_real_victim(H, V)', 'taboo_pair_last(H.ckey, V.ckey, path)',
                     'taboo_ledger_note(H.ckey, V.ckey, path)', 'H.taboo_sacrifice_day == today'):
            self.assertIn(gate, record)
        # Non-followers are recorded silently.
        self.assertIn('if (H.taboo_follower())', record)

    def test_real_victims_only(self):
        real = body(TEXT, '/proc/taboo_real_victim(')
        for check in ('victim.ckey == actor.ckey', '!victim.client', 'playtime_hours(victim.ckey)',
                      'computer_id == victim.client.computer_id', 'address == victim.client.address'):
            self.assertIn(check, real)

    def test_sacrifice_fills_at_most_half_and_never_distinct(self):
        acts = body(TEXT, '/mob/living/human/proc/taboo_path_acts(')
        self.assertIn('round(cap / 2)', acts)
        self.assertIn('key != "[path]|sacrifice"', body(TEXT, '/mob/living/human/proc/taboo_path_distinct('))

    def test_ledger_is_shared_and_flags_mutual_farming(self):
        self.assertIn('account_shared_whole_file("taboo_ledger.json"', TEXT)
        note = body(TEXT, '/proc/taboo_ledger_note(')
        self.assertIn('row["flags"][victim]', note)
        self.assertIn('taboo_staff_note(', note)

    def test_titles_are_per_character(self):
        grant = body(TEXT, '/mob/living/human/proc/taboo_grant_title(')
        self.assertIn('taboo_titles += id', grant)
        self.assertIn('var/list/taboo_titles = null', TEXT)
        self.assertIn('"titles"', body(TEXT, '/proc/taboo_title_name('))

    def test_stain_is_clamped_and_fades(self):
        self.assertIn('clamp(round(taboo_stain + amount), 0, 100)', body(TEXT, '/mob/living/human/proc/taboo_add_stain('))
        self.assertIn('stain_decay_per_day', body(TEXT, '/mob/living/human/proc/taboo_stain_decay()'))

    def test_followers_look_inward_and_staff_list(self):
        beseech = body(COVENANT, '/mob/living/human/proc/divine_beseech()')
        self.assertIn('taboo_has_record()', beseech)
        self.assertIn('taboo_look_inward()', beseech)
        self.assertIn('if (!taboo_follower())', body(TEXT, '/mob/living/human/proc/taboo_look_inward()'))
        self.assertIn('"List the stained"', PATRON)
        self.assertIn('check_rights(R_ADMIN)', body(ADMIN, '/client/proc/taboo_list_stained()'))


if __name__ == '__main__':
    unittest.main()
