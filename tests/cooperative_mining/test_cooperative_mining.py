import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def simulate_coop_mining(workers, dt=0.1):
    """Discrete-tick mirror of /datum/pickaxe_mining_action coop_step() and lead handoff.

    Each worker is dict(name, duration, start=0.0, leave=None, steel=False).
    Returns dict(finish_time, finisher, progress, contributions, goal_samples, best_steel).
    """
    progress = 0.0
    t = 0.0
    contributions = {w["name"]: 0.0 for w in workers}
    goal_samples = {}
    finisher = None
    active_lead = None

    max_ticks = int(max(w["duration"] + w.get("start", 0.0) for w in workers) / dt) + 200
    for _ in range(max_ticks):
        t = round(t + dt, 4)
        active = [
            w
            for w in workers
            if t > w.get("start", 0.0) + 1e-9
            and (w.get("leave") is None or t <= w["leave"] + 1e-9)
        ]
        if not active:
            continue
        if active_lead not in active:
            active_lead = active[0]
        total_rate = 0.0
        for w in active:
            rate = 1.0 / w["duration"]
            total_rate += rate
            contributions[w["name"]] += dt * rate
        progress = min(1.0, progress + dt * total_rate)
        if len(active) > 1 or any(w.get("start", 0.0) > 0 for w in active):
            for w in active:
                elapsed = max(0.1, t - w.get("start", 0.0))
                p = min(max(progress, 0.01), 1.0)
                goal_samples[(w["name"], t)] = round(max(0.1, elapsed / p), 4)
        if progress >= 0.999999:
            progress = 1.0
            finisher = active[-1]["name"]
            best_steel = any(w.get("steel", False) for w in active)
            return {
                "finish_time": t,
                "finisher": finisher,
                "progress": progress,
                "contributions": contributions,
                "goal_samples": goal_samples,
                "best_steel": best_steel,
                "lead": active_lead["name"],
            }
    raise AssertionError("Cooperative mining simulation did not finish")


