"""Offline source checks for faction stockpiles and offline work controls."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def proc_text(source, signature):
    start = source.index(signature)
    line_start = source.rfind('\n', 0, start) + 1
    next_proc = source.find('\n/', start + len(signature))
    next_proc = len(source) if next_proc < 0 else next_proc
    return source[line_start:next_proc]


class FactionStockpileSource(unittest.TestCase):
    def test_included_once_and_local_defines(self):
        dme = read('civ13.dme')
        self.assertEqual(dme.count('#include "code\\game\\mob\\groups\\faction_stockpiles.dm"'), 1)
        source = read('code/game/mob/groups/faction_stockpiles.dm')
        defines = re.findall(r'^#define\s+(FACTION_STOCKPILE_\w+)', source, re.M)
        self.assertTrue(defines)
        for name in defines:
            self.assertIn('#undef ' + name, source)
        self.assertNotIn('#define ', source.split('#undef')[-1])

    def test_no_eager_globals_or_blocking_sleeps(self):
        source = read('code/game/mob/groups/faction_stockpiles.dm')
        for banned in ('var/global/', 'sleep(', 'spawn(', 'WWinput('):
            self.assertNotIn(banned, source)
        self.assertIn('/obj/map_metadata/var/tmp/list/faction_stockpiles_drawn', source)

    def test_records_are_only_text_and_numbers(self):
        source = read('code/game/mob/groups/faction_stockpiles.dm')
        to_list = proc_text(source, '/datum/faction_stockpile/proc/to_list(')
        for field in ('"name"', '"kind"', '"x1"', '"y1"', '"x2"', '"y2"', '"z"'):
            self.assertIn(field, to_list)
        self.assertNotIn('ref(', to_list)
        self.assertNotIn('\ref', to_list)

    def test_roster_normalize_and_rename_hooks(self):
        roster = read('code/game/mob/groups/faction_roster.dm')
        normalize = proc_text(roster, '/obj/map_metadata/proc/faction_roster_normalize(')
        self.assertIn('stockpile_normalize()', normalize)
        self.assertIn('faction_labour_normalize()', normalize)
        rename = proc_text(roster, '/obj/map_metadata/proc/faction_roster_rename(')
        self.assertIn('faction_stockpile_rename(old_name, new_name)', rename)
        self.assertIn('faction_labour_rename(old_name, new_name)', rename)

    def test_stockpile_limits_and_authority(self):
        source = read('code/game/mob/groups/faction_stockpiles.dm')
        self.assertIn('#define FACTION_STOCKPILE_MAX_SIDE 10', source)
        self.assertIn('#define FACTION_STOCKPILE_MAX_COUNT 20', source)
        self.assertIn('#define FACTION_STOCKPILE_HAUL_MIN 5', source)
        manager = proc_text(source, '/obj/map_metadata/proc/faction_stockpile_manager(')
        for power in ('"works"', '"treasury"', '"registry"'):
            self.assertIn(power, manager)
        add = proc_text(source, '/obj/map_metadata/proc/faction_stockpile_add(')
        self.assertIn('persistence_admission_blocked()', add)
        self.assertIn('faction_stockpile_overlaps(S, O)', add)
        self.assertNotIn('H.persistence_owner_ckey', add)

    def test_floor_marking_is_transient_effect(self):
        source = read('code/game/mob/groups/faction_stockpiles.dm')
        tile = proc_text(source, '/obj/effect/faction_stockpile_tile\n')
        self.assertIn("icon = 'icons/effects/effects.dmi'", tile)
        self.assertIn('icon_state = "white"', tile)
        self.assertIn('should_save = FALSE', tile)
        self.assertIn('alpha = 40', tile)
        self.assertIn('mouse_opacity = FALSE', tile)

    def test_loose_goods_skip_unsafe_items(self):
        source = read('code/game/mob/groups/faction_stockpiles.dm')
        blocked = proc_text(source, '/proc/faction_stockpile_item_blocked(')
        for flag in ('I.anchored', 'I.nodrop', 'I.nodrop_special_check()', 'I.extraction_surface_source', 'I.magic_repo_id', 'I.woodwork_owner', 'logs.onfire', 'logs.splitting_in_progress', 'uranium_extracting'):
            self.assertIn(flag, blocked)
        loose = proc_text(source, '/obj/map_metadata/proc/faction_stockpile_loose_goods(')
        self.assertIn('locate(/obj/structure/table)', loose)
        self.assertIn('faction_stockpile_trade_category(I)', loose)
        self.assertIn('S.contains(I.loc)', loose)
        self.assertIn('for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))', loose)
        self.assertNotIn(' in world', loose)

    def test_work_order_haul_paths(self):
        source = read('code/game/objects/structures/faction_work_orders.dm')
        for proc in ('work_orders_post_hauling(', 'work_orders_post_hauling_refusal(', 'work_orders_haul_deliver(', 'work_orders_cancel_haul_stockpile(', 'work_orders_haul_order_for('):
            self.assertIn('/obj/structure/noticeboard/proc/' + proc, source)
        haul = proc_text(source, '/obj/structure/noticeboard/proc/work_orders_post_hauling(')
        self.assertIn('WORK_ORDER_LIMIT', haul)
        self.assertIn('work_orders_haul_order_for(S.name)', haul)
        self.assertIn('faction_stockpile_haul_minimum()', haul)
        self.assertIn('O.unit_pay = 0', haul)
        self.assertIn('O.denomination = "haul"', haul)
        deliver = proc_text(source, '/obj/structure/noticeboard/proc/work_orders_haul_deliver(')
        self.assertIn('S.contains(I.loc)', deliver)
        self.assertIn('S.takes(I)', deliver)
        self.assertIn('persistence_admission_blocked()', deliver)
        self.assertLess(deliver.index('discord_notice_order_filled(O, work_order_faction)'), deliver.index('qdel(O)'))
        cancel = proc_text(source, '/obj/structure/noticeboard/proc/work_orders_cancel(')
        self.assertIn('faction_work_order_is_haul(O)', cancel)
        self.assertIn('work_orders_remote_officer(H)', cancel)

    def test_board_and_worker_hooks(self):
        board = read('code/game/objects/structures/noticeboard.dm')
        for action in ('work_haul_post', 'labour_toggle', 'labour_house'):
            self.assertIn('"' + action + '"', board)
        self.assertIn('work_orders_post_hauling(H)', board)
        self.assertIn('faction_labour_set_enabled(work_order_faction', board)
        self.assertIn('faction_labour_set_house_rest(work_order_faction', board)
        view = read('code/game/objects/structures/notice_board_sections_view.dm')
        self.assertIn('noticeboard_stock_section(user)', view)
        self.assertIn('noticeboard_labour_section(user)', view)
        orders = read('code/modules/agent_control/inactive_faction_orders.dm')
        self.assertIn('map.faction_labour_pause_reason(H)', orders)
        self.assertLess(orders.index('map.faction_labour_pause_reason(H)'), orders.index('work_order_haul_carry(H, generation, carry_orders)'))
        self.assertIn('verify_custody(generation)', proc_text(orders, '/datum/agent_character/inactive_slot/proc/work_order_haul_carry('))
        self.assertIn('verify_custody(generation)', proc_text(orders, '/datum/agent_character/inactive_slot/proc/work_order_haul_start('))
        jobs = read('code/modules/agent_control/inactive_slot_jobs.dm')
        self.assertIn('var/labour_pause = map.faction_labour_pause_reason(H)', jobs)

    def test_labour_controls_never_show_account_keys(self):
        source = read('code/game/mob/groups/faction_stockpiles.dm')
        rows = proc_text(source, '/obj/map_metadata/proc/faction_labour_member_rows(')
        self.assertNotIn('ckey', rows)
        display = proc_text(source, '/obj/map_metadata/proc/faction_labour_house_display(')
        self.assertIn('faction_house_name(house, sample)', display)
        self.assertIn('"House [index]"', display)
        self.assertNotIn('display = "[house]', display)
        view = read('code/game/objects/structures/notice_board_sections_view.dm')
        labour = proc_text(view, '/obj/structure/noticeboard/proc/noticeboard_labour_section(')
        self.assertNotIn('persistence_owner_ckey', labour)


if __name__ == '__main__':
    unittest.main()
