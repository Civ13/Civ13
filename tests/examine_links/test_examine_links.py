"""Source checks: examining a person links each visible worn or held item, and the link only opens items an onlooker can see."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "code/game/mob/living/carbon/human/examine.dm").read_text(encoding="utf-8")
SLOTS = ["w_uniform", "head", "wear_suit", "back", "shoulder", "l_hand", "r_hand", "gloves", "belt", "shoes", "wear_mask", "l_ear", "r_ear", "wear_id"]


def proc_body(name):
    match = re.search(r"^/mob/living/human/proc/" + name + r"\(.*?\n(.*?)(?=^/|\Z)", SOURCE, re.S | re.M)
    assert match, name
    return match.group(1)


class ExamineLinkTests(unittest.TestCase):
    def test_every_item_line_is_a_link(self):
        for slot in SLOTS:
            with self.subTest(slot=slot):
                self.assertNotRegex(SOURCE, r"\\a \[" + slot + r"\]\][^)]*\\n\"", "plain item name left")
                self.assertIn(f'examine_item_link({slot}, "\\a [{slot}]")', SOURCE)

    def test_topic_checks_visibility_and_sight(self):
        topic = SOURCE[SOURCE.index('if (href_list["examine_item"])'):]
        topic = topic[:topic.index("examine_details(I)")]
        self.assertIn("in examine_visible_items()", topic)
        self.assertIn("(src in view(viewer))", topic)
        self.assertIn("los_read_allowed(viewer, src", topic)
        self.assertIn("!viewer.stat", topic)
        self.assertIn("!is_blind(viewer)", topic)

    def test_covered_slots_are_not_visible(self):
        body = proc_body("examine_visible_items")
        for slot, flag in (("w_uniform", "HIDEJUMPSUIT"), ("gloves", "HIDEGLOVES"), ("shoes", "HIDESHOES"), ("wear_mask", "HIDEMASK")):
            with self.subTest(slot=slot):
                self.assertIn(f"if ({slot} && !(hide_flags & {flag})) . += {slot}", body)
        self.assertIn("if (!(hide_flags & HIDEEARS))", body)
        for slot in SLOTS:
            self.assertIn(slot, body)


if __name__ == "__main__":
    unittest.main()
