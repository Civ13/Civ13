"""Routes across storeys: offline seam checks.

The native probe (probe.dm, run.py) plans and walks real routes up stairs,
across a loft and down a hatch. These checks keep the hooks in place: the
plain tile planner stays the path where no loft lies near, and players and
agents both take the stairs a route plans.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


ROUTE = read('code/modules/1713/click_route.dm')
STOREY = read('code/modules/multiz/storey_routes.dm')
AGENT = read('code/modules/agent_control/agent_movement.dm')


def body(text, head):
    return text.split(head, 1)[1].split('\n/', 1)[0]


class StoreyRouteSources(unittest.TestCase):
    def test_storey_planner_only_near_lofts(self):
        plan = body(ROUTE, '/proc/click_route_plan(mob/living/M, turf/start, turf/goal, goal_storey = null, list/storeys_out = null, list/stairs_out = null, turf/avoid = null)\n')
        self.assertIn('if (length(loft_pieces))', plan)
        self.assertIn('if (start_storey || goal_storey || storey_routes_near(start.z, sminx, smaxx, sminy, smaxy))', plan)
        self.assertLess(plan.index('storey_route_plan('), plan.index('var/list/targets = list()'))
        near = body(STOREY, '/proc/storey_routes_near(z, minx, maxx, miny, maxy)\n')
        self.assertIn('if (!length(loft_pieces))', near.splitlines()[0])

    def test_walk_on_stairs_force_the_climb(self):
        plan = body(STOREY, '/proc/storey_route_plan(')
        self.assertIn('forced[nkey] = W', plan)
        self.assertIn('(must ? list(must) : T.contents)', plan)

    def test_players_and_agents_take_planned_stairs(self):
        self.assertIn('W = stairs_step()', body(ROUTE, '/datum/click_route/proc/steer()\n'))
        self.assertIn('W = stairs_step()', body(ROUTE, '/datum/click_route/proc/agent_next_dir()\n'))
        self.assertIn('storey_route_take_stairs(mover, S, up)', ROUTE)
        self.assertIn('if (d == -1)', AGENT)
        self.assertIn('click_route_plan(M, get_turf(M), goal, goal_storey, route_storeys, route_stairs)', AGENT)

    def test_replan_keeps_the_storey(self):
        replan = body(ROUTE, '/datum/click_route/proc/replan(why)\n')
        self.assertIn('click_route_plan(mover, get_turf(mover), goal, goal_storey, new_storeys, new_stairs)', replan)


if __name__ == '__main__':
    unittest.main()
