"""Source contracts: religion and divine state travel between regions. Never launches BYOND."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
TRAVEL = (ROOT / 'code/modules/persistence/region_travel.dm').read_text(encoding='utf-8')
FAITH = (ROOT / 'code/modules/persistence/region_travel_faith.dm').read_text(encoding='utf-8')


def between(text, start, end):
    return text[text.index(start):text.index(end, text.index(start))]


class TravelFaithSources(unittest.TestCase):
    def test_built(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\persistence\\region_travel_faith.dm"', dme)

    def test_sent_cleaned_and_restored(self):
        self.assertIn('var/list/faith = region_travel_faith()\n\tif(faith)\n\t\tP["faith"] = faith', TRAVEL)
        self.assertIn('var/list/divine = region_travel_divine()\n\tif(divine)\n\t\tP["divine"] = divine', TRAVEL)
        self.assertIn('if((field in P) && !islist(P[field])) return null', TRAVEL)
        self.assertIn('P["faith"] = region_travel_faith_clean(P["faith"])', TRAVEL)
        self.assertIn('P["divine"] = region_travel_divine_clean(P["divine"])', TRAVEL)
        self.assertIn('H.region_travel_restore_faith(P["faith"])', TRAVEL)
        self.assertIn('H.region_travel_restore_divine(P["divine"])', TRAVEL)

    def test_every_religion_field_is_carried(self):
        send = between(FAITH, '/mob/living/human/proc/region_travel_faith()', '/mob/living/human/proc/region_travel_restore_faith')
        restore = between(FAITH, '/mob/living/human/proc/region_travel_restore_faith', '// ---------- what a god gave them')
        for var in ('religion', 'religion_type', 'religion_style', 'religious_clergy', 'religious_leader', 'religious_title', 'faith_rank', 'faith_uplifted_at',
                    'offering_seen_at', 'offering_played', 'burial_faction_seen', 'burial_faction_since', 'faith_points'):
            self.assertIn(var, send, var)
            self.assertIn(var, restore, var)
        # Timers and frozen faith_points still travel when religion == "none".
        self.assertNotIn('if (!istext(religion) || religion == "none")\n\t\treturn null', send)
        divine_send = between(FAITH, '/mob/living/human/proc/region_travel_divine()', '/mob/living/human/proc/region_travel_restore_divine')
        divine_restore = FAITH[FAITH.index('/mob/living/human/proc/region_travel_restore_divine'):]
        for var in ('divine_offered_day', 'divine_offered_today'):
            self.assertIn(var, divine_send, var)
            self.assertIn(var, divine_restore, var)

    def test_every_divine_field_is_carried(self):
        send = between(FAITH, '/mob/living/human/proc/region_travel_divine()', '/mob/living/human/proc/region_travel_restore_divine')
        restore = FAITH[FAITH.index('/mob/living/human/proc/region_travel_restore_divine'):]
        for var in ('divine_patron', 'divine_known', 'divine_slot_spent', 'divine_spent_realtime',
                    'divine_ask', 'divine_joined_at', 'divine_policy_version',
                    'arcane_renounced', 'faith_dormant_of', 'faith_days', 'faith_link_cid', 'faith_link_ip', 'arcane_apostate_of', 'arcane_apostate_at', 'arcane_apostate_uses', 'arcane_apostate_fades',
                    'arcane_gathers_spent', 'arcane_gathers_since', 'arcane_communed_at',
                    'heteromorph_id', 'heteromorph_colour', 'heteromorph_granted_by', 'heteromorph_cooldown_until'):
            self.assertIn(var, send, var)
            self.assertIn(var, restore, var)
        self.assertIn('divine_refresh_verbs()', restore)

    def test_taboo_record_travels(self):
        self.assertIn('"taboo" = taboo_travel()', FAITH)
        self.assertIn('taboo_travel_clean(D["taboo"])', FAITH)
        self.assertIn('taboo_travel_restore(D["taboo"])', FAITH)
        core = (ROOT / 'code/modules/divine/taboo_core.dm').read_text(encoding='utf-8')
        send = between(core, '/mob/living/human/proc/taboo_travel()', '/proc/taboo_travel_clean')
        restore = core[core.index('/mob/living/human/proc/taboo_travel_restore'):]
        for var in ('taboo_acts', 'taboo_seen', 'taboo_nodes', 'taboo_refused', 'taboo_titles', 'taboo_stain', 'taboo_ruin',
                    'taboo_hoard', 'taboo_last_threshold_at', 'taboo_day', 'taboo_day_count', 'taboo_sacrifice_day',
                    'taboo_last_act_at', 'taboo_stain_checked_at', 'taboo_stain_by', 'taboo_refused_end_day',
                    'taboo_faces_until', 'taboo_allegiance_day',
                    'taboo_return_state', 'taboo_unnamed_day', 'taboo_unnamed_until'):
            self.assertIn(var, send, var)
            self.assertIn(var, restore, var)

    def test_land_bound_ids_wait_in_their_land(self):
        self.assertIn('region_travel_divine_land_clean(list("altars" = arcane_altar_spots))', FAITH)
        self.assertIn('region_travel_divine_take_back()', FAITH)
        for path in ('code/modules/divine/repository.dm', 'code/modules/divine/repository_tiers.dm'):
            self.assertIn('magic_repos_kept().len + magic_kept_elsewhere() >= magic_repo_allowance()', (ROOT / path).read_text(encoding='utf-8'), path)
        altars = (ROOT / 'code/modules/divine/arcane_altars.dm').read_text(encoding='utf-8')
        self.assertEqual(altars.count('arcane_my_altars().len + magic_elsewhere_count("altars") >= ARCANE_ALTARS_EACH'), 2)
        self.assertNotIn('arcane_my_altars().len >= ARCANE_ALTARS_EACH', altars)

    def test_repositories_and_ties_travel_with_their_lands(self):
        self.assertIn('magic_tie_mark_away(src)', FAITH)
        for key in ('"kept" = magic_kept_repos', '"registered" = magic_registered_repos', '"repo_lands" = region_travel_repo_lands()', '"tie_id" = magic_tie_id'):
            self.assertIn(key, FAITH, key)
        for var in ('magic_kept_repos = D["kept"]', 'magic_registered_repos = D["registered"]', 'magic_repo_lands = D["repo_lands"]', 'magic_tie_id = D["tie_id"]'):
            self.assertIn(var, FAITH, var)
        repo = (ROOT / 'code/modules/divine/repository.dm').read_text(encoding='utf-8')
        self.assertIn('/proc/magic_region_here()', repo)
        self.assertIn('restored && !magic_repo_kept_away(', repo)
        ties = (ROOT / 'code/modules/divine/repository_ties.dm').read_text(encoding='utf-8')
        for proc in ('/proc/magic_tie_mark_away(', '/obj/proc/magic_tie_here(', 'magic_repo_target_lands'):
            self.assertIn(proc, ties, proc)
        self.assertIn('magic_repo_home_land', (ROOT / 'code/modules/divine/repository_upkeep.dm').read_text(encoding='utf-8'))

    def test_file_local_defines_undefined(self):
        for name in ('REGION_TRAVEL_FAITH_TEXT', 'REGION_TRAVEL_DIVINE_IDS', 'REGION_TRAVEL_DIVINE_LANDS'):
            self.assertIn('#define ' + name, FAITH)
            self.assertIn('#undef ' + name, FAITH)


if __name__ == '__main__':
    unittest.main()
