"""A bank's exchange desk and the saved currency list - source contract checks.

    python3 tests/bank_exchange/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/bank_exchange/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def body(text, proc):
    return text.split(proc, 1)[1].split('\n/', 1)[0]


class BankExchangeSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = read('code/modules/1713/bank_exchange.dm')
        cls.bank = read('code/modules/1713/banking.dm')

    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\bank_exchange.dm"', read('civ13.dme'))

    def test_no_money_from_nowhere(self):
        self.assertNotIn('new /obj/item/stack/money', self.text)
        self.assertNotIn('company_pay_coins', self.text)

    def test_no_real_world_prices(self):
        # Players set these rates; the real-world feeds are for Extraction only.
        self.assertNotIn('exchange_rates', self.text)

    def test_trade_rechecks_after_the_prompt(self):
        menu = body(self.text, '/proc/exchange_menu(')
        tail = menu.split('var/pick = WWinput(', 1)[1]
        trade = tail.index('exchange_money(M, out_key, user)')
        for needle in ('M.amount != amount', 'user.Adjacent(src)', 'now["take"] != offered["take"]', 'now["pay"] != offered["pay"]'):
            self.assertLess(tail.index(needle), trade)

    def test_keeper_rechecks_after_prompts(self):
        tail = body(self.text, '/proc/set_rate_menu(').split('// ', 1)[0]
        self.assertLess(tail.rindex('is_keeper(user)'), tail.index('post_rate('))

    def test_counter_uses_the_desk(self):
        self.assertIn('clean_exchange()', body(self.bank, '/bank_counter/after_load('))
        self.assertIn('exchange_lines()', body(self.bank, '/proc/books_text('))
        self.assertIn('exchange_menu(M, user)', body(self.bank, '/bank_counter/attackby('))

    def test_board_is_checked_on_every_action(self):
        board = read('code/modules/1713/exchange_board.dm')
        act = body(board, '/terminal/ui_act(')
        self.assertLess(act.index('if (!board_ready(user))'), act.index('switch (action)'))
        self.assertEqual(act.count('board_own_bank(user)'), 2)
        self.assertLess(act.index('persistence_save_in_progress'), act.index('switch (action)'))
        for path in ('modern_terminal.dm', 'physical_data_lan.dm'):
            self.assertIn('open_board(H)', read('code/modules/1713/' + path), path)

    def test_printed_currencies_survive_a_restart(self):
        fiat = read('code/modules/1713/fiatcurrency.dm')
        self.assertIn('fiat_restore(', body(fiat, '/obj/item/stack/money/fiat/after_load('))
        self.assertIn('fiat_restore(', body(fiat, '/obj/structure/money_printer/after_load('))


if __name__ == '__main__':
    unittest.main()
