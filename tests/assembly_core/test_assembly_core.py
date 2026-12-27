"""Offline source contracts for Civ13 Assembly Core runtime, bus layer, and industrial 1:1 parity."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig')
PIECE_PROJECTS = (ROOT / 'code/modules/1713/piece_projects.dm').read_text(encoding='utf-8')
COMPILER = (ROOT / 'code/modules/assembly/assembly_compiler.dm').read_text(encoding='utf-8')
BODIES = (ROOT / 'code/modules/assembly/assembly_bodies.dm').read_text(encoding='utf-8')
BUSES = (ROOT / 'code/modules/assembly/assembly_buses.dm').read_text(encoding='utf-8')
INDUSTRIAL = (ROOT / 'code/modules/assembly/assembly_industrial.dm').read_text(encoding='utf-8')
CROSS_DOMAIN = (ROOT / 'code/modules/assembly/assembly_cross_domain.dm').read_text(encoding='utf-8')


class AssemblyCoreContracts(unittest.TestCase):
    def test_civ13_dme_includes_core_assembly_and_modules(self):
        self.assertIn('#include "core\\core_assembly.dme"', DME)
        mfd_pos = DME.index('#include "core\\core\\modules\\mfd\\mfd.dm"')
        asm_pos = DME.index('#include "core\\core_assembly.dme"')
        begin_pos = DME.index('// BEGIN_INCLUDE')
        self.assertLess(mfd_pos, asm_pos)
        self.assertLess(asm_pos, begin_pos)
        for rel in (
            'code\\modules\\assembly\\assembly_bodies.dm',
            'code\\modules\\assembly\\assembly_buses.dm',
            'code\\modules\\assembly\\assembly_compiler.dm',
            'code\\modules\\assembly\\assembly_cross_domain.dm',
            'code\\modules\\assembly\\assembly_industrial.dm',
        ):
            self.assertEqual(DME.count(f'#include "{rel}"'), 1, f'expected single include for {rel}')

    def test_piece_projects_reconciles_with_core_assembly(self):
        self.assertIn('#ifdef CORE_HAS_ASSEMBLY', PIECE_PROJECTS)
        self.assertIn('/datum/piece_plan/New()', PIECE_PROJECTS)
        self.assertIn('preset_stages', PIECE_PROJECTS)
        self.assertIn('/datum/piece_plan/proc/spent(done, list/paid)', PIECE_PROJECTS)
        self.assertIn('/proc/piece_pay(', PIECE_PROJECTS)
        self.assertIn('/proc/piece_refund(', PIECE_PROJECTS)

    def test_zero_eager_global_lists_and_forbidden_patterns(self):
        for name, src in (
            ('assembly_compiler.dm', COMPILER),
            ('assembly_bodies.dm', BODIES),
            ('assembly_buses.dm', BUSES),
            ('assembly_industrial.dm', INDUSTRIAL),
            ('assembly_cross_domain.dm', CROSS_DOMAIN),
        ):
            self.assertIsNone(
                re.search(r'^\s*var/global/list/\w+\s*=\s*list\(', src, re.M),
                f'eager global list in {name}',
            )
            self.assertNotIn('spawn(', src, f'spawn() found in {name}')
            self.assertNotIn(' in world)', src, f'in world loop found in {name}')

    def test_preset_registry_covers_all_required_domains(self):
        self.assertIn('/proc/assembly_presets()', COMPILER)
        self.assertIn('/proc/assembly_preset(preset_id)', COMPILER)
        self.assertIn('/proc/civ13_assembly_instantiate(', COMPILER)
        self.assertIn('/proc/assembly_survey(', COMPILER)
        self.assertIn('/proc/assembly_codec_encode(', COMPILER)
        self.assertIn('/proc/assembly_codec_decode(', COMPILER)
        for preset_id in (
            'car_sedan', 'truck_cargo', 'bus_transit', 'tank_medium',
            'plane_prop', 'ship_patrol', 'sub_coastal', 'house_cottage',
            'furniture_armchair', 'computer_minicomputer', 'gun_service_rifle',
        ):
            self.assertIn(f'"{preset_id}"', COMPILER)

    def test_concrete_bodies_and_civ13_bridges_exist(self):
        self.assertIn('/datum/assembly_body/civ13_mobile_grid', BODIES)
        self.assertIn('craft_rigid_begin(', BODIES)
        self.assertIn('craft_rigid_settle(', BODIES)
        self.assertIn('/datum/vehicle_offset', BODIES)
        self.assertIn('turn_swing_time(', BODIES)
        for metric in ('turning_tip_factor', 'aircraft_stall_margin', 'ship_list_deg', 'ship_drag_factor'):
            self.assertIn(f'"{metric}"', BODIES)

        self.assertIn('/datum/assembly_body/civ13_static', BODIES)
        self.assertIn('/proc/assembly_blueprint_from_house_plan(', BODIES)
        self.assertIn('/proc/house_plan_from_assembly_blueprint(', BODIES)
        self.assertIn('/datum/assembly_body/civ13_static/proc/compile_contractor_piece_plan(', BODIES)
        self.assertIn('/datum/assembly_body/civ13_static/proc/structural_load_report()', BODIES)
        self.assertIn('/datum/assembly_body/civ13_static/proc/repair_outlines(', BODIES)

        self.assertIn('/datum/assembly_body/civ13_single_atom', BODIES)
        self.assertIn('/proc/assembly_from_modular_furniture(', BODIES)
        self.assertIn('/proc/assembly_from_modular_computer(', BODIES)
        self.assertIn('/proc/assembly_from_gun_code(', BODIES)
        self.assertIn('/proc/gun_code_from_assembly(', BODIES)

    def test_physical_bus_runtime_and_mfd_providers(self):
        self.assertIn('/datum/assembly_bus_runtime', BUSES)
        self.assertIn('/datum/assembly_bus_runtime/proc/apply_cell_damage(', BUSES)
        self.assertIn('/datum/assembly_bus_runtime/proc/repair_cell_buses(', BUSES)
        self.assertIn('/datum/assembly_bus_runtime/proc/dispatch_signal(', BUSES)
        self.assertIn('/datum/mfd_page_provider/assembly_buses', BUSES)
        self.assertIn('/datum/mfd_page_provider/assembly_diff', BUSES)
        for bus_const in (
            'ASSEMBLY_BUS_TORQUE', 'ASSEMBLY_BUS_FUEL', 'ASSEMBLY_BUS_POWER',
            'ASSEMBLY_BUS_FLUID', 'ASSEMBLY_BUS_SIGNAL', 'ASSEMBLY_BUS_LOAD',
        ):
            self.assertIn(bus_const, BUSES)

    def test_industrial_1to1_line_and_prefab_kits(self):
        self.assertIn('/obj/structure/assembly_line_bay', INDUSTRIAL)
        self.assertIn('/obj/structure/assembly_line_bay/mfd_usable(', INDUSTRIAL)
        self.assertIn('/datum/assembly/civ13/mfd_usable(', COMPILER)
        self.assertIn('civ13_assembly_instantiate(', INDUSTRIAL)
        self.assertIn('/obj/item/prefab_subassembly_kit', INDUSTRIAL)
        for kind in ('powerpack', 'body_kit', 'precast_wall_panel', 'turret_ring'):
            self.assertIn(f'if ("{kind}")', INDUSTRIAL)
        self.assertIn('/proc/assembly_salvage_slot_part(', INDUSTRIAL)

    def test_docs_and_guide_present(self):
        self.assertTrue((ROOT / 'docs/assembly-core-civ13.md').is_file())
        self.assertTrue((ROOT / 'wiki/src/guides/Guide_to_Modular_Assemblies.md').is_file())
    def test_docs_present(self):
        self.assertTrue((ROOT / 'docs/assembly-core-civ13.md').is_file())

    def test_cross_domain_hooks_reuse_house_and_furniture_tables(self):
        for needle in (
            'house_plan_floors()', 'house_plan_pieces()', 'house_plan_roofs()', 'house_plan_furniture()',
            '/datum/house_plan/proc/staged_piece_plan()', '/datum/house_plan/proc/survey_code()',
            '/proc/house_plan_repair_outlines(', '/proc/house_plan_world_repair_outlines(',
            '/proc/assembly_furniture_state(', '/proc/modular_furniture_apply_state(',
            '/proc/modular_computer_manifest(', '/proc/assembly_computer_manifest(',
        ):
            self.assertIn(needle, CROSS_DOMAIN)
        for key in ('base:house_floor:', 'edge:house_piece:', 'roof:house_roof:', 'slot:house_furniture:'):
            self.assertIn(key, CROSS_DOMAIN)
        # Part keys must match what assembly_blueprint_from_house_plan() writes.
        for key in ('house_floor:', 'house_piece:', 'house_roof:', 'house_furniture:'):
            self.assertIn(key, BODIES)
        self.assertNotIn('innerHTML', CROSS_DOMAIN)


if __name__ == '__main__':
    unittest.main()
