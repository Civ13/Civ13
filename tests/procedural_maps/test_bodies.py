"""The Moon and Mars generator (tools/procedural_maps/bodies.py) and the maps it shipped."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

from tools.procedural_maps import bodies, survey
from tools.procedural_maps.source_audit import parse_classic

ROOT = Path(__file__).resolve().parents[2]
SHIPPED = {"moon": ("moon", "moon-1"), "mars": ("barren", "barren-1")}


def reached(world):
    """Open tiles walkable from the first start, and all open tiles."""
    rows, w, h = world["rows"], world["config"]["width"], world["config"]["height"]
    todo = [tuple(world["starts"][0])]
    seen = set(todo)
    while todo:
        x, y = todo.pop()
        for p in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= p[0] < w and 0 <= p[1] < h and p not in seen and rows[p[1]][p[0]] != bodies.RIDGE:
                seen.add(p)
                todo.append(p)
    return len(seen), sum(len(r) - r.count(bodies.RIDGE) for r in rows)


class GeneratorTests(unittest.TestCase):
    def test_same_seed_same_world_and_other_seed_another(self):
        config = bodies.body_config("moon", "t-0", 96, 80)
        self.assertEqual(bodies.build(config), bodies.build(config))
        self.assertNotEqual(bodies.generate(config)["rows"], bodies.generate(dict(config, seed="t-1"))["rows"])

    def test_every_world_is_whole_and_its_edges_are_clear(self):
        for body in bodies.BODIES:
            for k, (w, h) in enumerate(((64, 80), (120, 90), (200, 200), (64, 64), (150, 220))):
                with self.subTest(body=body, k=k):
                    world = bodies.generate(bodies.body_config(body, "whole-%d" % k, w, h))
                    got, wanted = reached(world)
                    self.assertEqual(wanted, got)
                    rows = world["rows"]
                    self.assertFalse(any(bodies.RIDGE in r for r in rows[:bodies.MARGIN] + rows[-bodies.MARGIN:]))
                    self.assertFalse(any(bodies.RIDGE in r[:bodies.MARGIN] + r[-bodies.MARGIN:] for r in rows))
                    self.assertEqual(6, len({tuple(p) for p in world["starts"]}))
                    self.assertGreater(len(world["craters"]), 3)

    def test_bad_configurations_are_refused(self):
        good = bodies.body_config("moon", "t")
        self.assertEqual([], bodies.config_errors(good))
        for change in (dict(body="venus"), dict(seed=""), dict(width=32), dict(height=500), dict(starts=0), dict(extra=1)):
            with self.assertRaisesRegex(ValueError, "BODY_CONFIG"):
                bodies.build(dict(good, **change))

    def test_missing_type_is_refused(self):
        turfs = bodies.BODIES["moon"]["turfs"]
        original = turfs[bodies.DARK]
        try:
            turfs[bodies.DARK] = original + "/not_real"
            with self.assertRaisesRegex(ValueError, "BODY_TYPE_MISSING"):
                bodies.verify_types("moon")
        finally:
            turfs[bodies.DARK] = original

    def test_cli_writes_a_folder_that_verifies(self):
        from tools.procedural_maps.__main__ import main
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "moon"
            args = ["body", "--body", "moon", "--seed", "cli", "--width", "64", "--height", "80", "--out", str(out)]
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(0, main(args))
                self.assertEqual(2, main(args))
                self.assertEqual(0, main(["survey-check", str(out), "--survey", str(out / "survey.json")]))
                other = json.loads((out / "survey.json").read_text(encoding="utf-8"))
                other["ir_sha256"] = "0" * 64
                (Path(tmp) / "other.json").write_text(json.dumps(other), encoding="utf-8")
                self.assertEqual(1, main(["survey-check", str(out), "--survey", str(Path(tmp) / "other.json")]))
                (Path(tmp) / "junk.json").write_text("{}", encoding="utf-8")
                self.assertEqual(2, main(["survey-check", str(out), "--survey", str(Path(tmp) / "junk.json")]))
            (out / "map.dmm").write_text("changed", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "BODY_MAP_MISMATCH"):
                bodies.verify(out)


class ShippedWorldTests(unittest.TestCase):
    """maps/space and config/space/survey hold exactly what the generator writes."""

    def test_shipped_files_are_the_generated_worlds(self):
        for body, (region, seed) in SHIPPED.items():
            with self.subTest(body=body):
                config = bodies.body_config(body, seed)
                text, heights, coarse, _, report = bodies.build(config)
                self.assertEqual(text, (ROOT / "maps/space" / (region + ".dmm")).read_text(encoding="utf-8"))
                self.assertEqual(survey.text(coarse), (ROOT / "config/space/survey" / (region + ".json")).read_text(encoding="utf-8"))
                shipped = ROOT / "maps/heights" / bodies.heights_name(config)
                self.assertEqual(heights, shipped.read_text(encoding="ascii"))
                self.assertIn('{terrain_height_file = "maps/heights/%s"}' % shipped.name, text)
                self.assertLessEqual(report["heights"]["highest"], 15)     # aircraft clear level 15

    def test_basins_lie_below_the_plain_and_slopes_can_be_walked(self):
        for body, (region, seed) in SHIPPED.items():
            with self.subTest(body=body):
                world = bodies.generate(bodies.body_config(body, seed))
                levels = world["levels"]
                plain = bodies.BODIES[body]["plain"]
                for x, y, r in world["craters"]:
                    if r >= 17 and world["rows"][y + r // 2][x] in (bodies.FLOOR, bodies.DARK):
                        self.assertLess(levels[y + r // 2][x], plain - 2, (x, y, r))
                for line in levels + [list(column) for column in zip(*levels)]:
                    self.assertLessEqual(max(abs(a - b) for a, b in zip(line, line[1:])), bodies.OPEN_STEP)
                for x, y in world["starts"]:
                    around = [levels[y + j][x + i] for i in (-1, 0, 1) for j in (-1, 0, 1)]
                    self.assertLessEqual(max(around) - min(around), 2)     # people arrive on easy ground

    def test_shipped_maps_are_one_bare_level(self):
        for body, (region, _) in SHIPPED.items():
            spec = bodies.BODIES[body]
            _, layout, dims = parse_classic((ROOT / "maps/space" / (region + ".dmm")).read_text(encoding="utf-8"), (1,))
            self.assertEqual([[320, 320, 1]], sorted(dims))
            self.assertIn(spec["metadata"] + "{", layout[(1, 1, 1)])
            allowed = set(spec["turfs"].values()) | {bodies.ICE_TURF, "/turf/floor/dirt/underground", spec["area"], spec["metadata"],
                                                     bodies.ROCK, "/obj/structure/wild/rock/basalt", "/obj/effect/landmark"}
            found = {atom.split("{")[0] for recipe in set(layout.values()) for atom in recipe.split(",")}
            self.assertEqual(allowed, found)


if __name__ == "__main__":
    unittest.main()
