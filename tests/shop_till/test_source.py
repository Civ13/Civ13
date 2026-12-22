"""Shop tills, clerks and company jobs: source contract checks.

    python3 tests/shop_till/test_source.py

The behaviour is driven natively by tests/shop_till/probe.dm.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


def proc(source, start):
    return source.split(start, 1)[1].split('\n/', 1)[0]


TILL = read('code/modules/1713/shop_till.dm')
JOBS = read('code/game/objects/structures/company_jobs.dm')
STALL = read('code/game/objects/structures/vending/vending_sales.dm')
PUMP = read('code/game/objects/structures/vending/fuel_pump.dm')
BOARD = read('code/game/objects/structures/noticeboard.dm')


class ShopTill(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\1713\\shop_till.dm"', dme)
        self.assertIn('#include "code\\game\\objects\\structures\\company_jobs.dm"', dme)

    def test_company_sale_never_credits_the_company_number(self):
        sale = proc(STALL, '/obj/structure/vending/sales/proc/complete_purchase(')
        till = sale.split('if (shop_company())', 1)[1].split('return TRUE', 1)[0]
        self.assertIn('shop_charge(', till)
        self.assertNotIn('custom_company_value', till)
        self.assertNotIn('custom_company_value', proc(TILL, '/obj/structure/vending/sales/proc/shop_charge('))

    def test_change_is_planned_before_any_coin_moves(self):
        charge = proc(TILL, '/obj/structure/vending/sales/proc/shop_charge(')
        self.assertLess(charge.index('if (!change_plan)'), charge.index('shop_coins_hand(change_plan'))
        self.assertLess(charge.index('shop_coins_hand(change_plan'), charge.index('shop_coins_store(takings, T)'))

    def test_sales_only_make_coins_from_old_counted_money(self):
        # New coins come only from the counted till's path and the one-time conversion.
        self.assertEqual(TILL.count('shop_coins_mint('), 2)

    def test_stall_and_pump_ask_the_lock_first(self):
        for source, owner in ((STALL, '/obj/structure/vending/sales/attackby('), (PUMP, '/obj/structure/fuelpump/attackby(')):
            body = proc(source, owner)
            self.assertLess(body.index('shop_lock_attackby(W, user)'), body.index('/obj/item/stack/money'))

    def test_till_actions_recheck_the_drawer(self):
        act = proc(TILL, '/obj/structure/proc/shop_till_act(')
        self.assertLess(act.index('!shop_till_opens(H)'), act.index('shop_coins_hand('))

    def test_clerks_cannot_list_goods(self):
        body = proc(STALL, '/obj/structure/vending/sales/attackby(')
        self.assertLess(body.index('Your stock key only lets you add'), body.index('What price do you want to set'))

    def test_a_buyer_is_checked_again_after_choosing_how_many(self):
        act = proc(STALL, '/obj/structure/vending/sales/ui_act(')
        self.assertLess(act.index('How many do you want to buy?'), act.index('R.amount < inp'))
        self.assertLess(act.index('R.amount < inp'), act.index('complete_purchase(R, user, inp)'))

    def test_jobs_check_before_they_move_anything(self):
        post = proc(JOBS, '/obj/structure/noticeboard/proc/company_job_post(')
        self.assertLess(post.index('companies_operated(H)'), post.index('shop_coins_take('))
        deliver = proc(JOBS, '/obj/structure/noticeboard/proc/company_job_deliver(')
        self.assertLess(deliver.index('if (!plan)'), deliver.index('company_job_take_goods('))
        self.assertLess(deliver.index('company_job_take_goods('), deliver.index('shop_coins_hand(plan'))

    def test_board_declares_and_guards_job_buttons(self):
        for action in ('job_post', 'job_deliver', 'job_cancel', 'job_collect'):
            self.assertIn('"%s"' % action, proc(BOARD, '/obj/structure/noticeboard/ui_actions('))
        act = proc(JOBS, '/obj/structure/noticeboard/proc/company_job_act(')
        self.assertLess(act.index('work_orders_local(H)'), act.index('switch (action)'))
        self.assertIn('company_jobs_salvage()', proc(BOARD, '/obj/structure/noticeboard/Destroy('))

    def test_no_background_spawn_or_global_list(self):
        for source in (TILL, JOBS):
            self.assertNotRegex(source, r'\bspawn\s*\(')
            self.assertNotRegex(source, r'var/global')


if __name__ == '__main__':
    unittest.main()
