"""Source checks for settlement notice boards (notice_board_sections.dm)."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


class NoticeBoardSources(unittest.TestCase):
    def setUp(self):
        self.core = read("code/game/objects/structures/notice_board_sections.dm")
        self.view = read("code/game/objects/structures/notice_board_sections_view.dm")
        self.board = read("code/game/objects/structures/noticeboard.dm")

    def test_board_calls_its_hooks(self):
        self.assertIn("noticeboard_on_pin(W) // notice_board_sections.dm", self.board)
        self.assertIn("noticeboard_on_unpin(P)", self.board)
        self.assertIn("noticeboard_remove_refusal(user, P)", self.board)
        self.assertIn("noticeboard_may_read(user, I)", self.board)
        self.assertIn("noticeboard_sections(user)", self.board)

    def test_new_marks_use_the_board_clock(self):
        # world.realtime cannot tell nearby moments apart in a 32-bit number.
        self.assertNotIn("world.realtime", self.core.split("#define", 1)[1])
        self.assertIn("O.posted_tick = noticeboard_tick()", read("code/game/objects/structures/faction_work_orders.dm"))

    def test_visit_only_on_opening(self):
        self.assertIn("if (!ui && force_open)\n\t\tnoticeboard_visit(user)", self.board)

    def test_outsiders_read_orders_but_only_members_deliver(self):
        self.assertIn("/obj/structure/noticeboard/proc/work_orders_public(", self.core)
        self.assertIn("Only members of", self.view)
        orders = read("code/game/objects/structures/faction_work_orders.dm")
        self.assertIn("!work_orders_member(H)", orders.split("/obj/structure/noticeboard/proc/work_orders_deliver(", 1)[1].split("\n", 2)[1])

    def test_no_eager_globals(self):
        for source in (self.core, self.view):
            self.assertNotIn("var/global", source)

    def test_suite_registered(self):
        self.assertIn("'notice_boards'", read("scripts/ci_baseline.py"))
        self.assertIn("tests/notice_boards/run.py", read(".github/workflows/test.yml"))


if __name__ == "__main__":
    unittest.main()
