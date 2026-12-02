"""Offline checks for the zombie city generator sources and base map.

They regenerate the blank base map and compare it with the checked-in DMM,
check that every turf and object type the generator and its interiors place
exists in the source tree, that the generator modules are included in civ13.dme, that the
loot table and density names match the horde and loot contracts, and that
the evidence checker's grid functions behave on small fixtures. They never
run BYOND; the headless probe (native_probe.py) is the generation evidence.

Run from the repository root:
    python3 -I -B -m unittest tests/zombie_city/test_zombie_city.py
"""
import json
from pathlib import Path
import re
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_base  # noqa: E402
import check  # noqa: E402
import native_probe  # noqa: E402

MODULE = ROOT / "code/modules/zombie_city"
GENERATOR = MODULE / "generator.dm"
INTERIORS = MODULE / "interiors.dm"
LEVELS = MODULE / "levels.dm"
DME = ROOT / "civ13.dme"
TYPE_PATH = re.compile(r"(?<![\w/])(/(?:turf|obj|area)/[\w/]+)")
DEFINITION_PREFIXES = ("/turf/", "/obj/", "/area/")


def defined_types():
    """Every type path declared at the start of a line in a .dm file."""
    found = set()
    for path in ROOT.glob("code/**/*.dm"):
        for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
            if line.startswith(DEFINITION_PREFIXES):
                found.add(line.split("//")[0].split("(")[0].split("/New")[0].split("/proc")[0].strip())
    return found


