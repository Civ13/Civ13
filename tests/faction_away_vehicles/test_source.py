"""Away workers who build vehicles, and the faction's vehicle record: source contract checks.

    python3 tests/faction_away_vehicles/test_source.py
Native probes: python3 tests/ecology_spawning/run_linux.py . tests/faction_away_vehicles/<probe>.dm 280
(probe, driving_probe, trip_probe, plane_probe, submarine_probe, ship_probe,
airship_probe, train_probe, rover_probe, repair_probe, train_service_probe and
ship_service_probe)
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, name):
    return source.split(name + '(', 1)[1].split('\n/', 1)[0]


class FactionAwayVehiclesSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.away = read('code/modules/agent_control/faction_away_vehicles.dm')
        cls.projects = read('code/modules/craft/vehicle_sheet_projects.dm')

    def test_a_worker_passes_the_checks_a_player_does(self):
        self.assertIn('sheet_project_refusal(H', proc(self.away, 'away/proc/wanted_design'))
        lay = proc(self.away, 'away/proc/draw_and_lay_down')
        self.assertLess(lay.index('sheet_project_refusal(H'), lay.index('lay_down_sheet('))

    def test_posted_plans_come_before_a_truck_of_their_own(self):
        wanted = proc(self.away, 'away/proc/wanted_design')
        self.assertLess(wanted.index('faction_open_plans('), wanted.index('away_truck_need('))
        self.assertIn('faction_plan_claimant(', wanted)

    def test_nothing_is_laid_down_the_stockpiles_cannot_finish(self):
        self.assertEqual(proc(self.away, 'away/proc/wanted_design').count('stores_lack('), 2)

    def test_a_vehicle_is_recorded_once_its_key_is_cut(self):
        out = proc(self.projects, 'proc/roll_out_sheet_project')
        order = [out.index(step) for step in ('issue_constructed(', 'record_faction_vehicle(', 'end_sheet_project()')]
        self.assertEqual(order, sorted(order))
        self.assertIn('sheet_project_faction = null', proc(self.projects, 'proc/end_sheet_project'))

    def test_the_record_follows_a_renamed_faction(self):
        rename = proc(read('code/game/mob/groups/faction_recruitment.dm'), 'proc/recruitment_rename_faction')
        self.assertIn('S["vehicles"], old_name, new_name', rename)

    def test_a_ship_passes_the_slipway_rules_and_is_recorded(self):
        ships = read('code/modules/agent_control/faction_away_ships.dm')
        action = proc(ships, 'away/proc/slipway_action')
        for check in ('draught_refusal(', 'draught_research_refusal('):
            self.assertLess(action.index(check), action.index('pin_draught('))
        launch = proc(read('code/modules/naval/slipway.dm'), 'slipway/proc/launch_by')
        self.assertIn('record_faction_ship(', launch)
        self.assertIn('launch_by(H)', proc(ships, 'away/proc/launch_ship'))
        self.assertIn('launch_by(H)', proc(read('code/modules/naval/slipway.dm'), 'slipway/attack_hand'))

    def test_an_airship_is_laid_by_the_players_own_step(self):
        yard = read('code/modules/naval/airship_yard.dm')
        away = read('code/modules/agent_control/faction_away_airships.dm')
        self.assertIn('lay_air_sheet(H', proc(yard, 'yard/proc/build_from_air_sheet'))
        self.assertIn('lay_air_sheet(H', proc(away, 'away/proc/airship_yard_action'))
        lay = proc(yard, 'yard/proc/lay_air_sheet')
        order = [lay.index(step) for step in ('air_refusal(', 'draw_cable_power(', 'wait_for_assembly(', 'build_airship(', 'record_faction_airship(')]
        self.assertEqual(order, sorted(order))
        self.assertIn('air_sheet_refusal(H', proc(away, 'away/proc/wanted_airship'))

    def test_a_train_is_laid_by_the_players_own_step(self):
        works = read('code/modules/1713/train_works.dm')
        away = read('code/modules/agent_control/faction_away_trains.dm')
        self.assertIn('lay_train_sheet(H', proc(works, 'rail_works/proc/build_from_sheet'))
        self.assertIn('lay_train_sheet(H', proc(away, 'away/proc/rail_works_action'))
        lay = proc(works, 'rail_works/proc/lay_train_sheet')
        order = [lay.index(step) for step in ('sheet_refusal(', 'do_after(', 'build_train(', 'record_faction_train(')]
        self.assertEqual(order, sorted(order))
        self.assertIn('draught_refusal(H', proc(away, 'away/proc/wanted_train'))

    def test_members_can_read_the_record(self):
        self.assertEqual(read('code/game/mob/groups/factions.dm').count('verbs += /mob/living/human/proc/faction_vehicles_menu'), 2)


class FactionAwayDrivingSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.driving = read('code/modules/agent_control/faction_away_driving.dm')
        cls.trips = read('code/modules/agent_control/faction_away_trips.dm')

    def test_the_way_is_checked_before_and_during_every_tile(self):
        moves = proc(self.driving, 'away/proc/drive_moves')
        self.assertLess(moves.index('away_drive_safe('), moves.rindex('wheel.attack_self(H)'))
        rolling = moves.split('while (!QDELETED(A) && A.away_drive_front() == from)', 1)[1]
        self.assertIn('!at_the_wheel(A) || !away_drive_safe(A, move, cells)', rolling)

    def test_it_looks_further_than_a_vehicle_crushes(self):
        # do_vehicle_check() (axis.dm) crushes people and goods up to two tiles ahead.
        look = int(self.driving.split('#define AWAY_DRIVE_LOOK ', 1)[1].split()[0])
        self.assertGreater(look, 2)
        self.assertIn('if (ahead <= 2)', proc(self.driving, '/proc/away_drive_safe'))

    def test_the_wheel_needs_the_key_and_an_absent_player(self):
        wheel = proc(self.driving, 'away/proc/at_the_wheel')
        self.assertIn('can_drive(controller)', wheel)
        self.assertIn('A.key_access(H)', wheel)

    def test_a_trip_asks_both_work_details(self):
        wanted = proc(self.trips, 'away/proc/trip_wanted')
        choose = proc(read('code/modules/agent_control/faction_away_jobs.dm'), 'away/proc/choose_work')
        for source in (wanted, choose.split('find_trip()', 1)[0]):
            self.assertIn('may_do("vehicles") && may_do("hauling")', source)

    def test_repairs_are_the_inspect_windows_jobs(self):
        repairs = read('code/modules/agent_control/faction_away_repairs.dm')
        window = read('code/modules/1713/machinery/modular_vehicles/vehicle_inspection.dm')
        self.assertIn('A.all_jobs(H)', repairs)
        self.assertIn('Q.do_job(repair_job)', repairs)
        kinds = set(re.findall(r'"(\w+)"', proc(repairs, '/proc/away_repair_kinds')))
        self.assertLessEqual(kinds, set(re.findall(r'"(\w+)"', proc(window, '/proc/vehicle_job_kinds'))))
        self.assertIn('car.train_jobs(H)', repairs)
        self.assertIn('T.ship_jobs(H)', repairs)

    def test_every_train_and_ship_job_has_its_goods(self):
        repairs = read('code/modules/agent_control/faction_away_repairs.dm')
        train = proc(read('code/modules/1713/train_inspection.dm'), '/proc/train_job_button')
        for kind in set(re.findall(r'"(\w+)" =', train)) - {'washout'}:
            self.assertIn(f'if ("{kind}")', proc(repairs, '/proc/train_repair_items'))
        ship = proc(read('code/modules/naval/hull_inspection.dm'), 'vehicle_jobs/ship/job_label')
        kinds = set(re.findall(r'"(\w+)" =', ship))
        self.assertEqual(len(kinds), 6)
        for kind in kinds:
            self.assertIn(f'if ("{kind}")', proc(repairs, '/proc/ship_repair_items'))

    def test_a_rover_is_assembled_by_the_players_own_step(self):
        away = read('code/modules/agent_control/faction_away_rovers.dm')
        self.assertIn('W.assemble_for(body', proc(away, 'away/proc/rover_bay_action'))
        self.assertIn('faction_rover_built(', proc(read('code/modules/space/surface_rovers.dm'), 'rover_bay/assemble_for'))
        for check in ('model_missing_research(H', 'clear_footprint(', 'yard_lack('):
            self.assertIn(check, proc(away, 'away/proc/wanted_rover'))


if __name__ == '__main__':
    unittest.main()
