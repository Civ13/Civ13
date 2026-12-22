"""Away workers who build vehicles, and the faction's vehicle record: source contract checks.

    python3 tests/faction_away_vehicles/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/faction_away_vehicles/probe.dm 280
"""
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
        self.assertEqual(proc(self.away, 'away/proc/wanted_design').count('stores_cover('), 2)

    def test_a_vehicle_is_recorded_once_its_key_is_cut(self):
        out = proc(self.projects, 'proc/roll_out_sheet_project')
        order = [out.index(step) for step in ('issue_constructed(', 'record_faction_vehicle(', 'end_sheet_project()')]
        self.assertEqual(order, sorted(order))
        self.assertIn('sheet_project_faction = null', proc(self.projects, 'proc/end_sheet_project'))

    def test_the_record_follows_a_renamed_faction(self):
        rename = proc(read('code/game/mob/groups/faction_recruitment.dm'), 'proc/recruitment_rename_faction')
        self.assertIn('S["vehicles"], old_name, new_name', rename)

    def test_members_can_read_the_record(self):
        self.assertEqual(read('code/game/mob/groups/factions.dm').count('verbs += /mob/living/human/proc/faction_vehicles_menu'), 2)


if __name__ == '__main__':
    unittest.main()
