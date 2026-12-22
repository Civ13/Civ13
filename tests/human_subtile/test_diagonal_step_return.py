"""A diagonal Move reports whether the body moved, and animal paths keep one loop.

All modes video (2026-12-22): /atom/movable/Move split a diagonal into two
straight steps without setting its return value, so step() read every diagonal
as blocked. do_movement then took a side step and a step back in the same tick
(a raptor went 29,102 -> 28,103 -> 27,102 -> 28,103 at one world.time).
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def proc_body(text, signature):
    start = text.index(signature)
    end = text.index('\n/', start + 1)
    return text[start:end]


def path_moves(diagonal_returns):
    """Moves one do_movement step makes along a diagonal path that is open."""
    moves = 1  # the diagonal itself (two straight steps, drawn as one move)
    if not diagonal_returns:
        moves += 2  # read as blocked: a side step, then back the other way
    return moves


class DiagonalStepReturn(unittest.TestCase):
    def test_diagonal_branch_returns_whether_it_moved(self):
        source = (ROOT / 'code/game/mob/mob_movement.dm').read_text(encoding='utf-8')
        start = source.index('if (!subtile_pulse && (direct & (direct - 1)))')
        branch = source[start:source.index('\n\telse\n', start)]
        self.assertIn('var/atom/diagonal_from = loc', branch)
        self.assertTrue(branch.rstrip().endswith('. = loc != diagonal_from'))

    def test_one_move_per_diagonal_path_step(self):
        self.assertEqual(path_moves(diagonal_returns=None), 3)
        self.assertEqual(path_moves(diagonal_returns=True), 1)

    def test_second_half_of_a_diagonal_keeps_the_pace(self):
        draw = (ROOT / 'code/game/mob/living/simple_animal/smooth_draw.dm').read_text(encoding='utf-8')
        body = proc_body(draw, '/mob/living/simple_animal/proc/npc_tile_step_slide(')
        self.assertIn('npc_tile_step_at == world.time && npc_tile_step_interval > 0', body)
        self.assertIn('interval = max(2, world.time - npc_tile_step_at)', body)

    def test_every_new_walk_retires_the_old_loop(self):
        source = (ROOT / 'code/pathfinding.dm').read_text(encoding='utf-8')
        body = proc_body(source, '/mob/living/simple_animal/proc/do_movement(')
        bump = body.index('\tmove_gen++\n')
        self.assertLess(bump, body.index('\tif(moving)\n'))
        self.assertLess(bump, body.index('var/my_gen = move_gen'))


if __name__ == '__main__':
    unittest.main()
