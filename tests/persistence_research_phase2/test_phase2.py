#!/usr/bin/env python3
"""Offline regression tests for Persistence Research Phase 2 (Zero-Timer Active Discovery Engine)."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


class PersistenceResearchPhase2Tests(unittest.TestCase):
    def test_files_in_dme_and_zero_eager_globals(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\research_tree\\research_tasks.dm"', dme)
        self.assertIn('#include "code\\modules\\research_tree\\research_trials.dm"', dme)
        for path in ('code/modules/research_tree/research_tasks.dm', 'code/modules/research_tree/research_trials.dm'):
            src = read(path)
            self.assertNotIn('var/global/list/', src)

    def test_passive_timers_and_solo_penalties_retired(self):
        book_research = read('code/modules/research_tree/book_research.dm')
        node = read('code/modules/research_tree/research_node.dm')
        team = read('code/modules/research_tree/team_research.dm')
        practice = read('code/modules/research_tree/scholar_practice.dm')
        tools = read('code/modules/research_tree/scholar_tools.dm')
        self.assertNotIn('if (book_mode())\n\t\treturn', book_research)
        self.assertIn('if (PN.mode == RESEARCH_MODE_PROTOTYPE && !(map && map.book_research_enabled()))', node)
        self.assertIn('if (map?.book_research_enabled())\n\t\t\treturn round(1 + helper_bonus(node_id, lead), 0.01)', team)
        self.assertIn('works as a passive desk prop near a research bench', practice)
        self.assertIn('if (map?.book_research_enabled())\n\t\treturn 1', tools)

    def test_halved_study_write_times_and_soft_competence(self):
        defs = read('code/__defines/research.dm')
        schol = read('code/modules/research_tree/scholarship.dm')
        self.assertIn('#define BOOK_WRITE_TIME(tier) (300 + 150 * max(0, tier))', defs)
        self.assertIn('#define BOOK_STUDY_TIME(tier) (300 + 150 * max(0, tier))', defs)
        self.assertIn('"digital_computing" = "engineering"', schol)
        self.assertIn('"digital_networks" = "engineering"', schol)
        self.assertIn('if (map?.book_research_enabled())\n\t\treturn TRUE', schol)

    def test_four_pillars_and_milestone_proof_model(self):
        tasks = read('code/modules/research_tree/research_tasks.dm')
        trials = read('code/modules/research_tree/research_trials.dm')
        field_work = read('code/modules/research_tree/field_work.dm')
        self.assertIn('/proc/milestone_state_for(', tasks)
        self.assertIn('/proc/milestone_dp_target(', tasks)
        self.assertIn('/proc/milestone_bill_scale(', tasks)
        self.assertIn('/proc/note_research_event(', tasks)
        self.assertIn('/proc/note_experimental_craft(', tasks)
        self.assertIn('/proc/note_physical_contact(', tasks)
        self.assertIn('/proc/book_compare_notes_union(', tasks)
        self.assertIn('note_research_event(H, activity, null, amount)', field_work)
        self.assertIn('/proc/expected_competence_for(', trials)
        self.assertIn('/mob/living/human/proc/effective_competence_for(', trials)
        self.assertIn('/proc/research_trial_odds(', trials)
        self.assertIn('/obj/structure/research_bench/proc/log_findings_to_bench(', trials)
        self.assertIn('/obj/structure/research_bench/proc/inspect_nearby_structure(', trials)
        self.assertIn('/mob/living/human/proc/note_reference_craft(', trials)

    def test_drafts_are_measured_against_their_point_target(self):
        # A chapter finishes on milestone_dp_target(); a share of the old tick
        # cost read 161% and put late prototypes and demonstrations out of reach.
        tasks = read('code/modules/research_tree/research_tasks.dm')
        self.assertIn('/proc/chapter_points_needed(', tasks)
        self.assertIn('var/needed = milestone_dp_target(node_id)', tasks)
        self.assertNotIn('cost_ticks', read('code/modules/research_tree/book_interface.dm'))
        book = read('code/modules/research_tree/book_research.dm')
        self.assertNotIn('/ N.cost_ticks', book)
        self.assertNotIn('AN.cost_ticks', book)
        self.assertIn('max(1, chapter_points_needed(node_id)) * DEMO_KIT_SHARE', read('code/modules/research_tree/demonstrations.dm'))
        protos = read('code/modules/research_tree/subject_prototypes.dm')
        self.assertNotIn('N.cost_ticks * SUBJECT_PROTO_SHARE', protos)
        self.assertEqual(protos.count('max(1, chapter_points_needed(node_id)) * SUBJECT_PROTO_SHARE'), 2)

    def test_inspired_charges_and_rebalanced_bills(self):
        mood = read('code/game/mob/living/carbon/human/mood_living.dm')
        bills = read('code/modules/research_tree/era_bills.dm')
        self.assertIn('gain_inspired_charges(', mood)
        self.assertIn('milestone_bill_scale(node_id, H)', bills)
        self.assertIn('"nuclear_power" = list("uranium" = 15, "lead" = 50, "steel" = 60, "concrete" = 40)', bills)

    def test_questboard_ui_actions_and_badges(self):
        bench = read('code/modules/research_tree/research_bench.dm')
        iface = read('code/modules/research_tree/book_interface.dm')
        tsx = read('tgui/src/interfaces/Research.tsx')
        for action in ('"log_findings"', '"inspect_structure"'):
            self.assertIn(action, bench)
        for key in ('"milestone_label"', '"dp_target"', '"trial_odds"', '"prop_bonus"', '"inspired"', '"findings"'):
            self.assertIn(key, iface)
        self.assertIn('Log Findings', tsx)
        self.assertIn('Run Experiment', tsx)
        self.assertIn('Inspect Nearby Structure (15s)', tsx)
        self.assertIn('Trial odds:', tsx)

    def test_verifier_fixes_no_softlock_event_aliases_storeys_and_guards(self):
        tasks = read('code/modules/research_tree/research_tasks.dm')
        trials = read('code/modules/research_tree/research_trials.dm')
        compare = read('code/modules/research_tree/compare_notes.dm')
        practice = read('code/modules/research_tree/practice_work.dm')
        bills = read('code/modules/research_tree/era_bills.dm')
        bench = read('code/modules/research_tree/research_bench.dm')
        self.assertIn('/proc/normalize_research_event_id(', tasks)
        self.assertIn('/proc/research_event_all_nodes(', tasks)
        self.assertIn('exp_recipes_credited', tasks)
        self.assertIn('exp_fail_dp', tasks)
        self.assertIn('PILLAR_B_FAIL_MAX', tasks)
        self.assertIn('storey_out_of_reach(user, RB)', tasks)
        self.assertIn('storey_out_of_reach(src, I)', trials)
        self.assertIn('storey_out_of_reach(src, O)', trials)
        self.assertIn('storey_out_of_reach(src, target)', trials)
        self.assertIn('/obj/structure/research_bench/proc/run_experimental_trial(', trials)
        self.assertIn('book_compare_notes_union(fuller, lesser, node_id, H)', compare)
        self.assertIn('CH.note_reference_craft(node_id)', practice)
        self.assertIn('milestone_bill_scale(node_id, H)', bills)
        self.assertIn('"run_experiment"', bench)
        self.assertLess(trials.index('if (room <= 0)\n\t\t\tcontinue'), trials.index('H.field_findings -= ev'))

    def test_stone_age_fieldwork_and_trial_limit_warning(self):
        tasks = read('code/modules/research_tree/research_tasks.dm')
        trials = read('code/modules/research_tree/research_trials.dm')
        self.assertIn('"basic_furniture"', tasks)
        self.assertIn('"stone_arms"', tasks)
        self.assertNotIn('"stone_age_arms"', tasks)
        self.assertIn('research_inspectable(H, O, assigned_node)', trials)
        self.assertIn('trial limit', trials)


if __name__ == '__main__':
    unittest.main()
