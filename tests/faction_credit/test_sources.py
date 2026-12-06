"""Source checks for credit before coin (faction_credit.dm)."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


class FactionCreditSources(unittest.TestCase):
    def setUp(self):
        self.credit = read("code/game/objects/structures/faction_credit.dm")
        self.orders = read("code/game/objects/structures/faction_work_orders.dm")

    def test_redeeming_strikes_the_foil_before_paying(self):
        body = self.credit.split("/obj/structure/noticeboard/proc/credit_redeem(", 1)[1].split("\n/", 1)[0]
        self.assertLess(body.index("credit_foils -= T.tally_id"), body.index("credit_give_goods("))

    def test_a_stick_needs_its_matching_foil(self):
        self.assertIn("credit_foils[T.tally_id] == T.credits", self.credit)
        # The foil decides, so a renamed faction still honours its sticks.
        self.assertNotIn("T.issuer != work_order_faction ||", self.credit)

    def test_credit_orders_reserve_nothing(self):
        self.assertIn('"credit" = "Credit (tally sticks)"', self.orders)
        self.assertIn("var/list/reserve = credit ? list()", self.orders)
        self.assertIn("credit_cut(H, count * pay,", self.orders)

    def test_nothing_creates_coin(self):
        self.assertNotIn("/obj/item/stack/money", self.credit)

    def test_no_eager_globals(self):
        self.assertNotIn("var/global", self.credit)

    def test_suite_registered(self):
        self.assertIn("'faction_credit'", read("scripts/ci_baseline.py"))
        self.assertIn("tests/faction_credit/run.py", read(".github/workflows/test.yml"))


if __name__ == "__main__":
    unittest.main()
