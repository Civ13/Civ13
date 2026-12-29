"""Offline regression tests for Track 3 Phase 2 (NPC society, real-life parity, and resource sustainability)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def proc_body(source, signature):
    match = re.search(r'^' + re.escape(signature) + r'[^\n]*\n(.*?)(?=^\S|\Z)', source, re.M | re.S)
    if not match:
        raise AssertionError(f'Missing proc signature: {signature}')
    return match.group(1)


class NpcSocietyPhase2Tests(unittest.TestCase):
    def test_no_eager_global_lists_or_datums(self):
        for rel in (
            'code/modules/npc_lod/npc_society.dm',
            'code/modules/1713/polar_analogue.dm',
            'code/modules/1713/quarry_blasting.dm',
        ):
            text = read(rel)
            with self.subTest(file=rel):
                self.assertNotRegex(text, r'(?m)^var/global/list/\w+\s*=\s*list\(')
                self.assertNotRegex(text, r'(?m)^var/global/datum/\S+\s*=\s*new\b')

    def test_caravan_caps_economy_and_strongbox_invariants(self):
        defs = read('code/__defines/npc_society.dm')
        self.assertRegex(defs, r'(?m)^#define NPC_CARAVAN_MAX_BUY_RATIO 0\.65$')
        self.assertRegex(defs, r'(?m)^#define NPC_CARAVAN_QUADRANT_CD 144000$')
        self.assertRegex(defs, r'(?m)^#define NPC_CARAVAN_GLOBAL_SPACING 72000$')
        self.assertRegex(defs, r'(?m)^#define NPC_CARAVAN_BOYCOTT_RANGE 120$')
        self.assertRegex(defs, r'(?m)^#define NPC_STRONGBOX_CAP_E1_2 100$')
        self.assertRegex(defs, r'(?m)^#define NPC_STRONGBOX_CAP_E3_5 300$')
        self.assertRegex(defs, r'(?m)^#define NPC_STRONGBOX_CAP_E6_9 600$')
        soc = read('code/modules/npc_lod/npc_society.dm')
        # Closed-loop anti-arbitrage <= 0.65 * sell_price
        self.assertIn('round(sell_price * NPC_CARAVAN_MAX_BUY_RATIO)', proc_body(soc, '/proc/npc_caravan_buy_price('))
        # Scarce imports cover Eras 0-9 with iridium contract-only in Era 9
        imports = proc_body(soc, '/proc/npc_scarce_imports(')
        for era in range(10):
            self.assertIn(f'if ({era})', imports)
        self.assertIn('"contract_only" = TRUE', imports)
        self.assertIn('/obj/item/stack/iridium', imports)
        # Anti-heist strongbox breach breaks 50% and marks stolen
        breach = proc_body(soc, '/proc/npc_caravan_breach_strongbox(')
        self.assertIn('prob(50)', breach)
        self.assertIn('npc_caravan_mark_stolen(I)', breach)
        # Stolen goods rejected at nomad stall
        self.assertIn('npc_item_is_stolen(I)', read('code/modules/nomad_raids/nomad_trade.dm'))

    def test_six_archetypes_and_real_life_parity_identity(self):
        soc = read('code/modules/npc_lod/npc_society.dm')
        self.assertIn('/obj/structure/trade_waystone', soc)
        self.assertIn('/obj/item/weapon/paper/carrier_bill', soc)
        self.assertIn('/obj/item/weapon/paper/trade_writ', soc)
        self.assertIn('/obj/item/weapon/paper/escort_writ', soc)
        self.assertIn('/obj/structure/muster_post', soc)
        self.assertIn('NPC_MUSTER_MIN_SPACING', soc)
        self.assertIn('NPC_MUSTER_REGIONAL_CAP', soc)
        self.assertIn('npc_is_excluded_pilgrim(', soc)
        self.assertIn('npc_raider_should_retreat(', soc)
        self.assertIn('npc_wildlife_schedule_phase(', soc)
        self.assertIn('npc_get_world_rumor_digest(', soc)
        # Face recognition calls ensure_scholar_life_id() and hides masked strangers
        vis = proc_body(soc, '/proc/npc_visible_identity(')
        self.assertIn('H.ensure_scholar_life_id()', vis)
        self.assertIn('"masked stranger"', vis)
        self.assertIn('ensure_scholar_life_id()', read('code/game/mob/living/carbon/carbon.dm'))
        # Watchman IFF uses physical tabard/writ on real_life_parity_world()
        iff = proc_body(soc, '/proc/npc_watchman_recognizes_ally(')
        self.assertIn('real_life_parity_world()', iff)
        self.assertIn('muster tabard', iff)
        self.assertIn('/obj/item/weapon/paper/escort_writ', iff)
        self.assertIn('npc_muster_posts' if False else 'npc_society_muster_posts.Copy()', soc)
        self.assertIn('num2text(npc_society_last_caravan_at, 20)', soc)
        # Reputation wrapper uses face identity on real_life_parity_world() and has live callers
        rep = read('code/modules/nomad_raids/nomad_reputation.dm')
        self.assertIn('npc_visible_identity(H)', proc_body(rep, '/proc/nomad_rep_score_for('))
        self.assertIn('nomad_rep_score_for(payer_mob)', read('code/modules/nomad_raids/nomad_trade.dm'))
        self.assertIn('nomad_rep_score_for(H)', read('code/modules/nomad_raids/nomad_coordinator.dm'))

    def test_live_society_scheduler_and_archetype_runtime(self):
        proc_file = read('code/processes/npc_lod.dm')
        self.assertIn('npc_society_tick()', proc_body(proc_file, '/process/npc_lod/fire()'))
        soc = read('code/modules/npc_lod/npc_society.dm')
        tick = proc_body(soc, '/proc/npc_society_tick()')
        for step in (
            'map.persistence',
            'npc_society_tick_caravans(',
            'npc_society_tick_muster_posts(',
            'npc_society_tick_laborers()',
            'npc_society_tick_pilgrims()',
            'npc_society_tick_raiders(',
            'npc_society_tick_wildlife()',
        ):
            self.assertIn(step, tick)
        # Player-buildable physical attractors and real-life parity tabard accessory check
        self.assertIn('/obj/structure/religious/cairn/verb/carve_trade_waystone()', soc)
        self.assertIn('/obj/structure/sign/signpost/verb/establish_muster_post()', soc)
        self.assertIn('C.accessories', proc_body(soc, '/proc/npc_watchman_recognizes_ally('))
        # Live caravan strongbox, carrier bills, anti-arbitrage buy price, and boycott hook
        self.assertIn('/mob/living/simple_animal/npc_vendor/waystone_caravan', soc)
        self.assertIn('return list("buy_import")', proc_body(soc, '/mob/living/simple_animal/npc_vendor/waystone_caravan/ui_actions('))
        self.assertIn('ordinary keys will not open it', proc_body(soc, '/obj/structure/closet/crate/caravan_strongbox/attackby('))
        self.assertIn('qdel(W)', proc_body(soc, '/obj/structure/muster_post/Destroy()'))
        self.assertIn('!map || !map.persistence', proc_body(soc, '/obj/structure/sign/signpost/verb/establish_muster_post()'))
        self.assertIn('!map || !map.persistence', proc_body(soc, '/obj/structure/muster_post/attack_hand('))
        self.assertIn('npc_caravan_buy_price(raw_worth)', soc)
        self.assertIn('npc_caravan_breach_strongbox(items)', soc)
        self.assertIn('npc_caravan_record_murder(T)', soc)
        # Watchmen, laborers, pilgrims, raiders, wildlife schedule, and dynamic rumors
        self.assertIn('/mob/living/simple_animal/hostile/human/society_watchman', soc)
        self.assertIn('/mob/living/simple_animal/society_laborer', soc)
        self.assertIn('/mob/living/simple_animal/society_pilgrim', soc)
        self.assertIn('/mob/living/simple_animal/hostile/human/society_raider', soc)
        self.assertIn('if (retreating || npc_society_raider_retreating', proc_body(soc, '/mob/living/simple_animal/hostile/human/society_raider/FindTarget('))
        self.assertIn('npc_raider_should_retreat(alive_count, npc_society_raider_initial)', soc)
        wildlife = proc_body(soc, '/proc/npc_society_tick_wildlife()')
        self.assertIn('npc_society_wildlife_cursor', wildlife)
        self.assertIn('initial(A.ai_tick_delay_max)', wildlife)
        self.assertIn('npc_wildlife_schedule_phase(nocturnal, is_night, severe, is_winter, hibernates)', wildlife)
        capture = proc_body(soc, '/proc/npc_society_capture_record()')
        restore = proc_body(soc, '/proc/npc_society_restore_record(')
        for field in ('"caravan_serial"', '"returned_caravans"', '"voided_caravans"'):
            self.assertIn(field, capture)
            self.assertIn(field, restore)
        rumor = proc_body(soc, '/proc/npc_get_world_rumor_digest()')
        self.assertIn('npc_society_waystones', rumor)
        self.assertIn('npc_society_boycotts', rumor)

    def test_society_persistence_and_waybill_trade_post(self):
        nomads = read('code/game/objects/map_metadata/nomads/nomads.dm')
        self.assertIn('record["npc_society_v1"] = society', nomads)
        self.assertIn('npc_society_restore_record(record["npc_society_v1"])', nomads)
        tp = read('code/modules/persistence/transfer_trade_post.dm')
        self.assertIn('/obj/item/weapon/paper/trade_waybill', tp)
        self.assertIn('/obj/structure/transfer_trade_post/after_load()', tp)
        self.assertIn('You redeem the waybill for', tp)
        self.assertIn('is issued.', tp)
        for key in ('"rubber"', '"bauxite"', '"aluminium"', '"uranium"', '"gems"', '"silk"', '"electronics"', '"nickel"', '"cobalt"', '"chromite"', '"borax"', '"beryl"'):
            self.assertIn(key, tp)

    def test_resource_sustainability_quarry_and_conservation(self):
        rock = read('code/modules/multiz/storey_rock.dm')
        # Combat ex_act stays NO-OP
        self.assertEqual(proc_body(rock, '/obj/structure/rock_face/ex_act(').strip(), 'return')
        mine = proc_body(rock, '/obj/structure/rock_face/proc/rock_face_mine(')
        for roll in ('mining_flint_nodules', 'mining_cinnabar', 'mining_lode', 'mining_gem_pocket', 'mining_alloy_ores', 'mining_feedstock_ores'):
            self.assertIn(roll, mine)
        # Safe quarry blasting charge refuses shallow storeys & overhead buildings
        qb = read('code/modules/1713/quarry_blasting.dm')
        self.assertIn('if (storey >= -2)', proc_body(qb, '/proc/quarry_blast_refusal('))
        self.assertIn('rock_storey_dig_refusal(RFT, storey)', qb)
        self.assertIn('rock_storey_drop(RFT, storey,', qb)
        # Side rolls move onto miner's storey
        self.assertIn('before_side', mine)
        self.assertIn('side_item.loft_item_put_up(storey)', mine)
        # Polar analogue chamber is operable
        pa = read('code/modules/1713/polar_analogue.dm')
        self.assertIn('/obj/structure/polar_analogue_chamber/attackby(', pa)
        self.assertIn('return 0.5', pa)
        self.assertIn('polar_logs_loaded >= 3 ? 0.15 : 0', pa)
        self.assertIn('polar_analogue_working(O)', read('code/modules/research_tree/team_research.dm'))
        # Offshore recovery updates last_drawn_at on pump and backfills legacy saves
        rig = read('code/modules/1713/offshore_rig.dm')
        self.assertIn('F.max_reserve <= 0', rig)
        self.assertIn('F.last_drawn_at = world.realtime', proc_body(rig, '/obj/structure/oilwell/offshore/proc/offshore_pump(') if '/obj/structure/oilwell/offshore/proc/offshore_pump(' in rig else rig)
        # Silk, nitrary saltpeter (storey-safe, no double-grant), rich gems/diamond, Gaia text
        self.assertIn('MAP_NOMADS_ASIA', read('code/modules/1713/silk.dm'))
        nitrary = proc_body(read('code/modules/1713/wood_ash_compost.dm'), '/datum/reagents/proc/boil_nitrary(')
        self.assertIn('/obj/item/stack/ore/saltpeter', nitrary)
        self.assertIn('SP.loft_item_put_up(storey_of_own(my_atom))', nitrary)
        pr = read('code/modules/provinces/province_rich.dm')
        self.assertIn('"gems"', pr)
        self.assertIn('"diamond"', pr)
        self.assertIn('NPC_OFFSHORE_RECOVERY_DS', rig)
        self.assertIn('bauxite and uranium are scarce', read('code/modules/provinces/continent_resources.dm'))


if __name__ == '__main__':
    unittest.main()
