"""Expedition lands: a world-chart template becomes a playable, biome-skinned
region map, the same one every time."""
import json
import tempfile
import unittest
from pathlib import Path

from tools.procedural_maps import land
from tools.procedural_maps.configuration import validate_config
from tools.procedural_maps.source_audit import parse_classic
from tools.transfer_storage import world_chart as wc


def template(biome="TEMPERATE_FOREST", land_type="COASTAL_PLAIN", size=96, coast=("S",)):
    return {
        "biome": biome, "land_type": land_type, "size": "TINY", "width": size, "height": size,
        "coast": list(coast), "seed": "test:1:2:r0",
        "features": {"rivers": 1, "lakes": 0, "ridges": 1, "caves": False},
        "resources": {"ore": "rich", "ores": ["iron"], "rare": [], "fertility": "poor", "game": ["deer"]},
    }


class LandConfigTests(unittest.TestCase):
    def test_every_chart_biome_has_a_skin_and_every_land_type_is_known(self):
        self.assertEqual(set(wc.BIOMES), set(land.BIOME_SKINS))
        self.assertEqual(set(wc.LAND_TYPES), set(land.LAND_TYPES))
        self.assertEqual(set(wc.SIZES), set(land.SIZES))
        self.assertTrue(land.verify_skin_types())

    def test_every_biome_and_land_type_gives_a_valid_config(self):
        for biome in land.BIOME_SKINS:
            for land_type in land.LAND_TYPES:
                t = template(biome, land_type, 200)
                c = land.land_config(t, 0)
                self.assertEqual([], validate_config(c), (biome, land_type))
                self.assertNotEqual(json.dumps(c, sort_keys=True), json.dumps(land.land_config(t, 1), sort_keys=True),
                                    "a retry uses another seed")

    def test_rolled_chart_templates_are_accepted(self):
        for x in range(40):
            biome = sorted(wc.BIOMES)[x % len(wc.BIOMES)]
            t = wc.roll_template("s", x, 4, 0, biome, ["E"])
            self.assertEqual([], land.template_errors(t), t)

    def test_bad_templates_are_refused(self):
        self.assertTrue(land.template_errors([]))
        for key, value in (("biome", "MOON"), ("land_type", "CASTLE"), ("width", 20), ("coast", []),
                           ("seed", ""), ("resources", {})):
            t = template()
            t[key] = value
            self.assertTrue(land.template_errors(t), key)
        with tempfile.TemporaryDirectory() as tmp:
            bad = template()
            bad["coast"] = ["UP"]
            with self.assertRaises(ValueError):
                land.build_land(bad, Path(tmp) / "out")

    def test_smaller_lands_get_more_ore_and_larger_more_forage(self):
        rich, poor = template(), template()
        poor["resources"] = dict(poor["resources"], ore="poor", fertility="rich")
        a, b = land.land_config(rich), land.land_config(poor)
        self.assertGreater(a["resources"]["density_per_1000_land_tiles"][0], b["resources"]["density_per_1000_land_tiles"][1])
        self.assertLess(a["vegetation"]["suitable_site_density_pct"][1], b["vegetation"]["suitable_site_density_pct"][0])


class ThinTreesTests(unittest.TestCase):
    def test_groves_are_thinned_with_ragged_edges_and_lone_trees_keep_their_share(self):
        skin = land.BIOME_SKINS["BOREAL"]
        grove = [(x, y) for x in range(1, 61) for y in range(1, 61)]
        lone = [(200 + 9 * i, 200 + 7 * (i % 5)) for i in range(60)]
        kept = land.thin_trees("test:thin", grove + lone, skin)
        self.assertEqual(kept, land.thin_trees("test:thin", grove + lone, skin), "the same seed thins the same way")
        core = [p for p in grove if 10 < p[0] <= 50 and 10 < p[1] <= 50]
        rim = [p for p in grove if p[0] in (1, 60) or p[1] in (1, 60)]
        core_share = sum(p in kept for p in core) / len(core)
        self.assertLess(core_share, 0.7, "a grove is no longer a solid block")
        self.assertGreater(core_share, 0.2, "a grove still reads as forest")
        self.assertLess(sum(p in kept for p in rim) / len(rim), core_share, "grove edges are thinner than the middle")
        self.assertTrue(all(p in kept for p in lone), "lone trees in a forest biome stay")

    def test_every_skin_has_a_grove_density_no_higher_than_its_tree_share(self):
        for name, skin in land.BIOME_SKINS.items():
            self.assertTrue(0 < skin["grove_density"] <= skin["tree_share"] <= 1, name)


class BuildLandTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.t = template("DESERT")
        cls.report = land.build_land(cls.t, Path(cls.tmp.name) / "one")
        cls.again = land.build_land(cls.t, Path(cls.tmp.name) / "two")

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_the_same_template_builds_the_same_land(self):
        self.assertEqual(self.report["dmm_sha256"], self.again["dmm_sha256"])
        self.assertEqual((96, 96), (self.report["width"], self.report["height"]))
        self.assertEqual(land.LAND_VERSION, self.report["schema"])

    def test_the_land_wears_its_biome(self):
        text = (Path(self.tmp.name) / "one" / "land.dmm").read_text(encoding="utf-8")
        skin = land.BIOME_SKINS["DESERT"]
        _, layout, _ = parse_classic(text, (land.LAND_Z,))
        surface = [recipe.split(",") for (x, y, z), recipe in layout.items() if z == land.LAND_Z]
        self.assertTrue(surface)
        self.assertTrue(all(skin["area"] in atoms and land.SURFACE_AREA not in atoms for atoms in surface))
        self.assertGreater(self.report["skin"]["ground swapped"], 0)
        self.assertEqual({"ore": "rich", "ores": ["iron"], "rare": [], "game": ["deer"]}, self.report["slot_world"])
        saved = json.loads((Path(self.tmp.name) / "one" / "land.json").read_text(encoding="utf-8"))
        self.assertEqual(self.report["dmm_sha256"], saved["dmm_sha256"])
        self.assertTrue((Path(self.tmp.name) / "one" / "bundle").is_dir())

    def test_the_land_names_one_grove_on_dry_ground_near_water(self):
        self.assertEqual(1, len(self.report["groves"]))
        x, y, r = self.report["groves"][0]
        self.assertEqual(land.GROVE_SITE_RADIUS, r)
        text = (Path(self.tmp.name) / "one" / "land.dmm").read_text(encoding="utf-8")
        _, layout, _ = parse_classic(text, (land.LAND_Z,))
        site = [layout.get((i, j, land.LAND_Z)) for i in range(x - r, x + r + 1) for j in range(y - r, y + r + 1)]
        dry = sum(1 for recipe in site if recipe and land._ground(recipe) == "land")
        self.assertGreaterEqual(dry, land.GROVE_LAND_SHARE * len(site))
        near = [land._ground(layout[(i, j, land.LAND_Z)]) for i in range(x - 12, x + 13) for j in range(y - 12, y + 13)
                if (i, j, land.LAND_Z) in layout]
        self.assertIn("water", near, "the grove has water within reach")
        self.assertEqual(self.report["groves"], self.again["groves"], "the same land names the same grove")


class GroveSiteTests(unittest.TestCase):
    def layout(self, size=30, ground="/turf/floor/grass"):
        cells = {(x, y, 1): "%s,/area/caribbean/nomads" % ground for x in range(1, size + 1) for y in range(1, size + 1)}
        for y in range(1, size + 1):
            cells[(1, y, 1)] = "/turf/floor/beach/water,/area/caribbean/nomads"
        return cells

    def test_ice_sheets_grow_no_grove(self):
        self.assertIsNone(land.choose_grove(self.layout(), template("ICE_SHEET"), 30, 30, 1))

    def test_the_grove_keeps_back_from_the_water_and_to_the_middle(self):
        x, y, r = land.choose_grove(self.layout(), template(), 30, 30, 1)
        self.assertGreaterEqual(x - 1, land.GROVE_WATER[0])
        self.assertLessEqual(x - 1, land.GROVE_WATER[1])
        self.assertTrue(abs(y - 15.5) <= 1.5, "as near the middle as the water allows")

    def test_a_land_too_small_for_a_grove_names_none(self):
        self.assertIsNone(land.choose_grove(self.layout(size=8), template(), 8, 8, 1))

    def test_a_land_with_no_water_still_gets_its_grove(self):
        cells = {(x, y, 1): "/turf/floor/dirt,/area/caribbean/nomads" for x in range(1, 21) for y in range(1, 21)}
        self.assertEqual(land.GROVE_SITE_RADIUS, land.choose_grove(cells, template(), 20, 20, 1)[2])


if __name__ == "__main__":
    unittest.main()
