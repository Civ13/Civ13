"""Source contracts: the offering of the self, rite core (docs/ritual-offering-plan.md, PR 1). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/offering_probe.dm 300
"""
from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


RITE = read('code/game/mob/groups/faith_offering.dm')
BURIAL = read('code/modules/research_tree/death_burial.dm')
LEGACY = read('code/modules/research_tree/death_legacy.dm')
ADMIN = read('code/modules/admin/verbs/offering_admin.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class OfferingSources(unittest.TestCase):
    def test_built_and_switched_on_with_rank(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\game\\mob\\groups\\faith_offering.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\offering_admin.dm"', dme)
        balance = json.loads(read('config/offering_balance.json'))
        self.assertIs(balance['enabled'], True)  # switched on with Offering rank (PR 2)
        self.assertEqual((balance['max_rank'], balance['rank_bonus']), (5, 0.04))
        self.assertEqual((balance['min_days'], balance['min_hours'], balance['min_subjects'], balance['min_scholarship'], balance['cooldown_days']), (7, 10, 15, 50, 14))
        enabled = body(RITE, '/proc/offering_enabled()')
        self.assertIn('offering_switch == FALSE', enabled)
        self.assertIn('map.persistence', enabled)
        self.assertIn('var/global/list/offering_balance_cache = null', RITE)

    def test_gates(self):
        refusal = body(RITE, '/mob/living/human/proc/offering_refusal()')
        for gate in ('verified_discord_id(ckey)', 'divine_is_own_god()', 'justice_custody_court', 'justice_death_court',
                     'offering_hurt_at', 'offering_seen_at', 'offering_played', 'min_subjects', 'cooldown_days', 'restrained()'):
            self.assertIn(gate, refusal)
        leader = body(RITE, '/mob/living/human/proc/offering_leader_refusal(')
        self.assertIn('faith_sanct_blocks(TRUE)', leader)
        self.assertIn('owner_key_account(', leader)
        self.assertIn('computer_id', leader)

    def test_two_confirmations_and_vigil(self):
        rite = body(RITE, '/mob/living/human/proc/offering_rite(')
        self.assertEqual(rite.count('player_alert(H, '), 2)
        self.assertIn('offering_vigil_holds(', rite)
        self.assertLess(rite.index('offering_vigil_holds('), rite.rindex('offering_complete('))

    def test_record_before_death(self):
        done = body(RITE, '/proc/offering_complete(')
        self.assertLess(done.index('shared_records.add(H.ckey, "offering"'), done.index('H.death()'))
        self.assertLess(done.index('H.offered_to_god = TRUE'), done.index('H.death()'))
        self.assertIn('H.offered_to_god = FALSE', done)  # kept alive: nothing given

    def test_revival_and_burial_split(self):
        self.assertIn('return body_desecrated || offered_to_god', body(BURIAL, '/mob/living/human/proc/body_unrevivable()'))
        self.assertIn('return body_desecrated', body(BURIAL, '/mob/living/human/proc/body_unburiable()'))
        refuses = body(BURIAL, '/obj/structure/religious/grave/proc/burial_refuses()')
        self.assertIn('body_unburiable()', refuses)
        self.assertNotIn('body_unrevivable()', refuses)
        self.assertIn('offering_tick()', body(BURIAL, '/mob/living/human/proc/burial_faction_tick()'))

    def test_death_legacy_keeps_nothing(self):
        note = body(LEGACY, '/proc/death_legacy_note(')
        offered = note.split('if (H.offered_to_god)', 1)[1].split('return', 1)[0]
        self.assertIn('record["offered"] = 1', offered)
        self.assertIn('record["weak"] = 0', offered)
        self.assertNotIn('record["kept"] = 1', offered)
        self.assertLess(note.index('if (H.offered_to_god)'), note.index('record["kept"] = 1'))

    def test_offering_rank(self):
        self.assertIn('length(offering_records(ckey))', body(RITE, '/proc/offering_rank_of('))
        rank = body(RITE, '/mob/living/human/proc/offering_rank()')
        self.assertIn('world.time - offering_rank_read_at > 3000', rank)  # never a disk read per gain
        learning = body(RITE, '/mob/living/human/proc/offering_learning_m(')
        self.assertIn('map.persistence', learning)
        self.assertIn('study && inheritors_insight_until > world.realtime', learning)  # the heir's blessing: study only
        traits = read('code/game/mob/living/carbon/human/playstyle_traits.dm')
        self.assertIn('offering_learning_m()', body(traits, '/mob/living/human/proc/trait_skill_gain_mult('))
        self.assertIn('offering_learning_m(TRUE)', body(traits, '/mob/living/human/proc/trait_scholarship_gain_mult('))
        self.assertIn('offering_learning_m(TRUE)', body(read('code/modules/research_tree/scholar_tools.dm'), '/mob/living/human/proc/scholar_study_time('))
        self.assertIn('offering_learning_m(TRUE)', body(read('code/modules/research_tree/scholarship.dm'), '/mob/living/human/proc/scholar_research_rate('))
        self.assertIn('"devoted" = list("Devoted"', read('code/modules/accolades/accolades.dm'))
        self.assertIn('accolade_meet(H.ckey, "devoted")', body(RITE, '/proc/offering_complete('))

    def test_god_favour_hidden(self):
        favour = read('code/modules/divine/offering_favour.dm')
        self.assertIn('Hidden mechanic: keep it out', favour)
        self.assertNotIn('Hidden mechanic', RITE.split('\n', 3)[0])  # the rite itself is public
        self.assertIn('offering_god_catalogue()', read('code/modules/divine/faith_gods.dm'))
        gain = body(favour, '/proc/offering_god_favour(')
        self.assertIn('offering_god_accepting(faith)', gain)
        self.assertIn('R.magic_repo_capacity * OFFERING_TEMPLE_SHARE', gain)
        self.assertIn('god_might_martyr(god, ', gain)
        self.assertIn('ward_refill(R, amount, "martyr")', gain)  # never scaled by might
        self.assertNotIn('key_name', gain.split('log_game', 1)[0])  # the god is never told who
        self.assertIn('offering_god_favour(H, H.religion, K, account)', body(RITE, '/proc/offering_complete('))

    def test_heir(self):
        refusal = body(RITE, '/mob/living/human/proc/offering_heir_refusal(')
        for gate in ('verified_discord_id(M.ckey)', 'owner_key_account(', 'computer_id', 'playtime_hours(M.ckey)', 'heir_cooldown_days'):
            self.assertIn(gate, refusal)
        bless = body(RITE, '/proc/offering_bless_heir(')
        self.assertIn('shared_records.add(heir.ckey, "offering_heir"', bless)
        self.assertNotIn('known_recipe_nodes', bless)  # no knowledge passes
        travel = read('code/modules/persistence/region_travel_faith.dm')
        self.assertIn('.["insight"] = region_travel_faith_time(F["insight"])', travel)
        self.assertIn('inheritors_insight_until = F["insight"]', travel)
        self.assertIn('var/inheritors_insight_until = 0', RITE)

    def test_unwilling(self):
        unwilling = read('code/modules/divine/offering_unwilling.dm')
        complete = body(unwilling, '/proc/offering_unwilling_complete(')
        self.assertIn('taboo_record_act(leader, "unwilling_offering", V)', complete)
        self.assertIn('taboo_stance(god, "severed") == "sanctioned"', complete)
        self.assertNotIn('god_might_martyr', unwilling)  # never martyr might
        self.assertNotIn('shared_records.add', unwilling)  # never Offering rank
        self.assertNotIn('offered_to_god = TRUE', unwilling)  # never a full wipe
        self.assertIn('"unwilling_offering" = list("severed", "victim"', read('code/modules/divine/taboo_core.dm'))
        taboo = json.loads(read('config/taboo_balance.json'))
        self.assertIn('unwilling_offering', taboo['stance_exempt'])
        self.assertIn('if ("sacrificed")', LEGACY)
        self.assertIn('loss = list(0, 0.4, 0, 6)', LEGACY)
        self.assertIn('if (H.offering_sacrificed)', LEGACY)
        self.assertIn('if (V.offering_sacrificed)', read('code/modules/divine/taboo_hooks.dm'))
        self.assertIn('offering_unwilling_rite(H, A)', body(RITE, '/mob/living/human/proc/offering_lead('))

    def test_memorial(self):
        memorial = read('code/game/mob/groups/faith_memorial.dm')
        self.assertIn('. += memorial_mark(user)', BURIAL)
        self.assertIn('. += memorial_rite(user)', BURIAL)
        self.assertIn('. += memorial_feast(here)', BURIAL)
        self.assertIn('memorial_examine(user)', read('code/modules/1713/stone_age_rites.dm'))
        refusal = body(memorial, '/proc/memorial_refusal(')
        self.assertIn('already buried', refusal)
        self.assertIn('burial_hash(mine) == M["account"]', refusal)
        for forbidden in ('death_legacy_record', 'known_recipe_nodes', 'offered_to_god = FALSE', 'revive('):
            self.assertNotIn(forbidden, memorial)  # nothing returns
        self.assertIsNone(re.search(r'\bgods?\b', memorial, re.I))  # gods stay hidden
        self.assertIn('/proc/offering_memorial_honoured(', read('code/modules/divine/offering_favour.dm'))

    def test_staff_menu(self):
        self.assertIn('check_rights(R_ADMIN)', body(ADMIN, '/client/proc/offering_admin_menu()'))
        self.assertIn('offering_admin_menu()', read('code/modules/admin/verbs/divine_patron.dm'))
        self.assertIn('H.offering_lead(src)', read('code/game/mob/groups/religions.dm'))

    def test_probe_registered(self):
        select = read('scripts/select-ci.py')
        self.assertIn("'tests/divine_approval/test_offering.py'", select)
        self.assertIn("'tests/divine_approval/offering_probe.dm'", select)
        self.assertIn("'tests/divine_approval/test_offering.py'", read('scripts/ci_baseline.py'))


if __name__ == '__main__':
    unittest.main()
