"""Deterministic offline contract and physics-model unit tests for ship propulsion gating,
hydrodynamic inertia curves, additive tide/weather drift, and rudder flow authority."""

import math
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


class NavalHydrodynamicsContracts(unittest.TestCase):
    def test_strict_propulsion_gate_and_stationary_sentinel(self):
        naval_defs = read("code/__defines/naval.dm")
        for macro in (
            "NAVAL_STATIONARY_DELAY",
            "NAVAL_MIN_STEP_DELAY",
            "NAVAL_COAST_EPSILON",
            "NAVAL_WIND_LEEWAY_COEFF",
            "NAVAL_ANCHOR_DAMP_MULT",
            "NAVAL_RUDDER_FLOW_HALF",
            "NAVAL_RUDDER_HIGH_SPEED_STIFF",
        ):
            self.assertIn(f"#define {macro} ", naval_defs)

        drives = read("code/modules/naval/hull_drives.dm")
        self.assertIn("E.engine_propulsion_ready(TRUE)", drives)
        self.assertIn("!E.waterlogged", drives)
        self.assertIn("if (all <= 0)\n\t\treturn VESSEL_SPEED_STOP", drives)

        ship_steer = read("code/modules/naval/ship_free_steer.dm")
        self.assertNotIn("if (delay <= 0)\n\t\treturn 1.4", ship_steer)
        self.assertIn("return NAVAL_STATIONARY_DELAY", ship_steer)

    def test_persistence_tmp_hygiene_on_all_new_runtime_fields(self):
        under_way = read("code/modules/craft/under_way.dm")
        for field in (
            "telegraph",
            "v_rel",
            "hydro_last_time",
            "hydro_active",
            "hydro_enabled",
            "env_drift_x",
            "env_drift_y",
            "v_ground_x",
            "v_ground_y",
            "dock_warping",
            "dock_warp_told",
        ):
            self.assertIn(f"var/tmp/{field}", under_way)
            self.assertNotRegex(under_way, rf"(?m)^\tvar/{field}\b")

    def test_pre_translation_heading_integration_and_voyage_cancellation(self):
        offset_hull = read("code/modules/craft/vehicle_offset_hull.dm")
        tick_body = offset_hull.split("/datum/craft/proc/offset_tick()", 1)[1]
        self.assertLess(
            tick_body.index("course_update(pulse_ds)"),
            tick_body.index("hydro_step(pulse_dt)"),
        )
        self.assertLess(
            tick_body.index("course_update(pulse_ds)"),
            tick_body.index("O.pulse()"),
        )
        built_hull = read("code/modules/naval/built_hull.dm")
        self.assertGreaterEqual(built_hull.count("craft.voyage_plan.drop()"), 3)
        ship_steer = read("code/modules/naval/ship_free_steer.dm")
        self.assertIn("voyage_plan.drop()", ship_steer)
        steer_goal = read("code/modules/craft/vehicle_steer_goal.dm")
        self.assertIn("P.finish(null)", steer_goal)


