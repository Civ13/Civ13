"""Vehicle offsets: offline seam checks.

The native probe (probe.dm, run.py) drives a crate, a motorcycle with its
rider, a frame car and a carriage by pixels in a real build and times the
pixel writes of a pulse. These checks keep the rules the probe relies on.
"""
import importlib.util
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
CORE = (ROOT / 'code/modules/craft/vehicle_offset.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
PROBE = (ROOT / 'tests/vehicle_offset/probe.dm').read_text(encoding='utf-8')
RIDE = (ROOT / 'code/modules/craft/vehicle_offset_ride.dm').read_text(encoding='utf-8')
FRAME = (ROOT / 'code/modules/craft/vehicle_offset_frame.dm').read_text(encoding='utf-8')


SPEC = importlib.util.spec_from_file_location(
    'vehicle_offset_source_adapter', ROOT / 'tests/save_movement/source_adapter.py',
)
ADAPTER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ADAPTER)


class DrawAtom:
    def __init__(self, x, y, sx, sy, rider=False):
        self.x, self.y = x, y
        self._step_x, self._step_y = sx, sy
        self.rider = rider
        self.writes = []
        self.drawn = []

    @property
    def step_x(self):
        return self._step_x

    @step_x.setter
    def step_x(self, value):
        self.writes.append(('x', value))
        self._step_x = value

    @property
    def step_y(self):
        return self._step_y

    @step_y.setter
    def step_y(self, value):
        self.writes.append(('y', value))
        self._step_y = value

    def vehicle_offset_drawn(self):
        self.drawn.append((self.step_x, self.step_y))


def proc(text, name):
    start = text.index(name)
    end = re.search(r'\n(?=/|#define|#undef|\Z)', text[start + 1:])
    return text[start:start + 1 + end.start()] if end else text[start:]


class VehicleOffsetSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\craft\\vehicle_offset.dm"', DME)

    def test_half_tile_wrap(self):
        advance = proc(CORE, '/datum/vehicle_offset/proc/advance(')
        self.assertIn('next >= VEHICLE_OFFSET_HALF || next < -VEHICLE_OFFSET_HALF', advance)
        self.assertIn('var/stepped = commit(way)', advance)
        # A check or tile step that squared the vehicle (a crash, a change of level) ends the pulse.
        self.assertEqual(advance.count('if (snaps != serial)'), 2)
        self.assertIn('snaps++', proc(CORE, '/datum/vehicle_offset/proc/snap('))
        self.assertIn('if (!can_cover(way))', advance)

    def test_wheelchair_transfer_counts_as_carried_for_floor_footsteps(self):
        chair = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/wheelchair.dm').read_text(encoding='utf-8')
        floor = (ROOT / 'code/game/turfs/turf.dm').read_text(encoding='utf-8')
        self.assertIn('/mob/living/var/tmp/obj/structure/bed/chair/wheelchair/wheelchair_carrying', chair)
        carry = proc(RIDE, '/mob/living/human/proc/carried_by_vehicle()')
        self.assertIn('if (buckled || wheelchair_carrying || driver || driver_vehicle)', carry)
        walk_sound = floor.index('playsound(src, footstepsound')
        self.assertLess(floor.index('!H.carried_by_vehicle()'), walk_sound)
        drive = proc(chair, '/obj/structure/bed/chair/wheelchair/relaymove(')
        move = proc(chair, '/obj/structure/bed/chair/wheelchair/Move()')
        self.assertIn('move_wheelchair_rider(buckled_mob, direction)', drive)
        self.assertIn('move_wheelchair_rider(occupant)', move)
        self.assertIn("'sound/effects/rollermove.ogg'", move)
        transfer = proc(chair, '/obj/structure/bed/chair/wheelchair/proc/move_wheelchair_rider(')
        self.assertLess(transfer.index('occupant.wheelchair_carrying = src'), transfer.index('SET_LAZY_ON(occupant, buckled, null)'))
        self.assertLess(transfer.index('SET_LAZY_ON(occupant, buckled, null)'), transfer.index('step(occupant, direction)'))
        self.assertIn('catch (var/exception/E)\n\t\tfinish_wheelchair_rider_move(occupant)\n\t\tthrow E', transfer)
        self.assertTrue(transfer.rstrip().endswith('finish_wheelchair_rider_move(occupant)'))
        finish = proc(chair, '/obj/structure/bed/chair/wheelchair/proc/finish_wheelchair_rider_move(')
        self.assertIn('occupant.wheelchair_carrying = null', finish)
        self.assertIn('if (!QDELETED(src) && buckled_mob == occupant && !occupant.buckled)', finish)

    def test_pulses_write_directly(self):
        # Pixel pulses never call Move(); only the tile step moves things between turfs.
        draw = proc(CORE, '/datum/vehicle_offset/proc/draw(')
        self.assertIn('draw_one(A)', draw)
        writer = proc(CORE, '/datum/vehicle_offset/proc/draw_one(')
        self.assertIn('A.step_x = ox + own[1]', writer)
        self.assertNotIn('Move(', writer)
        self.assertNotIn('Move(', draw)
        self.assertNotIn('spawn(', CORE)
        self.assertNotIn('sleep(', CORE)

    def test_small_boats_only_write_changed_step_axes(self):
        draw = ADAPTER.project(
            CORE, '/datum/vehicle_offset/proc/draw_one', 'A, carried, ox, oy, write_changed_steps_only',
            {'ismob': lambda atom: atom.rider, 'VEHICLE_OFFSET_TILE': 32},
        )
        self.assertIn('var/write_changed_steps_only = FALSE', CORE)
        self.assertIn('/datum/vehicle_offset/single/small_boat\n\twrite_changed_steps_only = TRUE', CORE)
        self.assertEqual(CORE.count('write_changed_steps_only = TRUE'), 1)
        for kind in ('boat', 'raft'):
            block = proc(RIDE, f'/obj/structure/vehicle/{kind}\n')
            self.assertIn('offset_mover_type = /datum/vehicle_offset/single/small_boat', block)
        self.assertEqual(RIDE.count('offset_mover_type = /datum/vehicle_offset/single/small_boat'), 2)

        for optimized in (False, True):
            hull = DrawAtom(4, 9, 0, 0)
            rider = DrawAtom(4, 9, 2, -1, rider=True)
            cargo = DrawAtom(4, 9, -2, 1)
            carried = {hull: {1: 0, 2: 0}, rider: {1: 2, 2: -1}, cargo: {1: -2, 2: 1}}
            cases = (
                (0, 0, 4, 9, ''), (4, 0, 4, 9, 'x'), (4, 3, 4, 9, 'y'),
                (15, 0, 4, 9, 'xy'), (-16, 0, 5, 9, 'x'),
            )
            for ox, oy, x, y, axes in cases:
                with self.subTest(optimized=optimized, ox=ox, oy=oy):
                    for atom in carried:
                        atom.x, atom.y = x, y
                        atom.writes.clear()
                        draw(atom, carried, ox, oy, optimized)
                        own = carried[atom]
                        self.assertEqual((atom.step_x, atom.step_y), (ox + own[1], oy + own[2]))
                        self.assertEqual((own[3], own[4]), (x * 32 + atom.step_x, y * 32 + atom.step_y))
                        self.assertEqual(''.join(axis for axis, _ in atom.writes), axes if optimized else 'xy')
            # A separately displaced rider still gets corrected when hull offsets do not change.
            rider.step_y = 3
            rider.writes.clear()
            draw(rider, carried, -16, 0, optimized)
            self.assertEqual(rider.writes, [('y', -1)] if optimized else [('x', -14), ('y', -1)])
            self.assertEqual(rider.drawn, [(2, -1), (6, -1), (6, 2), (17, -1), (-14, -1), (-14, -1)])

    def test_nothing_saved(self):
        # A datum, never a var on a saved atom: saves keep tiles only.
        self.assertIn('/proc/vehicle_offset_snap_all()', CORE)
        self.assertNotIn('persistence', CORE.lower().replace('nothing here is saved', ''))

    def test_probe_is_pinned(self):
        self.assertIn('world.byond_version == 516 && world.byond_build == 1694', PROBE)
        for label in ('moto_stops_flush_at_wall', 'coasts_to_a_stop', 'turn_keeps_sideways_offset', 'save_snaps_ridden_vehicles', 'car_moves_as_one', 'wall_stops_flush', 'rider_stays_seated', 'carriage_crossed', 'snap_all_before_save'):
            self.assertIn(label, PROBE)

    def test_ride_included_after_core(self):
        core = DME.index('craft\\vehicle_offset.dm')
        self.assertLess(core, DME.index('craft\\vehicle_offset_ride.dm'))

    def test_ride_falls_back_to_tile_loop(self):
        loop = proc(RIDE, '/obj/structure/vehicle/movementloop(')
        self.assertIn('if (!axis || !vehicle_offset_drives())', loop)
        self.assertIn('return ..()', loop)
        drives = proc(RIDE, '/obj/structure/vehicle/proc/vehicle_offset_drives(')
        self.assertIn('persistence_save_in_progress', drives)
        self.assertIn('O.watched()', drives)
        self.assertIn('key == "offset_mover"', RIDE)
        self.assertNotIn('spawn(', RIDE)

    def test_watchers_count_where_a_client_sees_from(self):
        # A player looking through a camera, scope or ghost eye sees the pixels too.
        view = proc(CORE, '/proc/vehicle_offset_view_turfs(')
        self.assertIn('get_turf(C.mob)', view)
        self.assertIn('get_turf(C.eye)', view)
        sources = {
            'core': (CORE, '/datum/vehicle_offset/proc/watched('),
            'frame': (FRAME, '/datum/vehicle_offset/axis/watched('),
            'hull': ((ROOT / 'code/modules/craft/vehicle_offset_hull.dm').read_text(encoding='utf-8'), '/datum/vehicle_offset/hull/watched('),
            'train': ((ROOT / 'code/modules/1713/train_offset.dm').read_text(encoding='utf-8'), '/datum/vehicle_offset/train/watched('),
        }
        for label, (text, head) in sources.items():
            with self.subTest(label):
                body = proc(text, head)
                self.assertIn('vehicle_offset_view_turfs(C)', body)
                self.assertNotIn('get_turf(C.mob)', body)

    def test_carried_riders_make_no_footsteps(self):
        turf = (ROOT / 'code/game/turfs/turf.dm').read_text(encoding='utf-8')
        self.assertIn('!H.carried_by_vehicle()', turf)
        carried = proc(RIDE, '/mob/living/human/proc/carried_by_vehicle(')
        for needle in ('buckled', 'V.ontop', 'F.axis.moving', 'F.axis.transporting'):
            self.assertIn(needle, carried)
        for label in ('driver_makes_no_footsteps', 'walker_keeps_footsteps', 'moving_car_passenger_carried'):
            self.assertIn(label, PROBE)

    def test_bicycles_and_rafts_roll_by_pixels(self):
        self.assertIn('/obj/structure/vehicle/bicycle\n\toffset_drive = TRUE', RIDE)
        # Pedal airships pedal by pixels aloft; rising and sinking square them first.
        self.assertIn('/obj/structure/vehicle/bicycle/airship\n\toffset_drive = TRUE', RIDE)
        airship = (ROOT / 'code/game/objects/structures/pedal_airship.dm').read_text(encoding='utf-8')
        self.assertIn('vehicle_offset_release()', proc(airship, '/obj/structure/vehicle/bicycle/airship/proc/float_to('))
        bike = proc(RIDE, '/obj/structure/vehicle/bicycle/movementloop(')
        self.assertIn('return ..()', bike)
        self.assertIn('pedal_next_move = world.time', bike)
        raft = proc(RIDE, '/obj/structure/vehicle/raft/processmove(')
        self.assertIn('if (!vehicle_offset_drives())', raft)
        self.assertIn('return ..()', raft)
        self.assertIn('key == "offset_paddling"', RIDE)
        for label in ('bike_pedals_by_pixels', 'bike_pays_stamina_per_tile', 'raft_paddles_its_speed', 'raft_drifts_to_a_stop', 'raft_stops_at_the_shore', 'unwatched_raft_paddles_by_tiles'):
            self.assertIn(label, PROBE)

    def test_carriages_roll_by_pixels(self):
        self.assertIn('/obj/structure/vehicle/carriage\n\toffset_drive = TRUE', RIDE)
        loop = proc(RIDE, '/obj/structure/vehicle/carriage/movementloop(')
        self.assertIn('return ..()', loop)
        self.assertIn('next_step = world.time', loop)
        self.assertIn('return facing', proc(RIDE, '/obj/structure/vehicle/carriage/vehicle_offset_heading('))
        self.assertIn('hitched_cart', proc(RIDE, '/obj/structure/vehicle/carriage/vehicle_offset_aboard('))
        self.assertIn('vehicle_offset_release()', proc(RIDE, '/obj/structure/vehicle/carriage/updatepassdir('))
        for label in ('coach_rolls_by_pixels', 'coach_stops_flush_before_a_wall', 'coach_turn_squares_first', 'coach_cart_hitched'):
            self.assertIn(label, PROBE)
    def test_frame_vehicles_roll_by_pixels(self):
        self.assertLess(DME.index('vehicle_offset_hull.dm'), DME.index('vehicle_offset_frame.dm'))
        loop = proc(FRAME, '/obj/structure/vehicleparts/axis/movementloop(')
        self.assertIn('return ..()', loop)
        self.assertIn('if (!vehicle_offset_drives())', loop)
        # The axes of one-object vehicles stay on whole tiles; frame ships and aircraft move by pixels.
        for kind in ('boat', 'bike', 'carriage'):
            self.assertIn('/obj/structure/vehicleparts/axis/%s\n\toffset_drive = FALSE' % kind, FRAME)
        drives = proc(FRAME, '/obj/structure/vehicleparts/axis/proc/vehicle_offset_drives(')
        for guard in ('persistence_save_in_progress', 'tow_out', 'tow_in', 'vehicle_offset_has_trailer()'):
            self.assertIn(guard, drives)
        # Its own crash checks run once per tile, as it starts to overlap the tiles ahead.
        self.assertIn('A.do_vehicle_check()', proc(FRAME, '/datum/vehicle_offset/axis/can_cover('))
        self.assertIn('glide_give_back(glide_was, null)', proc(FRAME, '/obj/structure/vehicleparts/axis/glide_step('))
        self.assertIn('vehicle_offset_release()', proc(FRAME, '/obj/structure/vehicleparts/axis/do_matrix('))
        self.assertNotIn('spawn(', FRAME)
        for key in ('offset_mover', 'offset_coast', 'offset_last_tick', 'offset_committing', 'offset_quiet_stop'):
            self.assertIn('key == "%s"' % key, FRAME)
        self.assertIn('F.axis.offset_coast > 0', proc(RIDE, '/mob/living/human/proc/carried_by_vehicle('))
        for label in ('frame_car_rolls_by_pixels', 'frame_car_coasts_square', 'frame_car_turn_squares_first', 'frame_car_stops_flush_before_a_wall', 'frame_car_unwatched_tile_steps'):
            self.assertIn(label, PROBE)

    def test_aircraft_move_by_pixels(self):
        air = (ROOT / 'code/modules/craft/vehicle_offset_air.dm').read_text(encoding='utf-8')
        loop = (ROOT / 'code/modules/1713/machinery/modular_vehicles/aircraft/aircraft.dm').read_text(encoding='utf-8')
        self.assertLess(DME.index('vehicle_offset_frame.dm'), DME.index('vehicle_offset_air.dm'))
        self.assertIn('/obj/structure/vehicleparts/axis/aircraft\n\toffset_drive = TRUE', air)
        self.assertNotIn('/obj/structure/vehicleparts/axis/aircraft\n\toffset_drive = FALSE', FRAME)
        self.assertIn('if (aircraft_offset_movementloop())', proc(loop, '/obj/structure/vehicleparts/axis/aircraft/movementloop('))
        # Altitude stays on whole tiles: every change of level squares her first.
        shift = proc(loop, '/obj/structure/vehicleparts/axis/aircraft/proc/aircraft_shift(')
        self.assertLess(shift.index('vehicle_offset_square()'), shift.index('shift_vehicle_level('))
        self.assertIn('vehicle_offset_settle()', proc(FRAME, '/obj/structure/vehicleparts/axis/proc/vehicle_offset_square('))
        # Her own pace, her own per-tile follow-up, and a refused step aloft holds course.
        self.assertIn('return aircraft_step_delay()', proc(air, '/obj/structure/vehicleparts/axis/aircraft/vehicle_offset_tile_time('))
        self.assertIn('after_aircraft_move()', proc(air, '/obj/structure/vehicleparts/axis/aircraft/vehicle_offset_stepped('))
        blocked = proc(air, '/obj/structure/vehicleparts/axis/aircraft/vehicle_offset_blocked(')
        self.assertIn('if (airborne() && moving)\n\t\treturn aircraft_step_delay()', blocked)
        self.assertIn('vehicle_offset_speed(vehicle_offset_tile_time())', proc(FRAME, '/obj/structure/vehicleparts/axis/proc/vehicle_offset_tick('))
        self.assertIn('istype(loc, /obj/structure/vehicleparts/frame)', proc(FRAME, '/obj/structure/vehicleparts/axis/proc/vehicle_offset_drives('))
        self.assertNotIn('spawn(', air)
        for label in ('air_taxis_by_pixels', 'air_takes_off_after_her_roll', 'air_lifts_off_in_one_piece', 'air_flies_by_pixels', 'air_edge_holds_course_square', 'airship_pedals_aloft_by_pixels', 'airship_sinks_square'):
            self.assertIn(label, PROBE)

    def test_frame_ships_sail_by_pixels(self):
        ship = (ROOT / 'code/modules/craft/vehicle_offset_ship.dm').read_text(encoding='utf-8')
        loop = (ROOT / 'code/modules/1713/machinery/modular_vehicles/ships/axis.dm').read_text(encoding='utf-8')
        self.assertLess(DME.index('vehicle_offset_frame.dm'), DME.index('vehicle_offset_ship.dm'))
        self.assertIn('/obj/structure/vehicleparts/axis/ship\n\toffset_drive = TRUE', ship)
        self.assertIn('if (ship_offset_movementloop())', proc(loop, '/obj/structure/vehicleparts/axis/ship/movementloop('))
        self.assertIn('return vehicle_offset_filter_transporting()', proc(loop, '/obj/structure/vehicleparts/axis/ship/add_transporting('))
        # The tile loop's checks run once per tile, before do_vehicle_check().
        cover = proc(FRAME, '/datum/vehicle_offset/axis/can_cover(')
        self.assertLess(cover.index('A.vehicle_offset_tile_ahead()'), cover.index('A.do_vehicle_check()'))
        self.assertIn('check_sails()', proc(ship, '/obj/structure/vehicleparts/axis/ship/vehicle_offset_tile_ahead('))
        self.assertIn('MC.check_naval_mines()', proc(ship, '/obj/structure/vehicleparts/axis/ship/vehicle_offset_stepped('))
        self.assertIn('offset_turn = tdir', proc(ship, '/obj/structure/vehicleparts/axis/ship/do_matrix('))
        self.assertIn('key == "offset_turn"', ship)
        self.assertNotIn('spawn(', ship)
        for label in ('ship_sails_her_pace', 'ship_turn_held', 'ship_comes_about_at_the_square', 'ship_stops_flush_at_the_shore'):
            self.assertIn(label, PROBE)

    def test_turns_swing_without_a_jump(self):
        glide = (ROOT / 'code/modules/craft/glide.dm').read_text(encoding='utf-8')
        axis = (ROOT / 'code/modules/1713/machinery/modular_vehicles/axis.dm').read_text(encoding='utf-8')
        matrix = proc(axis, '/obj/structure/vehicleparts/axis/proc/do_matrix(')
        # Glide is set before the moves (the engine draws a move at the glide it has then).
        self.assertLess(matrix.index('glide_turn_hold(was_at)'), matrix.index('transforming_vehicle = TRUE'))
        self.assertIn('craft_glide_holder = glide_was', matrix)
        self.assertIn('glide_slide(M, dx, dy, time, SINE_EASING)', proc(glide, '/obj/structure/vehicleparts/axis/proc/glide_turn('))


if __name__ == '__main__':
    unittest.main()
