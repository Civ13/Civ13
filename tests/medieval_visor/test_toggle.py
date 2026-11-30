"""Source contract for the immediate redraw of worn sallet and bascinet visors."""
from pathlib import Path
import re
import unittest

SOURCE = (Path(__file__).resolve().parents[2] / "code/modules/1713/apparel_medieval.dm"
          ).read_text(encoding="utf-8")
HELMET = "/obj/item/clothing/head/helmet"


def proc(path):
    match = re.search(rf"^{re.escape(path)}\(\)\n((?:\t[^\n]*\n)+)", SOURCE, re.M)
    if not match:
        raise AssertionError(f"Missing procedure {path}")
    return match[1]


class MedievalVisorTest(unittest.TestCase):
    def test_both_positions_set_coverage_before_the_redraw(self):
        for helmet in ("sallet/italian", "sallet/german", "sallet/burg", "bascinet"):
            with self.subTest(helmet=helmet):
                toggle = proc(f"{HELMET}/{helmet}/verb/toggle_visor")
                raised, lowered = toggle.split("else if (!toggled)", 1)
                self.assertIn("flags_inv = BLOCKHEADHAIR", raised)
                self.assertIn("flags_inv = BLOCKHAIR", lowered)
                for branch in (raised, lowered):
                    self.assertRegex(branch, r"body_parts_covered = [^\n]+\n\s*flags_inv = [^\n]+")
                self.assertRegex(toggle, r"flags_inv = BLOCKHAIR\n\trefresh_worn_visor\(\)\n$")
                self.assertNotIn("update_clothing_icon()", toggle)

    def test_rebuilds_hair_only_for_the_worn_helmet_before_the_head_redraw(self):
        refresh = proc(f"{HELMET}/proc/refresh_worn_visor")
        self.assertRegex(refresh, r"if \(istype\(wearer\) && wearer.head == src\)\n"
                          r"\t\twearer.update_hair\(FALSE\)\n"
                          r"\t\twearer.update_inv_head\(\)")


if __name__ == "__main__":
    unittest.main()
