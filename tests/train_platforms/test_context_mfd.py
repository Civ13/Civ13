"""Source contracts for the context display (code/modules/mfd/context_mfd.dm). Never launches BYOND."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
CONTEXT = (ROOT / 'code/modules/mfd/context_mfd.dm').read_text(encoding='utf-8')
from tests.train_platforms.mfd_bundle import mfd_assembled_html

PAGE = mfd_assembled_html()
CAB_HUD = (ROOT / 'tests/train_platforms/cab_hud.dm').read_text(encoding='utf-8')
ROOM = (ROOT / 'code/modules/mfd/context_room.dm').read_text(encoding='utf-8')
TRAVEL = (ROOT / 'code/modules/mfd/context_travel.dm').read_text(encoding='utf-8')
WORK = (ROOT / 'code/modules/mfd/context_work.dm').read_text(encoding='utf-8')
ROOM_PROBE = (ROOT / 'tests/room_descriptions/probe.dm').read_text(encoding='utf-8')


def body(text, head):
    start = text.index(head)
    nxt = re.search(r'(?m)^/', text[start + 1:])
    return text[start:start + 1 + nxt.start()] if nxt else text[start:]


class ContextMfdSources(unittest.TestCase):
    def test_compiled(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\mfd\\context_mfd.dm"', dme)

    def test_verb_opens_it(self):
        verb = body(CONTEXT, '/mob/living/human/verb/context_display(')
        self.assertIn('set name = "Context Display"', verb)
        self.assertIn('set category = "IC"', verb)
        self.assertIn('mfd_context_open(src)', verb)

    def test_orders_carry_the_token(self):
        topic = body(CONTEXT, '/datum/mfd/context/handle(')
        self.assertIn('if (order == "mfd_ready")', topic)
        self.assertLess(topic.index('if (order == "mfd_ready")'), topic.index('!= token'))
        self.assertIn('text2num(href_list["t"]) != token', topic)
        # The token check comes before any order is handled.
        self.assertLess(topic.index('!= token'), topic.index('if ("status")'))
        self.assertLess(topic.index('!= token'), topic.index('return ..()', topic.index('!= token')))
        self.assertIn("(R.ctx?';t='+encodeURIComponent(R.ctx.t):'')", PAGE)

    def test_new_source_new_token_no_settings(self):
        follow = body(CONTEXT, '/datum/mfd/context/proc/follow(')
        for line in ('token++', 'settings = null', 'page = null'):
            self.assertIn(line, follow)

    def test_never_opens_a_second_display(self):
        topic = body(CONTEXT, '/datum/mfd/context/handle(')
        self.assertIn('order == "other"', topic)

    def test_walking_past_a_helm_is_not_working_it(self):
        source = body(CONTEXT, '/proc/mfd_context_source(')
        # Tillers, bridge helms, airship helms and diving stations count only once worked.
        for kind in ('hull_tiller', 'bridge_helm', 'airship_helm', 'hull_dive_station'):
            self.assertNotIn(kind, source)
        self.assertIn('H.mfd_worked_station()', source)
        for path, holder in (('code/modules/naval/built_hull.dm', '/obj/structure/hull_tiller/attack_hand('),
                             ('code/modules/naval/air_hull.dm', '/obj/structure/airship_helm/attack_hand('),
                             ('code/modules/naval/hull_diving.dm', '/obj/structure/hull_dive_station/attack_hand(')):
            text = (ROOT / path).read_text(encoding='utf-8')
            self.assertIn('mfd_context_station_used(H, src)', body(text, holder))
        bridge = (ROOT / 'code/modules/naval/hull_bridge_controls.dm').read_text(encoding='utf-8')
        tiller = (ROOT / 'code/modules/naval/built_hull.dm').read_text(encoding='utf-8')
        self.assertIn('open_helm_menu(H, src)', body(bridge, '/obj/structure/bridge_helm/attack_hand('))
        self.assertIn('mfd_context_station_used(H, station)', body(tiller, '/obj/structure/hull_tiller/proc/open_helm_menu('))

    def test_worked_station_is_a_weak_reference(self):
        self.assertIn('var/tmp/datum/weakref/mfd_station_used', CONTEXT)
        self.assertIn('A.mfd_usable(src)', body(CONTEXT, '/mob/living/human/proc/mfd_worked_station('))

    def test_falls_back_to_status(self):
        pick = body(CONTEXT, '/datum/mfd/context/proc/pick_source(')
        self.assertTrue(pick.rstrip().endswith('return viewer'))
        self.assertIn('pinned.mfd_usable(viewer)', pick)

    def test_window_keys(self):
        self.assertIn("go(\\'status\\')", PAGE)
        self.assertIn("go(\\'pin\\')", PAGE)

    def test_native_checks_registered(self):
        for label in ('cab_takes_the_display', 'old_token_dropped', 'pin_lasts_while_usable', 'worked_station_only_while_there'):
            self.assertIn('"context_mfd/%s"' % label, CAB_HUD)

    def test_room_page_compiled_and_drawn(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\mfd\\context_room.dm"', dme)
        self.assertIn("'room/ROOM'", PAGE)

    def test_room_comes_after_vehicles_and_before_status(self):
        pick = body(CONTEXT, '/datum/mfd/context/proc/pick_source(')
        self.assertLess(pick.index('mfd_context_source(viewer)'), pick.index('room.mfd_usable(viewer)'))

    def test_room_orders_stay_in_the_room(self):
        fixture = body(ROOM, '/datum/context_room_survey/proc/fixture(')
        self.assertIn('tile_set[get_turf(O)]', fixture)
        order = body(ROOM, '/datum/context_room_survey/mfd_order(')
        for name in ('exit', 'walk', 'look', 'detail', 'around', 'plan'):
            self.assertIn('if ("%s")' % name, order)
        self.assertIn('room_description_walk_exit(owner, value)', order)
        self.assertIn('owner.examinate(O)', order)

    def test_room_reads_only_what_a_visitor_sees(self):
        self.assertIn('room_description_can_look(owner)', body(ROOM, '/datum/context_room_survey/proc/room('))
        fixture = body(ROOM, '/proc/context_room_fixture(')
        self.assertIn('O.invisibility', fixture)
        self.assertIn('room_storey_holds(O, s)', fixture)

    def test_room_native_checks(self):
        self.assertIn('room_fixture_context_room(owner)', ROOM_PROBE)
        self.assertIn('the context display shows the room inside', ROOM_PROBE)

    def test_travel_page_compiled_and_drawn(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\mfd\\context_travel.dm"', dme)
        self.assertIn("'travel/TRAVEL'", PAGE)

    def test_travel_after_room(self):
        pick = body(CONTEXT, '/datum/mfd/context/proc/pick_source(')
        self.assertLess(pick.index('room.mfd_usable(viewer)'), pick.index('travel.mfd_usable(viewer)'))

    def test_finds_come_only_from_what_the_character_did(self):
        for path, call in (('code/modules/1713/prospecting.dm', 'finder.note_field_find(report, T)'),
                           ('code/modules/ecology/foraging.dm', 'note_field_find("Foraged [initial(found.name)].", T)')):
            self.assertIn(call, (ROOT / path).read_text(encoding='utf-8'))
        # The page never asks the oil map anything itself.
        for secret in ('land_oil_richness_at', 'land_oil_cell_richness', 'prospect_report(', 'seismic_survey_report('):
            self.assertNotIn(secret, TRAVEL)

    def test_finds_travel_and_are_bounded(self):
        cond = (ROOT / 'code/modules/persistence/region_travel_condition.dm').read_text(encoding='utf-8')
        self.assertIn('context_finds_clean(C["finds"])', cond)
        self.assertIn('C["finds"] = field_finds', cond)
        self.assertIn('#define CONTEXT_FINDS_MAX 20', TRAVEL)
        self.assertIn('strip_html_properly(text)', body(TRAVEL, '/mob/living/human/proc/note_field_find('))

    def test_travel_native_checks(self):
        self.assertIn('room_fixture_context_travel(owner)', ROOM_PROBE)
        self.assertIn('finds travel with the character', ROOM_PROBE)

    def test_work_page_compiled_and_drawn(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\mfd\\context_work.dm"', dme)
        self.assertIn("'work/WORK'", PAGE)

    def test_work_before_room(self):
        pick = body(CONTEXT, '/datum/mfd/context/proc/pick_source(')
        self.assertLess(pick.index('work.mfd_usable(viewer)'), pick.index('room.mfd_usable(viewer)'))

    def test_walking_past_a_bench_is_not_working_it(self):
        for path in ('code/modules/research_tree/research_bench.dm', 'code/modules/1713/rendering_kettle.dm'):
            self.assertIn('mfd_context_work_used(user, src)', (ROOT / path).read_text(encoding='utf-8'))
        self.assertIn('/datum/weakref/context_work_station', WORK)

    def test_progressbar_records_the_work(self):
        bar = (ROOT / 'code/datums/progressbar.dm').read_text(encoding='utf-8')
        self.assertIn('user.context_work_bar = src', bar)

    def test_work_native_checks(self):
        self.assertIn('room_fixture_context_work(owner)', ROOM_PROBE)

    def test_knowledge_needs_gear(self):
        marks = body(TRAVEL, '/datum/context_travel_survey/proc/known_marks(')
        self.assertIn('has_radio()', marks)
        self.assertIn('M.owner == owner', marks)
        self.assertIn('known_marks(radio)', body(TRAVEL, '/datum/context_travel_survey/proc/marks('))
        self.assertNotIn('field_marks_for(owner)))', TRAVEL)
        sky = body(TRAVEL, '/datum/context_travel_survey/proc/sky(')
        self.assertIn('has_thermometer()', sky)
        self.assertIn('"temp" = thermometer ? celsius : null', sky)
        for proc in ('marks(', 'route(', 'edges(', 'finds(', 'places('):
            self.assertIn('measured(', body(TRAVEL, '/datum/context_travel_survey/proc/' + proc))

    def test_travel_hoists_get_contents_to_one_scan_per_reading(self):
        gear = body(TRAVEL, '/datum/context_travel_survey/proc/gear_flags(')
        self.assertEqual(gear.count('owner.get_contents()'), 1)
        reading = body(TRAVEL, '/datum/context_travel_survey/mfd_reading(')
        self.assertIn('var/list/gear = gear_flags()', reading)
        for helper in ('has_compass()', 'has_radio()', 'has_thermometer()'):
            self.assertNotIn(helper, reading)

    def test_context_open_requires_conscious(self):
        self.assertIn('if (M.stat != CONSCIOUS)', body(CONTEXT, '/proc/mfd_context_open('))
        self.assertIn('H.stat != CONSCIOUS', body(CONTEXT, '/proc/context_display_login_open('))

    def test_storey_aware_reach_and_incapacitation_guards(self):
        worked = body(WORK, '/mob/living/human/proc/context_worked_station(')
        self.assertIn('!within_reach(src, A)', worked)
        self.assertNotIn('get_dist(src, A) > 1', worked)
        dock = (ROOT / 'code/modules/space/docking_view.dm').read_text(encoding='utf-8')
        helm_usable = body(dock, '/obj/structure/chart_helm/orbit/mfd_usable(')
        self.assertIn('within_reach(user, src)', helm_usable)
        self.assertNotIn('get_dist(user, src) <= 1', helm_usable)
        self.assertIn('H.incapacitated() || H.restrained()', body(dock, '/obj/structure/orbit_pod/mfd_order('))
        self.assertIn('H.incapacitated() || H.restrained()', body(dock, '/obj/structure/chart_helm/orbit/mfd_order('))

    def test_power_grid_panel_auth_context_hook_and_read_purity(self):
        power = (ROOT / 'code/modules/1713/machinery/power_electronics.dm').read_text(encoding='utf-8')
        remote = body(power, '/obj/structure/power_protection/proc/remote_switch(')
        order = body(power, '/obj/structure/grid_panel/mfd_order(')
        reading = body(power, '/obj/structure/grid_panel/mfd_reading(')
        hand = body(power, '/obj/structure/grid_panel/attack_hand(')
        for block in (remote, order):
            self.assertIn('H.lying || H.incapacitated() || H.restrained() || !H.can_use_hands()', block)
        self.assertNotIn('update_icon()', reading)
        self.assertIn('mfd_context_station_used(H, src)', hand)

    def test_context_surveys_hold_owner_weakly_and_room_detail_keys_fit_limit(self):
        for text in (ROOM, TRAVEL, WORK):
            self.assertIn('SET_WEAK(owner, H)', text)
            self.assertIn('SET_WEAK(owner, null)', text)
        self.assertIn('/proc/context_room_detail_key(name)', ROOM)
        self.assertIn('"detail_keys" = detail_keys', ROOM)
        self.assertIn('d.detail_keys', PAGE)

    def test_places_travel_and_are_bounded(self):
        cond = (ROOT / 'code/modules/persistence/region_travel_condition.dm').read_text(encoding='utf-8')
        self.assertIn('context_places_clean(C["places"])', cond)
        self.assertIn('C["places"] = remembered_places', cond)
        self.assertIn('#define CONTEXT_PLACES_MAX 10', TRAVEL)
        self.assertIn('strip_html_properly(name)', body(TRAVEL, '/mob/living/human/proc/remember_place('))
        self.assertIn('remembered places travel with the character', ROOM_PROBE)

    def test_spacecraft_page_drawn_and_followed(self):
        dock = (ROOT / 'code/modules/space/docking_view.dm').read_text(encoding='utf-8')
        self.assertIn("'spacecraft/DOCK'", PAGE)
        self.assertIn("'spacecraft/TRAFFIC'", PAGE)
        self.assertEqual(dock.count('list("DOCK", "TRAFFIC")'), 2)
        self.assertIn('/obj/structure/orbit_pod/mfd_kind()', dock)
        self.assertIn('/obj/structure/chart_helm/orbit/mfd_kind()', dock)
        self.assertIn('istype(H.buckled, /obj/structure/orbit_pod)', body(CONTEXT, '/proc/mfd_context_source('))
        self.assertIn('mfd_context_station_used(H, src)', (ROOT / 'code/modules/space/spacecraft.dm').read_text(encoding='utf-8'))
        self.assertIn('the context display follows the pod', (ROOT / 'tests/orbit_world/docking_view_probe.dm').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
