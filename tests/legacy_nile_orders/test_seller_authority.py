"""Source contracts for group-authorized Nile seller operations."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "code/modules/1713/computers/programs.dm").read_text()
NILE = SOURCE.split("/datum/program/nilestore/proc/active_seller_order", 1)[1].split(
    "/datum/program/elektra", 1)[0]


class NileSellerTests(unittest.TestCase):
    def test_live_order_bound_to_requester_and_group_without_migration(self):
        gate = NILE.split("/datum/program/nilestore/program_action", 1)[0]
        for check in (
            "actor != usr", "actor != user", "actor != origin.user",
            "actor.z != origin.z", "!within_reach(actor, origin)",
            "var/account = actor.civilization", "order[1] != account",
            'order[5] != "nile"', "order[6] != id", "order[7] != 1", "!QDELETED(I)",
        ):
            self.assertIn(check, gate)
        self.assertIn('list(user.civilization,ST,ST.amount,price*4,"nile"', NILE)
        self.assertIn('list(user.civilization,M,1,price*4,"nile"', NILE)

    def test_price_revalidates_exact_order_and_session_after_prompt(self):
        reprice = NILE.split('if (findtext(href_list["nile"],"ch") == 1)', 1)[1].split(
            'if (findtext(href_list["nile"],"cn") == 1)', 1)[0]
        prompt = reprice.index("player_input(actor")
        self.assertLess(reprice.index("if (!order)"), prompt)
        for guard in ("map != order_map", "origin != order_computer",
                      "active_seller_order(tcode, actor) != order"):
            self.assertLess(prompt, reprice.index(guard))
            self.assertLess(reprice.index(guard), reprice.index("order[4] = newprice*4"))

    def test_group_management_menu_and_cancellation_use_same_boundary(self):
        self.assertEqual(NILE.count("if (active_seller_order(i, user))"), 2)
        cancel = NILE.split('if (findtext(href_list["nile"],"cn") == 1)', 1)[1].split(
            'switch(href_list["nile"])', 1)[0]
        self.assertLess(cancel.index("if (!order)"), cancel.index("map.globalmarketplace -= tcode"))
        self.assertLess(cancel.index("map.globalmarketplace -= tcode"), cancel.index("BO.forceMove(site)"))

    def test_buy_validates_nile_order_payment_and_removes_by_key(self):
        buy = NILE.split('if (findtext(href_list["nile"], "b") == 1)', 1)[1].split(
            'if (findtext(href_list["nile"],"ch") == 1)', 1)[0]
        for guard in (
            "if (!map)",
            'var/tcode = copytext(href_list["nile"], 2)',
            "var/list/order = map.globalmarketplace[tcode]",
            "!islist(order)",
            "order.len < 7",
            'order[5] != "nile"',
            "order[6] != tcode",
            "order[7] != 1",
            "!isnum(order[4])",
            "order[4] <= 0",
            "var/obj/item/BO = order[2]",
            "!istype(BO) || QDELETED(BO)",
            "var/turf/site = get_turf(origin)",
            "!is_counterfeit_money(mstack)",
            "mstack.value > 0",
            "mstack.value * mstack.amount >= cost",
            "mstack.use(ceil(cost / mstack.value))",
        ):
            self.assertIn(guard, buy)
        self.assertNotIn("text2num(", buy)
        self.assertNotIn("mstack.amount -=", buy)
        self.assertNotIn("map.globalmarketplace -= map.globalmarketplace[tcode]", buy)
        self.assertLess(buy.index("order[7] = 0"), buy.index("map.globalmarketplace -= tcode"))
        self.assertLess(buy.index("map.globalmarketplace -= tcode"), buy.index("BO.forceMove(site)"))
        self.assertLess(buy.index("mstack.use(ceil(cost / mstack.value))"), buy.index("map.marketplaceaccounts[seller] += cost"))


if __name__ == "__main__":
    unittest.main()
