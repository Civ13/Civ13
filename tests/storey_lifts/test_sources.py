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
HOISTS = read('code/modules/multiz/storey_hoists.dm')
LIFTING = read('code/modules/1713/lifting_machines.dm')
CRANES = read('code/modules/1713/power_cranes.dm')


class StoreyLiftsSources(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\lifts.dm'), dme.index('multiz\\storey_lifts.dm'))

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
        # One animate per part on pixel_z, only near players, never per step and never vis_contents.
        self.assertIn('if (storey_lift_glide_watched(get_turf(src)))', STOREY_LIFTS)
        self.assertNotIn('vis_contents', STOREY_LIFTS)
        self.assertNotIn('loop =', STOREY_LIFTS)
        for call in STOREY_LIFTS.split('animate(')[1:]:
            self.assertTrue(call.split(',', 1)[1].lstrip().startswith('pixel_z ='), call[:60])
        travel = STOREY_LIFTS.split('/proc/storey_travel(', 1)[1].split('/proc/storey_finish_travel(', 1)[0]
        self.assertLess(travel.index('storey_glide_depart('), travel.index('do_after('))
        self.assertIn('storey_glide_settle(0)', travel)
        finish = STOREY_LIFTS.split('/proc/storey_finish_travel(', 1)[1].split('/proc/storey_lift_glide_watched(', 1)[0]
        self.assertLess(finish.index('storey_lift_arrive(s, carried)'), finish.index('storey_glide_settle(s > from ? 1 : -1'))
        self.assertEqual(finish.count('storey_glide_settle(0)'), 3)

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
