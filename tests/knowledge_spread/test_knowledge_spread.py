#!/usr/bin/env python3
"""Offline source contracts for knowledge spreading with a lag."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


class KnowledgeSpreadTests(unittest.TestCase):
    def test_the_module_is_compiled_in(self):
        self.assertIn('#include "code\\modules\\research_tree\\knowledge_spread.dm"', read('civ13.dme'))

    def test_the_lags_are_server_config_with_the_agreed_defaults(self):
        configuration = read('code/datums/configuration.dm')
        self.assertRegex(configuration, r'var/knowledge_spreading_eras = 2\b')
        self.assertRegex(configuration, r'var/knowledge_common_eras = 4\b')
        self.assertIn('if ("knowledge_spreading_eras", "knowledge_common_eras")', configuration)
        config = read('config/config.txt')
        self.assertRegex(config, r'(?m)^KNOWLEDGE_SPREADING_ERAS 2$')
        self.assertRegex(config, r'(?m)^KNOWLEDGE_COMMON_ERAS 4$')

    def test_only_book_research_worlds_spread_knowledge(self):
        module = read('code/modules/research_tree/knowledge_spread.dm')
        band = module[module.index('/proc/knowledge_band(node_id)'):module.index('/proc/knowledge_band_name')]
        self.assertIn('!map.book_research_enabled()', band)
        self.assertIn('N.mode == RESEARCH_MODE_BOOK', band)

    def test_the_research_windows_name_the_band(self):
        self.assertIn('"era_name" = research_era_label(N)', read('code/modules/research_tree/tech_tree_view.dm'))
        book = read('code/modules/research_tree/book_interface.dm')
        self.assertIn('out["era_name"] = research_era_label(N)', book)
        self.assertNotIn('ordinal_age_name(N.era_tier)', book)

    def test_common_knowledge_reaches_new_and_living_characters(self):
        module = read('code/modules/research_tree/knowledge_spread.dm')
        login = module[module.index('/mob/living/human/Login()'):]
        self.assertLess(login.index('..()'), login.index('grant_common_knowledge()'))
        self.assertLess(login.index('if (awake_for_era_benefits())'), login.index('grant_common_knowledge()'))
        grant = module[module.index('/mob/living/human/proc/grant_common_knowledge'):module.index('/mob/living/human/Login()')]
        self.assertIn('stat == DEAD', grant)
        self.assertIn('recipe_knowledge_exempt()', grant)
        book = read('code/modules/research_tree/book_research.dm')
        finished = book[book.index('/obj/map_metadata/proc/book_research_node_finished'):]
        self.assertIn('var/next_era = persistence ? min(N.era_tier, ordinal_age + 1) : N.era_tier', finished)
        self.assertLess(finished.index('ordinal_age = next_era'), finished.index('knowledge_era_advanced()'))

    def test_only_awake_characters_share_an_era_advance(self):
        module = read('code/modules/research_tree/knowledge_spread.dm')
        awake = module.split('/mob/living/human/proc/awake_for_era_benefits()', 1)[1].split('\n\n', 1)[0]
        for part in ('stat != DEAD', '!inducedSSD', 'research_presence()'):
            self.assertIn(part, awake)
        advanced = module.split('/proc/knowledge_era_advanced()', 1)[1].split('\n\n', 1)[0]
        self.assertIn('H.awake_for_era_benefits() && H.grant_common_knowledge()', advanced)
        # Sleepers catch up from what is common when they wake.
        helpers = read('code/game/mob/living/carbon/human/human_helpers.dm')
        for proc in ('/mob/living/human/verb/mob_wakeup()', '/mob/living/human/proc/finish_wake_up()'):
            body = helpers.split(proc, 1)[1].split('\n/', 1)[0]
            self.assertLess(body.index('inducedSSD = FALSE'), body.index('grant_common_knowledge()'))
        self.assertIn('!H.inducedSSD', read('code/modules/accolades/accolades.dm').split('/proc/accolade_era_research(faction)', 1)[1].split('\n\n', 1)[0])

    def test_losing_an_era_takes_nothing_back(self):
        lose = read('code/modules/research_tree/era_loss.dm').split('/obj/map_metadata/proc/lose_era()', 1)[1]
        self.assertNotIn('known_recipe_nodes', lose)
        self.assertNotIn('forget_recipe_knowledge', lose)

    def test_spreading_subjects_are_quicker_to_learn(self):
        self.assertRegex(read('code/modules/research_tree/_research_tree_defines.dm'), r'#define KNOWLEDGE_SPREADING_STUDY 0\.5\b')
        self.assertIn('* knowledge_study_mult(node_id)', read('code/modules/research_tree/scholar_tools.dm'))
        self.assertIn('knowledge_band(N.id) == KNOWLEDGE_SPREADING) ? 1 : TRADE_LATE_CAP', read('code/modules/research_tree/trade_learning.dm'))
        book = read('code/modules/research_tree/book_interface.dm')
        # The bench's compact estimate still applies the rate directly. The
        # book window applies it through the same timing helper as the wait.
        self.assertIn('BOOK_STUDY_TIME(N.era_tier) * knowledge_study_mult(node_id) / desk', book)
        window = book.split('/obj/item/weapon/book/proc/research_book_ui_data', 1)[1]
        self.assertIn('research_chapter_study_time(H, N, written_in, tutor)', window)
        research = read('code/modules/research_tree/book_research.dm')
        timing = research.split('/proc/research_chapter_study_time(', 1)[1].split('/proc/study_research_source(', 1)[0]
        self.assertIn('H.scholar_study_time(N.era_tier, N.id)', timing)

    def test_rediscovery_costs_a_third_at_the_bench_only(self):
        self.assertRegex(read('code/modules/research_tree/_research_tree_defines.dm'), r'#define KNOWLEDGE_REDISCOVERY_RATE 3\b')
        research = read('code/modules/research_tree/book_research.dm')
        self.assertEqual(research.count('knowledge_rediscovery_rate('), 1)
        tick = research[research.index('if (B.add_research_work(assigned_node, round(base_tick_rate'):]
        self.assertIn('* knowledge_rediscovery_rate(assigned_node) *', tick[:tick.index('\n')])
        book = read('code/modules/research_tree/book_interface.dm')
        self.assertIn('* late_bench_rate(N) * knowledge_rediscovery_rate(node_id) *', book)
        self.assertIn('"Spreading knowledge, already known in the world"', book)
        # Samples, field work, prototypes and compared notes keep their usual shares.
        for path in ('field_work.dm', 'subject_prototypes.dm', 'compare_notes.dm', 'naturalist_finds.dm'):
            self.assertNotIn('knowledge_rediscovery_rate', read('code/modules/research_tree/' + path))

    def test_the_band_is_not_saved(self):
        module = read('code/modules/research_tree/knowledge_spread.dm')
        self.assertIsNone(re.search(r'map_storage_saved_vars|round_state', module))


if __name__ == '__main__':
    unittest.main()