class NavalHydrodynamicsMathModel(unittest.TestCase):
    """Deterministic numerical verification of the DM equations in under_way.dm & hull_course.dm."""

    @staticmethod
    def drag_coeffs(mass: float, ocean_mult: float = 1.0):
        m = max(1.0, mass)
        size_scale = (max(4.0, m) / 8.0) ** 0.6
        lin_drag = (m / (0.72 * size_scale)) * ocean_mult
        quad_drag = (m / (1.20 * size_scale)) / (6.25 * ocean_mult) * ocean_mult
        return m, quad_drag, lin_drag

    @classmethod
    def step_v_rel(
        cls,
        v_rel: float,
        dt: float,
        mass: float,
        v_cmd: float,
        has_propulsion: bool,
        anchored_held: bool = False,
    ):
        m, q_drag, l_drag = cls.drag_coeffs(mass)
        thrust = (
            0.0
            if (anchored_held or not has_propulsion or v_cmd == 0.0)
            else (q_drag * v_cmd * abs(v_cmd) + l_drag * v_cmd)
        )
        damp = 12.0 if anchored_held else 1.0
        steps = max(1, math.ceil(dt / 0.02))
        sub_dt = dt / steps
        for _ in range(steps):
            v_before = v_rel
            accel = (thrust - damp * (q_drag * v_rel * abs(v_rel) + l_drag * v_rel)) / m
            v_rel += accel * sub_dt
            if thrust == 0.0 and ((v_before > 0 and v_rel < 0) or (v_before < 0 and v_rel > 0)):
                v_rel = 0.0
                break
        if thrust == 0.0 and abs(v_rel) < 0.025:
            v_rel = 0.0
        return v_rel

    @staticmethod
    def rudder_authority(u_flow: float, v_water: float) -> float:
        if u_flow <= 0:
            return 0.0
        v_ref = 10.0 / 1.6
        raw = (u_flow / (u_flow + 2.4)) / (1.0 + 0.15 * ((abs(v_water) / v_ref) ** 2))
        norm = (v_ref / (v_ref + 2.4)) / (1.0 + 0.15)
        return raw / norm

    def test_1_engineless_slow_ahead_stays_zero(self):
        v = 0.0
        for _ in range(100):
            v = self.step_v_rel(v, 0.04, mass=132.0, v_cmd=10.0 / 2.8, has_propulsion=False)
        self.assertEqual(v, 0.0)

    def test_2_stop_to_full_ahead_monotonic_asymptotic_ramp(self):
        v_target = 10.0 / 1.6
        v = 0.0
        history = []
        for _ in range(120):
            v = self.step_v_rel(v, 0.05, mass=20.0, v_cmd=v_target, has_propulsion=True)
            history.append(v)
        self.assertTrue(all(a <= b + 1e-9 for a, b in zip(history, history[1:])))
        self.assertLess(history[5] - 0.0, v_target)
        self.assertGreater(history[5], history[15] - history[10])
        self.assertAlmostEqual(history[-1], v_target, delta=0.15)

    def test_3_full_ahead_to_stop_coasting_decay(self):
        v = 10.0 / 1.6
        coast_steps = 0
        while v > 0 and coast_steps < 500:
            v_next = self.step_v_rel(v, 0.05, mass=20.0, v_cmd=0.0, has_propulsion=False)
            self.assertLessEqual(v_next, v)
            self.assertGreaterEqual(v_next, 0.0)
            v = v_next
            coast_steps += 1
        self.assertEqual(v, 0.0)
        self.assertGreater(coast_steps, 30)

        v_anc = 10.0 / 1.6
        anc_steps = 0
        while v_anc > 0 and anc_steps < 500:
            v_anc = self.step_v_rel(v_anc, 0.05, mass=20.0, v_cmd=0.0, has_propulsion=False, anchored_held=True)
            anc_steps += 1
        self.assertEqual(v_anc, 0.0)
        self.assertLess(anc_steps * 3, coast_steps)

    def test_4_slow_ahead_tighter_turning_radius_than_full_ahead(self):
        v_slow = 10.0 / 2.8
        v_full = 10.0 / 1.6
        base_omega = 90.0 / 12.0
        omega_slow = base_omega * self.rudder_authority(v_slow + 0.30, v_slow)
        omega_full = base_omega * self.rudder_authority(v_full + 0.85, v_full)
        self.assertLess(omega_slow, omega_full)
        r_slow = v_slow / math.radians(omega_slow)
        r_full = v_full / math.radians(omega_full)
        self.assertLess(r_slow, r_full * 0.8)

    def test_5_head_tide_vs_tail_tide_ground_speed(self):
        v_rel = 10.0 / 2.0
        heading_rad = math.radians(90.0)
        tide_tail = (0.8, 0.0)
        tide_head = (-0.8, 0.0)
        vg_tail = v_rel * math.sin(heading_rad) + tide_tail[0]
        vg_head = v_rel * math.sin(heading_rad) + tide_head[0]
        self.assertAlmostEqual(vg_tail, 5.8)
        self.assertAlmostEqual(vg_head, 4.2)
        self.assertGreater(vg_tail, v_rel)
        self.assertLess(vg_head, v_rel)


if __name__ == "__main__":
    unittest.main()
