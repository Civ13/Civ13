"""Lifts through storeys and crane storey reach: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build: a
lift riding a shaft left open through two loft storeys with its rider and car
floor, stopping only at landings, a floor over the shaft as its top, a rooftop
raised over the shaft, calls from a landing, and cranes hauling up from
storeys within their height with landing spots nearest first.

    python3 tests/storey_lifts/test_sources.py
    python3 tests/storey_lifts/run.py --byond-bin <dir with DreamMaker/DreamDaemon>
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


LIFTS = read('code/modules/multiz/lifts.dm')
STOREY_LIFTS = read('code/modules/multiz/storey_lifts.dm')
RIDES = read('code/modules/multiz/lift_rides.dm')
RIDING = read('code/modules/free_view/riding.dm')
HOISTS = read('code/modules/multiz/storey_hoists.dm')
LIFTING = read('code/modules/1713/lifting_machines.dm')
CRANES = read('code/modules/1713/power_cranes.dm')


class StoreyLiftsSources(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\lifts.dm'), dme.index('multiz\\storey_lifts.dm'))
        self.assertIn('multiz\\lift_rides.dm', dme)
        self.assertIn('free_view\\riding.dm', dme)

    def test_lift_hooks(self):
        self.assertEqual(LIFTS.count('storey_stops() // storey_lifts.dm'), 2)
        self.assertIn('storey_stop_choices(options, ride_choices)', LIFTS)
        self.assertIn('storey_travel(user, ride_choices[pick], TRUE)', LIFTS)
        self.assertIn('if (storey_call(user, P))', LIFTS)
        self.assertIn('if (storeys_replace_levels() && storey_retired_level(z))', LIFTS)

    def test_ride_rechecks_after_the_wait(self):
        travel = STOREY_LIFTS.split('/proc/storey_travel(', 1)[1].split('/proc/storey_finish_travel(', 1)[0]
        finish = STOREY_LIFTS.split('/proc/storey_finish_travel(', 1)[1].split('/proc/storey_lift_arrive(', 1)[0]
        self.assertLess(travel.index('do_after('), travel.index('return storey_finish_travel('))
        self.assertLess(finish.index('storey_load_refusal(carried)'), finish.index('storey_lift_arrive(s, carried)'))
        self.assertIn('!(s in storey_stops())', finish)

    def test_arrival_rolls_back(self):
        arrive = STOREY_LIFTS.split('/proc/storey_lift_arrive(', 1)[1].split('/proc/storey_stop_choices(', 1)[0]
        self.assertLess(arrive.index('storey_load_transfer(ordered, T, from, s)'), arrive.index('qdel(old)'))
        self.assertIn('if (fresh)\n\t\t\tqdel(fresh)', arrive)

    def test_ride_is_drawn_cheaply(self):
        # A few animates per part, only near players, never per step and never vis_contents.
        self.assertIn('if (storey_lift_glide_watched(get_turf(src)))', STOREY_LIFTS)
        for text in (STOREY_LIFTS, RIDES, RIDING):
            self.assertNotIn('vis_contents', text)
            self.assertNotIn('loop =', text)
            self.assertNotIn('addtimer(', text)
        slide = RIDES.split('/proc/slide(', 1)[1].split('\n///', 1)[0]
        self.assertEqual(slide.count('animate('), 2)
        self.assertEqual(RIDES.count('animate('), 2)
        travel = STOREY_LIFTS.split('/proc/storey_travel(', 1)[1].split('/proc/storey_finish_travel(', 1)[0]
        self.assertLess(travel.index('storey_glide_depart('), travel.index('do_after('))
        self.assertIn('storey_glide_back()', travel)

    def test_the_whole_ride_takes_as_long_as_the_drive_needs(self):
        travel = STOREY_LIFTS.split('/proc/storey_travel(', 1)[1].split('/proc/storey_finish_travel(', 1)[0]
        finish = STOREY_LIFTS.split('/proc/storey_finish_travel(', 1)[1].split('/proc/storey_lift_glide_watched(', 1)[0]
        self.assertIn('do_after(user, time - last,', travel)
        self.assertIn('storey_rests_at = world.time + lift_ride_last(time)', finish)
        self.assertIn('return moving || world.time < storey_rests_at', STOREY_LIFTS)
        # Nothing starts or loads a car that is still seen moving.
        self.assertNotRegex(LIFTS + STOREY_LIFTS, r'if \(moving\b')
        self.assertIn('return carries_heavy && !in_motion()', LIFTS)

    def test_every_way_out_of_a_ride_ends_its_drawing(self):
        finish = STOREY_LIFTS.split('/proc/storey_finish_travel(', 1)[1].split('/proc/storey_lift_glide_watched(', 1)[0]
        self.assertEqual(finish.count('return FALSE'), finish.count('storey_glide_back()\n'))
        # Being put on another floor takes a rider out of the ride, so it is noted before.
        self.assertLess(finish.index('rides[A] = lift_ride_of(A)'), finish.index('storey_lift_arrive(s, carried)'))
        self.assertLess(finish.index('storey_lift_arrive(s, carried)'), finish.index('storey_glide_settle('))
        self.assertIn('/obj/structure/lift_platform/Uncrossed(', STOREY_LIFTS)

    def test_the_tilted_view_draws_the_car(self):
        self.assertIn('/obj/structure/lift_platform = TILT_SHAPE_LIFT', read('code/modules/free_view/solid.dm'))
        core_tilt = read('core/core/modules/free_view/tilt.dm')
        civ_tilt = read('code/modules/free_view/tilt.dm')
        self.assertIn('fv_is_lift_car(floors["[s]"]) ? fv_lift_pieces(', core_tilt)
        self.assertIn('istype(A, /obj/structure/loft/lift_car)', civ_tilt)
        self.assertIn('return lift_pieces(A, seen, up, storey)', civ_tilt)
        # The flat map's own drift moves the pictures too, and is taken off again.
        rising = read('core/core/modules/free_view/rising.dm')
        self.assertEqual(rising.count('lag.len > 3'), 2)

    def test_the_view_shows_each_storey_a_rider_passes(self):
        core_tilt = read('core/core/modules/free_view/tilt.dm')
        look = core_tilt.split('/datum/free_view/proc/look_cut(', 1)[1].split('\n/', 1)[0]
        # What is hidden goes by the storey the view shows, so it is worked out last.
        self.assertIn('var/storey = fv_own_storey()', look)
        self.assertLess(look.index('hall_look('), look.index('fv_ride_passes()'))
        # The server has them on the storey they left: without this nothing on the way up would be sent to them.
        self.assertIn('storey_hide_level(lift_passes())', read('code/game/mob/living/life.dm'))
        self.assertIn('watched ? null : lift_passes()', read('code/modules/multiz/loft_storeys.dm'))

    def test_riders_leave_the_room_below_with_the_car(self):
        finish = STOREY_LIFTS.split('/proc/storey_finish_travel(', 1)[1].split('/proc/storey_lift_glide_watched(', 1)[0]
        self.assertLess(finish.index('storey_lift_arrive(s, carried)'), finish.index('M.storey_lift_hides()'))
        self.assertLess(finish.index('M.storey_lift_hides()'), finish.index('storey_glide_settle('))

    def test_a_figure_overhead_is_never_the_source_of_its_walker(self):
        refresh = read('code/modules/multiz/loft_storeys.dm').split('/obj/effect/loft_tread/proc/refresh(', 1)[1].split('\n/', 1)[0]
        self.assertLess(refresh.index('appearance = look'), refresh.index('render_target = "*loft-tread-'))

    def test_crane_storey_heights(self):
        self.assertIn('var/storey_levels = 1', LIFTING)
        self.assertIn('storey_levels = 2', LIFTING)
        self.assertIn('storey_levels = 3', CRANES)
        self.assertIn('storey_levels = TOWER_CRANE_STOREYS', CRANES)
        self.assertNotIn('lift_levels', HOISTS)
        self.assertEqual(LIFTING.count('storey_pick_landing('), 1)
        self.assertEqual(HOISTS.count('storey_pick_landing(H, load, landing, from)'), 1)


if __name__ == '__main__':
    unittest.main()
