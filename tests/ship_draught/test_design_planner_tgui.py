"""Unified TGUI DesignPlanner DM backend contract tests."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BACKEND = (ROOT / 'code/modules/craft/design_planner_tgui.dm').read_text(encoding='utf-8')
SESSIONS = (ROOT / 'code/modules/craft/designer_sessions.dm').read_text(encoding='utf-8')
TGUI = (ROOT / 'code/modules/nano/tgui.dm').read_text(encoding='utf-8')
DISCORD = (ROOT / 'code/modules/agent_control/agent_discord_plan.dm').read_text(encoding='utf-8')
GUN = (ROOT / 'code/modules/1713/gunsmithing/gun_design_code.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8', errors='replace')

ALL_DRAUGHT_KINDS = (
    'SHIP', 'SUB', 'CAR', 'AIR', 'TRAIN', 'RAIL', 'HARBOR',
    'HOUSE', 'MECH', 'WATER', 'ROCKET', 'CRAFT', 'STATION', 'SEABASE',
)
SLOT_DOMAINS = ('GUN', 'FURNITURE', 'COMPUTER')

VIEWPORT_MAP = {
    'SHIP': 'grid', 'SUB': 'grid', 'CAR': 'grid', 'AIR': 'grid',
    'RAIL': 'grid', 'HOUSE': 'grid', 'STATION': 'grid', 'CRAFT': 'grid', 'SEABASE': 'grid',
    'TRAIN': 'consist',
    'ROCKET': 'stack',
    'MECH': 'graph',
    'WATER': 'route', 'HARBOR': 'route',
    'GUN': 'slots', 'FURNITURE': 'slots', 'COMPUTER': 'slots',
}

DESIGNER_FILES = (
    ('code/modules/naval/ship_designer.dm', 'SHIP'),
    ('code/modules/naval/sub_designer.dm', 'SUB'),
    ('code/modules/craft/vehicle_designer.dm', 'CAR'),
    ('code/modules/naval/air_designer.dm', 'AIR'),
    ('code/modules/1713/train_designer.dm', 'TRAIN'),
    ('code/modules/1713/rail_designer.dm', 'RAIL'),
    ('code/modules/naval/harbor_planner.dm', 'HARBOR'),
    ('code/game/objects/house_designer.dm', 'HOUSE'),
    ('code/modules/1713/contraption_designer.dm', 'MECH'),
    ('code/modules/1713/waterworks_designer.dm', 'WATER'),
    ('code/modules/space/rocket_designer.dm', 'ROCKET'),
    ('code/modules/space/station_designer.dm', 'STATION'),
    ('code/modules/space/spacecraft_designer.dm', 'CRAFT'),
    ('code/modules/space/seabase_designer.dm', 'SEABASE'),
)


class DesignPlannerTguiTests(unittest.TestCase):
    def test_included_and_no_eager_globals(self):
        self.assertIn('#include "code\\modules\\craft\\design_planner_tgui.dm"', DME)
        self.assertNotRegex(BACKEND, r'\bvar/global/')
        self.assertIn('design_planner_sessions()', SESSIONS)
        for define in re.findall(r'^#define (\w+)', BACKEND, re.M):
            self.assertIn('#undef ' + define, BACKEND)

    def test_all_17_kinds_have_catalog_state_figures_and_viewport(self):
        catalog_fn = BACKEND.split('/proc/design_planner_catalog(', 1)[1].split('\n/proc/', 1)[0]
        state_fn = BACKEND.split('/proc/design_planner_state(', 1)[1].split('\n/proc/', 1)[0]
        figs_fn = BACKEND.split('/proc/design_planner_figures(', 1)[1].split('\n/proc/', 1)[0]
        for kind in ALL_DRAUGHT_KINDS + SLOT_DOMAINS:
            with self.subTest(kind=kind):
                self.assertIn('if ("%s")' % kind, catalog_fn)
                self.assertIn('if ("%s")' % kind, state_fn)
                self.assertIn('if ("%s")' % kind, figs_fn)
        vp_fn = BACKEND.split('/proc/design_planner_viewport_for_kind(', 1)[1].split('\n/proc/', 1)[0]
        for kind, vp in VIEWPORT_MAP.items():
            if vp != 'grid':
                self.assertIn('"%s"' % vp, vp_fn)

    def test_gun_furniture_computer_extra_kinds_and_previews(self):
        extra = BACKEND.split('/proc/design_planner_extra_kinds()', 1)[1].split('\n/proc/', 1)[0]
        for kind in SLOT_DOMAINS:
            self.assertIn('"%s" = list(' % kind, extra)
        self.assertIn('/proc/design_planner_kind_row(', BACKEND)
        self.assertIn('/obj/item/blueprint/gun/proc/open_design_planner(', GUN)
        self.assertIn('design_planner_tgui_preview_gun(', GUN)
        for proc in ('design_planner_tgui_preview_gun(', 'design_planner_tgui_preview_furniture(', 'design_planner_tgui_preview_computer('):
            self.assertIn('/proc/' + proc, BACKEND)

    def test_tgui_transport_hooks_and_action_guards(self):
        self.assertIn('/datum/proc/ui_max_payload_length(ui_key)', TGUI)
        self.assertIn('/datum/proc/ui_max_params(ui_key)', TGUI)
        self.assertIn('src_object.ui_max_payload_length(ui_key)', TGUI)
        self.assertIn('src_object.ui_max_params(ui_key)', TGUI)
        self.assertIn('/datum/topic_state/design_planner', BACKEND)
        self.assertNotIn('/datum/topic_state/default', BACKEND)
        self.assertIn('/datum/nanoui/tgui/design_planner/close()', BACKEND)
        self.assertIn('/proc/design_planner_plan_from_state(', BACKEND)
        self.assertIn('/proc/design_planner_mech_x(', BACKEND)
        self.assertIn('/proc/design_planner_mech_cell(', BACKEND)
        ui_act = BACKEND.split('/datum/design_planner_session/ui_act(', 1)[1].split('\n/obj/', 1)[0]
        for guard in (
            'H != drawer',
            'design_planner_sessions()[H] != src',
            'can_edit_sheet(H)',
            'harbor_can_draw(H, sheet)',
            'draught_age_available(H, ',
            'sheet.on_saved(H)',
            'force_classic_designer = TRUE',
            'decode_submitted_plan(params)',
            'survey_site',
            'forecast',
        ):
            self.assertIn(guard, ui_act)
        self.assertIn('persistence_admission_blocked()', BACKEND)
        self.assertIn('harbor_can_draw(H, sheet)', BACKEND.split('/datum/design_planner_session/proc/can_edit_sheet(', 1)[1].split('\n/datum/', 1)[0])
        for action in ('update_state', 'preview', 'save', 'import_code', 'export_code', 'load_preset', 'domain_action', 'forecast'):
            self.assertIn('"%s"' % action, BACKEND)

    def test_all_14_designers_wire_tgui_before_classic_allocation(self):
        for rel, kind in DESIGNER_FILES:
            with self.subTest(path=rel, kind=kind):
                src = (ROOT / rel).read_text(encoding='utf-8')
                self.assertIn('open_design_planner_tgui(', src)
                self.assertIn('"%s"' % kind, src)
                self.assertIn('show_browse(', src)
                tgui_pos = src.index('open_design_planner_tgui(')
                if 'browse_rsc(' in src:
                    self.assertLess(tgui_pos, src.index('browse_rsc('))
                if 'habitat_designer_send_sprites(' in src:
                    self.assertLess(tgui_pos, src.index('habitat_designer_send_sprites('))
                if rel.endswith('contraption_designer.dm'):
                    render_fn = src.split('/datum/contraption_designer/proc/render()', 1)[1].split('\n/', 1)[0]
                    self.assertNotIn('open_design_planner_tgui(', render_fn)
                if rel.endswith('harbor_planner.dm'):
                    show_fn = src.split('/datum/harbor_designer/proc/show()', 1)[1].split('\n/', 1)[0]
                    self.assertNotIn('open_design_planner_tgui(', show_fn)

    def test_discord_agent_supports_json_mode_and_payload_state(self):
        self.assertIn('req["format"] == "json"', DISCORD)
        self.assertIn('"mode" = "json"', DISCORD)
        self.assertIn('"template" = "design_planner.tmpl"', DISCORD)
        self.assertIn('design_planner_plan_from_state(kind, payload_state', DISCORD)
        self.assertIn('design_planner_snapshot(kind, JD', DISCORD)
        self.assertIn('"act"', DISCORD)
        self.assertIn('forecast', DISCORD)


if __name__ == '__main__':
    unittest.main()
