"""Offline checks for the Voyage island chart. The generator itself is checked natively by probe.dm."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "code/game/objects/map_metadata/voyage_islands.dm").read_text(encoding="utf-8")


class VoyageIslands(unittest.TestCase):
    def test_every_hand_made_place_on_the_chart_has_its_map(self):
        chart = SOURCE[SOURCE.index("/proc/chart_islands()"):SOURCE.index("/proc/new_island_place(")]
        places = [(m, side) for m, side in re.findall(r'list\("(\w+)", "(north|south)"\)', chart)]
        self.assertEqual(4, len(places))
        for name, side in places + [("piratetown", "north"), ("piratetown", "south")]:
            self.assertTrue((ROOT / f"maps/zones/voyage/{side}/{name}.dmm").is_file(), f"{side}/{name}")

    def test_forts_have_their_maps(self):
        voyage = (ROOT / "code/game/objects/map_metadata/voyage.dm").read_text(encoding="utf-8")
        names, side = re.search(r'load_map\(pick\(([^)]*)\),"(north|south)"\)', voyage).groups()
        for name in re.findall(r'"(\w+)"', names):
            self.assertTrue((ROOT / f"maps/zones/voyage/{side}/{name}.dmm").is_file(), name)


if __name__ == "__main__":
    unittest.main()
