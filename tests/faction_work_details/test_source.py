"""Faction work details and the away worker's jobs: source contract checks.

    python3 tests/faction_work_details/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/faction_work_details/probe.dm 240
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, name):
    return source.split(name + '(', 1)[1].split('\n/', 1)[0]


class FactionWorkDetailsSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.details = read('code/game/mob/groups/faction_work_details.dm')
        cls.jobs = read('code/modules/agent_control/faction_away_jobs.dm')

    def test_only_those_who_keep_the_stockpiles_set_work(self):
        self.assertIn('map.can_manage_stockpiles(src, faction)', proc(self.details, 'proc/faction_work_may_set'))
        menu = proc(self.details, 'proc/faction_work_details_menu')
        # The menus block, so the right is checked again before the change.
        self.assertLess(menu.rindex('faction_work_may_set(faction)'), menu.index('map.set_faction_work_mode('))
        picks = proc(self.details, 'proc/faction_work_pick_members')
        self.assertLess(picks.rindex('faction_work_may_set(faction)'), picks.index('map.toggle_faction_work_member('))

    def test_details_follow_a_renamed_faction(self):
        rename = proc(read('code/game/mob/groups/faction_recruitment.dm'), 'proc/recruitment_rename_faction')
        self.assertIn('S["work_details"], old_name, new_name', rename)

    def test_every_job_asks_the_work_details(self):
        choose = proc(self.jobs, 'away/proc/choose_work')
        for job in ('farming', 'hauling', 'building', 'vehicles', 'woodcutting', 'animals'):
            self.assertIn(f'may_do("{job}")', choose)
        self.assertIn('may_do(', proc(self.jobs, 'away/proc/site_wanted'))

    def test_wild_and_tree_plants_are_left_alone(self):
        plot = proc(self.jobs, '/proc/away_plot_task')
        for kept in ('P.vstatic', 'P.wild', 'farming/plant/tree'):
            self.assertIn(kept, plot)

    def test_a_tree_falls_only_while_the_worker_still_has_the_body(self):
        commit = proc(self.jobs, 'away/proc/commit_felling')
        self.assertLess(commit.index('can_drive(controller)'), commit.index('finish_felling()'))

    def test_verb_granted_with_the_faction_verbs(self):
        self.assertEqual(read('code/game/mob/groups/factions.dm').count('verbs += /mob/living/human/proc/faction_work_details_menu'), 2)


if __name__ == '__main__':
    unittest.main()