class NativeProbeExitTest(unittest.TestCase):
    def test_daemon_status_and_receipt_must_both_pass(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            dmb, rsc = root / "city.dmb", root / "city.rsc"
            dmb.touch()
            rsc.touch()
            cases = (
                (0, None, None),
                (23, None, "DreamDaemon exited with status 23"),
                (0, "generation failed", "generation failed"),
                (23, "generation failed", "generation failed"),
            )
            for status, failure, expected_failure in cases:
                with self.subTest(status=status, failure=failure):
                    run = root / "seed"
                    run.mkdir(exist_ok=True)
                    receipt = {"seed": 1, "passed": failure is None, "failure": failure}
                    (run / "result.json").write_text(json.dumps(receipt))
                    with patch.object(native_probe.subprocess, "check_output", return_value=""), \
                         patch.object(native_probe.subprocess, "Popen") as launch:
                        process = launch.return_value
                        process.poll.return_value = status
                        process.returncode = status
                        result = native_probe.run_seed(root, dmb, rsc, run, 1, 10)
                    self.assertEqual(result["passed"], expected_failure is None)
                    self.assertEqual(result["daemon_exit"], status)
                    self.assertEqual(result["failure"], expected_failure)
                    self.assertEqual(json.loads((run / "result.json").read_text()), receipt)

    def test_invalid_receipt_preserves_raw_evidence_and_daemon_status(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            dmb, rsc = root / "city.dmb", root / "city.rsc"
            dmb.touch()
            rsc.touch()
            for raw, status in ((b"{", 0), (bytes([0xff]), 23)):
                with self.subTest(raw=raw, status=status):
                    run = root / f"exit-{status}"
                    run.mkdir()
                    receipt = run / "result.json"
                    receipt.write_bytes(raw)
                    with patch.object(native_probe.subprocess, "check_output", return_value=""), \
                         patch.object(native_probe.subprocess, "Popen") as launch:
                        launch.return_value.poll.return_value = status
                        launch.return_value.returncode = status
                        result = native_probe.run_seed(root, dmb, rsc, run, 2, 10)
                    self.assertFalse(result["passed"])
                    self.assertEqual(result["seed"], 2)
                    self.assertEqual(result["daemon_exit"], status)
                    self.assertIn("Invalid JSON in result.json for seed 2", result["failure"])
                    self.assertEqual(receipt.read_bytes(), raw)

    def test_checker_rejects_archived_pass_after_failed_exit(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            run = {"seed": 1, "passed": True, "daemon_exit": 23, "run_dir": temp}
            (root / "runs.json").write_text(json.dumps([run, run]))
            result = check.check(root)
            self.assertFalse(result["passed"])
            self.assertIn("seed 1: DreamDaemon exited with status 23", result["problems"])


class BaseMapTest(unittest.TestCase):
    def test_checked_in_base_map_matches_builder(self):
        self.assertEqual(build_base.MAP_PATH.read_text(encoding="utf-8"), build_base.build())

    def test_base_map_shape(self):
        text = build_base.build()
        rows = text.split('(1,1,1) = {"\n')[1].split('"}')[0].split("\n")
        rows = [row for row in rows if row]
        self.assertEqual(len(rows), build_base.HEIGHT)
        self.assertTrue(all(len(row) == build_base.WIDTH for row in rows))
        self.assertTrue(all(row[0] == row[-1] == "b" for row in rows[:-1]))
        self.assertEqual(rows[-1][0], "c")
        self.assertEqual(set(rows[0]), {"b"})
        upper = text.split('(1,1,2) = {"\n')[1].split('"}')[0].split("\n")
        upper = [row for row in upper if row]
        self.assertEqual(len(upper), build_base.HEIGHT)
        self.assertEqual(set("".join(upper)), {"d"})
        self.assertNotIn('(1,1,3)', text)


class SourceTest(unittest.TestCase):
    def test_generator_files_are_included(self):
        dme = DME.read_text(encoding="utf-8-sig")
        for name in ("generator.dm", "interiors.dm", "levels.dm", "map.dm", "markers.dm", "rng.dm", "horde.dm", "loot.dm"):
            self.assertIn(f'#include "code\\modules\\zombie_city\\{name}"', dme)

    def test_placed_types_exist(self):
        existing = defined_types()
        source = GENERATOR.read_text(encoding="utf-8") + INTERIORS.read_text(encoding="utf-8") + LEVELS.read_text(encoding="utf-8")
        used = set(TYPE_PATH.findall(source))
        self.assertGreater(len(used), 50)
        missing = sorted(path for path in used if path not in existing)
        self.assertEqual(missing, [])

    def test_contract_names_match_consumers(self):
        source = GENERATOR.read_text(encoding="utf-8") + INTERIORS.read_text(encoding="utf-8") + LEVELS.read_text(encoding="utf-8")
        horde = (MODULE / "horde.dm").read_text(encoding="utf-8")
        loot = (MODULE / "loot.dm").read_text(encoding="utf-8")
        for density in re.findall(r'"(sparse|normal|dense|infested)"', source):
            self.assertIn(f'"{density}"', horde)
        for table in ("residential", "grocery", "pharmacy", "hardware", "police", "garage", "military", "medical"):
            self.assertIn(f'"{table}"', loot)
            self.assertIn(f'"{table}"', source)
        self.assertIn("zombie_horde_add_block(", source)
        self.assertIn("zombie_city_roll_loot(", source)
        self.assertIn("zombie_city_add_insertion(", source)
        self.assertIn("zombie_city_add_evacuation(", source)
        code = "\n".join(line.split("//")[0] for line in source.splitlines())
        self.assertEqual(re.findall(r"(?<![\w.])(?:rand|prob|pick|shuffle)\(", code), [])

    def test_metadata_opts_in(self):
        map_source = (MODULE / "map.dm").read_text(encoding="utf-8")
        self.assertIn("var/zombie_city = TRUE", map_source)
        self.assertIn("ID = MAP_ZOMBIE_CITY", map_source)
        self.assertIn('#define MAP_ZOMBIE_CITY "ZOMBIE_CITY"', (ROOT / "code/__defines/maps.dm").read_text(encoding="utf-8"))

    def test_room_kinds_have_furniture_and_fill(self):
        source = INTERIORS.read_text(encoding="utf-8")
        kinds_block = source.split("proc/room_kinds")[1].split("proc/room_furniture")[0]
        kinds = set(re.findall(r'"([a-z]+)"', kinds_block)) - {"house", "apartment", "office", "hospital", "police", "room"}
        furniture_block = source.split("proc/room_furniture")[1].split("proc/room_fill")[0]
        furnished = set(re.findall(r'if \(([^)]*)\)', furniture_block))
        furnished = set(re.findall(r'"([a-z]+)"', " ".join(furnished)))
        self.assertEqual(sorted(kinds - furnished), [])
        for marker in ("ZC_WALL_INNER", "ZC_DOOR_INNER", "ZC_WINDOW_BROKEN"):
            self.assertIn(marker, GENERATOR.read_text(encoding="utf-8"))


class HordeProbeTest(unittest.TestCase):
    def test_summary_requires_clean_exit_and_preserves_probe_failure(self):
        import horde_probe
        checks = [{"check": name, "passed": True} for name in horde_probe.REQUIRED_CHECKS]
        receipt = {"passed": True, "checks": checks}
        self.assertTrue(horde_probe.summarize(receipt, {}, 0, 1, ROOT)["passed"])
        failed = horde_probe.summarize(receipt, {}, 23, 1, ROOT)
        self.assertFalse(failed["passed"])
        self.assertEqual(failed["daemon_exit"], 23)
        self.assertEqual(failed["failure"], "DreamDaemon exited with status 23")
        receipt.update(passed=False, failure="no bite", failed_phase="pursuit")
        failed = horde_probe.summarize(receipt, {}, 23, 1, ROOT)
        self.assertEqual(failed["failure"], "no bite")
        self.assertEqual(failed["failed_phase"], "pursuit")


class CheckerTest(unittest.TestCase):
    GRID = [
        "###########",
        "#E==.WwWwW#",
        "#===.DfWfL#",
        "#===.WWWDW#",
        "#=V=.......",
        "###########",
    ]

    def test_reachability_passes_on_open_fixture(self):
        result = check.reachability(self.GRID)
        self.assertEqual(result["entries"], 1)
        self.assertEqual(result["required"], 5)
        self.assertEqual(result["unreachable"], {})

    def test_broken_window_is_passable_and_glass_is_not(self):
        rows = list(self.GRID)
        rows[3] = "#===.WWWWW#"
        rows[2] = "#===.DfofL#"
        self.assertEqual(check.reachability(rows)["unreachable"], {})
        rows[2] = "#===.DfwfL#"
        self.assertEqual(sum(check.reachability(rows)["unreachable"].values()), 1)

    def test_reachability_reports_sealed_loot(self):
        rows = list(self.GRID)
        rows[2] = "#===.WfWfL#"
        rows[3] = "#===.WWWWW#"
        result = check.reachability(rows)
        self.assertEqual(sum(result["unreachable"].values()), 1)

    def test_ground_grid_markers_must_match_world_coordinates(self):
        with TemporaryDirectory() as tmp:
            evidence = Path(tmp)
            manifest = {"entries": [{"x": 1, "y": 2}], "exits": [{"x": 3, "y": 1}],
                        "blocks": [], "buildings": []}
            (evidence / "layout.json").write_text(json.dumps(manifest))
            (evidence / "runs.json").write_text(json.dumps([{"seed": 1, "passed": True, "run_dir": tmp}]))
            for grid, fields in (("E..\n..V", []),
                                 ("...\n..V", ["entries"]),
                                 ("...\nE.V", ["entries"]),
                                 ("E.V\n..V", ["exits"])):
                with self.subTest(grid=grid):
                    (evidence / "grid.txt").write_text(grid)
                    errors = check.check(evidence)["problems"]
                    for field in ("entries", "exits"):
                        prefix = f"seed 1: {field} grid markers disagree"
                        self.assertEqual(any(p.startswith(prefix) for p in errors), field in fields)

    def test_archived_generation_time_uses_the_layout_when_missing_from_batch(self):
        with TemporaryDirectory() as tmp:
            evidence = Path(tmp)
            (evidence / "grid.txt").write_text("E")
            manifest = {"entries": [], "exits": [], "blocks": [], "buildings": []}
            run = {"seed": 1, "passed": True, "run_dir": tmp}
            for batch, layout, seconds, error in (
                ({"generation_ds": 120}, {}, 12, None),
                ({}, {"generation_ds": 300}, 30, None),
                ({}, {"generation_ds": 1221.31}, 122.131, "generation took 122.1 s, over 30 s"),
                ({}, {}, None, "missing or invalid generation time"),
                ({"generation_ds": -1}, {}, None, "missing or invalid generation time"),
                ({"generation_ds": True}, {}, None, "missing or invalid generation time"),
                ({"generation_ds": None}, {}, None, "missing or invalid generation time"),
            ):
                with self.subTest(batch=batch, layout=layout):
                    (evidence / "runs.json").write_text(json.dumps([run | batch]))
                    (evidence / "layout.json").write_text(json.dumps(manifest | layout))
                    summary = check.check(evidence)
                    self.assertEqual(summary["runs"][0]["generation_s"], seconds)
                    timing_errors = [p for p in summary["problems"] if "generation" in p]
                    self.assertEqual(timing_errors, [f"seed 1: {error}"] if error else [])

    def test_spacing_and_counts(self):
        manifest = {"entries": [{"x": 3, "y": 198}, {"x": 50, "y": 198}], "exits": [{"x": 3, "y": 3, "checkpoint": True}],
                    "blocks": [], "buildings": [], "pois": {}}
        self.assertTrue(any("closer" in p for p in check.spacing(manifest)))
        problems = check.counts(manifest)
        self.assertTrue(any("entries" in p for p in problems))
        self.assertTrue(any("hospital" in p for p in problems))

    def test_rooms_fit_and_hold_loot(self):
        building = {"id": 1, "x1": 10, "y1": 10, "x2": 20, "y2": 20, "loot": [{"x": 12, "y": 12}],
                    "rooms": [{"kind": "bedroom", "x1": 11, "y1": 11, "x2": 14, "y2": 14}]}
        self.assertEqual(check.rooms({"buildings": [building]}), [])
        building["rooms"].append({"kind": "hall", "x1": 15, "y1": 11, "x2": 16, "y2": 19})
        self.assertEqual(check.rooms({"buildings": [building]}), [])
        building["rooms"][0]["x2"] = 12
        building["loot"].append({"x": 18, "y": 18})
        problems = check.rooms({"buildings": [building]})
        self.assertTrue(any("smaller" in p for p in problems))
        self.assertTrue(any("not in a room" in p for p in problems))
        building["rooms"][0]["x1"] = 10
        self.assertTrue(any("outside" in p for p in check.rooms({"buildings": [building]})))

    def test_upper_level_reachable_from_stairs(self):
        ground = [
            "###########",
            "#E==.WwWwW#",
            "#===.DfSfW#",
            "#===.WWWWW#",
            "#=V=.......",
            "###########",
        ]
        upper = [
            "~~~~~~~~~~~",
            "~~~~~WwWwW~",
            "~~~~~WffDL~",
            "~~~~~WWWWW~",
            "~~~~~~~~~~~",
            "~~~~~~~~~~~",
        ]
        self.assertEqual(check.reachability(ground)["unreachable"], {})
        result = check.upper_reachability(ground, upper)
        self.assertEqual(result["entries"], 1)
        self.assertEqual(result["required"], 2)
        self.assertEqual(result["unreachable"], {})
        upper[2] = "~~~~~WffWL~"
        self.assertEqual(check.upper_reachability(ground, upper)["unreachable"], {"all stairs": ["column 10 row 4"]})
        with self.assertRaises(ValueError):
            check.upper_reachability(ground, upper[:-1])

    def test_only_walkable_landings_above_ground_stairs_start_the_upper_walk(self):
        ground = ["S..S.."]
        for blocked in sorted(check.BLOCKED):
            with self.subTest(blocked=blocked):
                upper = ["Sf~" + blocked + "SL"]
                result = check.upper_reachability(ground, upper)
                self.assertEqual(result["entries"], 1)
                self.assertEqual(result["unreachable"]["all stairs"], ["column 6 row 1"])
                self.assertEqual(result["unreachable"]["invalid stair landings"],
                                 ["column 4 row 1", "column 5 row 1"])
        self.assertEqual(check.upper_reachability(ground, ["Sf~ffL"])["unreachable"], {})

    def test_upper_loot_across_open_sky_is_unreachable(self):
        ground = ["S.."]
        self.assertEqual(check.upper_reachability(ground, ["ffL"])["unreachable"], {})
        self.assertEqual(check.upper_reachability(ground, ["f~L"])["unreachable"],
                         {"all stairs": ["column 3 row 1"]})

    def test_missing_upper_grid_is_reported_when_either_record_declares_it(self):
        with TemporaryDirectory() as tmp:
            evidence = Path(tmp)
            (evidence / "grid.txt").write_text("ES")
            for layout_z, run_z in ((2, 2), (2, 0), (0, 2), (0, 0)):
                with self.subTest(layout_z=layout_z, run_z=run_z):
                    manifest = {"upper_z": layout_z, "entries": [], "exits": [], "blocks": [], "buildings": []}
                    run = {"seed": 1, "passed": True, "upper_z": run_z, "run_dir": tmp}
                    (evidence / "layout.json").write_text(json.dumps(manifest))
                    (evidence / "runs.json").write_text(json.dumps([run]))
                    problems = check.check(evidence)["problems"]
                    self.assertEqual("seed 1: missing grid2.txt for the upper level" in problems,
                                     bool(layout_z or run_z))

    def test_ragged_grid_rejected(self):
        with self.assertRaises(ValueError):
            check.parse_grid("###\n##\n")


class MissingSeedReceiptTest(unittest.TestCase):
    def test_deadline_fails_the_seed_and_preserves_raw_files(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            dmb, rsc = root / "city.dmb", root / "city.rsc"
            dmb.touch()
            rsc.touch()
            for index, receipt in enumerate((None, '{"seed": 2, "passed": true}', '{"seed":')):
                with self.subTest(receipt=receipt):
                    run = root / str(index)
                    run.mkdir()
                    raw = run / "result.json"
                    if receipt is not None:
                        raw.write_text(receipt)
                    with patch.object(native_probe.subprocess, "check_output", return_value=""), \
                         patch.object(native_probe.subprocess, "Popen") as launch, \
                         patch.object(native_probe.time, "monotonic", side_effect=[0, 11, 11]):
                        process = launch.return_value
                        process.poll.return_value = None
                        process.returncode = -9
                        result = native_probe.run_seed(root, dmb, rsc, run, 2, 10)
                    process.kill.assert_called_once()
                    process.wait.assert_called_once()
                    self.assertFalse(result["passed"])
                    self.assertEqual(result["seed"], 2)
                    self.assertEqual(result["daemon_exit"], -9)
                    self.assertIn("10-second deadline", result["failure"])
                    self.assertEqual(result["wall_seconds"], 11)
                    self.assertEqual(raw.read_text() if raw.exists() else None, receipt)
                    self.assertEqual(json.loads((run / "runtime-errors.json").read_text()), {})

    def test_missing_receipt_returns_a_failed_seed_for_the_batch(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            dmb, rsc = root / "city.dmb", root / "city.rsc"
            dmb.touch()
            rsc.touch()
            for status in (0, 23):
                with self.subTest(status=status):
                    run = root / f"exit-{status}"
                    with patch.object(native_probe.subprocess, "check_output", return_value=""), \
                         patch.object(native_probe.subprocess, "Popen") as launch:
                        launch.return_value.poll.return_value = status
                        launch.return_value.returncode = status
                        result = native_probe.run_seed(root, dmb, rsc, run, 2, 10)
                    self.assertFalse(result["passed"])
                    self.assertEqual(result["seed"], 2)
                    self.assertEqual(result["daemon_exit"], status)
                    self.assertIn("No result.json", result["failure"])
                    self.assertEqual(result["run_dir"], str(run))
                    self.assertFalse((run / "result.json").exists())


if __name__ == "__main__":
    unittest.main()
