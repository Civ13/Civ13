"""Offline verification for EFT & Titanfall Phases 2 & 3 maps, sprites, and gateway catalog."""
from pathlib import Path
import sys
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts" / "gaia-host"))
sys.path.insert(0, str(ROOT / "scripts" / "shard-group"))

import host_games
import shard_group


class EftTitanfallPhases23Tests(unittest.TestCase):
    def test_eft_extraction_maps_have_required_markers_and_three_z_levels(self):
        maps = (
            ("extraction_factory.dmm", "/obj/map_metadata/extraction_survival/factory"),
            ("extraction_customs.dmm", "/obj/map_metadata/extraction_survival/customs"),
            ("extraction_woods.dmm", "/obj/map_metadata/extraction_survival/woods"),
            ("extraction_reserve.dmm", "/obj/map_metadata/extraction_survival/reserve"),
            ("extraction_labs.dmm", "/obj/map_metadata/extraction_survival/labs"),
        )
        for fname, meta in maps:
            path = ROOT / "maps" / "extraction" / fname
            self.assertTrue(path.is_file(), f"Missing {fname}")
            text = path.read_text(encoding="utf-8")
            self.assertIn(meta, text)
            self.assertIn("/obj/effect/extraction_raid_marker", text)
            self.assertIn("/obj/effect/extraction_exit", text)
            self.assertIn("/obj/effect/extraction_boss_marker", text)
            self.assertIn("/obj/effect/extraction_house_marker", text)
            self.assertIn("/obj/effect/extraction_hub_terminal", text)
            self.assertIn("(1,1,1) = {", text)
            self.assertIn("(1,1,2) = {", text)
            self.assertIn("(1,1,3) = {", text)

    def test_frontier_multi_z_maps_exist_with_drop_pods_and_dropship(self):
        import re

        bool_literal_re = re.compile(r"=\s*(TRUE|FALSE)\b")
        cid_re = re.compile(r"/obj/effect/extraction_loot_marker\{container_id = (\d+);")
        maps = (
            ("frontier_angel_city.dmm", "/obj/map_metadata/train_raid/angel_city"),
            ("frontier_kodai.dmm", "/obj/map_metadata/train_raid/kodai"),
        )
        for fname, meta in maps:
            path = ROOT / "maps" / "EFT" / fname
            self.assertTrue(path.is_file(), f"Missing {fname}")
            text = path.read_text(encoding="utf-8")
            self.assertIn(meta, text)
            self.assertIn("/obj/structure/frontier_drop_pod", text)
            self.assertIn('warzone_faction = "imc"', text)
            self.assertIn('warzone_faction = "militia"', text)
            self.assertIn('warzone_faction = "scav_raider"', text)
            self.assertIn("auto_deploy = 1", text)
            self.assertIsNone(bool_literal_re.search(text), f"{fname} must use literal 0/1 booleans, not TRUE/FALSE")
            self.assertIn("/obj/structure/frontier_barricade", text)
            self.assertIn("/obj/effect/frontier_maneuver_spot", text)
            self.assertIn("/obj/structure/frontier_med_dispenser", text)
            self.assertIn("/obj/structure/frontier_objective", text)
            self.assertIn("/mob/living/simple_animal/hostile/human/frontier/vip", text)
            self.assertIn("/obj/structure/dagger_terminal/titan_bay", text)
            self.assertIn("/obj/structure/frontier_dropship", text)
            # Forever Winter combined-arms spatial separation: salvage caches + Titan-proof stealth routes
            self.assertIn("/obj/item/extraction_salvage", text)
            self.assertIn("/obj/item/weapon/titan_battery", text)
            self.assertIn("/obj/item/extraction_valuable/frontier_intel", text)
            self.assertIn("/obj/effect/frontier_titan_choke", text)
            self.assertIn("/obj/structure/frontier_scav_exit", text)
            self.assertIn("/obj/effect/extraction_exit/manhole", text)
            cids = [int(m) for m in cid_re.findall(text)]
            self.assertGreaterEqual(len(cids), 8, f"{fname} should have at least 8 loot containers")
            self.assertEqual(len(cids), len(set(cids)), f"{fname} has duplicate extraction_loot_marker container_id")
            self.assertIn("(1,1,1) = {", text)
            self.assertIn("(1,1,2) = {", text)

    def test_titanfall_dmi_contains_all_expected_states(self):
        dmi = ROOT / "icons" / "obj" / "titanfall.dmi"
        self.assertTrue(dmi.is_file(), "Missing icons/obj/titanfall.dmi")
        data = dmi.read_bytes()
        self.assertTrue(data.startswith(b"\x89PNG\r\n\x1a\n"))
        idx = data.find(b"zTXtDescription\x00\x00")
        self.assertGreater(idx, 0)
        chunk_len = int.from_bytes(data[idx - 4:idx], "big")
        zdata = data[idx + 17:idx + 4 + chunk_len]
        desc = zlib.decompress(zdata).decode("utf-8")
        for state in ("stryder", "atlas", "ogre", "titan_battery", "drop_pod", "dropship",
                      "charge_rifle", "archer", "mgl", "thunderbolt", "data_knife", "a_wall", "titanfall_beacon"):
            self.assertIn(f'state = "{state}"', desc)

    def test_gateway_and_discord_mode_meta_include_extraction_and_titanfall(self):
        for mode_id, port in (("extraction", 2061), ("titanfall", 2081)):
            self.assertIn(mode_id, shard_group.BESIDE)
            self.assertEqual(port, shard_group.BESIDE[mode_id]["port"])
            self.assertIn(mode_id, shard_group.DISCORD_MODE_META)
            self.assertEqual("live", shard_group.DISCORD_MODE_META[mode_id]["kind"])
            self.assertIn(mode_id, host_games.GAMES)


if __name__ == "__main__":
    unittest.main()
