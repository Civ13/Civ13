"""Offline source contracts for Phase 0 GC fixes and Phase 2 1:1 bulk-vs-modular vehicle parity.

Native runtime coverage lives in tests/vehicle_papers/parity_probe.dm.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
MV = 'code/modules/1713/machinery/modular_vehicles/'
EXT = 'code/modules/1713/extraction/'
CRAFT = 'code/modules/craft/'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class VehiclePhase0AndParityContracts(unittest.TestCase):
    def test_dead_factory_and_wall_data_retired(self):
        dme = read('civ13.dme')
        self.assertNotIn('modular_vehicles\\factory.dm', dme)
        self.assertNotIn('modular_vehicles\\wall_data.dm', dme)
        self.assertFalse((ROOT / MV / 'factory.dm').exists())
        self.assertFalse((ROOT / MV / 'wall_data.dm').exists())
        frame = read(MV + 'frame.dm')
        self.assertNotIn('datum/vehicle_walls', frame)
        self.assertNotIn('walls = new()', frame)

    def test_frame_and_axis_destroy_and_code_rot_fixes(self):
        frame = read(MV + 'frame.dm')
        destroy = frame.split('/obj/structure/vehicleparts/frame/Destroy()', 1)[1].split('\n/obj/', 1)[0]
        self.assertIn('return ..()', destroy)
        self.assertIn('axis.frame_lost(src)', destroy)
        self.assertIn('SET_LAZY(lights, null)', destroy)
        try_destroy = frame.split('/obj/structure/vehicleparts/frame/try_destroy()', 1)[1].split('\n/obj/', 1)[0]
        self.assertIn('qdel(src)', try_destroy)
        self.assertNotIn('\t\t\tDestroy()', try_destroy)

        axis = read(MV + 'axis.dm')
        axis_destroy = axis.rsplit('\n/obj/structure/vehicleparts/axis/Destroy()', 1)[1].split('\n//', 1)[0]
        for needle in ('stopmovementloop()', 'steer_stop()', 'components.Cut()', 'wheels.Cut()', 'masts.Cut()', 'SET_LAZY(engine, null)', 'SET_LAZY(wheel, null)', 'SET_LAZY(driver, null)', 'return ..()'):
            self.assertIn(needle, axis_destroy)
        self.assertNotIn('ST.Destroy()', axis)
        self.assertIn('vehicle_sync_part_dir(MO)', axis)
        self.assertIn('/obj/structure/vehicleparts/axis/proc/vehicle_finalize_assembled(', axis)

        parts = read(MV + 'frame_parts.dm')
        self.assertIn('"c_wall" = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)', parts)
        self.assertIn('"c_window" = list("c_window",FALSE,TRUE,10,40,FALSE,FALSE)', parts)

        icons = read(MV + 'frame_icons.dm')
        self.assertLess(
            icons.index('replacetext(src.icon_state,"frame","roof")'),
            icons.index('roof.icon_state = "roof_steel_hatch_driver"'),
        )

    def test_canonical_turf_axis_loc_everywhere(self):
        auto = read('code/game/objects/effects/autoassembler.dm')
        self.assertNotIn('A.MouseDrop(F)', auto)
        self.assertIn('assembled_axis.assembly_square()', auto)
        self.assertIn('assembled_axis.vehicle_finalize_assembled()', auto)

        air = read(MV + 'aircraft/aircraft_parts.dm')
        self.assertIn('A.loc = get_turf(A.corners[2])', air)
        self.assertNotIn('A.loc = A.corners[2]\n', air)

        sub = read(MV + 'ships/submarine.dm')
        self.assertIn('A.loc = get_turf(A.corners[2])', sub)
        self.assertNotIn('A.loc = A.corners[2]\n', sub)

        codec = read(EXT + 'vehicle_codec.dm')
        self.assertIn('if (istype(A.loc, /obj/structure/vehicleparts/frame)) A.loc = get_turf(A.loc)', codec)
        self.assertNotIn('if (A.hand_built && istype(A.loc, /obj/structure/vehicleparts/frame))', codec)

    def test_no_arbitrary_hand_built_wall_or_zero_point_one_hp_cars(self):
        conv = read(MV + 'vehicle_conversions.dm')
        self.assertNotIn('only a hand-built vehicle takes new parts', conv)
        self.assertIn('if (non_dismantlable)', conv)
        asm = read(CRAFT + 'vehicle_assembly.dm')
        self.assertNotIn('it was not built by hand', asm)
        self.assertIn('if (non_dismantlable)', asm)

        cars = read(MV + 'carparts/cars.dm')
        self.assertEqual(len(re.findall(r'w_(?:front|back|left|right)\s*=\s*list\([^)]*,0\.1,', cars)), 0)
        fparts = read(MV + 'frame_parts.dm')
        self.assertEqual(len(re.findall(r'w_(?:front|back|left|right)\s*=\s*list\([^)]*,0\.1,', fparts)), 0)

        body = read(MV + 'vehicle_body_parts.dm')
        for needle in ('var/skin = null', 'var/source_frame_type = null', 'P.source_frame_type = type', 'P.source_frame_type == type', '/proc/vehicle_frame_skin(', 'side_body_part_type(', 'proc/mend_part('):
            self.assertIn(needle, body)

    def test_draught_engine_matching_and_c13car_edges(self):
        draught = read(CRAFT + 'vehicle_draught.dm')
        self.assertIn('if (istype(A.engine, epath))', draught)
        self.assertIn('if (!F || (F.len != 7 && F.len != 8))', draught)
        self.assertIn('var/body_skin = null', draught)
        self.assertIn('var/list/edges = null', draught)
        for needle in ('proc/prune_invalid_body()', 'proc/edge_allowed(', 'proc/has_armour_edges()', '/proc/vehicle_draught_edge_cost(', '/proc/vehicle_draught_apply_frame_edge(', '/proc/vehicle_draught_apply_frame_edges('):
            self.assertIn(needle, draught)

        sp = read(CRAFT + 'vehicle_sheet_projects.dm')
        self.assertIn('if (length(D.edges))', sp)
        self.assertIn('if ("edge")', sp)
        self.assertIn('vehicle_draught_apply_frame_edge(', sp)
        self.assertNotIn('vehicle_draught_apply_frame_edges(', sp)

        sw = read(CRAFT + 'vehicle_sheet_works.dm')
        self.assertIn('D.has_armour_edges()', sw)

    def test_breakdown_case_insensitive_and_expanded_whitelist(self):
        bd = read(CRAFT + 'vehicle_breakdown.dm')
        self.assertIn('if (lowertext(model_name) == lowertext(A.name))', bd)
        for path in ('/obj/structure/vehicle_stairs', '/obj/structure/emergency_lights', '/obj/structure/vehicle_lever_board',
                     '/obj/structure/vehicle_joint', '/obj/structure/shellrack', '/obj/structure/radio', '/obj/structure/cannon'):
            self.assertIn(path, bd)

    def test_workshop_purchase_and_sheet_works_wiring_parity(self):
        ws = read(MV + 'car_workshop.dm')
        self.assertIn('A.vehicle_finalize_assembled(', ws)
        self.assertIn('A.destroy_assembled_vehicle()', ws)
        self.assertLess(ws.index('vehicle_key_service.issue_constructed(A, get_turf(src))'), ws.index('stock[key] -= required[key]'))

        purch = read(EXT + 'vehicle_purchase.dm')
        self.assertIn('vehicle_key_service.issue_constructed(A, get_turf(S.house))', purch)

        sw = read(CRAFT + 'vehicle_sheet_works.dm')
        self.assertIn('A.vehicle_sheet_code = D.to_code()', sw)
        self.assertIn('map?.record_faction_vehicle(faction, A, H)', sw)
        self.assertIn('A.destroy_assembled_vehicle()', sw)
        self.assertLess(sw.index('if (!vehicle_key_service.issue_constructed(A, get_turf(src)))'), sw.index('stock[key] -= costs[key]'))

    def test_codec_and_transfer_5x5_wood_and_all_13_fields(self):
        codec = read(EXT + 'vehicle_codec.dm')
        self.assertNotIn('!ispath(path, /obj/structure/vehicleparts/frame/wood)', codec)
        self.assertIn('var/reach = big ? 8 : 5', codec)
        for field in ('covered_deck', 'wreck', 'body_make', 'speed_class', 'takeoff_roll', 'vehicle_sheet_code',
                      'sunroof', 'upper_deck', 'plated', 'wall_full', 'wheel_lock', 'vehicle_groups', 'vehicle_buttons',
                      '/obj/structure/emergency_lights', '/obj/structure/vehicle_stairs',
                      '/obj/structure/vehicle_lever_board', '/obj/structure/vehicle_joint', '/obj/structure/bed/chair/mgunner'):
            self.assertIn(field, codec)

        transfer = read(EXT + 'vehicle_transfer.dm')
        self.assertIn('? 8 : 5', transfer)
        self.assertIn('in_place ? 36 : 25', transfer)

    def test_parity_probe_exists(self):
        self.assertTrue((ROOT / 'tests/vehicle_papers/parity_probe.dm').exists())

    def test_vehicle_assembly_core_cutover_contracts(self):
        dme = read('civ13.dme')
        self.assertLess(
            dme.index('code\\modules\\assembly\\assembly_industrial.dm'),
            dme.index('code\\modules\\1713\\machinery\\modular_vehicles\\vehicle_assembly_core.dm'),
        )
        vac = read(MV + 'vehicle_assembly_core.dm')
        self.assertNotIn('spawn(', vac)
        self.assertNotIn('var/global/list/', vac)
        for needle in (
            'proc/to_assembly_blueprint()',
            'proc/sync_core_assembly(',
            'proc/core_blueprint_code()',
            'proc/core_balance_metrics()',
            'proc/core_bus_telemetry()',
            'proc/core_apply_cell_damage(',
            'proc/core_repair_cell_buses(',
            'proc/core_mfd_pages(',
            'proc/core_mfd_reading(',
            'proc/core_mfd_order(',
            'civ13_assembly_instantiate(',
        ):
            self.assertIn(needle, vac)

        axis = read(MV + 'axis.dm')
        self.assertIn('core_destroy_assembly()', axis)
        self.assertIn('sync_core_assembly()', axis)

        mfd = read(MV + 'vehicle_mfd.dm')
        self.assertIn('if ("BUS_NET", "BLUEPRINT_DIFF")', mfd)
        self.assertIn('core_mfd_reading(page, user, view)', mfd)
        self.assertIn('core_mfd_order(page, order, value, user, view)', mfd)

        self.assertIn('core_origin_tag = assembled_axis.hand_built ? "hand" : "premade"', read('code/game/objects/effects/autoassembler.dm'))
        self.assertIn('A.core_origin_tag = works ? "works" : "workshop"', read(MV + 'car_workshop.dm'))
        self.assertIn('A.core_origin_tag = "hangar"', read(MV + 'aircraft/aircraft_parts.dm'))
        self.assertIn('A.core_origin_tag = "submarine"', read(MV + 'ships/submarine.dm'))
        self.assertIn('core_origin_tag = vehicle_sheet_code ? "sheet" : "hand"', read(CRAFT + 'vehicle_assembly.dm'))


if __name__ == '__main__':
    unittest.main()
