"""Offline regression tests for Phase 1 unified 3-tier NPC LOD and 16x16 spatial index."""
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


class NpcLodPhase1Tests(unittest.TestCase):
    def test_no_eager_global_lists_or_datums(self):
        for rel in (
            'code/modules/npc_lod/spatial_index.dm',
            'code/modules/npc_lod/npc_lod.dm',
            'code/processes/npc_lod.dm',
        ):
            text = read(rel)
            with self.subTest(file=rel):
                self.assertNotRegex(text, r'^var/global/list/\w+\s*=\s*list\(', )
                self.assertNotRegex(text, r'^var/global/datum/\S+\s*=\s*new\b')

    def test_defines_and_hysteresis_constants(self):
        defs = read('code/__defines/npc_lod.dm')
        expected = {
            'NPC_LOD_CELL_SIZE': '16',
            'NPC_LOD_OBSERVER_CELL_SIZE': '32',
            'NPC_LOD_T2_ENTER': '32',
            'NPC_LOD_T2_EXIT': '40',
            'NPC_LOD_T1_ENTER': '84',
            'NPC_LOD_T1_EXIT': '104',
            'NPC_LOD_SPAWN_MIN': '22',
            'NPC_LOD_SPAWN_MAX': '32',
            'NPC_LOD_BIO_TICK': '20',
            'NPC_LOD_AWAY_T0_TICK': '300',
            'NPC_LOD_MAX_HAZARD_DT': '5',
        }
        for name, val in expected.items():
            self.assertRegex(defs, rf'(?m)^#define {name} {val}$', f'Missing {name}')

    def test_spatial_index_and_perception_prefilter_before_los(self):
        src = read('code/modules/npc_lod/spatial_index.dm')
        perceive = proc_body(src, '/proc/npc_perceive_mobs(')
        self.assertIn('npc_mob_spatial_cells', perceive)
        self.assertIn('QDELETED(M) || M.stat == DEAD', perceive)
        self.assertIn('storey_blocks(observer, M)', perceive)
        self.assertIn('outbreak_sees(OT, MT)', perceive)
        self.assertLess(perceive.index('storey_blocks(observer, M)'), perceive.index('outbreak_sees(OT, MT)'))
        self.assertLess(perceive.index('max(abs(MT.x - OT.x), abs(MT.y - OT.y)) > dist'), perceive.index('outbreak_sees(OT, MT)'))
        self.assertIn('proc/npc_spatial_index_poi(', src)
        self.assertIn('proc/npc_spatial_pois_near(', src)
        # Debounced 32x32 observer cell-change trigger
        check = proc_body(src, '/proc/npc_check_observer_cell_changes(')
        self.assertIn('NPC_LOD_OBSERVER_CELL_SIZE', check)
        self.assertIn('TIMER_UNIQUE', check)
        self.assertIn('npc_lod_on_observer_cells_changed', check)
        # Unindex cancels Tier-1 queue
        unindex = proc_body(src, '/proc/npc_spatial_unindex_mob(')
        self.assertIn('npc_lod_tier1_queue.cancel(M)', unindex)
        # No in-place mutation during bucket iteration
        pois = proc_body(src, '/proc/npc_spatial_pois_near(')
        self.assertIn('for (var/atom/A in bucket.Copy())', pois)
        self.assertIn('npc_poi_spatial_cells -= key', pois)
        self.assertIn('for (var/mob/living/M in bucket.Copy())', perceive)
        self.assertIn('npc_mob_spatial_cells -= key', perceive)

    def test_hysteresis_model_matches_contract(self):
        # Verify no oscillation between 32/40 and 84/104 boundaries
        def next_tier(tier, dist):
            if tier == 2 and dist > 40:
                return 1
            if tier == 1:
                if dist <= 32:
                    return 2
                if dist > 104:
                    return 0
            if tier == 0 and dist <= 84:
                return 1
            return tier

        self.assertEqual(next_tier(2, 40), 2)
        self.assertEqual(next_tier(2, 41), 1)
        self.assertEqual(next_tier(1, 33), 1)
        self.assertEqual(next_tier(1, 32), 2)
        self.assertEqual(next_tier(1, 104), 1)
        self.assertEqual(next_tier(1, 105), 0)
        self.assertEqual(next_tier(0, 85), 0)
        self.assertEqual(next_tier(0, 84), 1)

        lod = read('code/modules/npc_lod/npc_lod.dm')
        upd = proc_body(lod, '/proc/npc_lod_update_tier(')
        self.assertIn('dist > NPC_LOD_T2_EXIT', upd)
        self.assertIn('dist <= NPC_LOD_T2_ENTER', upd)
        self.assertIn('dist > NPC_LOD_T1_EXIT', upd)
        proj = proc_body(lod, '/proc/npc_lod_project_spawn_turf(')
        self.assertIn('npc_lod_turf_walkable(cand)', proj)
        self.assertIn('base_x + rand(-6, 6)', proj)
        self.assertIn('outbreak_sees(O, cand)', proj)
        walkable = proc_body(lod, '/proc/npc_lod_turf_walkable(')
        for check in ('/turf/floor/beach/water', '/turf/floor/broken_floor', 'sea_storey_is_water', 'A.density'):
            self.assertIn(check, walkable)

    def test_away_worker_uses_in_place_hibernation_never_qdel(self):
        lod = read('code/modules/npc_lod/npc_lod.dm')
        away = proc_body(lod, '/proc/npc_lod_away_worker_tick_allowed(')
        self.assertNotIn('qdel(', away)
        self.assertIn('npc_lod_hibernating = TRUE', away)
        self.assertIn('NPC_LOD_AWAY_T0_TICK', away)
        self.assertIn('dist <= NPC_LOD_T1_ENTER', away)
        self.assertIn('dist > NPC_LOD_T1_EXIT', away)
        away_proc = read('code/processes/away_work.dm')
        self.assertIn('npc_lod_away_worker_tick_allowed(H)', away_proc)

    def test_tier0_fold_whitelist_and_safe_bio_dt(self):
        lod = read('code/modules/npc_lod/npc_lod.dm')
        fold = proc_body(lod, '/proc/npc_can_fold_to_tier0(')
        for reject in (
            'A.origin',
            'A.rider',
            'A.buckled',
            'A.hitched_cart',
            'storey_of_own(A) != 0',
            'A.following_mob',
            'A.can_fold_to_tier0()',
            '/obj/item/stack',
            '/obj/item/weapon/book',
            '/obj/item/weapon/paper',
            '/obj/item/weapon/gun',
            '/obj/item/weapon/storage',
            'length(I.contents)',
            '/mob/living/simple_animal/pet',
            '/mob/living/simple_animal/complex_animal',
            '/mob/living/simple_animal/hostile/commanded',
            '/mob/living/simple_animal/hostile/human',
            '/mob/living/simple_animal/npc_vendor',
            '/mob/living/simple_animal/pepelsibirsk_trader',
            '"pregnant" in A.vars',
            '"cub" in A.vars',
            'W.btype != initial(W.btype)',
            'B.btype != initial(B.btype)',
        ):
            self.assertIn(reject, fold)
        dt = proc_body(lod, '/proc/npc_safe_bio_dt(')
        self.assertIn('clamp(round((now - last_time) / 10), 1, NPC_LOD_MAX_HAZARD_DT)', dt)
        fast = proc_body(lod, '/proc/npc_bio_needs_fast_tick(')
        for cond in ('A.health < A.maxHealth', 'A.on_fire', 'A.radiation > 0', 'weather_hail_about', 'A.simplehunger < 200'):
            self.assertIn(cond, fast)

    def test_animals_with_something_to_keep_are_never_folded(self):
        lod = read('code/modules/npc_lod/npc_lod.dm')
        base = proc_body(lod, '/mob/living/simple_animal/proc/can_fold_to_tier0()')
        for own in ('domesticable', 'livestock_kind(src)', 'livestock_juvenile()', 'length(friends)', 'npc_is_pilgrim', 'on_demand_transient'):
            self.assertIn(own, base)
        for path, keeps in {
            'deer': '!babydeer',
            'deer/reindeer/male': '!babyreindeer',
            'deer/dikdik/male': '!babydikdikdeer',
            'boar_boar': '!piglet',
            'boar_gilt': '!piglet',
            'bison': '!calf',
            'bisonbull': '!calf',
            'camel': 'return FALSE',
            'pigeon': '!pigeon_home_id',
            'civilian': 'return FALSE',
            'hostage': 'return FALSE',
            'hostile/poison/snake': '!venom_milked',
            'sea': '!sea_keep',
        }.items():
            with self.subTest(animal=path):
                self.assertIn(keeps, proc_body(lod, f'/mob/living/simple_animal/{path}/can_fold_to_tier0()'))

    def test_every_young_animal_flag_is_covered(self):
        # A type with its own "still young" flag loses it when folded, so it needs a refusal.
        lod = read('code/modules/npc_lod/npc_lod.dm')
        genetics = read('code/modules/1713/livestock_genetics.dm')
        flags = set()
        for path in (ROOT / 'code/game/mob/living/simple_animal').rglob('*.dm'):
            text = path.read_text(encoding='utf-8', errors='replace')
            flags |= set(re.findall(r'(?m)^\tvar/(baby\w+|piglet|calf|lamb|cub)\b', text))
        self.assertGreaterEqual(len(flags), 6)
        for flag in flags:
            with self.subTest(flag=flag):
                self.assertRegex(lod + genetics, rf'\b{flag}\b')

    def test_folded_animals_still_count_in_the_wildlife_census(self):
        census = proc_body(read('code/modules/ecology/ecology_spawning.dm'), '/datum/ecology_spawner/proc/census()')
        self.assertIn('npc_lod_actors', census)
        self.assertIn('species_for_type(text2path(actor.actor_type))', census)
        self.assertLess(census.index('npc_lod_actors'), census.index('last_census = counts'))

    def test_save_freeze_dedup_and_map_record_persistence(self):
        lod = read('code/modules/npc_lod/npc_lod.dm')
        self.assertIn('return persistence_save_in_progress || npc_lod_save_paused', proc_body(lod, '/proc/npc_lod_transitions_blocked('))
        restore = proc_body(lod, '/proc/npc_lod_restore_record(')
        self.assertIn('npc_lod_live_ids[key]', restore)
        self.assertIn('if (existing || npc_lod_actors[key])', restore)
        materialize = proc_body(lod, '/proc/npc_lod_materialize_actor(')
        self.assertIn('npc_lod_live_ids[key]', materialize)
        self.assertIn('existing.npc_lod_actor_id == actor.actor_id', materialize)
        self.assertIn('npc_lod_transitions_blocked()', materialize)

        nomads = read('code/game/objects/map_metadata/nomads/nomads.dm')
        self.assertIn('/obj/map_metadata/nomads/capture_map_record()', nomads)
        self.assertIn('record["npc_lod_v1"] = lod', nomads)
        self.assertIn('/obj/map_metadata/nomads/map_record_loaded(', nomads)
        self.assertIn('npc_lod_restore_record(record["npc_lod_v1"])', nomads)

        functions = read('code/modules/persistence/functions.dm')
        self.assertIn('/proc/npc_lod_pause_for_save', functions)
        self.assertIn('/proc/npc_lod_resume_after_save', functions)

    def test_engine_hooks_and_dme_includes(self):
        dme = read('civ13.dme')
        for inc in (
            r'code\__defines\npc_lod.dm',
            r'code\modules\npc_lod\spatial_index.dm',
            r'code\modules\npc_lod\npc_lod.dm',
            r'code\processes\npc_lod.dm',
        ):
            self.assertIn(f'#include "{inc}"', dme)
        self.assertIn('npc_perceive_mobs(src, dist, TRUE, TRUE)', read('code/game/mob/living/simple_animal/hostile/tactical_ai.dm'))
        self.assertIn('npc_check_observer_cell_changes()', read('code/modules/ecology/ecology_spawning.dm'))
        self.assertIn('npc_spatial_index_mob(src)', read('code/game/mob/living/living.dm'))
        self.assertIn('npc_spatial_index_mob(src)', read('code/game/atoms_movable.dm'))
        self.assertIn('npc_spatial_index_mob(src)', read('code/modules/persistence/derived_assets.dm'))
        self.assertIn('npc_spatial_index_mob(src)', read('code/modules/multiz/loft_storeys.dm'))
        self.assertIn('npc_spatial_unindex_mob(src)', read('code/modules/projectiles/targeting/targeting_mob.dm'))
        sa = read('code/game/mob/living/simple_animal/simple_animal.dm')
        self.assertIn('npc_lod_should_skip_life(src)', sa)
        self.assertIn('npc_spatial_unindex_mob(src)', proc_body(sa, '/mob/living/simple_animal/death('))
        self.assertIn('npc_spatial_index_mob(src)', proc_body(sa, '/mob/living/simple_animal/Life('))
        self.assertIn('npc_lod_tier != NPC_LOD_TIER2', read('code/game/mob/living/simple_animal/hostile/humans/human.dm'))
        self.assertIn('npc_lod_tier != NPC_LOD_TIER2', read('code/modules/1713/complex_animal/_backend.dm'))


if __name__ == '__main__':
    unittest.main()
