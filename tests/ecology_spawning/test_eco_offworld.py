"""Offline source-projected checks and contracts for Eco-style off-world wildlife
simulation, reachability unloading, and memory cleanup; does not execute BYOND.
"""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
from types import SimpleNamespace
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = spec_from_file_location('source_adapter', ROOT / 'tests/save_movement/source_adapter.py')
ADAPTER = module_from_spec(SPEC)
SPEC.loader.exec_module(ADAPTER)

DEFINES_PATH = ROOT / 'code/__defines/ecology.dm'
OFFWORLD_PATH = ROOT / 'code/modules/ecology/offworld_sim.dm'
LAND_PATH = ROOT / 'code/modules/ecology/land_wildlife.dm'
ONDEMAND_PATH = ROOT / 'code/modules/ecology/on_demand_spawning.dm'
SIMPLE_ANIMAL_PATH = ROOT / 'code/game/mob/living/simple_animal/simple_animal.dm'
DOMESTICATION_PATH = ROOT / 'code/modules/1713/domestication.dm'
DME_PATH = ROOT / 'civ13.dme'


class DMList(list):
    @property
    def len(self):
        return len(self)


def block(source, header):
    start = source.index(header + '\n') + len(header) + 1
    end = source.find('\n/', start)
    return source[start:end if end >= 0 else None]


class EcoOffworldTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.defines = DEFINES_PATH.read_text(encoding='utf-8-sig')
        cls.offworld = OFFWORLD_PATH.read_text(encoding='utf-8-sig')
        cls.land = LAND_PATH.read_text(encoding='utf-8-sig')
        cls.ondemand = ONDEMAND_PATH.read_text(encoding='utf-8-sig')
        cls.simple_animal = SIMPLE_ANIMAL_PATH.read_text(encoding='utf-8-sig')
        cls.domestication = DOMESTICATION_PATH.read_text(encoding='utf-8-sig')
        cls.dme = DME_PATH.read_text(encoding='utf-8-sig')

    def test_dme_includes_and_non_persistent_guards(self):
        self.assertIn('#include "code\\__defines\\ecology.dm"', self.dme)
        self.assertIn('#include "code\\modules\\ecology\\offworld_sim.dm"', self.dme)
        # No duplicate persistence_runtime_var on simple_animal; new eco fields are var/tmp/.
        self.assertEqual(self.simple_animal.count('/mob/living/simple_animal/persistence_runtime_var('), 0)
        for field in ('eco_sim_owner', 'eco_zone_key', 'eco_species_key',
                      'eco_counted_loaded', 'eco_unloading', 'eco_last_reachable_at', 'eco_last_harmed_at'):
            self.assertIn(f'var/tmp/{field}', re.sub(r'var/tmp/datum/eco_population_sim/', 'var/tmp/', self.simple_animal))
        for datum in ('/datum/eco_zone_state', '/datum/eco_population_sim'):
            body = block(self.offworld, datum)
            self.assertIn('should_save = FALSE', body)

    def test_visitors_preserves_people_mobs_and_filters_afk(self):
        body = ADAPTER.extract(self.ondemand, '/datum/on_demand_population/proc/visitors')
        self.assertIn('in people_mobs())', body)
        self.assertNotIn('in clients)', body)
        self.assertIn('M.client.inactivity > ECO_UNLOAD_INACTIVITY', body)

    def test_land_wildlife_should_unload_control_flow_and_mutations(self):
        decl = '/datum/on_demand_population/land_wildlife/should_unload'
        def run_unload(source, *, kept=False, turf=True, visible=False, visitors=(),
                       explicit_empty=False, last_reachable=0, now=2000, reach_budget=4,
                       unwatched_flag=False, reachable=False):
            sa = SimpleNamespace(eco_last_reachable_at=last_reachable, is_sa=True)
            state = SimpleNamespace(reach_checks_left=reach_budget, reach_checks_run=0, reach_calls=0)
            def reach_fn(*_args):
                state.reach_calls += 1
                return reachable
            env = {
                'ECO_UNWATCHED_GRACE': 300,
                'ECO_BARRIER_INACTIVITY': 1200,
                'ECO_REACH_MAX_NODES': 384,
                'view_margin': 15,
                'keep_anyway': lambda a: kept,
                'get_turf': lambda a: SimpleNamespace(x=50, y=20, z=1) if turf else None,
                'istype': lambda a, *_t: getattr(a, 'is_sa', False),
                'ecology_visible_to_players': lambda t, m: visible,
                'unwatched': lambda t, v: unwatched_flag,
                'eco_turf_reachable_by_any': reach_fn,
                'state': state,
            }
            projected_src = (source
                             .replace('reach_checks_left', 'state.reach_checks_left')
                             .replace('reach_checks_run', 'state.reach_checks_run'))
            proc = ADAPTER.project(projected_src, decl, 'A, visitors, now, explicit_empty_visitors = False', env)
            vlist = None if visitors is None else DMList(visitors)
            res = proc(sa, vlist, now, explicit_empty)
            return res, sa.eco_last_reachable_at, state.reach_checks_left, state.reach_checks_run, state.reach_calls

        # 1) Never unload inside view_margin, even when isolated.
        res, refreshed, _, _, calls = run_unload(self.land, visible=True, visitors=(), explicit_empty=True, reachable=False, now=5000)
        self.assertFalse(res)
        self.assertEqual(refreshed, 5000)
        self.assertEqual(calls, 0)

        # 2) Never unload when keep_anyway is true.
        self.assertFalse(run_unload(self.land, kept=True, visitors=(), explicit_empty=True)[0])

        # 3) Unwatched/AFK grace behavior.
        self.assertFalse(run_unload(self.land, visitors=(), explicit_empty=False, last_reachable=1800, now=2000)[0])
        self.assertTrue(run_unload(self.land, visitors=(), explicit_empty=False, last_reachable=1600, now=2000)[0])
        self.assertTrue(run_unload(self.land, visitors=(), explicit_empty=True, last_reachable=2000, now=2000)[0])

        # 4) Out of keep_range unloads immediately without running reachability.
        res, _, _, _, calls = run_unload(self.land, visitors=['v'], unwatched_flag=True, last_reachable=2000, now=2000)
        self.assertTrue(res)
        self.assertEqual(calls, 0)

        # 5) Within keep_range: waits for ECO_BARRIER_INACTIVITY, respects budget, refreshes on reachable, unloads on unreachable.
        res, _, _, _, calls = run_unload(self.land, visitors=['v'], unwatched_flag=False, last_reachable=1500, now=2000)
        self.assertFalse(res)
        self.assertEqual(calls, 0)

        res, refreshed, left, run_cnt, calls = run_unload(self.land, visitors=['v'], unwatched_flag=False, last_reachable=100, now=2000, reachable=True, reach_budget=3)
        self.assertFalse(res)
        self.assertEqual(refreshed, 2000)
        self.assertEqual((left, run_cnt, calls), (2, 1, 1))

        res, _, left, run_cnt, calls = run_unload(self.land, visitors=['v'], unwatched_flag=False, last_reachable=100, now=2000, reachable=False, reach_budget=3)
        self.assertTrue(res)
        self.assertEqual((left, run_cnt, calls), (2, 1, 1))

        # Budget exhausted skips reachability and does not unload.
        res, _, left, run_cnt, calls = run_unload(self.land, visitors=['v'], unwatched_flag=False, last_reachable=100, now=2000, reachable=False, reach_budget=0)
        self.assertFalse(res)
        self.assertEqual((left, run_cnt, calls), (0, 0, 0))

        # Mutation controls: removing view_margin or ECO_BARRIER_INACTIVITY guard changes outcomes.
        no_view = self.land.replace('if (ecology_visible_to_players(T, view_margin))', 'if (FALSE)', 1)
        self.assertNotEqual(self.land, no_view)
        self.assertTrue(run_unload(no_view, visible=True, visitors=(), explicit_empty=True)[0])

        no_grace = self.land.replace('if ((now - SA.eco_last_reachable_at) < ECO_BARRIER_INACTIVITY)', 'if (FALSE)', 1)
        self.assertNotEqual(self.land, no_grace)
        self.assertTrue(run_unload(no_grace, visitors=['v'], unwatched_flag=False, last_reachable=1999, now=2000, reachable=False)[0])

    def test_memory_cleanup_and_counter_reconciliation_contracts(self):
        prep = block(self.land, '/datum/on_demand_population/land_wildlife/prepare_unload(mob/living/A)')
        for required in ('SA.eco_unloading = TRUE', 'record_unload(', 'SA.stop_pulling()',
                         'SA.found_path.Cut()', 'SA.npc_set_following(null)', 'SA.LoseTarget()'):
            self.assertIn(required, prep)
        destroy = block(self.simple_animal, '/mob/living/simple_animal/Destroy()')
        for required in ('npc_spatial_unindex_mob(src)', 'stop_pulling()', 'found_path.Cut()',
                         'eco_counted_loaded && !eco_unloading && eco_sim_owner'):
            self.assertIn(required, destroy)
        death = block(self.simple_animal, '/mob/living/simple_animal/death(gibbed, deathmessage = "dies!")')
        self.assertIn('eco_counted_loaded && !eco_unloading && eco_sim_owner', death)
        self.assertIn('eco_counted_loaded = FALSE', death)
        # Claiming and inheritance integrate with eco_sim_owner.
        self.assertIn('record_claim(eco_zone_key, eco_species_key)', self.land)
        self.assertIn('record_loaded_birth(eco_zone_key, eco_species_key)', self.land)
        self.assertIn('on_demand_inherit_transient()', self.domestication)


if __name__ == '__main__':
    unittest.main()
