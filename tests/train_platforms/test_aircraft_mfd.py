"""Source contracts for the aircraft's cockpit displays on the shared vehicle display frame. Never launches BYOND."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from tests.train_platforms.mfd_bundle import mfd_assembled_html

PAGE = mfd_assembled_html()
AIR = (ROOT / 'code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_mfd.dm').read_text(encoding='utf-8')
HUD = (ROOT / 'code/_onclick/hud/hud_aircraft.dm').read_text(encoding='utf-8')
HUD_BASE = (ROOT / 'code/_onclick/hud/hud.dm').read_text(encoding='utf-8')
PLAN = (ROOT / 'code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_autopilot.dm').read_text(encoding='utf-8')


def page_html():
    return PAGE


class AircraftMfdSources(unittest.TestCase):
    def test_file_is_compiled(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\1713\\machinery\\modular_vehicles\\aircraft\\aircraft_mfd.dm"', dme)

    def test_every_aircraft_page_has_a_layout(self):
        html = page_html()
        for page in ('FLIGHT', 'ILS', 'AUTO', 'TRAFFIC', 'WEAPONS'):
            self.assertIn('"%s"' % page, AIR)
            self.assertIn("id='p_aircraft_%s'" % page, html)
            self.assertIn("'aircraft/%s':" % page, html)

    def test_aircraft_pages_are_drawn_as_an_aircraft(self):
        self.assertIn('/obj/structure/vehicleparts/axis/aircraft/mfd_kind()\n\treturn "aircraft"', AIR)

    def test_page_sends_the_orders_the_aircraft_takes(self):
        html = page_html()
        for order in ('control', 'tune', 'ils_off', 'approach', 'call', 'pick', 'set', 'force', 'cancel', 'refresh', 'answer'):
            self.assertIn('if ("%s"' % order if order not in ('set', 'force') else '"%s"' % order, AIR)
            self.assertRegex(html, r"go\(\\*'%s\\*'" % order)
        for control in ('throttle_up', 'throttle_down', 'left', 'right', 'climb', 'descend'):
            self.assertIn('"%s"' % control, AIR)
            self.assertIn("'%s'" % control, html)

    def test_controls_go_through_the_column(self):
        body = AIR[AIR.index('proc/mfd_control('):]
        for call in ('climb(user)', 'descend(user)', 'wheel.attack_self(user)', 'wheel.secondary_attack_self(user)', 'wheel.turndir(user, "left")', 'wheel.turndir(user, "right")'):
            self.assertIn(call, body)
        order = AIR[AIR.index('/mfd_order('):]
        self.assertIn('if (!mfd_pilot_ok(user))', order[:400])

    def test_plans_share_the_menu_procs(self):
        for proc in ('proc/flight_plan_destinations()', 'proc/flight_plan_reckon(', 'proc/flight_plan_apply('):
            self.assertIn(proc, PLAN)
        menu = PLAN[PLAN.index('proc/flight_plan_menu('):]
        self.assertIn('flight_plan_destinations()', menu)
        self.assertIn('flight_plan_apply(D, user, K[6])', menu)
        self.assertIn('flight_plan_apply(D, user, K[6])', AIR)

    def test_cockpit_has_the_display_button(self):
        self.assertIn('/obj/screen/vehicle/flight/display', HUD)
        self.assertIn('vehicle_mfd_open(parentmob, A)', HUD)
        self.assertIn('/obj/screen/vehicle/flight/display)', HUD_BASE)

    def test_traffic_page_reads_and_answers_through_the_traffic_file(self):
        traffic = (ROOT / 'code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_traffic.dm').read_text(encoding='utf-8')
        self.assertIn('R = mfd_traffic()', AIR)
        self.assertIn('return traffic_answer(value, user)', AIR)
        self.assertIn('traffic_alert()', AIR[AIR.index('proc/mfd_flight_warnings('):])
        self.assertIn('proc/mfd_traffic()', traffic)
        html = page_html()
        # The radio is every craft's: space_traffic/traffic_radio.dm.
        radio = (ROOT / 'code/modules/space_traffic/traffic_radio.dm').read_text(encoding='utf-8')
        for answer in ('wilco', 'unable', 'again', 'land'):
            self.assertIn('"%s" = ' % answer, radio)
            self.assertIn("tfAnswer(\\'%s\\')" % answer, html)
        self.assertNotRegex(traffic, r'(?m)^var/global/')

    def test_no_eager_globals(self):
        self.assertNotRegex(AIR, r'(?m)^var/global/')

    def test_flight_reuses_same_tick_terrain_and_endurance(self):
        flight = AIR[AIR.index('proc/mfd_flight()'):AIR.index('proc/mfd_endurance()')]
        self.assertIn('mfd_flight_warnings(terrain, endurance_raw, fuel, tank, TRUE)', flight)
        warns = AIR[AIR.index('proc/mfd_flight_warnings('):AIR.index('// ILS')]
        self.assertIn('if (!precomputed)', warns)

    def test_destination_keys_fit_60_byte_mfd_limit(self):
        self.assertIn('/proc/aircraft_mfd_dest_key(key)', AIR)
        self.assertIn('length(key) <= 60', AIR)
        dests = AIR[AIR.index('proc/mfd_destinations('):AIR.index('proc/mfd_destination(')]
        self.assertIn('D[aircraft_mfd_dest_key(key)] = raw[key]', dests)


if __name__ == '__main__':
    unittest.main()
