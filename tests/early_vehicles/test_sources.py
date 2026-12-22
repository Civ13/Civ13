"""Offline wiring checks for half-tracks, steam traction engines and gliders
(code/modules/1713/machinery/modular_vehicles/halftracks.dm, traction_engine.dm
and aircraft/aircraft_glider.dm).

The native cases live in tests/early_vehicles/probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/early_vehicles/probe.dm 300
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
VEHICLES = 'code/modules/1713/machinery/modular_vehicles/'
NEW_FILES = (
    VEHICLES + 'halftracks.dm',
    VEHICLES + 'traction_engine.dm',
    VEHICLES + 'aircraft/aircraft_glider.dm',
)


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        for path in NEW_FILES:
            self.assertIn('#include "%s"' % path.replace('/', '\\'), dme)

    def test_new_files_follow_conventions(self):
        for path in NEW_FILES:
            source = read(path)
            self.assertNotIn('spawn(', source, path)
            self.assertNotIn(' in world', source, path)
            self.assertNotIn('—', source, path)
            for name in re.findall(r'^#define (\w+)', source, re.M):
                self.assertIn('#undef %s' % name, source, '%s leaves %s defined' % (path, name))

    def test_terrain_hook(self):
        self.assertIn('return loaded_step_delay(delay, factor * terrain_speed_factor() * running_gear_delay_factor() * terrain_grade_factor())',
                      read('code/modules/1713/machinery/vehicles.dm'))
        source = read(VEHICLES + 'halftracks.dm')
        self.assertIn('/turf/proc/vehicle_soft_ground()', source)
        self.assertIn('/obj/structure/vehicleparts/axis/proc/running_gear()', source)
        self.assertIn('/obj/effects/premadevehicles/apc/halftrack', source)

    def test_steam_hooks(self):
        self.assertIn('if (control.axis.runs_on_steam())', read(VEHICLES + 'wheels.dm'))
        self.assertIn('istype(O, /obj/structure/engine) && A.runs_on_steam()', read(VEHICLES + 'car_workshop.dm'))
        assembly = read('code/modules/craft/vehicle_assembly.dm')
        self.assertIn('axis.runs_on_steam()))', assembly)
        self.assertIn('if (!tank && !axis.runs_on_steam())', assembly)
        self.assertIn('"traction" = list(20, 14, 10),', read(VEHICLES + 'vehicle_speeds.dm'))

    def test_belt_power_hook(self):
        source = read(VEHICLES + 'traction_engine.dm')
        self.assertIn('/obj/proc/belt_power_available()', source)
        self.assertIn('/obj/structure/engine/belt_power_available()', source)
        self.assertIn('/proc/belt_power_near(atom/A, reach = 1)', source)

    def test_cart_hitch_hooks(self):
        hitch = read('code/game/objects/structures/cart_hitch.dm')
        self.assertIn('return vehicle_hitch_refusal(leader)', hitch)
        self.assertIn('return follow_vehicle(leader, swing)', hitch)
        self.assertIn('choices += hitchable_vehicles()', hitch)

    def test_works_specs(self):
        works = read('code/modules/craft/vehicle_works.dm')
        self.assertIn('"Traction engine" = list("path" = /obj/effects/premadevehicles/traction_engine,', works)
        self.assertIn('"Half-track" = list("path" = /obj/effects/premadevehicles/apc/halftrack, "size" = 4, "node" = "mechanized_war",', works)

    def test_glider_hooks(self):
        aircraft = read(VEHICLES + 'aircraft/aircraft.dm')
        self.assertIn('if ((tow_in || tow_out) && !glider_tow_takeoff_allowed())', aircraft)
        self.assertIn('lift_towed_glider()', aircraft)
        self.assertIn('towed_flight_tick()', aircraft)
        self.assertIn('if (losing_lift())', aircraft)
        parts = read(VEHICLES + 'aircraft/aircraft_parts.dm')
        self.assertIn('"Glider" = /obj/structure/vehicleparts/axis/aircraft/glider,', parts)
        self.assertIn('"Troop glider" = /obj/structure/vehicleparts/axis/aircraft/glider/troop,', parts)
        hangar = read(VEHICLES + 'aircraft/aircraft_hangar.dm')
        self.assertRegex(hangar, r'"Glider", "Troop glider"[,)]')
        self.assertIn('return list("wood" = 24, "steel" = 4, "glass" = 2, "cloth" = 6, "cable" = 4, "wheels" = 4)', hangar)
        glider = read(VEHICLES + 'aircraft/aircraft_glider.dm')
        self.assertIn('/obj/structure/vehicleparts/axis/aircraft/glider/check_engine()', glider)
        self.assertIn('/proc/aircraft_troop_glider_layout()', glider)

    def test_probe_registered(self):
        self.assertTrue((ROOT / 'tests/early_vehicles/probe.dm').exists())


if __name__ == '__main__':
    unittest.main()
