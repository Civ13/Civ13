"""Banks: deposits, loans and marine insurance - source contract checks.

    python3 tests/banking/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/banking/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/1713/banking.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class BankingSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = SOURCE.read_text(encoding='utf-8')

    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\banking.dm"', read('civ13.dme'))

    def test_craftable_with_the_printing_press(self):
        self.assertIn('bank counter,/obj/structure/closet/crate/bank_counter,', read('config/crafting/material_recipes_global.txt'))
        self.assertIn('"/obj/structure/closet/crate/bank_counter" = "printing_currency"', read('code/modules/research_tree/research_node.dm'))

    def test_no_money_from_nowhere(self):
        # Every coin paid comes out of the vault: no coin is made here.
        self.assertNotIn('new /obj/item/stack/money', self.text)
        self.assertNotIn('company_pay_coins', self.text)
        for proc in ('redeem_note(', 'lend(', 'settle_policy('):
            body = self.text.split('/proc/' + proc, 1)[1].split('\n/', 1)[0]
            self.assertIn('coin_pay_from(stock(),', body, proc)
            self.assertIn('can_pay(', body, proc)

    def test_bank_list_is_lazy(self):
        self.assertIn('var/global/list/bank_counters //', self.text)
        self.assertNotIn('bank_counters = list(', self.text)

    def test_loss_hooked_where_a_hull_goes_down(self):
        sink = read('code/modules/naval/hull_ledger.dm').split('/datum/hull_ledger/proc/sink(', 1)[1].split('\n/', 1)[0]
        self.assertIn('marine_insurance_loss(craft)', sink)

    def test_terms_recheck_after_prompts(self):
        lend = self.text.split('/proc/lend_menu(', 1)[1].split('\n/', 1)[0]
        tail = lend.split('// Both still at the counter', 1)[1]
        for needle in ('is_keeper(user)', 'B.Adjacent(src)', 'can_pay(worth)'):
            self.assertIn(needle, tail)
        insure = self.text.split('/proc/insure_menu(', 1)[1].split('\n/', 1)[0]
        tail = insure.split('// The terms, the ship and the coin are checked again', 1)[1]
        for needle in ('premium != premium_for(cover, days)', 'policy_in_force(C.name, party)', 'user.Adjacent(src)'):
            self.assertIn(needle, tail)

    def test_days_are_real_days(self):
        self.assertIn('world.realtime / 864000', self.text)
        self.assertNotIn('world.time', self.text)


if __name__ == '__main__':
    unittest.main()
