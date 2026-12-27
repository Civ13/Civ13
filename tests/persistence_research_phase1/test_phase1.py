#!/usr/bin/env python3
"""Offline regression tests for Persistence Research Phase 1 (Undoability & Gate Foundation)."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


class PersistenceResearchPhase1Tests(unittest.TestCase):
    def test_durable_schema_v10_milestone_history(self):
        contract = read('code/modules/persistence/durable_contract.dm')
        world = read('code/modules/persistence/durable_world.dm')
        functions = read('code/modules/persistence/functions.dm')
        self.assertIn('"milestone_history"', contract)
        self.assertIn('version in list(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)', contract)
        self.assertIn('schema.len != 141', contract)
        self.assertIn('if(version <= 9) schema -= "milestone_history"', contract)
        self.assertIn('result["milestone_history"] = list()', contract)
        self.assertIn('"map_fields_version" = 10', world)
        self.assertIn('milestone_history_backfill', functions)

    def test_death_legacy_v2_and_travel_guard(self):
        functions = read('code/modules/persistence/functions.dm')
        travel = read('code/modules/persistence/region_travel.dm')
        legacy = read('code/modules/research_tree/death_legacy.dm')
        self.assertIn('!(record["version"] in list(1, 2))', functions)
        self.assertIn('one.len > 32', functions)
        self.assertIn('P["v"] >= 3 ? clean_scholarship(P["scholarship"]) : list()', travel)
        self.assertIn('has_pending_death_legacy()', travel)
        self.assertIn('return list("version" = 2, "accounts" = death_legacies.Copy())', legacy)
        for field in ('death_id', 'forget_tier', 'method', 'settle_at'):
            self.assertIn(f'"{field}"', legacy)

    def test_persistence_era_gate_waived_decoupling(self):
        civ_recipes = read('code/game/objects/items/stacks/civ_recipes.dm')
        modern_gen = read('code/modules/1713/machinery/modern_generation.dm')
        telecom = read('code/modules/1713/modern_telecom.dm')
        shore = read('code/modules/1713/machinery/shore_power.dm')
        blackpowder = read('code/modules/1713/gunsmithing/blackpowder_assembly.dm')
        lab = read('code/modules/reagents/laboratory.dm')
        self.assertIn('/proc/persistence_era_gate_waived()', civ_recipes)
        self.assertIn('persistence_era_gate_waived()', modern_gen)
        self.assertIn('persistence_era_gate_waived()', telecom)
        self.assertIn('persistence_era_gate_waived()', shore)
        self.assertIn('persistence_era_gate_waived()', blackpowder)
        self.assertIn('controlled_reaction_user_allowed(', lab)

    def test_tier_0_to_5_matrix_and_post_mortem_hooks(self):
        legacy = read('code/modules/research_tree/death_legacy.dm')
        activity = read('code/modules/player_activity/player_activity.dm')
        punishment = read('code/modules/1713/punishment.dm')
        desecrate = read('code/modules/divine/desecrate_dead.dm')
        offering = read('code/modules/divine/offering_unwilling.dm')
        death = read('code/game/mob/living/carbon/human/death.dm')
        self.assertIn('/proc/player_activity_death_method(', activity)
        self.assertIn('/proc/death_legacy_tier_for(', legacy)
        self.assertIn('/proc/death_legacy_upgrade(', legacy)
        self.assertIn('/proc/death_legacy_prune_nodes(', legacy)
        self.assertIn('/proc/death_legacy_settle_pending(', legacy)
        self.assertIn('/mob/living/human/proc/has_amnesia_fog()', legacy)
        self.assertIn('AMNESIA_FOG_ENTER 40', legacy)
        self.assertIn('AMNESIA_FOG_CLEAR 20', legacy)
        self.assertIn('DEATH_LEGACY_PENDING_DS 1800', legacy)
        self.assertIn('(by_station || tier >= 2) ? 0 : DEATH_LEGACY_BED_EXTRA', legacy)
        self.assertIn('target.died_by_own_hand = TRUE', punishment)
        self.assertIn('death_legacy_upgrade(src, 4, "desecrated")', desecrate)
        self.assertIn('death_method_override = "sacrificed"', offering)
        self.assertIn('death_legacy_upgrade(src, 5, "gibbed")', death)

    def test_solo_burial_parity_keeps_anti_alt_checks(self):
        burial = read('code/modules/research_tree/death_burial.dm')
        self.assertIn('if (!real_life_parity_world())', burial)
        self.assertIn('owner_key_account(mine) == owner_key_account(account)', burial)
        self.assertIn('burial_hash(user.client.computer_id)', burial)
        self.assertIn('burial_hash(user.client.address)', burial)

    def test_horcrux_proof_era_loss(self):
        era_loss = read('code/modules/research_tree/era_loss.dm')
        self.assertIn('ERA_RECORD_STALE_DS (14 * 864000)', era_loss)
        self.assertIn('ERA_RECORD_SHELVED_STALE_DS (30 * 864000)', era_loss)
        self.assertIn('ERA_SCHOLAR_GAIA_ACTIVE_DS (7 * 864000)', era_loss)
        self.assertIn('ERA_SCHOLAR_SLEEPER_WINDOW_DS (48 * 36000)', era_loss)
        self.assertIn('ERA_SCHOLAR_SLEEPER_MIN_AWAKE_DS (15 * 600)', era_loss)
        self.assertIn('/obj/item/weapon/book/on_runtime_spawn()', era_loss)
        self.assertIn('/obj/item/weapon/paper/research_page/on_runtime_spawn()', era_loss)
        self.assertIn('carrier.offline_sleep_protected()', era_loss)
        self.assertIn('awake_play_within_48h(now)', era_loss)

    def test_research_recollected_and_ink_cost(self):
        book_research = read('code/modules/research_tree/book_research.dm')
        book_pages = read('code/modules/research_tree/book_pages.dm')
        book = read('code/modules/1713/book.dm')
        printing = read('code/modules/research_tree/book_printing.dm')
        bills = read('code/modules/research_tree/era_bills.dm')
        slots = read('code/modules/materials/machine_slots.dm')
        self.assertIn('var/research_recollected = ""', book_research)
        self.assertIn('min(0.75, H.study_fraction(node_id))', book_research)
        self.assertIn('add_research_recollected(node_id, H)', book_pages)
        self.assertIn('!length(research_recollected)', book)
        self.assertIn('length(original.research_recollected_list())', printing)
        self.assertIn('var/printing_ink = 0', printing)
        self.assertIn('load_printing_ink(W, user)', slots)
        self.assertIn('has_research_recollected(node_id) ? 0.35 : milestone_bill_scale(node_id, H)', bills)

    def test_amnesia_fog_blocks_writing_teaching_and_read_aloud(self):
        self.assertIn('H.has_amnesia_fog()', read('code/modules/research_tree/book_pages.dm'))
        self.assertIn('H.has_amnesia_fog()', read('code/modules/research_tree/read_aloud.dm'))
        self.assertIn('!teacher.has_amnesia_fog()', read('code/modules/research_tree/book_distribution.dm'))
        self.assertIn('researcher.has_amnesia_fog() ? 0.5 : 1', read('code/modules/research_tree/book_research.dm'))

    def test_verifier_fixes_recollected_ui_containers_hooks_and_loss_text(self):
        book_research = read('code/modules/research_tree/book_research.dm')
        book_interface = read('code/modules/research_tree/book_interface.dm')
        era_loss = read('code/modules/research_tree/era_loss.dm')
        morgue = read('code/game/objects/structures/morgue.dm')
        organs = read('code/modules/organs/organ_external.dm')
        activity = read('code/modules/player_activity/player_activity.dm')
        legacy = read('code/modules/research_tree/death_legacy.dm')
        self.assertIn('!source.holds_research_chapter(node_id) && !is_recollected', book_research)
        self.assertIn('chapter_reading_choices(H, chapters + recollected)', book_research)
        self.assertIn('var/list/recollected_ids = research_recollected_list()', book_interface)
        self.assertIn('while (A && !isturf(A))', era_loss)
        self.assertIn('death_legacy_upgrade(M, 4, "cremated")', morgue)
        self.assertIn('death_legacy_upgrade(owner, 3, "decapitated")', organs)
        self.assertIn('if(!H.get_organ("head")) return "decapitated"', activity)
        self.assertIn('record["death_id"] != expected_id', legacy)
        self.assertIn('/proc/death_legacy_tier_loss_text(', legacy)
        self.assertNotIn('prev_pending["returns"] = clamp', legacy)

    def test_tier_3_to_5_strips_last_rites(self):
        legacy = read('code/modules/research_tree/death_legacy.dm')
        self.assertIn('if (new_tier >= 3)\n\t\tcorpse.strip_last_rites()', legacy)
        self.assertIn('if (tier >= 3)\n\t\tH.strip_last_rites()', legacy)


if __name__ == '__main__':
    unittest.main()
