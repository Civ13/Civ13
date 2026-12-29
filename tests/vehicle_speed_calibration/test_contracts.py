"""Offline acceptance & contract checks for vehicle speed calibration and weather/water physics."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


class VehicleDefinesAndHelpers(unittest.TestCase):
    def test_tick_compensated_defines_and_preserved_sail_delays(self):
        naval = read('code/__defines/naval.dm')
        for name, max_val in (
            ('VESSEL_BASE_DELAY_SLOW', 2.8),
            ('VESSEL_BASE_DELAY_HALF', 2.0),
            ('VESSEL_BASE_DELAY_FULL', 1.6),
            ('AIRSHIP_DELAY_SLOW', 2.8),
            ('AIRSHIP_DELAY_HALF', 2.0),
            ('AIRSHIP_DELAY_FULL', 1.2),
            ('SUBMERSIBLE_MOVE_SURFACE', 2.0),
            ('SUBMERSIBLE_MOVE_SUBMERGED', 2.4),
        ):
            match = re.search(rf'#define\s+{name}\s+([0-9.]+)', naval)
            self.assertIsNotNone(match, name)
            self.assertLessEqual(float(match.group(1)), max_val, name)
        self.assertIn('#define SAIL_DELAY_BEATING 12', naval)
        self.assertIn('#define SAIL_DELAY_CLOSE 2.5', naval)
        self.assertIn('#define SAIL_DELAY_REACH 1', naval)
        self.assertIn('#define SAIL_DELAY_RUNNING 1.3', naval)

        aircraft = read('code/__defines/aircraft.dm')
        for macro in ('AIRCRAFT_WIND_GROUND_MIN', 'AIRCRAFT_WIND_GROUND_MAX', 'AIRCRAFT_CROSSWIND_DRIFT_MS', 'AIRCRAFT_ICING_TEMP'):
            self.assertIn(f'#define {macro} ', aircraft)

        offset = read('code/__defines/vehicle_offset.dm')
        for macro in ('VEHICLE_GLAZE_COAST_EXTRA', 'VEHICLE_GLAZE_SKID_CHANCE', 'VEHICLE_AMPHIBIOUS_SWIM_DELAY'):
            self.assertIn(f'#define {macro} ', offset)

    def test_shared_weather_physics_wired_into_dme(self):
        dme = read('civ13.dme')
        self.assertIn('vehicle_weather_physics.dm', dme)
        src = read('code/modules/1713/machinery/modular_vehicles/vehicle_weather_physics.dm')
        for proc_name in (
            '/proc/vehicle_wind_groundspeed_factor(',
            '/proc/vehicle_crosswind_drift_dir(',
            '/proc/vehicle_glaze_traction(',
            '/proc/vehicle_glaze_delay_mult(',
        ):
            self.assertIn(proc_name, src)


class VehicleContracts(unittest.TestCase):
    def test_small_boat_fixes_and_canal_pin_preserved(self):
        transports = read('code/game/objects/structures/transports.dm')
        vehicles = read('code/modules/1713/machinery/vehicles.dm')
        self.assertEqual(transports.count('canal_step_blocked(get_turf(src), '), 2)
        self.assertIn('claim_ride_glides', transports)
        self.assertIn('swamped_refusal()', transports)
        self.assertIn('can_paddle_unpowered', transports + vehicles)
        self.assertIn('/obj/structure/vehicleparts/axis/boat/fast/check_enginepower(', vehicles)

    def test_built_hulls_carriers_and_airships_use_smooth_ocean_stepping(self):
        under_way = read('code/modules/craft/under_way.dm')
        vessel = read('code/modules/naval/vessel.dm')
        ocean = read('code/modules/naval/ocean_regions.dm')
        self.assertIn('VESSEL_BASE_DELAY_FULL', under_way + ocean)
        self.assertIn('VESSEL_BASE_DELAY_FULL', vessel + ocean)
        self.assertIn('VESSEL_OCEAN_CRUISE_DIV', ocean)

    def test_submarine_emergency_blow_and_frame_ship_rigging(self):
        sub_sys = read('code/modules/1713/machinery/modular_vehicles/ships/submarine_systems.dm')
        sub = read('code/modules/1713/machinery/modular_vehicles/ships/submarine.dm')
        self.assertIn('proc/emergency_blow(', sub + sub_sys)
        steer = read('code/modules/naval/ship_free_steer.dm')
        self.assertNotIn('speedlist[1] =', steer)

    def test_air_weather_and_lightning_hooks(self):
        lightning = read('code/modules/1713/weather_lightning.dm')
        self.assertIn('weather_airborne_lightning_target(', lightning)
        aircraft = read('code/modules/1713/machinery/modular_vehicles/aircraft/aircraft.dm')
        self.assertIn('vehicle_wind_groundspeed_factor(', aircraft + read('code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_aero.dm') + read('code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_load.dm'))

    def test_amphibious_apcs_and_glaze_traction(self):
        vehicles = read('code/modules/1713/machinery/modular_vehicles/carparts/apcs.dm') + read('code/modules/1713/machinery/vehicles.dm')
        self.assertIn('amphibious = TRUE', vehicles)
        axis = read('code/modules/1713/machinery/modular_vehicles/axis.dm')
        self.assertIn('vehicle_glaze_traction(', axis)
        self.assertIn('amphibious', axis)

    def test_probe_uses_probe_guard_without_spawn_in_try(self):
        probe = read('tests/vehicle_speed_calibration/probe.dm')
        self.assertIn('#include "../probe_support/probe_guard.dm"', probe)
        self.assertIn('probe_guard_finish()', probe)
        self.assertIn('probe_guard_verdict(', probe)
        self.assertNotIn('spawn(', probe)


if __name__ == '__main__':
    unittest.main()
