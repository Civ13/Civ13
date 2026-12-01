"""Ground vehicles over linked map edges (ground_crossing.dm, docs/edge-crossings.md).

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/ground_crossing/probe.dm
(pack and wire checks, anchorage, rebuild by trip, crew placement, edge refusal).
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SRC = (ROOT / 'code/modules/1713/machinery/modular_vehicles/ground_crossing.dm').read_text(encoding='utf-8')
AXIS = (ROOT / 'code/modules/1713/machinery/modular_vehicles/axis.dm').read_text(encoding='utf-8')
TRAVEL = (ROOT / 'code/modules/persistence/region_travel.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig')


class GroundCrossingSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('modular_vehicles\\ground_crossing.dm"', DME)

    def test_defines_are_file_local(self):
        for name in re.findall(r'^#define (\w+)', SRC, re.M):
            self.assertIn('#undef ' + name, SRC, name)

    def test_no_eager_global_list(self):
        for line in re.findall(r'^var/global/list/\w+.*$', SRC, re.M):
            self.assertRegex(line, r'= null$|^var/global/list/\w+$', line)

    def test_axis_drives_on_at_an_edge(self):
        self.assertRegex(AXIS, r'if \(!T && !reverse\)\s+ground_edge_drive_on\(FR, dir\)')

    def test_not_for_craft_with_their_own_crossing(self):
        kind = SRC[SRC.index('proc/ground_crossing_kind()'):]
        kind = kind[:kind.index('\n/')]
        for word in ('aircraft', 'ship', 'boat', 'bike', 'carriage'):
            self.assertIn(word, kind)

    def test_travel_carries_and_checks_the_vehicle(self):
        for key in ('"ground_trip"', '"ground_driver"', '"vehicle"'):
            self.assertIn(key, TRAVEL)
        self.assertIn('!islist(P["vehicle"])', TRAVEL)
        self.assertIn('findtext(payload, "\\"vehicle\\":")', TRAVEL)
        self.assertIn('if(!ground_crossing_payload_ok(P)) return null', TRAVEL)
        self.assertIn('ground_crossing_arrival_turf(P, incoming)', TRAVEL)
        self.assertIn('ground_crossing_arrived(H, P, incoming)', TRAVEL)

    def test_uses_the_shared_vehicle_codec(self):
        self.assertIn('extraction_vehicle_codec', SRC)
        self.assertIn('extraction_vehicle_transfer', SRC)


if __name__ == '__main__':
    unittest.main()
