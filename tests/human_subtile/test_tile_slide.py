"""Clientless walkers (agents, NPC humans) draw each tile step as a slide.

The agent queue takes the next step when it wakes after next_action: rounded up
to the next 0.4 ds tick and sometimes later. A slide that ended exactly at the
step's time left the body standing still at each tile, then jumping on (all
modes video, master 8560972c). human_tile_step_slide carries the drawn lag into
the next step and runs a buffer longer. This emulates it against a jittered
step schedule and checks the drawn walk never stalls, steps back or jumps.
"""
import math
from pathlib import Path
import random
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
MODULE = (ROOT / 'code/game/mob/living/carbon/human/subtile_movement.dm').read_text(encoding='utf-8')
DEFINES = (ROOT / 'code/__defines/mobs.dm').read_text(encoding='utf-8')
TICK = 0.4
FRAME = 0.1


def define(name):
    return float(re.search(r'#define %s (\S+)' % name, DEFINES).group(1))


def proc_body(name):
    start = MODULE.index('/mob/living/human/proc/%s(' % name)
    end = MODULE.index('\n/', start + 1)
    return MODULE[start:end]


def drawn_track(step_delay, steps, carry, late_ticks=None, seed=1):
    rng = random.Random(seed)
    buffer = define('HUMAN_TILE_SLIDE_BUFFER') if carry else 0
    limit = define('HUMAN_TILE_SLIDE_MAX')
    t = 0.0
    x = 0
    anims = []  # (start, from, time)
    real = []
    s_start, s_time, s_from = None, 0, 0
    for i in range(steps):
        x += 32
        real.append((t, x))
        lag = 0
        if carry and s_start is not None and s_time > 0:
            left = 1 - (t - s_start) / s_time
            if left > 0:
                lag = s_from * left
        lag -= 32
        if abs(lag) > limit:
            lag = -32
        time = max(1, step_delay) + buffer * TICK
        s_start, s_time, s_from = t, time, lag
        anims.append((t, lag, time))
        # sleep(wait) wakes on the next tick at or after next_action.
        due = t + max(1, step_delay)
        t = math.ceil(due / TICK - 1e-9) * TICK
        extra = late_ticks(i) if late_ticks else rng.choice((0, 0, 0, 1))
        t += extra * TICK
    out = []
    f = 0.0
    end = real[-1][0]
    while f < end:
        rx = max([px for (pt, px) in real if pt <= f] or [0])
        last = [a for a in anims if a[0] <= f]
        off = 0
        if last:
            a_start, a_from, a_time = last[-1]
            off = a_from * max(0, 1 - (f - a_start) / a_time)
        out.append(rx + off)
        f = round(f + FRAME, 6)
    return out


def frame_steps(track, skip=20):
    return [b - a for a, b in zip(track[skip:], track[skip + 1:])]


