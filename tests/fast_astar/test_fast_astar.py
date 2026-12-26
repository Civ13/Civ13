"""Offline source contract and algorithmic tests for fastAstar and human_mob_list scans."""
import heapq
import math
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel_path):
    return (ROOT / rel_path).read_text(encoding='utf-8')


PATHFINDING = read('code/pathfinding.dm')


def extract_proc(source, signature):
    start = source.index(signature)
    tail = source[start + len(signature):]
    match = re.search(r'\n/', tail)
    return source[start:start + len(signature) + match.start()] if match else source[start:]


class FastAstarSourceTests(unittest.TestCase):
    def test_cirrastar_to_check_turf_passable_preserved(self):
        # cirrAstar through checkTurfPassable must remain untouched for existing pins.
        self.assertIn('/proc/cirrAstar(var/turf/start, var/turf/goal, var/min_dist=1, var/maxtraverse = 500)', PATHFINDING)
        self.assertIn('/proc/heuristic(turf/start, turf/goal)', PATHFINDING)
        self.assertIn('/proc/getNeighbors(turf/current, list/directions, list/passableCache)', PATHFINDING)
        self.assertIn('/proc/checkTurfPassable(turf/T)', PATHFINDING)
        self.assertLess(PATHFINDING.index('/proc/checkTurfPassable(turf/T)'),
                        PATHFINDING.index('/proc/fast_octile_heuristic('))
        self.assertLess(PATHFINDING.index('/proc/fast_octile_heuristic('),
                        PATHFINDING.index('/proc/fastAstar('))

    def test_fast_astar_structure_and_contracts(self):
        heuristic_src = extract_proc(PATHFINDING, '/proc/fast_octile_heuristic(')
        self.assertIn('0.414', heuristic_src)
        self.assertIn('abs(a.x - b.x)', heuristic_src)
        self.assertIn('abs(a.y - b.y)', heuristic_src)

        fast_src = extract_proc(PATHFINDING, '/proc/fastAstar(')
        for required in (
            'start.z != goal.z',
            'open_turfs',
            'open_f',
            'open_pos',
            'passableCache',
            'checkTurfPassable(T)',
            'cardinal_bits',
            'kestrel_gaia && kestrel_gaia.enabled',
            'kestrel_gaia.path_score(current_score, step_scale, terrain_cost)',
            'reconstructPath(cameFrom, current)',
            'neighbors.Cut()',
        ):
            self.assertIn(required, fast_src)
        self.assertNotIn('getNeighbors(', fast_src)
        self.assertNotIn('openList', fast_src)

    def test_callers_switched_to_fast_astar(self):
        get_path_src = extract_proc(PATHFINDING, '/mob/living/simple_animal/proc/get_path(')
        self.assertIn('fastAstar(ta, tb, 1, max_nodes)', get_path_src)
        self.assertNotIn('cirrAstar(', get_path_src)

        for rel_path in (
            'code/modules/1713/extraction/bosses.dm',
            'code/modules/1713/extraction/city_zombies.dm',
            'code/modules/1713/extraction/npc_extraction.dm',
            'code/modules/1713/extraction/npcs.dm',
        ):
            text = read(rel_path)
            self.assertIn('fastAstar(', text, rel_path)
            self.assertNotIn('cirrAstar(', text, rel_path)

    def test_no_in_world_human_scans_in_owned_files(self):
        jobs = read('code/game/jobs/job_controller.dm')
        self.assertNotRegex(jobs, r'for\s*\(\s*var/mob/living/human/\w+\s+in\s+world\s*\)')
        self.assertEqual(jobs.count('for(var/mob/living/human/HM in human_mob_list)'), 3)
        self.assertEqual(jobs.count('!QDELETED(HM) && ishuman(HM)'), 3)

        mob = read('code/game/mob/mob.dm')
        self.assertNotRegex(mob, r'for\s*\(\s*var/mob/living/human/\w+\s+in\s+world\s*\)')
        self.assertIn('for (var/mob/living/human/O in human_mob_list)', mob)
        self.assertIn('O && !QDELETED(O) && ishuman(O)', mob)


