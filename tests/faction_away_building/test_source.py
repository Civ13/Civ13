"""Away workers who build from shared pegs: source contract checks.

    python3 tests/faction_away_building/test_source.py
Native probes, a minute or two each:
    python3 tests/ecology_spawning/run_linux.py . tests/faction_away_building/probe.dm 280
    python3 tests/ecology_spawning/run_linux.py . tests/faction_away_building/pen_probe.dm 100
    python3 tests/ecology_spawning/run_linux.py . tests/faction_away_building/plan_probe.dm 100
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, name):
    return source.split(name + '(', 1)[1].split('\n/', 1)[0]


class FactionAwayBuildingSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.build = read('code/modules/agent_control/faction_away_building.dm')

    def test_only_pegs_shared_with_the_faction(self):
        for body in ('away/proc/find_building', 'away/proc/building_wanted'):
            self.assertIn('M.share_civ', proc(self.build, body))

    def test_the_work_board_sets_the_order(self):
        for body in ('away/proc/find_building', 'away/proc/building_wanted'):
            self.assertIn('map.faction_plan_rank(H.civilization, M.set_id)', proc(self.build, body))

    def test_pieces_are_made_by_the_ordinary_recipes(self):
        # Nothing is placed by hand: research, skill, time and price all stay the recipe's.
        self.assertIn('S.produce_recipe(R, 1, H)', proc(self.build, 'away/proc/build_step'))
        self.assertIn('recipe_makeable_now(H, R)', proc(self.build, 'away/proc/build_recipe'))
        for placed in ('new /obj', 'new result', 'new path', '= new('):
            self.assertNotIn(placed, self.build)

    def test_solid_pieces_leave_a_way_home(self):
        step = proc(self.build, 'away/proc/work_building')
        self.assertLess(step.index('way_home_past(T)'), step.index('build_piece(work_spot)'))

    def test_only_a_worker_skips_the_roof_question(self):
        confirm = proc(read('code/game/objects/roof_stuff.dm'), 'roofbuilder/proc/building_confirm')
        self.assertIn('if (user.away_worked())', confirm)
        self.assertIn('WWinput(user', confirm)


if __name__ == '__main__':
    unittest.main()
