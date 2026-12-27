"""Source contracts: the divine reserve and favour (staff gods plan PR 3). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_favour_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


FAVOUR = read('code/modules/divine/divine_favour.dm')
MENUS = read('code/modules/admin/verbs/divine_favour.dm')
BALANCE = json.loads(read('config/god_balance.json'))


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivineFavourSources(unittest.TestCase):
    def test_built_hidden_and_lazy(self):
        self.assertIn('#include "code\\modules\\divine\\divine_favour.dm"', read('civ13.dme'))
        self.assertIn('#include "code\\modules\\admin\\verbs\\divine_favour.dm"', read('civ13.dme'))
        self.assertIn('Hidden mechanic: keep it', FAVOUR)
        for name in ('divine_reserve_data', 'divine_reserve_pending'):
            self.assertIn(f'var/global/list/{name} = null', FAVOUR)
        self.assertNotIn('var/static/list', FAVOUR)

    def test_balance(self):
        self.assertEqual([t['cost'] for t in BALANCE['favour_tiers']], [25, 75, 200, 500])
        self.assertEqual(BALANCE['reserve_share'], 0.2)
        self.assertEqual(BALANCE['reserve_daily'], 1000)
        self.assertEqual(BALANCE['favour_high_daily'], 3)
        self.assertTrue(BALANCE['enabled']['favour'])

    def test_reserve_fed_only_by_worship(self):
        self.assertIn('divine_reserve_from_temple(repo, added)', body(read('code/modules/divine/repository.dm'), '/proc/ward_refill('))
        flush = body(FAVOUR, '/proc/divine_reserve_flush()')
        self.assertIn('divine_reserve_load(TRUE)', flush)
        self.assertIn('daily - row["fed"]', flush)
        spend = body(FAVOUR, '/proc/divine_reserve_spend(')
        self.assertIn('divine_reserve_load(TRUE)', spend)
        self.assertIn('divine_log_add(', spend)

    def test_refusals(self):
        refusal = body(FAVOUR, '/proc/divine_favour_refusal(')
        for needle in ('magic_access_applies()', 'god_feature_enabled("favour")', 'pantheon_god_awake(god)',
                       'divine_person_refusal(H, player_ckey)', 'pantheon_player(god) == H.magic_key()', 'H.divine_favour_now()', 'divine_renounced_by', 'arcane_apostate_of',
                       'divine_marked_by(god)'):
            self.assertIn(needle, refusal)
        person = body(FAVOUR, '/proc/divine_person_refusal(')
        for needle in ('magic_key_allowed(key)', 'divine_is_admin_staff(key)', 'computer_id', 'address',
                       'justice_custody_kind'):
            self.assertIn(needle, person)
        self.assertNotIn('divine_identity_is_staff(', person)

    def test_reserve_flushed_and_offered_today_persisted(self):
        self.assertIn('var/divine_offered_today = 0', FAVOUR)
        self.assertIn('var/divine_offered_day = 0', FAVOUR)
        self.assertNotIn('var/tmp/divine_offered_today', FAVOUR)
        self.assertNotIn('var/tmp/divine_offered_day', FAVOUR)
        self.assertIn('divine_reserve_flush()', body(read('code/modules/persistence/saving.dm'), '/map_storage/proc/save_world_contents('))
        world_src = read('code/world.dm')
        self.assertIn('divine_reserve_flush()', body(world_src, '/world/Del()'))

    def test_menus_are_staff_and_claim_checked(self):
        for path in ('/client/proc/divine_favour_menu(', '/client/proc/divine_favour_lift_menu('):
            menu = body(MENUS, path)
            self.assertIn('divine_rights()', menu)
            self.assertIn('divine_claim_of(src) != god', menu)
        patron = read('code/modules/admin/verbs/divine_patron.dm')
        for action in ('Grant favour', 'Send disfavour', 'Lift a favour', 'Divine reserve'):
            self.assertIn(f'"{action}"', patron)

    def test_effect_hooks(self):
        self.assertIn('divine_favour_mood(parts)', read('code/game/mob/groups/faith_worship.dm'))
        traits = read('code/game/mob/living/carbon/human/playstyle_traits.dm')
        self.assertEqual(traits.count('. *= divine_favour_learning_m()'), 2)
        self.assertIn('justice_ward_hunger_m() * divine_favour_hunger_m()', read('code/game/mob/living/carbon/human/human_life.dm'))
        self.assertIn('divine_favour_damage_m()', body(read('code/modules/organs/organ_external.dm'), '/obj/item/organ/external/take_damage('))
        self.assertIn('+ divine_favour_stat()', body(read('code/game/mob/living/carbon/human/human_stats.dm'), '/mob/living/human/proc/getStat('))
        self.assertIn('divine_favour_examine(H)', read('code/modules/divine/taboo_powers.dm'))
        self.assertIn('H.divine_renounced_by = claim', read('code/modules/admin/verbs/taboo_admin.dm'))

    def test_travels(self):
        travel = read('code/modules/persistence/region_travel_faith.dm')
        self.assertIn('D["favour"] = divine_favour_now()', travel)
        self.assertIn('divine_favour_clean(D["favour"])', travel)
        self.assertIn('divine_renounced_by = D["renounced_by"]', travel)

    def test_offerings_take_coins_only_by_metal(self):
        value = body(FAVOUR, '/proc/divine_offering_value(')
        self.assertIn('is_metal_coin()', value)
        self.assertIn('M.stat != DEAD', value)
        offer = body(FAVOUR, '/mob/living/human/proc/divine_offer_at(')
        self.assertIn('offering_daily_each', offer)
        self.assertIn('do_after(', offer)


    def test_rites(self):
        rites = read('code/modules/divine/divine_rites.dm')
        balance = json.loads(read('config/god_balance.json'))
        self.assertTrue(balance['enabled']['rites'])
        self.assertEqual(balance['rite_daily'], 3)
        self.assertEqual(set(balance['rite_costs']), {'rain', 'tempest', 'heat', 'clear', 'cure', 'sicken'})
        refusal = body(rites, '/proc/divine_rite_refusal(')
        for gate in ('magic_access_applies()', 'god_feature_enabled("rites")', 'pantheon_god_awake(god)', 'rite_daily'):
            self.assertIn(gate, refusal)
        self.assertIn('divine_spend_shared(god, divine_rite_cost(kind, god)', body(rites, '/proc/divine_rite_pay('))
        sickness = body(rites, '/proc/divine_rite_sickness_refusal(')
        self.assertIn('divine_favour_refusal(god, H, -1, player_ckey)', sickness)  # who may be cursed
        self.assertIn('H.disease_type = "flu"', rites)  # never a deadly plague
        self.assertNotIn('"plague"', rites)
        self.assertIn('weather_system_spawn(WEATHER_SYSTEM_STORM', rites)
        self.assertIn('weather_disperse(A)', rites)
        self.assertNotIn('input(', rites)  # menus live under admin/verbs
        self.assertIn('divine_rites_menu(claim)', read('code/modules/admin/verbs/divine_patron.dm'))


if __name__ == '__main__':
    unittest.main()
