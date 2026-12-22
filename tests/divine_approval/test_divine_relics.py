"""Source contracts: relics (playable gods expansion step 5). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_relics_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


RELICS = read('code/modules/divine/divine_relics.dm')
MENU = read('code/modules/admin/verbs/divine_relics.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivineRelicSources(unittest.TestCase):
    def test_built_hidden_and_lazy(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\divine_relics.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\divine_relics.dm"', dme)
        self.assertIn('Hidden mechanic: keep it out of', RELICS)
        self.assertIn('var/global/list/divine_relics_here = null', RELICS)
        balance = json.loads(read('config/god_balance.json'))
        self.assertTrue(balance['enabled']['relics'])
        self.assertEqual((balance['relic_cost'], balance['relics_max'], balance['relic_daily']), (200, 3, 1))

    def test_making_one_is_checked_and_paid(self):
        gate = body(RELICS, '/proc/divine_relic_refusal(')
        for needle in ('magic_access_applies()', 'god_feature_enabled("relics")', 'pantheon_god_awake(god)', '"relics_max"', '"relic_daily"', 'divine_relic_cost()'):
            self.assertIn(needle, gate)
        self.assertIn('divine_person_refusal(H, player_ckey)', body(RELICS, '/proc/divine_relic_make_refusal('))
        make = body(RELICS, '/proc/divine_relic_make(god')
        self.assertLess(make.index('divine_relic_make_refusal('), make.index('divine_reserve_spend('))

    def test_the_record_names_no_account(self):
        for proc in ('/proc/divine_relic_make(god', '/obj/item/proc/divine_relic_note('):
            text = body(RELICS, proc)
            self.assertNotIn('magic_key()', text)
            self.assertIn('"name" = H.real_name', text)

    def test_hooks(self):
        items = read('code/game/objects/items.dm')
        for needle in ('divine_relic_handled()', 'divine_relic_examine(user)', 'LAZYREMOVE(divine_relics_here, src)'):
            self.assertIn(needle, items)
        self.assertIn('divine_relic_loaded()', read('code/processes/abandoned_items.dm'))
        held = body(read('code/modules/persistence/region_travel_gear.dm'), '/proc/region_travel_held_kind(')
        self.assertLess(held.index('if(I.relic_id)'), held.index('region_travel_item_kind(I)'))
        war = body(read('code/modules/divine/divine_holy_war.dm'), '/proc/divine_war_end(')
        self.assertIn('divine_war_sites(W, "a")', war)
        favour = read('code/modules/divine/divine_favour.dm')
        self.assertIn('divine_relic_mood(parts)', favour)
        self.assertIn('divine_relic_learning_m()', favour)

    def test_menus_check_again_after_each_question(self):
        for proc in ('divine_relic_menu', 'divine_relic_release_menu'):
            menu = body(MENU, '/client/proc/%s(' % proc)
            questions = menu.count('input(src') + menu.count('alert(src')
            self.assertGreaterEqual(menu.count('divine_claim_of(src) != god'), questions + 1, proc)


if __name__ == '__main__':
    unittest.main()
