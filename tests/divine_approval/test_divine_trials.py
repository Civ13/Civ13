"""Source contracts: trials, promotion and Champions (staff gods plan PR 5). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_trials_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


TRIALS = read('code/modules/divine/divine_trials.dm')
MENUS = read('code/modules/admin/verbs/divine_trials.dm')
BALANCE = json.loads(read('config/god_balance.json'))


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivineTrialSources(unittest.TestCase):
    def test_built_hidden_and_lazy(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\divine_trials.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\divine_trials.dm"', dme)
        self.assertIn('Hidden mechanic: keep it', TRIALS)
        self.assertIn('var/global/list/divine_voice_last = null', TRIALS)
        self.assertNotIn('input(', TRIALS.replace('player_input(', ''))
        self.assertNotIn('/mob/living/human/verb/', TRIALS)

    def test_balance(self):
        self.assertEqual(BALANCE['trials_open'], 3)
        self.assertEqual(BALANCE['trial_days'], 14)
        self.assertTrue(BALANCE['enabled']['trials'])

    def test_posting_is_capped_and_logged(self):
        post = body(TRIALS, '/proc/divine_trial_post(')
        self.assertIn('god_feature_enabled("trials")', post)
        self.assertIn('faith_god_faiths(god)', post)
        self.assertIn('god_balance_num("trials_open", 3)', post)
        self.assertIn('pantheon_load(TRUE)', post)
        self.assertIn('divine_log_add(', post)

    def test_progress_needs_verified_members(self):
        note = body(TRIALS, '/proc/divine_trial_note(')
        self.assertIn('H.magic_allowed()', note)
        self.assertIn('magic_access_applies()', note)
        self.assertIn('faith_god_of(H.religion)', note)

    def test_hooks(self):
        worship = read('code/game/mob/groups/faith_worship.dm')
        self.assertIn('if (M.faith_uplift(fervor))\n\t\t\tdivine_trial_note(M, "worship", 1, A)', worship)
        self.assertIn('divine_trial_note(M, "pilgrimage", 1, A)', worship)
        self.assertIn('divine_trial_note(src, "offer", value, A)', read('code/modules/divine/divine_favour.dm'))
        self.assertIn('divine_trial_note(user, "burial", ., src)', read('code/modules/research_tree/death_burial.dm'))
        self.assertIn('divine_voice_remember(key, msg)', read('code/modules/divine/divine_voice.dm'))
        self.assertIn('divine_champion_refresh_verbs()', body(read('code/modules/divine/covenant.dm'), '/mob/living/human/proc/divine_refresh_verbs()'))
        self.assertIn('past_cap = FALSE', read('code/game/mob/groups/faith_houses.dm'))

    def test_promotion_never_touches_the_head(self):
        promote = body(TRIALS, '/proc/divine_promote(')
        self.assertIn('list("member", "novice", "clergy")', promote)
        self.assertIn('H.faith_rank_now() == "head"', promote)
        self.assertIn('faith_log_change', promote)
        self.assertIn('divine_log_add(', promote)

    def test_champion_rules(self):
        refusal = body(TRIALS, '/proc/divine_champion_refusal(')
        for needle in ('magic_key_allowed(key)', 'divine_is_admin_staff(key)', 'pantheon_player(god) == key', 'H.divine_avatar_god', 'faith_god_faiths(god)'):
            self.assertIn(needle, refusal)
        self.assertNotIn('divine_identity_is_staff(', refusal)

    def test_trial_notices_iterate_clients_directly(self):
        reward = body(TRIALS, '/proc/divine_trial_reward(')
        self.assertIn('for (var/client/C in divine_staff_for(god))', reward)
        self.assertNotIn('directory[who]', reward)

    def test_menus_are_staff_and_claim_checked(self):
        for path in ('/client/proc/divine_trials_menu(', '/client/proc/divine_promote_menu(', '/client/proc/divine_champion_menu('):
            menu = body(MENUS, path)
            self.assertIn('divine_rights()', menu)
            self.assertIn('divine_claim_of(src) != god', menu)
        patron = read('code/modules/admin/verbs/divine_patron.dm')
        for action in ('Trials', 'Promote or demote', 'Champion'):
            self.assertIn(f'"{action}"', patron)


    def test_saints(self):
        saints = read('code/modules/divine/divine_saints.dm')
        self.assertTrue(BALANCE['enabled']['saints'])
        self.assertEqual(BALANCE['saints_max'], 5)
        clean = body(saints, '/proc/divine_saints_clean(')
        self.assertNotIn('account', clean)  # a saint never names an account
        candidates = body(saints, '/proc/divine_saint_candidates(')
        self.assertIn('H.offered_to_god', candidates)
        self.assertIn('divine_champion_of(god)', candidates)
        self.assertIn('H.stat != DEAD', candidates)
        refusal = body(saints, '/proc/divine_saint_refusal(')
        for gate in ('magic_access_applies()', 'god_feature_enabled("saints")', 'pantheon_god_awake(god)', 'saints_max'):
            self.assertIn(gate, refusal)
        self.assertNotIn('input(', saints)
        self.assertIn('divine_saint_choices(key, entry["name"], divine_identity_label(entry))', read('code/modules/divine/identity.dm'))
        pantheon = read('code/modules/divine/pantheon.dm')
        self.assertIn('divine_saints_clean(row["saints"])', pantheon)
        self.assertIn('divine_saints_line(key)', pantheon)
        self.assertIn('divine_saints_menu(claim)', read('code/modules/admin/verbs/divine_patron.dm'))


if __name__ == '__main__':
    unittest.main()
