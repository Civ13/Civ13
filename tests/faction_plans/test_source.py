"""Faction plans: source contract checks.

    python3 tests/faction_plans/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/faction_plans/probe.dm 200
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, name):
    return source.split(name + '(', 1)[1].split('\n/', 1)[0]


class FactionPlansSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.plans = read('code/game/mob/groups/faction_plans.dm')

    def test_board_accepts_every_plan_button(self):
        board = read('code/game/objects/structures/noticeboard.dm')
        forms = proc(read('code/game/mob/groups/faction_orders.dm'), 'proc/faction_order_forms')
        forms += proc(read('code/game/mob/groups/faction_runways.dm'), 'proc/faction_runway_form')
        forms += proc(read('code/game/mob/groups/faction_rovers.dm'), 'proc/faction_rover_form')
        sent = set(re.findall(r'"(plan_\w+)"', proc(self.plans, 'proc/plans_panel') + forms))
        self.assertEqual(sent, set(re.findall(r'"(plan_\w+)"', proc(board, 'noticeboard/ui_actions'))))
        handled = set(re.findall(r'"(plan_\w+)"', proc(self.plans, 'proc/plans_act')))
        self.assertEqual(sent, handled)
        self.assertIn('plans_act(H, action, params)', proc(board, 'noticeboard/ui_act'))

    def test_only_members_at_the_board_use_plans(self):
        for name in ('proc/plans_act', 'proc/plans_post', 'proc/plans_panel'):
            self.assertIn('work_orders_member(H)', proc(self.plans, name))

    def test_plans_and_pegs_follow_a_renamed_faction(self):
        rename = proc(read('code/game/mob/groups/faction_recruitment.dm'), 'proc/recruitment_rename_faction')
        self.assertLess(rename.index('S["plans"], old_name, new_name'), rename.index('reshare_faction_plans(new_name)'))

    def test_posted_pegs_stay_put(self):
        pegs = read('code/game/objects/house_plan_pegs.dm')
        for source, name in ((pegs, 'proc/house_pegs_forget'), (pegs, 'proc/peg_share_toggle'),
                             (read('code/modules/1713/rail_plan.dm'), 'proc/rail_peg_menu'),
                             (read('code/modules/1713/waterworks_plan.dm'), 'proc/waterworks_peg_menu')):
            self.assertIn('faction_plan_site_locked(', proc(source, name))
        self.assertIn('faction_plan_redrawn(', proc(pegs, 'proc/house_peg_menu'))

    def test_workshops_report_to_the_plan(self):
        projects = read('code/modules/craft/vehicle_sheet_projects.dm')
        slipway = read('code/modules/naval/slipway_draught.dm')
        self.assertIn('faction_plan_laid_by(', proc(projects, 'proc/lay_down_sheet'))
        self.assertIn('lay_down_sheet(', proc(projects, 'proc/start_sheet_project'))
        self.assertIn('pin_draught(H, D)', proc(slipway, 'proc/offer_draught'))
        self.assertIn('faction_plan_laid_by(', proc(slipway, 'proc/pin_draught'))
        out = proc(projects, 'proc/roll_out_sheet_project')
        self.assertLess(out.index('faction_plan_finished_at('), out.index('end_sheet_project()'))
        launch = proc(slipway, 'proc/launch_draught')
        self.assertLess(launch.index('faction_plan_finished_at('), launch.index('draught_code = ""'))
        self.assertIn('faction_plan_finished_at(', proc(read('code/modules/craft/vehicle_sheet_works.dm'), 'proc/build_from_sheet'))
        self.assertIn('faction_plan_finished_at(', proc(read('code/modules/1713/train_works.dm'), 'proc/lay_train_sheet'))

    def test_plans_power_exists(self):
        self.assertIn('"plans" = "', proc(read('code/game/mob/groups/faction_offices.dm'), 'proc/faction_power_label_list'))
        self.assertIn('faction_power(H, faction, "plans")', self.plans)


if __name__ == '__main__':
    unittest.main()
