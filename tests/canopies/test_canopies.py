import json
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class TestCanopies(unittest.TestCase):
    def test_sprite_sheet_current(self):
        proc = subprocess.run(
            [sys.executable, str(ROOT / "tests/sprites/create_canopies.py"), "--check"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual(proc.stdout.strip(), "current")

    def test_dme_includes_canopies(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        self.assertIn('#include "code\\modules\\1713\\canopies.dm"', dme)

    def test_canopy_structures_never_add_loft_or_roof(self):
        src = (ROOT / "code/modules/1713/canopies.dm").read_text(encoding="utf-8")
        for path in (
            "/obj/structure/canopy",
            "/obj/structure/canopy/ship",
            "/obj/structure/canopy/ship/tarred",
            "/obj/structure/canopy/ship/nylon",
            "/obj/structure/canopy/thatch",
            "/obj/structure/canopy/palm",
            "/obj/structure/canopy/hide",
            "/obj/structure/canopy/cloth",
            "/obj/structure/canopy/staked",
            "/obj/structure/canopy/staked/cloth",
            "/obj/structure/canopy/staked/tarred",
            "/obj/structure/canopy/staked/hide",
            "/obj/structure/canopy/staked/nylon",
            "/obj/structure/canopy_anchor",
            "/obj/structure/canopy_stake",
            "/obj/structure/canopy_pole",
            "/obj/structure/canopy_rope",
        ):
            self.assertIn(f"\n{path}\n", src, f"Missing type definition: {path}")
        self.assertIn("density = FALSE", src)
        self.assertIn("climbable = FALSE", src)
        self.assertIn("WEATHER_ROOF_PLANE", src)
        self.assertNotIn("new /obj/roof", src)
        self.assertNotIn("new /obj/structure/loft", src)

    def test_rain_fall_climbing_and_ship_roof_drop_hooks(self):
        shelter = (ROOT / "code/modules/1713/canopy_shelter.dm").read_text(encoding="utf-8")
        self.assertIn("storey_locate(/obj/structure/canopy, T, who)", shelter)

        wground = (ROOT / "code/modules/1713/weather_ground.dm").read_text(encoding="utf-8")
        self.assertIn("canopy_masks_ground_weather(T)", wground)

        hstorm = (ROOT / "code/modules/naval/hull_storm.dm").read_text(encoding="utf-8")
        self.assertIn("under_canopy(at, who)", hstorm)

        for rel in (
            "code/modules/multiz/loft_storeys.dm",
            "code/modules/multiz/open_space.dm",
            "code/modules/multiz/window_drop.dm",
            "code/game/objects/building_levels.dm",
            "code/game/objects/building_collapse.dm",
            "code/game/objects/structures/tree_climbing.dm",
            "code/modules/1713/machinery/modular_vehicles/vehicle_decks.dm",
            "code/modules/1713/siege/castle_pour.dm",
        ):
            txt = (ROOT / rel).read_text(encoding="utf-8")
            self.assertIn("canopy_fall_impact(", txt, f"Missing canopy_fall_impact hook in {rel}")

        for rel in (
            "code/modules/multiz/storey_levels_retired.dm",
            "code/modules/multiz/pit_climbing.dm",
            "code/modules/multiz/hole_ladder.dm",
        ):
            txt = (ROOT / rel).read_text(encoding="utf-8")
            self.assertIn("canopy_at_storey(", txt, f"Missing climb block in {rel}")

        roof_dm = (ROOT / "code/game/objects/roof_stuff.dm").read_text(encoding="utf-8")
        hull_st = (ROOT / "code/modules/naval/hull_storeys.dm").read_text(encoding="utf-8")
        self.assertIn("hull_storey_roof_drop(site)", roof_dm)
        self.assertIn("/proc/hull_storey_roof_drop(", hull_st)

    def test_crafting_recipes_needs_and_research_nodes(self):
        recipes = (ROOT / "config/crafting/material_recipes_global.txt").read_text(encoding="utf-8")
        needs = json.loads((ROOT / "config/craft_needs.json").read_text(encoding="utf-8"))
        rnodes = (ROOT / "code/modules/research_tree/research_node.dm").read_text(encoding="utf-8")

        expected_items = (
            "/obj/item/canopy_stake",
            "/obj/item/canopy_pole",
            "/obj/item/canopy_kit/thatch",
            "/obj/item/canopy_kit/palm",
            "/obj/item/canopy_kit/hide",
            "/obj/item/canopy_kit/cloth",
            "/obj/item/canopy_kit/ship",
            "/obj/item/canopy_kit/ship/tarred",
            "/obj/item/canopy_kit/ship/nylon",
            "/obj/item/canopy_sheet/hide",
            "/obj/item/canopy_sheet/cloth",
            "/obj/item/canopy_sheet/tarred",
            "/obj/item/canopy_sheet/nylon",
        )
        for item_path in expected_items:
            self.assertIn(f",{item_path},", recipes, f"Missing recipe for {item_path}")
            self.assertIn(f'"{item_path}" =', rnodes, f"Missing research gate for {item_path}")

        for kit_path in (
            "/obj/item/canopy_kit/thatch",
            "/obj/item/canopy_kit/palm",
            "/obj/item/canopy_kit/hide",
            "/obj/item/canopy_kit/cloth",
            "/obj/item/canopy_kit/ship",
            "/obj/item/canopy_kit/ship/tarred",
            "/obj/item/canopy_kit/ship/nylon",
        ):
            self.assertIn(kit_path, needs, f"Missing craft_needs entry for {kit_path}")

    def test_wiki_guides_cover_ship_and_staked_canopies(self):
        boats = (ROOT / "wiki/src/guides/Guide_to_Boats.md").read_text(encoding="utf-8")
        const = (ROOT / "wiki/src/guides/Guide_to_Construction.md").read_text(encoding="utf-8")
        surv = (ROOT / "wiki/src/guides/Guide_to_Survival.md").read_text(encoding="utf-8")
        self.assertIn("Deck canopies:", boats)
        self.assertIn("### Canopies and staked tarps", const)
        self.assertIn("Framed or staked canopy", surv)
        for guide in (boats, const, surv):
            self.assertNotIn("—", guide)
            self.assertNotIn("Persistence", guide)


if __name__ == "__main__":
    unittest.main()
