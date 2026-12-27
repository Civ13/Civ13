"""Offline source contract for magic scaling by the land's era; does not execute DM."""
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


ERA = read('code/modules/divine/magic_era.dm')
BALANCE = json.loads(read('config/magic_law_balance.json'))


class MagicEraSource(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\divine\\magic_era.dm"', read('civ13.dme'))

    def test_table_falls_with_the_era(self):
        table = BALANCE['era_strength']
        self.assertEqual(len(table), 10)
        self.assertEqual(table[0], 1.35)
        self.assertEqual(table[3], 1.0)
        self.assertEqual(table[-1], 0.42)
        self.assertEqual(table, sorted(table, reverse=True))
        self.assertIn('list(1.35, 1.28, 1.15, 1.00, 0.86, 0.74, 0.64, 0.56, 0.48, 0.42)', ERA)
        cost_table = BALANCE['era_cost_mult']
        self.assertEqual(cost_table[0], 0.90)
        self.assertEqual(cost_table[3], 1.0)
        self.assertEqual(cost_table[-1], 2.00)
        self.assertEqual(cost_table, sorted(cost_table))

    def test_reads_the_land_era(self):
        self.assertIn('map.ordinal_age', ERA)
        self.assertIn('amount * magic_era_mult()', ERA)
        self.assertIn('amount * mult', ERA)
        self.assertIn('faith_house_grade(A.religion) >= 3 && A.arcane_altar_standing() >= 2', ERA)

    def test_phase2_providence_globals_and_avatars(self):
        signals = read('code/__defines/dcs/signals.dm')
        for sig in ('COMSIG_FAITH_SERVICE_DONE', 'COMSIG_ALTAR_OFFERED', 'COMSIG_ALTAR_BROKEN', 'COMSIG_OATH_SWORN', 'COMSIG_BURIAL_RITE_DONE'):
            self.assertIn(sig, signals)
        prov = read('code/modules/divine/divine_providence.dm')
        for marker in ('should_save = FALSE', 'PROVIDENCE_DORMANCY_DAYS 30', 'PROVIDENCE_BOONS_DAILY 2', 'PROVIDENCE_CORE_EMBER 0.30', 'pantheon_primordial_spheres()'):
            self.assertIn(marker, prov)
        self.assertIn('min(2.0, magic_era_mult() * magic_god_might(god))', read('code/modules/divine/god_might.dm'))
        self.assertIn('round(800 * magic_god_might(god))', read('code/modules/divine/divine_favour.dm'))
        self.assertIn('divine_inspire_vessel(', read('code/modules/divine/divine_avatar.dm'))
        self.assertIn('avatar_bound', read('code/modules/divine/divine_avatar.dm'))
        self.assertIn('heteromorph_flight_lock_until', read('code/modules/divine/heteromorph_flight.dm'))
        self.assertIn('divine_god_id_of(', read('code/modules/divine/identity.dm'))
        self.assertIn('faith_immutable_id(', read('code/game/mob/groups/faith_registry.dm'))
        # Verifier #171 regression guards:
        self.assertIn('divine_vessel_check_eject()', read('code/game/mob/living/carbon/human/human_life.dm'))
        self.assertIn('divine_reserve_soft_decay(row["charge"]', read('code/modules/divine/divine_favour.dm'))
        self.assertIn('A gentle warmth lingers after the service.', prov)
        wts = read('code/modules/persistence/world_time_stamps.dm')
        self.assertIn('"divine_vessel_until"', wts)
        self.assertIn('"heteromorph_flight_lock_until"', wts)

    def test_phase3_spellwork_dag_and_parity(self):
        budget = read('code/modules/divine/spellwork/spellwork_budget.dm')
        self.assertIn('/proc/world_budget_take(', budget)
        self.assertIn('var/global/list/world_budget_tick = null', budget)
        engine = read('code/modules/divine/spellwork/spellwork_engine.dm')
        for marker in ('SPELLWORK_PREFIX "C13SPELL/1/"', 'SPELLWORK_MAX_NODES 5', 'SPELLWORK_MAX_DEPTH 4', 'SPELLWORK_TICK_BUDGET 32',
                       'spellwork_dispatch_depth > 0', 'lift_hold requires direct_phrase trigger', 'spellwork_try_lift_hold(',
                       'arcane_mundane_damage_mult(', 'spellwork_mundane_disrupt(', 'spellwork_wipe_drafts()'):
            self.assertIn(marker, engine)
        self.assertIn('H.spellwork_wipe_drafts()', read('code/game/mob/groups/faith_offering.dm'))
        self.assertIn('spellwork_clean_drafts(', read('code/modules/persistence/region_travel_faith.dm'))
        self.assertIn('has_oath_charter_for(court)', read('code/game/mob/groups/faction_magic_law.dm'))
        self.assertIn('spellwork_mundane_disrupt(get_turf(src), src)', read('code/modules/divine/arcane_ward.dm'))
        self.assertIn('"spellwork_lift_immune_until"', read('code/modules/persistence/world_time_stamps.dm'))
        # Verifier #197 regression guards:
        ward = read('code/modules/divine/arcane_ward.dm')
        self.assertIn('arcane_ward_religion', ward)
        self.assertIn('TAL.religion == arcane_ward_religion', ward)
        self.assertNotIn('H.ckey == arcane_ward_by', ward)
        self.assertIn('spellwork_filters_pass(', engine)
        self.assertIn('!(target in view(SPELLWORK_LIFT_RANGE, caster)) || storey_blocks(caster, target)', engine)
        self.assertIn('if ("seal_door")', engine)
        self.assertIn('if ("mark_omen")', engine)
        self.assertNotIn('findtext(nm, "ash")', engine)
        self.assertIn('charter.oath_witnessed = TRUE', read('code/game/mob/groups/faith_worship.dm'))
        self.assertIn('P.oath_witnessed', read('code/game/mob/groups/faction_magic_law.dm'))
        # Public wiki stays free of "Persistence" and hidden divine/spellwork mechanics.
        rel_wiki = read('wiki/src/guides/Guide_to_Religion.md')
        needs_wiki = read('wiki/src/guides/Guide_to_Needs_and_Focus.md')
        for hidden in ('Persistence', 'C13SPELL', 'spellwork', 'divine_providence', 'heteromorph', 'taboo_stain'):
            self.assertNotIn(hidden, rel_wiki)
            self.assertNotIn(hidden, needs_wiki)

    def test_every_magic_system_scales(self):
        cases = {
            'code/modules/divine/covenant.dm': ('arcane_component_bonus(component, spell) * magic_era_mult()',
                                                'divine_drain(caster, magic_era_cost(0.3))',
                                                'divine_drain(M, magic_era_cost(0.25))'),
            'code/modules/divine/arcane_enchant.dm': ('magic_era_power(charges[',),
            'code/modules/divine/arcane_bless.dm': ('magic_era_power(0.08)', 'magic_era_power(0.05)', 'magic_era_power(3)'),
            'code/modules/divine/arcane_unbind.dm': ('ward_drain(repo, magic_era_power(amount), src)',),
            'code/modules/divine/repository_tiers.dm': ('magic_era_mult())) // magic_era.dm',
                                                        'magic_repo_capacity = magic_repo_capacity_for(src, magic_repo_tier, magic_repo_skill)\n\tmagic_repo_check_seat()'),
            'code/game/mob/groups/faction_magic_law.dm': ('return magic_era_cost(costs[action])', 'magic_era_cost(1)',
                                                          'magic_era_cost(0.1 * banes.len)'),
            'code/modules/persistence/region_travel.dm': ('H.magic_era_felt()',),
        }
        for path, needles in cases.items():
            text = read(path)
            for needle in needles:
                self.assertIn(needle, text, f'{path}: {needle}')

    def test_no_numbers_shown(self):
        felt = ERA.split('/mob/living/human/proc/magic_era_felt()', 1)[1]
        self.assertNotIn('[mult]', felt)
        self.assertNotIn('ordinal_age', felt)


if __name__ == '__main__':
    unittest.main()
