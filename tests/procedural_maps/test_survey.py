import json
from pathlib import Path
import unittest

from tools.procedural_maps import bodies, survey

ROOT = Path(__file__).resolve().parents[2]


class SurveyMapTests(unittest.TestCase):
    def test_majority_wins_and_ties_favour_the_hazard(self):
        # Each 2x2 cell holds 3 plains + 1 ridge or 2 + 2: the tie goes to the ridge.
        self.assertEqual([".^" * 4] * 8, survey.survey_rows(["..^^" * 4, "." * 16] * 8, 2))

    def test_dark_and_bright_ground_are_plains(self):
        self.assertEqual(["." * 8] * 8, survey.survey_rows(["dbd." * 4] * 16, 2))
        self.assertEqual(["o~*^...." ] * 8, survey.survey_rows(["o~*^db.."] * 8, 1))

    def test_cells_follow_the_size_of_the_world(self):
        self.assertEqual(5, survey.cell_tiles_for(64, 80))
        self.assertEqual(5, survey.cell_tiles_for(200, 200))
        self.assertEqual(8, survey.cell_tiles_for(320, 320))

    def test_refusals(self):
        rows = ["." * 64] * 64
        with self.assertRaisesRegex(ValueError, "SURVEY_CELL_TILES"):
            survey.survey_rows(rows, 0)
        with self.assertRaisesRegex(ValueError, "SURVEY_SIZE"):
            survey.survey_rows(rows, 16)
        world = dict(config=bodies.body_config("moon", "t", 64, 64), rows=["^" * 64] * 64)
        with self.assertRaisesRegex(ValueError, "SURVEY_NO_PLAINS"):
            survey.build(world, "0" * 64)

    def test_shipped_maps_are_well_formed(self):
        for region in ("moon", "barren"):
            data = json.loads((ROOT / "config/space/survey" / (region + ".json")).read_text(encoding="utf-8"))
            self.assertEqual(survey.SCHEMA, data["schema"])
            self.assertEqual((40, 40, 8), (data["width"], data["height"], data["cell_tiles"]))
            self.assertTrue(len(data["rows"]) == 40 and all(len(r) == 40 and set(r) <= set(survey.TIE_ORDER) for r in data["rows"]))
            self.assertGreater(sum(r.count(survey.PLAIN) for r in data["rows"]), 400)
            for mark in survey.TIE_ORDER:
                self.assertTrue(any(mark in r for r in data["rows"]), (region, mark))


if __name__ == "__main__":
    unittest.main()
