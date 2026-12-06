"""Source contracts: the god's ledger window (clergy rebuild PR 12). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/god_ledger_probe.dm 300
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


LEDGER = read('code/modules/divine/god_ledger.dm')
PAGE = read('code/modules/divine/god_ledger_page.dm')
MIGHT = read('code/modules/divine/god_might.dm')
GODS = read('code/modules/divine/faith_gods.dm')


class GodLedgerSources(unittest.TestCase):
    def test_built_and_hidden(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\god_ledger.dm"', dme)
        self.assertIn('#include "code\\modules\\divine\\god_ledger_page.dm"', dme)
        self.assertIn('Hidden mechanic: keep it out', LEDGER)

    def test_defines_are_file_local(self):
        for name in ('GOD_LEDGER_WINDOW', 'GOD_LEDGER_DAYS', 'GOD_LEDGER_DAY', 'GOD_LEDGER_GRACE_DAYS', 'GOD_LEDGER_TRIALS_CLOSED'):
            self.assertIn('#define ' + name, LEDGER)
            self.assertIn('#undef ' + name, LEDGER)

    def test_every_tab_has_a_builder(self):
        tabs = ('overview', 'requirements', 'faiths', 'houses', 'stolen', 'redemption', 'trials')
        listed = LEDGER.split('/proc/god_ledger_tabs()')[1].split('/datum/god_ledger/proc/data()')[0]
        self.assertEqual(tuple(re.findall(r'"id" = "(\w+)"', listed)), tabs)
        for tab in tabs:
            self.assertIn('/proc/god_ledger_' + tab, LEDGER)
            self.assertIn('R.' + tab + '=function(', PAGE)
        topic = LEDGER.split('/datum/god_ledger/Topic(')[1]
        self.assertIn('in list(' + ', '.join('"%s"' % tab for tab in tabs) + ')', topic)

    def test_trials_tab_shows_counts_and_closes_with_rights(self):
        self.assertIn('.["trials"] = god_ledger_trials(claim)', LEDGER)
        one = LEDGER.split('/proc/god_ledger_trial(list/T)')[1].split('/proc/god_ledger_trials(god)')[0]
        for field in ('"objective" = divine_trial_kind_text(T)', '"reward" = divine_trial_reward_text(T)', '"story"', '"wanted"',
                      '"hours_left"', '"members"', '"best"', '"need"'):
            self.assertIn(field, one)
        # The record keys progress and winners by account, and "by" is a ckey: only counts leave.
        for private in ('T["by"]', '"progress" =', '"done" = done,', '"account"'):
            self.assertNotIn(private, one)
        self.assertIn('divine_trials_open(god, name)', LEDGER)
        self.assertIn('if ("close_trial")', LEDGER)
        close = LEDGER.split('/datum/god_ledger/proc/close_trial(id)')[1].split('// ---- History')[0]
        self.assertEqual(close.count('!divine_rights() || divine_claim_of(viewer) != claim'), 2)
        self.assertLess(close.rindex('divine_rights()'), close.index('divine_trial_close(claim, id, usr.ckey)'))
        self.assertLess(close.index('player_alert('), close.rindex('divine_rights()'))
        self.assertNotIn('input(', LEDGER.replace('player_input(', ''))
        self.assertIn("data-a=\\'close_trial\\' data-id=", PAGE)
        self.assertIn('>Close trial</button>', PAGE)
        self.assertIn('No open trials.', PAGE)
        self.assertNotIn('\u2014', PAGE + LEDGER)

    def test_the_menu_opens_the_ledger(self):
        self.assertIn('god_ledger_open(claim)', GODS)
        self.assertNotIn('/client/proc/faith_god_edit_rules', GODS)

    def test_history_is_kept_and_pruned_daily(self):
        self.assertIn('god_ledger_snapshot_all(L)', MIGHT)
        self.assertIn('god_ledger_history_prune(G)', MIGHT)

    def test_the_page_takes_data_once_and_updates_in_place(self):
        self.assertEqual(PAGE.count('@@DATA@@'), 1)
        self.assertIn('ledgerData', PAGE)
        self.assertIn('[GOD_LEDGER_WINDOW].browser:ledgerData', LEDGER)

    def test_house_measures_reach_the_ledger(self):
        self.assertIn('"quality" = S["quality"], "repair" = S["repair"], "furnish" = S["furnish"]',
                      read('code/game/mob/groups/faith_houses.dm'))

    def test_no_world_loops(self):
        self.assertNotIn(' in world', LEDGER)


if __name__ == '__main__':
    unittest.main()
