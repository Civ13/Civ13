"""Faction laws, courts and warrants: source contract checks.

    python3 tests/faction_justice/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/faction_justice/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/game/mob/groups/faction_justice.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class FactionJusticeSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = SOURCE.read_text(encoding='utf-8')

    def test_included_after_offices(self):
        self.assertIn('#include "code\\game\\mob\\groups\\faction_offices.dm"\n#include "code\\game\\mob\\groups\\faction_justice.dm"', read('civ13.dme'))

    def test_verb_hooks_and_recipes(self):
        self.assertEqual(read('code/game/mob/groups/factions.dm').count('verbs += /mob/living/human/proc/faction_justice'), 2)
        roster = read('code/game/mob/groups/faction_roster.dm')
        self.assertIn('justice_rename(old_name, new_name)', roster)
        self.assertIn('justice_normalize()', roster)
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('RECIPE: /material/wood/,gavel block,/obj/item/weapon/gavelblock,', recipes)
        self.assertIn('RECIPE: /material/wood/,gavel hammer,/obj/item/weapon/gavelhammer,', recipes)

    def test_judges_set_cell_timers(self):
        ops = read('code/modules/1713/cmss13_ops.dm')
        self.assertIn('justice_can_jail(H)', ops.split('/proc/can_set_cell_timer(', 1)[1].split('\n/', 1)[0])

    def test_trial_needs_a_gavel_and_rechecks(self):
        trial = self.text.split('/mob/living/human/proc/justice_hold_trial(', 1)[1].split('\n/', 1)[0]
        tail = trial.split('// Everything is checked again after the prompts.', 1)[1]
        self.assertIn('justice_court_near(src)', tail)
        self.assertIn('justice_can_judge(faction, src, "criminal")', tail)

    def test_law_prompts_keep_controls_separate_from_stored_text(self):
        choices = self.text.split('/proc/justice_law_choices(', 1)[1].split('\n/', 1)[0]
        self.assertIn('choices["[i]. [islist(law) ? justice_law_label(law) : law]"] = i', choices)
        repeal = self.text.split('/mob/living/human/proc/justice_repeal_law(', 1)[1].split('\n/', 1)[0]
        self.assertIn('justice_law_choices(offered)', repeal)
        self.assertIn('options + "Cancel"', repeal)
        self.assertIn('justice_repeal_law_at(current["laws"], offered, options[pick])', repeal)
        self.assertNotIn('-= pick', repeal)
        charge = self.text.split('/mob/living/human/proc/justice_charge(', 1)[1].split('\n/', 1)[0]
        self.assertIn('map.justice_laws_in_force(faction, book)', charge)
        self.assertIn('justice_law_choices(offered)', charge)
        self.assertIn('options + "Cancel"', charge)
        self.assertNotIn('Something else', charge)
        self.assertIn('return offered[options[pick]]', charge)
        for name in ('hold_trial', 'issue_warrant'):
            action = self.text.split(f'/mob/living/human/proc/justice_{name}(', 1)[1].split('\n/', 1)[0]
            self.assertIn('var/list/law = justice_charge(faction, ', action)
            self.assertIn('var/charge = law["text"]', action)

    def test_papers_escape_player_text(self):
        for proc in ('/proc/justice_warrant_text(', '/proc/justice_judgment_text('):
            body = self.text.split(proc, 1)[1].split('\n/', 1)[0]
            self.assertIn('html_encode(name)', body)

    def test_law_books(self):
        books = read('code/game/mob/groups/faction_law_books.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_law_books.dm"', read('civ13.dme'))
        self.assertIn('#define JUSTICE_LAW_DELAY 432000', books)
        self.assertIn('#define JUSTICE_ALLOWANCE_START 20', books)
        self.assertIn('if (remedy == "Death" && class != "violence")', books)
        self.assertIn('justice_laws_normalize(R)', self.text)
        trial = self.text.split('/mob/living/human/proc/justice_hold_trial(', 1)[1].split('\n/', 1)[0]
        self.assertIn('justice_sentences_for(law)', trial)
        self.assertIn('!(sentence in sentences)', trial)
        for define in ('JUSTICE_LAW_DELAY', 'JUSTICE_ALLOWANCE_START', 'JUSTICE_PROPOSAL_DAYS'):
            self.assertIn(f'#undef {define}', books)

    def test_jurisdiction_order(self):
        books = read('code/game/mob/groups/faction_law_books.dm')
        where = books.split('/proc/justice_courts_at(', 1)[1].split('\n/', 1)[0]
        order = [where.index(token) for token in ('province_holder_of(c)', 'map.land_plot_at(T)', 'province_seat_factions_at(T)', 'island_claim_parent()')]
        self.assertEqual(order, sorted(order))

    def test_courts_admin_verb(self):
        self.assertIn('/client/proc/courts_admin,', read('code/modules/admin/admin_verbs.dm'))
        admin = read('code/modules/admin/courts_admin.dm')
        self.assertIn('check_rights(R_ADMIN)', admin)
        self.assertIn('map.justice_allowance_grant(court, book, total, key_name(usr))', admin)

    def test_fines_paid_at_the_strongbox(self):
        self.assertIn('pay_fine(user)', read('code/game/mob/groups/faction_treasury.dm'))


if __name__ == '__main__':
    unittest.main()
