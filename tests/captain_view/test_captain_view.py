"""Captain's view: the helmsman of a boat or ship at her top speed on open water
gets a wider view that opens a stage at a time and closes when she slows, nears
land or the captain leaves the helm.

Offline checks on code/modules/naval/captain_view.dm. The stage test mirrors
captain_view_at() and checks every stage of both default views.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/modules/naval/captain_view.dm').read_text(encoding='utf-8')
FLIGHT = (ROOT / 'code/modules/1713/machinery/modular_vehicles/aircraft/flight_view.dm').read_text(encoding='utf-8')
CLIMB = (ROOT / 'code/game/objects/structures/climb_view.dm').read_text(encoding='utf-8')
GAME = (ROOT / 'code/__defines/__game.dm').read_text(encoding='utf-8')


def define(name, text=SOURCE):
    return int(re.search(rf'#define {name} (\d+)', text)[1])


def view_define(name):
    w, h = re.search(rf'#define {name} "(\d+)x(\d+)"', GAME).groups()
    return int(w), int(h)


def captain_view_at(base, n):
    """Mirror of captain_view_at(): rows grow per stage, columns keep the shape."""
    cols, rows = base
    if n <= 0:
        return base
    new_rows = rows + n * define('CAPTAIN_VIEW_STAGE_ROWS')
    new_cols = round(cols * new_rows / rows)
    if new_cols % 2 == 0:
        new_cols += 1
    return new_cols, new_rows


class Stages(unittest.TestCase):
    def test_every_stage_is_odd_growing_and_inside_the_los_limit(self):
        stages = define('CAPTAIN_VIEW_STAGES')
        for name in ('WORLD_VIEW', 'SQUARE_VIEW'):
            base = view_define(name)
            last = base
            for n in range(1, stages + 1):
                cols, rows = captain_view_at(base, n)
                self.assertEqual(cols % 2, 1, (name, n))
                self.assertEqual(rows % 2, 1, (name, n))
                self.assertGreater(rows, last[1])
                self.assertGreaterEqual(cols, last[0])
                # los_context.viewport() admits views up to 63 cells a side.
                self.assertLessEqual(max(cols, rows), 63)
                # Keeps the default view's shape so the map pane needs no refit.
                self.assertAlmostEqual(cols / rows, base[0] / base[1], delta=0.12)
                last = (cols, rows)

    def test_widest_widescreen_view(self):
        self.assertEqual(captain_view_at(view_define('WORLD_VIEW'), define('CAPTAIN_VIEW_STAGES')), (35, 25))

    def test_python_round_matches_byond_round_for_these_sizes(self):
        # BYOND round() rounds halves up; no stage lands on a half here.
        for name in ('WORLD_VIEW', 'SQUARE_VIEW'):
            cols, rows = view_define(name)
            for n in range(1, define('CAPTAIN_VIEW_STAGES') + 1):
                r = rows + n * define('CAPTAIN_VIEW_STAGE_ROWS')
                self.assertNotAlmostEqual((cols * r / rows) % 1, 0.5)


class Wiring(unittest.TestCase):
    def test_included_once(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\naval\\captain_view.dm"'), 1)

    def test_defines_are_file_local(self):
        for name in re.findall(r'#define (\w+)', SOURCE):
            self.assertIn(f'#undef {name}', SOURCE)

    def test_runs_on_a_loop_from_startup(self):
        self.assertIn('/hook/startup/proc/captain_view_start()', SOURCE)
        self.assertIn('TIMER_LOOP', SOURCE)

    def test_players_can_turn_it_off(self):
        self.assertIn('/datum/client_preference/captain_view', SOURCE)
        self.assertIn('is_preference_enabled(/datum/client_preference/captain_view)', SOURCE)

    def test_only_widens_from_the_default_view_and_yields_to_other_zoom(self):
        update = SOURCE[SOURCE.index('/client/proc/captain_view_update()'):SOURCE.index('/client/proc/captain_view_wanted()')]
        self.assertIn('view != captain_view_set', update)
        self.assertIn('view == base && !pixel_x && !pixel_y', update)
        self.assertIn('apply_hud_layout()', update)
        # Closes faster than it opens.
        self.assertGreater(define('CAPTAIN_VIEW_CLOSE_STEP'), 1)

    def test_steering_needs_top_speed(self):
        craft = SOURCE[SOURCE.index('/mob/living/human/proc/captain_view_craft()'):SOURCE.index('/proc/captain_view_open_water(')]
        self.assertIn('C.speed >= C.max_speed()', craft)
        self.assertIn('V.speed >= V.max_speed', craft)
        self.assertIn('A.currentspeed >= A.speeds', craft)
        self.assertIn('B.axis.currentspeed >= B.axis.speeds', craft)
        self.assertIn('!C.anchored', craft)
        self.assertIn('ledger?.dived', craft)
        self.assertIn('if (length(crafts))', craft)
        self.assertIn('if (length(naval_vessels))', craft)
        self.assertIn('range(1, src)', craft)

    def test_open_water_excludes_shore_and_seabed(self):
        water = SOURCE[SOURCE.index('/proc/captain_view_open_water('):]
        self.assertIn('/turf/floor/beach/water/deep)', water)
        self.assertIn('!istype(S, /turf/floor/beach/water/deep/saltwater/underwater)', water)
        self.assertIn('C.body.carries(S)', water)
        self.assertLess(define('CAPTAIN_VIEW_SEA_NEAR'), define('CAPTAIN_VIEW_SEA_FAR'))

    def test_never_puts_a_turf_in_vis_contents(self):
        self.assertNotIn('vis_contents', SOURCE)


class FlightView(unittest.TestCase):
    """Everyone aloft gets a wider view through the captain view's stages."""

    def test_included_once(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\machinery\\modular_vehicles\\aircraft\\flight_view.dm"'), 1)

    def test_defines_are_file_local(self):
        for name in re.findall(r'#define (\w+)', FLIGHT):
            self.assertIn(f'#undef {name}', FLIGHT)

    def test_stages_fit_the_captain_view(self):
        low = define('FLIGHT_VIEW_STAGES_LOW', FLIGHT)
        high = define('FLIGHT_VIEW_STAGES_HIGH', FLIGHT)
        self.assertLess(0, low)
        self.assertLess(low, high)
        self.assertLessEqual(high, define('CAPTAIN_VIEW_STAGES'))
        self.assertIn('. = mob.flight_view_stages()', SOURCE)
        self.assertIn('return clamp(., 0, CAPTAIN_VIEW_STAGES)', SOURCE)

    def test_target_uses_the_helm_first_then_flight(self):
        target = SOURCE[SOURCE.index('/client/proc/captain_view_target()'):SOURCE.index('/client/proc/captain_view_wanted()')]
        self.assertLess(target.index('captain_view_wanted()'), target.index('flight_view_stages()'))
        self.assertIn('is_preference_enabled(/datum/client_preference/flight_view)', target)
        self.assertIn('eye != mob', target)
        self.assertIn('target = captain_view_target()', SOURCE)
        # Stepping down from the cruise view to the low one stops at the low one.
        self.assertIn('max(target, captain_view_stage - CAPTAIN_VIEW_CLOSE_STEP)', SOURCE)

    def test_who_counts_as_flying(self):
        self.assertIn('/datum/client_preference/flight_view', FLIGHT)
        self.assertIn('/mob/proc/flight_view_stages()', FLIGHT)
        human = FLIGHT[FLIGHT.index('/mob/living/human/flight_view_stages()'):]
        self.assertIn('A.airborne()', human)
        self.assertIn('A.flight_state == AIRCRAFT_CRUISE', human)
        self.assertIn('C.ground_z()', human)
        self.assertIn('P.aloft && P.driver == src', human)
        self.assertIn('heteromorph_flying && !stat', FLIGHT)

    def test_never_puts_a_turf_in_vis_contents(self):
        self.assertNotIn('vis_contents', FLIGHT)


class ClimbView(unittest.TestCase):
    """Climbers up a tree, a mast or in a crow's nest see further."""

    def test_included_once(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\game\\objects\\structures\\climb_view.dm"'), 1)

    def test_defines_are_file_local(self):
        for name in re.findall(r'#define (\w+)', CLIMB):
            self.assertIn(f'#undef {name}', CLIMB)

    def test_stages_grow_with_height_and_fit_the_captain_view(self):
        tree = define('CLIMB_VIEW_STAGES_TREE', CLIMB)
        mast = define('CLIMB_VIEW_STAGES_MAST', CLIMB)
        nest = define('CLIMB_VIEW_STAGES_NEST', CLIMB)
        self.assertLess(0, tree)
        self.assertLess(tree, mast)
        self.assertLess(mast, nest)
        self.assertLessEqual(nest, define('CAPTAIN_VIEW_STAGES'))

    def test_target_asks_climbing_with_its_own_preference(self):
        target = SOURCE[SOURCE.index('/client/proc/captain_view_target()'):SOURCE.index('/client/proc/captain_view_wanted()')]
        self.assertIn('is_preference_enabled(/datum/client_preference/climb_view)', target)
        self.assertIn('max(., mob.climb_view_stages())', target)
        self.assertLess(target.index('captain_view_wanted()'), target.index('climb_view_stages()'))
        self.assertIn('/datum/client_preference/climb_view', CLIMB)

    def test_who_counts_as_up_high(self):
        self.assertIn('/mob/proc/climb_view_stages()', CLIMB)
        human = CLIMB[CLIMB.index('/mob/living/human/climb_view_stages()'):]
        self.assertIn('climbed_tree.loc != loc', human)
        self.assertIn('/obj/structure/vehicleparts/movement/sail/M = climbed_tree', human)
        self.assertIn('M.crows_nest ? CLIMB_VIEW_STAGES_NEST : CLIMB_VIEW_STAGES_MAST', human)
        self.assertIn('return CLIMB_VIEW_STAGES_TREE', human)
        self.assertIn('locate(/obj/covers/repairedfloor/crows_nest) in T', human)

    def test_never_puts_a_turf_in_vis_contents(self):
        self.assertNotIn('vis_contents', CLIMB)


if __name__ == '__main__':
    unittest.main()
