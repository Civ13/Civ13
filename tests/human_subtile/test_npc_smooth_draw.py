"""Animals draw their movement as slides (simple_animal/smooth_draw.dm).

Dream Seeker glides neither offset moves nor whole-tile steps (516.1693), so
watched animals hopped 8px per pulse at the tick rate and tile steps jumped a
whole tile. This checks the hooks and emulates the drawn track of a pulsed walk.
"""
import math
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
DRAW = (ROOT / 'code/game/mob/living/simple_animal/smooth_draw.dm').read_text(encoding='utf-8')
NPC = (ROOT / 'code/game/mob/living/simple_animal/subtile_movement.dm').read_text(encoding='utf-8')
MOVE = (ROOT / 'code/game/mob/mob_movement.dm').read_text(encoding='utf-8')
DEFINES = (ROOT / 'code/__defines/mobs.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
TICK = 0.4
FRAME = 0.1


def define(name):
    return float(re.search(r'#define %s (\S+)' % name, DEFINES).group(1))


def proc_body(source, name):
    start = source.index('/mob/living/simple_animal/proc/%s(' % name)
    end = source.find('\n/', start + 1)
    end = len(source) if end < 0 else end
    return source[start:end]


def drawn_track(ticks_per_step, pulse_px=8, steps=12):
    duration = ticks_per_step * TICK
    pulses_per_step = 32 // pulse_px
    spacing = duration * pulse_px / 32
    limit = define('NPC_SMOOTH_MAX')
    pulses = []
    for step in range(steps):
        start = step * duration
        pulses.append((math.ceil(start / TICK - 1e-9) * TICK, pulse_px))
        for i in range(2, pulses_per_step + 1):
            due = start + (i - 1) * duration / pulses_per_step
            pulses.append((math.ceil(due / TICK - 0.5) * TICK, pulse_px))
    real, anims = [], []
    x = 0
    s_start, s_time, s_from = None, 0, 0
    for t, dx in pulses:
        x += dx
        real.append((t, x))
        lag = 0
        if s_start is not None and s_time > 0:
            left = 1 - (t - s_start) / s_time
            if left > 0:
                lag = s_from * left
        lag -= dx
        if abs(lag) > limit:
            lag = -dx
        time = max(TICK, spacing) + TICK
        s_start, s_time, s_from = t, time, lag
        anims.append((t, lag, time))
    out = []
    f = 0.0
    while f < pulses[-1][0]:
        rx = max([px for (pt, px) in real if pt <= f] or [0])
        last = [a for a in anims if a[0] <= f]
        off = 0
        if last:
            a_start, a_from, a_time = last[-1]
            off = a_from * max(0, 1 - (f - a_start) / a_time)
        out.append(rx + off)
        f = round(f + FRAME, 6)
    return out


class NpcSmoothDraw(unittest.TestCase):
    def test_included_and_steps_not_drawn_by_the_engine(self):
        self.assertIn('#include "code\\game\\mob\\living\\simple_animal\\smooth_draw.dm"', DME)
        self.assertIn('animate_movement = NO_STEPS', DRAW)

    def test_slide_carries_lag_and_skips_players_and_mounts(self):
        body = proc_body(DRAW, 'npc_smooth_slide')
        self.assertIn('npc_smooth_from_x * left', body)
        self.assertIn('if (client ||', body)
        self.assertIn('ride && rider', body)
        self.assertIn('npc_smooth_pending_flags = own_step_animate_flags()', body)
        self.assertIn('human_tile_slides_pending[src] = TRUE', body)
        self.assertNotIn('ANIMATION_PARALLEL', body)
        self.assertNotIn('pixel_x', body)

    def test_craft_carry_is_not_a_step(self):
        # A built hull's own tile move carries her crew by forceMove; slid like a
        # step, they were drawn off her deck for a frame at each crossing.
        self.assertIn('if (craft_carrying())', proc_body(DRAW, 'npc_tile_step_moved'))
        human = (ROOT / 'code/game/mob/living/carbon/human/subtile_movement.dm').read_text(encoding='utf-8')
        start = human.index('/mob/living/human/proc/human_tile_moved(')
        body = human[start:human.find('\n/', start + 1)]
        self.assertLess(body.index('if (craft_carrying())'), body.index('human_tile_step_slide('))

    def test_crossing_draws_the_crew_back_over_one_tick(self):
        # Dream Seeker puts a NO_STEPS body on the new tile at once but eases its
        # step offset over the tick: the crew was drawn ahead of the deck.
        offset = (ROOT / 'code/modules/craft/vehicle_offset.dm').read_text(encoding='utf-8')
        start = offset.index('/datum/vehicle_offset/proc/advance(')
        body = offset[start:offset.find('\n/', start + 1)]
        self.assertLess(body.index('crossings++\n\t\t\t\tnext +='), body.index('carried_crossed(way)'))
        self.assertIn('L.animate_movement == NO_STEPS', offset)
        human = (ROOT / 'code/game/mob/living/carbon/human/subtile_movement.dm').read_text(encoding='utf-8')
        self.assertIn('pixel_w = round(lag_x - dx, 0.01)', human)
        self.assertIn('animate(pixel_w = 0, pixel_z = 0, time = H.human_tile_slide_pending_rest)', human)
        self.assertIn('/mob/living/simple_animal/vehicle_carry_crossed(dx, dy)', DRAW)

    def test_pulses_and_tile_steps_are_hooked(self):
        self.assertIn('actor.npc_smooth_pulse(actual_x, actual_y,', NPC)
        # Only a successful plain tile step, not a pulse, a diagonal pair or a teleport.
        self.assertIn('stepper.npc_tile_step_moved(A, from_step_x, from_step_y)', MOVE)
        moved = proc_body(DRAW, 'npc_tile_step_moved')
        self.assertIn('abs(dx) >= 64 || abs(dy) >= 64', moved)
        # Part of a tile is a pulse's; a wide body stands at minus its bounds' start (wide_bodies.dm).
        self.assertIn('(step_x && step_x != -bound_x) || (step_y && step_y != -bound_y)', moved)
        tile = proc_body(DRAW, 'npc_tile_step_slide')
        self.assertIn('NPC_SMOOTH_BUFFER * world.tick_lag', tile)

    def test_pulsed_walk_is_drawn_evenly(self):
        for ticks in (4, 6, 8, 10, 13, 16):
            track = drawn_track(ticks)
            steps = [b - a for a, b in zip(track[20:], track[21:])][:-20]
            pace = 32 / (ticks * TICK) * FRAME
            self.assertEqual(sum(1 for s in steps if s < 0.05), 0, ticks)
            self.assertTrue(all(s > -0.01 for s in steps), ticks)
            self.assertLess(max(steps), pace * 2.5, ticks)


if __name__ == '__main__':
    unittest.main()
