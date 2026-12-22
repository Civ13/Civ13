"""Offline checks for the hulls round the Voyage ships. The hulls are laid natively by probe.dm."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tests/sprites"))
import create_voyage_hulls as hulls  # noqa: E402


class VoyageHulls(unittest.TestCase):
    def test_sheet_matches_the_ships_on_the_maps(self):
        self.assertTrue(hulls.save(hulls.states(), True),
                        "voyage_hulls.dmi is stale: run python3 tests/sprites/create_voyage_hulls.py")

    def test_every_ship_map_has_the_shape_its_hull_was_drawn_for(self):
        def shape(ship):
            return {(x - ship.x0, y - ship.y0) for x, y in ship.upper | ship.lower}

        drawn = {name: shape(hulls.Ship(path)) for name, path in hulls.SHIPS.items()}
        maps = sorted((ROOT / "maps/zones/voyage").glob("*/ship*.dmm"))
        self.assertTrue(maps)
        for path in maps:
            name = path.stem.split("_")[0]
            self.assertIn(name, drawn, f"{path.name} has no hull in create_voyage_hulls.py")
            # A hatch may be covered on one ship and open on the next: only the outline matters.
            self.assertLessEqual(len(shape(hulls.Ship(path)) ^ drawn[name]), 9, path)


if __name__ == "__main__":
    unittest.main()