class TestCooperativeMining(unittest.TestCase):
    def test_dme_includes_cooperative_mining(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        self.assertIn('#include "code\\modules\\1713\\cooperative_mining.dm"', dme)

    def test_no_raw_refs_or_unpruned_global_list(self):
        src = (ROOT / "code/modules/1713/cooperative_mining.dm").read_text(encoding="utf-8")
        self.assertIn("\nvar/global/list/coop_mining_sessions\n", src)
        self.assertNotIn("var/global/list/coop_mining_sessions =", src)
        self.assertIn("coop_mining_sessions = null", src)
        self.assertNotIn("\\ref[", src)
        self.assertNotIn("sleep(", src)
        self.assertNotIn("spawn(", src)

    def test_do_after_and_atom_schema_untouched(self):
        mobs = (ROOT / "code/_helpers/mobs.dm").read_text(encoding="utf-8")
        self.assertNotIn("coop_mining", mobs)
        coop = (ROOT / "code/modules/1713/cooperative_mining.dm").read_text(encoding="utf-8")
        self.assertNotIn("/turf/var/", coop)
        self.assertNotIn("/mob/var/", coop)

    def test_all_seven_mining_targets_wired(self):
        floor_dm = (ROOT / "code/game/turfs/floor_attackby.dm").read_text(encoding="utf-8")
        self.assertIn("pickaxe_mining_owner.coop_add_worker(M)", floor_dm)
        self.assertIn("coop_commit_crew()", floor_dm)
        self.assertIn('coop_mining_site_key("mining_floor", src)', floor_dm)

        storey_dm = (ROOT / "code/modules/multiz/storey_rock.dm").read_text(encoding="utf-8")
        self.assertIn('coop_mining_site_key("rock_face", src)', storey_dm)
        self.assertIn("coop.crew_has_steel_pick", storey_dm)
        self.assertIn("coop.crew_recognizes_uranium", storey_dm)
        self.assertIn('coop_mining_site_key("rock_steps", here, "[from]:[face]")', storey_dm)

        mtn_dm = (ROOT / "code/modules/1713/mountain_seams.dm").read_text(encoding="utf-8")
        self.assertIn('var/coop_key = "mountain_seam:[tile_key]"', mtn_dm)
        self.assertIn("do_after(H, time, T, mining_context = coop)", mtn_dm)

        rich_dm = (ROOT / "code/modules/provinces/province_rich.dm").read_text(encoding="utf-8")
        self.assertIn('var/coop_key = "province_rich:[tile_key]"', rich_dm)
        self.assertIn("do_after(H, time, T, mining_context = coop)", rich_dm)

        quarry_dm = (ROOT / "code/modules/1713/blast_quarry.dm").read_text(encoding="utf-8")
        self.assertIn('coop_mining_site_key("quarry_cluster", src)', quarry_dm)
        self.assertIn("do_after(H, duration, src, needhand = FALSE, mining_context = coop)", quarry_dm)

        rocks_dm = (ROOT / "code/game/objects/structures/rocks.dm").read_text(encoding="utf-8")
        self.assertIn('coop_mining_site_key("barren_rock", src)', rocks_dm)
        self.assertIn("do_after(H, wait, src, mining_context = coop)", rocks_dm)

    def test_discrete_tick_cooperative_rate_integration(self):
        solo = simulate_coop_mining([{"name": "A", "duration": 60.0}])
        self.assertAlmostEqual(solo["finish_time"], 60.0, places=3)

        pair = simulate_coop_mining(
            [{"name": "A", "duration": 60.0}, {"name": "B", "duration": 60.0}]
        )
        self.assertAlmostEqual(pair["finish_time"], 30.0, places=3)
        self.assertAlmostEqual(pair["contributions"]["A"], 0.5, places=3)
        self.assertAlmostEqual(pair["contributions"]["B"], 0.5, places=3)
        self.assertAlmostEqual(pair["goal_samples"][("A", 15.0)], 30.0, places=3)
        self.assertAlmostEqual(pair["goal_samples"][("B", 15.0)], 30.0, places=3)

        trio = simulate_coop_mining(
            [
                {"name": "A", "duration": 60.0},
                {"name": "B", "duration": 60.0},
                {"name": "C", "duration": 60.0},
            ]
        )
        self.assertAlmostEqual(trio["finish_time"], 20.0, places=3)

        asymmetric = simulate_coop_mining(
            [
                {"name": "StoneMiner", "duration": 60.0, "steel": False},
                {"name": "SteelMiner", "duration": 30.0, "steel": True},
            ]
        )
        self.assertAlmostEqual(asymmetric["finish_time"], 20.0, places=3)
        self.assertTrue(asymmetric["best_steel"])

        mid_join = simulate_coop_mining(
            [
                {"name": "Lead", "duration": 60.0, "start": 0.0},
                {"name": "Helper", "duration": 60.0, "start": 20.0},
            ]
        )
        self.assertAlmostEqual(mid_join["finish_time"], 40.0, places=3)

        lead_leaves = simulate_coop_mining(
            [
                {"name": "Lead", "duration": 60.0, "start": 0.0, "leave": 18.0},
                {"name": "Helper", "duration": 60.0, "start": 0.0},
            ]
        )
        # Together for 18 ticks -> 0.6 progress; Helper finishes remaining 0.4 solo in 24 ticks -> t = 42.0.
        self.assertAlmostEqual(lead_leaves["finish_time"], 42.0, places=3)
        self.assertEqual(lead_leaves["lead"], "Helper")

    def test_wiki_guide_documents_cooperative_mining(self):
        guide = (ROOT / "wiki/src/guides/Guide_to_Resource_Extraction.md").read_text(encoding="utf-8")
        self.assertIn("## Mining together", guide)
        self.assertIn("shared progress bar", guide)
        self.assertNotIn("—", guide)
        self.assertNotIn("Persistence", guide)


if __name__ == "__main__":
    unittest.main()
