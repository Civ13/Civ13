"""Pit latrines and stone cisterns can be filled in with dirt piles (soil_fill.dm); source checks."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8", errors="ignore")


SOURCE = read("code/modules/1713/soil_fill.dm")


class SoilFillTest(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\soil_fill.dm"', read("civ13.dme"))

    def test_sandbags_are_not_soil(self):
        self.assertIn("!istype(I, /obj/item/weapon/barrier/sandbag)", SOURCE)

    def test_cistern_and_latrine_take_soil(self):
        self.assertIn("/obj/structure/reagent_dispensers/cistern/attackby", SOURCE)
        self.assertIn("soil_fill_latrine", read("code/game/objects/structures/watercloset.dm"))
        self.assertIn("qdel(src)", SOURCE)


if __name__ == "__main__":
    unittest.main()
