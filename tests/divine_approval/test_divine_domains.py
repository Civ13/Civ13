"""Source contracts: domain acts (playable gods expansion step 1). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_domains_probe.dm 300
"""
from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


ACTS = read('code/modules/divine/divine_domains.dm')
MENU = read('code/modules/admin/verbs/divine_domains.dm')
PANTHEON = read('code/modules/divine/pantheon.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivineDomainSources(unittest.TestCase):
    def test_built_hidden_and_lazy(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\divine_domains.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\divine_domains.dm"', dme)
        self.assertIn('Hidden mechanic: keep it out', ACTS)
        self.assertIn('var/global/list/divine_blessings_here = null', ACTS)
        self.assertNotIn(' input(', ACTS)  # menus live under admin/verbs

    def test_every_domain_has_one_priced_act(self):
        domains = set(re.findall(r'"([a-z]+)"', body(PANTHEON, '/proc/pantheon_domains()').split('domains = list(', 1)[1].split(')', 1)[0]))
        acts = dict(re.findall(r'\n\t\t\t"([a-z]+)" = list\("[^"]+", "([a-z]+)"', ACTS))
        balance = json.loads(read('config/god_balance.json'))
        self.assertEqual(len(domains), 18)
        self.assertEqual(set(acts), domains)
        self.assertEqual(set(balance['act_costs']), domains)
        self.assertEqual(set(acts.values()), {'site', 'spot', 'wind', 'follower', 'pair'})
        self.assertTrue(balance['enabled']['domains'])
        self.assertEqual(balance['act_daily'], 3)
        self.assertEqual(balance['domain_change_days'], 30)

    def test_one_gate_and_one_payment(self):
        refusal = body(ACTS, '/proc/divine_act_refusal(')
        for gate in ('magic_access_applies()', 'god_feature_enabled("domains")', 'pantheon_god_awake(god)',
                     'divine_has_domain(god, act)', 'act_daily', 'divine_act_cost(god, act)'):
            self.assertIn(gate, refusal)
        pay = body(ACTS, '/proc/divine_act_pay(')
        self.assertIn('pantheon_daily_use(god, "act"', pay)
        self.assertIn('divine_spend_shared(', pay)
        for proc in ('at_site', 'lightning', 'wind', 'on_person', 'on_pair'):
            work = body(ACTS, '/proc/divine_act_%s(' % proc)
            self.assertIn('divine_act_refusal(god', work)
            self.assertIn('divine_act_pay(god', work)
            self.assertIn('log_game(', work)
        for proc in ('/proc/divine_person_act_refusal(', '/proc/divine_pair_refusal('):
            self.assertIn('divine_person_refusal(H, player_ckey)', body(ACTS, proc))

    def test_lightning_warns_and_never_kills(self):
        call = body(ACTS, '/proc/divine_act_lightning(')
        self.assertLess(call.index('about to strike'), call.index('addtimer('))
        strike = body(ACTS, '/proc/divine_lightning_strike(')
        self.assertIn('H.health > H.maxHealth * 0.5', strike)
        self.assertIn('divine_is_own_god()', strike)
        self.assertIn('rod.take_strike()', strike)
        self.assertNotIn('weather_lightning_fire', strike)

    def test_pairs_agree_first(self):
        ask = body(ACTS, '/proc/divine_act_ask_pair(')
        answer = body(ACTS, '/proc/divine_pair_ask(')
        self.assertIn('player_alert(H', answer)
        self.assertLess(answer.index('agreed.len < 2'), answer.index('divine_act_on_pair('))
        self.assertNotIn('divine_act_pay(', ask + answer)

    def test_hooks(self):
        for path, needle in (
                ('code/game/mob/living/carbon/human/human_life.dm', 'divine_sun_warmth(src, loc_temp)'),
                ('code/modules/1713/crop_frost.dm', 'divine_blessed("sun", src)'),
                ('code/modules/1713/weather_fog.dm', 'divine_fog_at('),
                ('code/modules/1713/fish_shoals.dm', 'divine_blessings_of("sea")'),
                ('code/modules/1713/wood_ash_compost.dm', 'divine_blessed("fire", src)'),
                ('code/processes/human_corpse_decay.dm', 'divine_blessed("death", H)'),
                ('code/game/mob/combat_reactions.dm', 'divine_war_effort_m()'),
                ('code/game/objects/crafting_quality.dm', 'H.divine_craft_bonus()'),
                ('code/game/mob/mob_movement.dm', 'divine_carry_m()'),
                ('code/modules/research_tree/book_research.dm', 'H.divine_study_gain_m()'),
                ('code/game/mob/living/simple_animal/hostile/tactical_ai.dm', 'H.divine_gift("wilds")'),
                ('code/modules/recognition/recognition.dm', 'H.divine_false_name()'),
                ('code/game/mob/groups/faction_magic_law.dm', 'divine_oath_struck(attacker, victim)')):
            self.assertIn(needle, read(path), path)

    def test_saved_and_carried(self):
        clean = body(PANTHEON, '/proc/pantheon_clean_god(')
        for field in ('divine_blessings_clean(row["blessings"])', '"domains_at"', '"avatar_barred"'):
            self.assertIn(field, clean)
        travel = read('code/modules/persistence/region_travel_faith.dm')
        self.assertIn('divine_gifts_clean(D["gifts"])', travel)
        self.assertIn('D["gifts"] = divine_gifts', travel)
        self.assertIn('divine_gifts = D["gifts"]', travel)

    def test_menu_checks_rights_and_claim_after_every_question(self):
        self.assertIn('divine_domains_menu(claim)', read('code/modules/admin/verbs/divine_patron.dm'))
        act = body(MENU, '/client/proc/divine_domain_act(')
        self.assertGreaterEqual(act.count('divine_claim_of(src) != god'), 6)
        self.assertNotIn('.ckey', act)  # a God-role player never sees keys

    def test_blessings_respect_storeys_and_skip_fallen_gods(self):
        place = body(ACTS, '/proc/divine_bless_place(')
        self.assertIn('storey_of(where)', place)
        self.assertIn('"storey" = storey', place)
        blessed = body(ACTS, '/proc/divine_blessed(')
        self.assertIn('storey_of(A)', blessed)
        self.assertIn('B["storey"]', blessed)
        load = body(ACTS, '/proc/divine_blessings_load()')
        self.assertIn('pantheon_god_fallen(god)', load)


if __name__ == '__main__':
    unittest.main()