class TileSlideContracts(unittest.TestCase):
    def test_slide_carries_drawn_lag(self):
        body = proc_body('human_tile_step_slide')
        self.assertIn('-human_tile_slide_dx * left', body)
        self.assertIn('HUMAN_TILE_SLIDE_BUFFER * world.tick_lag', body)
        self.assertIn('HUMAN_TILE_SLIDE_MAX', body)
        # The following camera's per-tick redraw reads the carried slide.
        self.assertIn('human_tile_slide_dx = -lag_x', body)
        self.assertLess(body.index('human_tile_slide_dx = -lag_x'), body.index('human_tile_follow_resync()'))
        self.assertIn('pixel_w = round(lag_x, 0.01)', body)
        self.assertNotIn('ANIMATION_PARALLEL', body)

    def test_carried_lag_uses_real_time_through_a_long_tick(self):
        # world.time stands still through a long server tick while the client
        # keeps animating; reading world.time alone drew walkers back behind a
        # spot they had already reached (all modes video, a tree falling).
        helper = MODULE[MODULE.index('/proc/slide_elapsed('):]
        helper = helper[:helper.index('\n/', 1)]
        self.assertIn('world.timeofday - start_tod', helper)
        self.assertIn('max(., real - 1)', helper)
        for name, start in (('human_tile_step_slide', 'human_tile_slide_start'),
                            ('human_subtile_smooth_pulse', 'human_subtile_smooth_start')):
            body = proc_body(name)
            self.assertIn('slide_elapsed(%s, %s_tod)' % (start, start), body)
            self.assertIn('%s_tod = world.timeofday' % start, body)
        draw = (ROOT / 'code/game/mob/living/simple_animal/smooth_draw.dm').read_text(encoding='utf-8')
        self.assertIn('slide_elapsed(npc_smooth_start, npc_smooth_start_tod)', draw)
        self.assertIn('npc_smooth_start_tod = world.timeofday', draw)

    def test_water_line_slide_does_not_cut_the_step_slide(self):
        water = (ROOT / 'code/game/mob/living/carbon/human/water_line_slide.dm').read_text(encoding='utf-8')
        self.assertIn('animate(filters[filters.len], y = water_slide_to, time = left, flags = ANIMATION_PARALLEL)', water)
        # Wading in or out redraws the body part way through a step: the slide restarts from where it got to.
        self.assertIn('human_tile_slide_redraw()', water[water.index('/mob/living/human/proc/water_line_slide_end('):])
        icons = (ROOT / 'code/game/mob/living/carbon/human/update_icons.dm').read_text(encoding='utf-8')
        refresh = icons[icons.index('/mob/living/human/proc/life_water_refresh()'):]
        refresh = refresh[:refresh.index('#undef')]
        self.assertLess(refresh.index('update_fire(1)'), refresh.index('human_tile_slide_redraw()'))
        redraw = proc_body('human_tile_slide_redraw')
        self.assertIn('slide_elapsed(human_tile_slide_start, human_tile_slide_start_tod)', redraw)
        self.assertIn('human_tile_slide_queue(left_time)', redraw)
        self.assertIn('if (client ||', redraw)
        # Inside Move() the body is already on the next tile while the last step's slide
        # is still stored: redrawing that slide there drew the body a tile ahead.
        self.assertIn('if (loc != human_tile_slide_turf)', redraw)
        self.assertLess(redraw.index('if (loc != human_tile_slide_turf)'), redraw.index('human_tile_slide_queue('))
        # A KEEP_TOGETHER body is drawn without its pixel_w slide: walkers get no water line slide.
        can_slide = water[water.index('/mob/living/human/proc/water_line_can_slide('):]
        can_slide = can_slide[:can_slide.index('\n/', 1)]
        self.assertIn('if (!client && human_tile_slide_owned)', can_slide)
        step = proc_body('human_tile_step_slide')
        self.assertIn('human_tile_slide_turf = loc', step)
        self.assertIn('human_tile_slide_turf = null', proc_body('human_tile_slide_release'))

    def test_steps_not_walked_slide_too(self):
        # A dodge (matt_combat.dm do_dodge, a plain step()) on a clientless body
        # jumped a whole tile: every real one-tile step of such a body now slides.
        moved = proc_body('human_tile_moved')
        self.assertIn('human_tile_walking_step', moved)
        self.assertIn('var/time = HUMAN_TILE_PUSH_SLIDE', moved)
        self.assertIn('human_tile_step_slide((x - old_loc.x) * 32, (y - old_loc.y) * 32, time)', moved)
        human = (ROOT / 'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')
        body = human[human.index('/mob/living/human/Move()'):]
        body = body[:body.index('\n/', 1)]
        self.assertIn('human_tile_moved(old_location)', body)
        walk = (ROOT / 'code/modules/agent_control/agent_movement.dm').read_text(encoding='utf-8')
        self.assertLess(walk.index('H.human_tile_walking_step = TRUE'), walk.index('M.Move(n, d)'))
        self.assertLess(walk.index('M.Move(n, d)'), walk.index('H.human_tile_walking_step = FALSE'))

    def test_walkers_drag_and_ride(self):
        # A clientless walker let go of what it pulled on its first step, and
        # its mount wandered off without it (all modes video).
        living = (ROOT / 'code/game/mob/living/living.dm').read_text(encoding='utf-8')
        self.assertIn('bounds_dist(src, pulling) < 32)) && ((client && client.moving) || pull_step_moving())', living)
        self.assertIn('return human_tile_walking_step', MODULE)
        walk = (ROOT / 'code/modules/agent_control/agent_movement.dm').read_text(encoding='utf-8')
        self.assertIn('H.human_tile_walk_time = max(1, step_delay)', walk)
        self.assertNotIn('!H.client && !H.riding && get_dist(old, M) == 1', walk)
        self.assertIn('human_tile_slide_mount(round(lag_x, 0.01), round(lag_y, 0.01), time)', proc_body('human_tile_step_slide'))
        self.assertIn('human_tile_slide_mount(lag_x, lag_y, left_time)', proc_body('human_tile_slide_redraw'))
        self.assertNotIn('mount.pixel_w = pixel_w', proc_body('human_tile_slide_mount'))
        # Dragged things slide at the walker's pace with carried lag; animals stand their own hook down.
        drag = proc_body('human_tile_drag_slide')
        self.assertIn('dragged.animate_movement = NO_STEPS', drag)
        self.assertIn('animal.npc_smooth_slide(dx, dy, time)', drag)
        self.assertIn('slide_elapsed(human_tile_drag_start, human_tile_drag_start_tod)', drag)
        self.assertIn('H.human_tile_drag_slide(dragged, dragged_from, step_delay)', walk)
        animals = (ROOT / 'code/game/mob/living/simple_animal/smooth_draw.dm').read_text(encoding='utf-8')
        self.assertIn('if (istype(puller) && puller.human_tile_walking_step)', animals)
        self.assertIn('puller.human_tile_walk_time', proc_body('human_tile_moved'))
        ai = (ROOT / 'code/game/mob/living/simple_animal/simple_ai.dm').read_text(encoding='utf-8')
        handle = ai[ai.index('/mob/living/simple_animal/proc/handle_ai()'):]
        self.assertLess(handle.index('if (ride && rider && rider.riding_mob == src)'), handle.index('turns_since_move++'))

    def test_hit_and_lunge_do_not_cut_the_step_slide(self):
        # A plain animate replaces the walker's pixel_w slide: a fighter striking
        # mid-step or after a dodge was drawn a tile ahead (all modes video).
        anims = (ROOT / 'code/game/mob/animations.dm').read_text(encoding='utf-8')
        self.assertIn('animate(src, pixel_x = pixel_x + pixel_x_diff, pixel_y = pixel_y + pixel_y_diff, time = 2, flags = ANIMATION_PARALLEL)', anims)
        living = (ROOT / 'code/game/mob/living/living.dm').read_text(encoding='utf-8')
        shake = living[living.index('/atom/movable/proc/receive_damage('):]
        shake = shake[:shake.index('\n/', 1)]
        self.assertIn('flags = ANIMATION_PARALLEL', shake)

    def test_pushes_slide_like_steps(self):
        # A spear push used forceMove, which skips Move: the fighter was drawn on
        # the tile behind at once (all modes video trace, 2026-12-22).
        misc = (ROOT / 'code/game/objects/items/weapons/material/misc.dm').read_text(encoding='utf-8')
        self.assertNotIn('TARGETMOB.forceMove(behind)', misc)
        self.assertEqual(misc.count('TARGETMOB.knockback_to(behind)'), 3)
        defense = (ROOT / 'code/game/mob/living/carbon/human/human_defense.dm').read_text(encoding='utf-8')
        self.assertIn('knockback_to(behind)', defense)
        living = (ROOT / 'code/game/mob/living/living.dm').read_text(encoding='utf-8')
        self.assertIn('knockback_drawn(old_loc)', living)
        slide = (ROOT / 'code/game/mob/living/carbon/human/subtile_movement.dm').read_text(encoding='utf-8')
        self.assertIn('/mob/living/human/knockback_drawn(atom/old_loc)\n\thuman_tile_moved(old_loc)', slide)
        swap = living[living.index('/mob/living/proc/swap_exact_positions('):]
        swap = swap[:swap.index('\n/', 1)]
        self.assertIn('knockback_drawn(my_loc)', swap)
        self.assertIn('tmob.knockback_drawn(their_loc)', swap)
        trench = (ROOT / 'code/modules/1713/trench.dm').read_text(encoding='utf-8')
        self.assertIn('L.knockback_drawn(old_loc)', trench)
        # Move and knockback_drawn can both report one forced step: slide it once.
        self.assertIn('if (human_tile_slide_turf == loc && human_tile_slide_start == world.time)\n\t\treturn', slide)
        icons_src = (ROOT / 'code/game/mob/living/carbon/human/update_icons.dm').read_text(encoding='utf-8')
        full = icons_src[icons_src.index('/mob/living/human/update_icons()'):]
        full = full[:full.index('\n/', 1)]
        self.assertIn('human_tile_slide_redraw()', full)
        # A heavy thrown spear staggers the target one tile with throw_at(range 1).
        self.assertIn('riding || (throwing && range > 1))', slide)

    def test_shoved_objects_slide(self):
        # A loose crate that was walked into, rammed or hit by a throw hopped a
        # whole tile in one frame (all modes video, 2026-12-22).
        slide = (ROOT / 'code/game/mob/living/carbon/human/subtile_movement.dm').read_text(encoding='utf-8')
        shove = slide[slide.index('/proc/shove_step('):]
        shove = shove[:shove.index('\n/', 1)]
        self.assertIn('. = step(AM, direction)', shove)
        self.assertIn('by.human_tile_drag_slide(AM, from, HUMAN_TILE_PUSH_SLIDE)', shove)
        self.assertIn('tile_slide_draw(AM, ', shove)
        for path, call in (
            ('code/game/mob/living/living.dm', 'shove_step(AM, t, src)'),
            ('code/game/mob/living/carbon/human/sprint.dm', 'if (shove_step(O, dir, src))'),
            ('code/game/atoms_movable.dm', 'shove_step(O, last_move)'),
            ('code/game/objects/structures/window.dm', 'shove_step(src, get_dir(AM, src))'),
        ):
            self.assertIn(call, (ROOT / path).read_text(encoding='utf-8'), path)

    def test_one_slide_per_tick(self):
        # Two animate() calls on one body in a tick: Dream Seeker drew the first
        # slide's start on the last tile (Sekigahara trace, 2026-12-22).
        slide = (ROOT / 'code/game/mob/living/carbon/human/subtile_movement.dm').read_text(encoding='utf-8')
        self.assertIn('human_tile_slide_queue(time)\n\thuman_tile_slide_mount(', slide)
        flush = slide[slide.index('/proc/human_tile_slides_flush('):]
        flush = flush[:flush.index('\n/', 1)]
        self.assertIn('animate(H, pixel_w = 0, pixel_z = 0, time = H.human_tile_slide_pending_time, flags = H.human_tile_slide_pending_flags)', flush)
        self.assertIn('/world/Tick()\n\thuman_tile_slides_flush()', slide)
        # A lunge in the same tick is drawn after the slide; a lag a little over
        # the limit is capped, not dropped (Sekigahara trace).
        self.assertIn('H.attack_lunge_draw(H.human_tile_lunge_x, H.human_tile_lunge_y)', flush)
        self.assertIn('lag_x = clamp(lag_x, -HUMAN_TILE_SLIDE_MAX, HUMAN_TILE_SLIDE_MAX)', slide)

    def test_a_dance_step_is_slid_once(self):
        # A dancer's step is drawn by stride() alone: Move() sliding it as well
        # drew every step from two tiles back.
        moves = (ROOT / 'code/game/mob/living/carbon/human/dance_moves.dm').read_text(encoding='utf-8')
        stride = moves[moves.index('/obj/effect/dance_rig/proc/stride('):]
        stride = stride[:stride.index('\n/', 1)]
        step = stride.index('\tstep(dancer')
        self.assertLess(stride.index('dancer.human_tile_walking_step = TRUE'), step)
        self.assertLess(step, stride.index('dancer.human_tile_walking_step = FALSE'))
        self.assertLess(stride.index('dancer.human_tile_walking_step = FALSE'), stride.index('human_tile_step_slide('))
        dancing = (ROOT / 'code/game/mob/living/carbon/human/dancing.dm').read_text(encoding='utf-8')
        perform = dancing[dancing.index('/obj/effect/dance_rig/proc/dance_on('):]
        self.assertLess(perform.index('dancer.human_tile_slide_claim()'), perform.index('perform(dance_routine()'))

    def test_old_slide_stalls_between_steps(self):
        steps = frame_steps(drawn_track(2.3, 30, carry=False))
        self.assertGreater(sum(1 for s in steps if s < 0.05), 5)

    def test_walk_is_drawn_without_stalls_or_back_steps(self):
        for delay in (1.0, 1.7, 2.3, 3.2, 4.5, 6.0):
            for seed in range(4):
                steps = frame_steps(drawn_track(delay, 40, carry=True, seed=seed))[:-40]
                pace = 32 / delay * FRAME
                self.assertEqual(sum(1 for s in steps if s < 0.05), 0, (delay, seed))
                self.assertTrue(all(s > -0.01 for s in steps), (delay, seed))
                self.assertLess(max(steps), pace * 2.5, (delay, seed))

    def test_one_late_step_has_no_catch_up_jump(self):
        # A step three ticks late (busy server): the body slows, never jumps.
        track = drawn_track(2.3, 30, carry=True, late_ticks=lambda i: 3 if i == 12 else 0)
        steps = frame_steps(track)[:-40]
        pace = 32 / 2.3 * FRAME
        self.assertTrue(all(s > -0.01 for s in steps))
        self.assertLess(max(steps), pace * 2.5)


if __name__ == '__main__':
    unittest.main()