class FastAstarAlgorithmTests(unittest.TestCase):
    @staticmethod
    def octile(a, b):
        dx = abs(a[0] - b[0])
        dy = abs(a[1] - b[1])
        return dx + 0.414 * dy if dx > dy else dy + 0.414 * dx

    @staticmethod
    def run_reference(width, height, blocked, start, goal, min_dist=1, maxtraverse=500):
        if start == goal or max(abs(start[0] - goal[0]), abs(start[1] - goal[1])) <= min_dist:
            return [start]
        closed = set()
        came_from = {}
        g_score = {start: 0.0}
        open_heap = [(FastAstarAlgorithmTests.octile(start, goal), 0, start)]
        in_open = {start}
        seq = 1
        traverse = 0
        while open_heap:
            _, _, cur = heapq.heappop(open_heap)
            if cur in closed:
                continue
            if max(abs(cur[0] - goal[0]), abs(cur[1] - goal[1])) <= min_dist:
                path = [cur]
                while path[-1] in came_from:
                    path.append(came_from[path[-1]])
                path.reverse()
                return path
            closed.add(cur)
            in_open.discard(cur)
            cx, cy = cur
            card_bits = 0
            neighbors = []
            for bit, dx, dy in ((1, 0, 1), (2, 0, -1), (4, 1, 0), (8, -1, 0)):
                nx, ny = cx + dx, cy + dy
                if 1 <= nx <= width and 1 <= ny <= height and (nx, ny) not in blocked:
                    card_bits |= bit
                    if (nx, ny) not in closed:
                        neighbors.append((nx, ny))
            for req, dx, dy in ((1 | 4, 1, 1), (1 | 8, -1, 1), (2 | 4, 1, -1), (2 | 8, -1, -1)):
                if (card_bits & req) == req:
                    nx, ny = cx + dx, cy + dy
                    if 1 <= nx <= width and 1 <= ny <= height and (nx, ny) not in blocked and (nx, ny) not in closed:
                        neighbors.append((nx, ny))
            for nb in neighbors:
                step = 1.0 if (nb[0] == cx or nb[1] == cy) else 1.414
                tentative = g_score[cur] + step
                if nb in in_open and tentative >= g_score[nb]:
                    continue
                came_from[nb] = cur
                g_score[nb] = tentative
                f = tentative + FastAstarAlgorithmTests.octile(nb, goal)
                heapq.heappush(open_heap, (f, seq, nb))
                seq += 1
                in_open.add(nb)
            traverse += 1
            if traverse > maxtraverse:
                return []
        return []

    def test_octile_heuristic_is_admissible_and_tighter_than_manhattan(self):
        for dx in range(0, 20):
            for dy in range(0, 20):
                h = self.octile((0, 0), (dx, dy))
                true_min = min(dx, dy) * 1.414 + abs(dx - dy)
                self.assertLessEqual(h, true_min + 1e-6)
                if dx > 0 and dy > 0:
                    self.assertLess(h, dx + dy)

    def test_corner_cutting_and_unreachable_cases(self):
        # Diagonal pinch at (10,11) and (11,10) blocks direct (10,10)->(11,11) step,
        # forcing a longer detour around the walls.
        pinch = {(10, 11), (11, 10)}
        path = self.run_reference(20, 20, pinch, (10, 10), (11, 11), min_dist=0)
        self.assertGreater(len(path), 2)
        for a, b in zip(path, path[1:]):
            self.assertFalse(a == (10, 10) and b == (11, 11))

        # Diagonal-only barrier around (11,11) is completely unreachable without corner-cutting.
        diag_box = {(10, 11), (11, 10), (12, 11), (11, 12)}
        self.assertEqual(self.run_reference(20, 20, diag_box, (10, 10), (11, 11), min_dist=0), [])

        # Enclosed box is unreachable.
        box = {(x, 5) for x in range(5, 10)} | {(x, 9) for x in range(5, 10)} | \
              {(5, y) for y in range(5, 10)} | {(9, y) for y in range(5, 10)}
        self.assertEqual(self.run_reference(20, 20, box, (2, 2), (7, 7), min_dist=0), [])


if __name__ == '__main__':
    unittest.main()
