"""Unit tests for canonical DM -> JSON design schema export (tools/export_design_schemas.py)."""
from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOOLS_DIR = ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import export_design_schemas as exporter  # noqa: E402


EXPECTED_DRAUGHT_KINDS = {
    "SHIP",
    "SUB",
    "CAR",
    "AIR",
    "TRAIN",
    "RAIL",
    "HARBOR",
    "HOUSE",
    "MECH",
    "WATER",
    "ROCKET",
    "CRAFT",
    "STATION",
    "SEABASE",
}
EXPECTED_SLOT_DOMAINS = {"GUN", "FURNITURE", "COMPUTER"}
VALID_VIEWPORTS = {"grid", "consist", "stack", "graph", "route", "slots"}


class DesignSchemaExportTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.schema = exporter.export_schemas(ROOT)

    def test_covers_all_14_draught_kinds_plus_slot_domains(self) -> None:
        self.assertEqual(set(self.schema["draught_kinds"]), EXPECTED_DRAUGHT_KINDS)
        domains = self.schema["domains"]
        self.assertEqual(set(domains.keys()), EXPECTED_DRAUGHT_KINDS | EXPECTED_SLOT_DOMAINS)
        for kind, entry in domains.items():
            with self.subTest(kind=kind):
                self.assertIn(entry["viewport"], VALID_VIEWPORTS)
                self.assertGreater(entry["code_max"], 0)
                self.assertTrue(entry["code_prefix"].startswith("C13"))

    def test_design_marks_extracted_from_dm(self) -> None:
        marks = {m["id"]: m for m in self.schema["marks"]}
        self.assertIn("blocks", marks)
        self.assertEqual(marks["blocks"]["name"], "blocks the way")

    def test_house_schema_matches_dm_furniture_and_marks(self) -> None:
        house = self.schema["domains"]["HOUSE"]
        self.assertEqual(house["constraints"]["side"], 20)
        self.assertEqual(house["constraints"]["storeys"], 6)
        furniture = house["catalog"]["furniture"]
        # Canonical DM mapping: sink is 'i', barrel is 'l' (never drifted)
        self.assertEqual(furniture["i"]["name"], "sink")
        self.assertEqual(furniture["l"]["name"], "barrel")
        self.assertEqual(furniture["t"]["marks"], ["blocks"])
        self.assertEqual(furniture["a"]["marks"], [])
        self.assertEqual(house["catalog"]["pieces"]["T"]["marks"], ["blocks"])
        self.assertIn("T", house["help"])

    def test_ship_rocket_train_and_space_schemas_are_complete(self) -> None:
        ship = self.schema["domains"]["SHIP"]
        self.assertEqual(ship["viewport"], "grid")
        self.assertEqual(set(ship["catalog"]["floors"].keys()), {"w", "s"})
        self.assertGreaterEqual(len(ship["catalog"]["pieces"]), 50)
        self.assertEqual(len(ship["catalog"]["decks"]), 6)
        self.assertGreaterEqual(len(ship["examples"]), 3)

        rocket = self.schema["domains"]["ROCKET"]
        self.assertEqual(rocket["viewport"], "stack")
        self.assertIn("N", rocket["catalog"]["pieces"])
        self.assertEqual(rocket["catalog"]["pieces"]["N"]["name"], "nuclear thermal engine")
        self.assertEqual(len(rocket["catalog"]["legs"]), 6)
        self.assertGreaterEqual(len(rocket["examples"]), 3)

        train = self.schema["domains"]["TRAIN"]
        self.assertEqual(train["viewport"], "consist")
        self.assertIn("loco_steam", train["catalog"]["stock"])
        self.assertIn("w", train["catalog"]["floors"])
        self.assertIn("d", train["catalog"]["edges"])

        for space_kind in ("CRAFT", "STATION", "SEABASE"):
            with self.subTest(kind=space_kind):
                dom = self.schema["domains"][space_kind]
                self.assertEqual(dom["viewport"], "grid")
                self.assertEqual(dom.get("min_age"), 7)
                self.assertGreaterEqual(len(dom["catalog"]["pieces"]), 7)
                self.assertGreaterEqual(len(dom["examples"]), 2)

    def test_gun_furniture_and_computer_slot_domains(self) -> None:
        gun = self.schema["domains"]["GUN"]
        self.assertEqual(gun["viewport"], "slots")
        self.assertEqual(gun["code_prefix"], "C13GUN/1")
        self.assertGreaterEqual(len(gun["catalog"]["stocks"]), 4)
        self.assertGreaterEqual(len(gun["catalog"]["receivers"]), 7)
        self.assertGreaterEqual(len(gun["catalog"]["barrels"]), 4)
        self.assertGreaterEqual(len(gun["examples"]), 3)

        furn = self.schema["domains"]["FURNITURE"]
        self.assertEqual(furn["viewport"], "slots")
        self.assertEqual([s["key"] for s in furn["catalog"]["shapes"]], ["Chair", "Bed", "Stool"])
        self.assertEqual({f["id"]: f["color"] for f in furn["catalog"]["finishes"]}, {
            "Natural": "#cda775",
            "Honey": "#e2b36b",
            "Dark": "#906952",
        })

        comp = self.schema["domains"]["COMPUTER"]
        self.assertEqual(comp["viewport"], "slots")
        slot_ids = {s["id"] for s in comp["catalog"]["slots"]}
        self.assertTrue({"cpu", "drive", "media", "expansion", "net", "power"}.issubset(slot_ids))
        self.assertGreaterEqual(len(comp["catalog"]["modules"]), 6)
        self.assertGreaterEqual(len(comp["catalog"]["chassis"]), 3)

    def test_export_is_deterministic_and_check_mode_works(self) -> None:
        first = exporter.format_schema_json(self.schema)
        second = exporter.format_schema_json(exporter.export_schemas(ROOT))
        self.assertEqual(first, second)
        # Committed tools/design_schemas.json must pass --check
        self.assertEqual(exporter.main(["--check"]), 0)

        with tempfile.TemporaryDirectory() as tmp:
            out_path = Path(tmp) / "schemas.json"
            self.assertEqual(exporter.main(["--output", str(out_path)]), 0)
            self.assertEqual(exporter.main(["--output", str(out_path), "--check"]), 0)
            parsed = json.loads(out_path.read_text(encoding="utf-8"))
            self.assertEqual(parsed["schema_version"], 1)

            # Mutating the file causes --check to fail cleanly
            out_path.write_text('{"schema_version": 0}\n', encoding="utf-8")
            self.assertEqual(exporter.main(["--output", str(out_path), "--check"]), 1)


if __name__ == "__main__":
    unittest.main()
