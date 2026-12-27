"""Source contracts: dreams, omens and prophecies (playable gods expansion step 3). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_portents_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


PORTENTS = read('code/modules/divine/divine_portents.dm')
MENU = read('code/modules/admin/verbs/divine_portents.dm')
WINDOW = read('code/modules/divine/god_window.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivinePortentSources(unittest.TestCase):
    def test_built_and_hidden(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\divine_portents.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\divine_portents.dm"', dme)
        self.assertIn('Hidden\n// mechanic', PORTENTS)
        balance = json.loads(read('config/god_balance.json'))
        for feature in ('dreams', 'omens', 'prophecies'):
            self.assertTrue(balance['enabled'][feature])
        for kind in ('dream', 'omen', 'prophecy'):
            self.assertGreater(balance[kind + '_cost'], 0)
            self.assertGreater(balance[kind + '_daily'], 0)

    def test_one_gate_and_one_payment(self):
        gate = body(PORTENTS, '/proc/divine_portent_refusal(')
        for needle in ('magic_access_applies()', 'god_feature_enabled(feature)', 'pantheon_god_awake(god)',
                       'divine_portent_cap(kind)', 'divine_portent_cost(kind)'):
            self.assertIn(needle, gate)
        for proc in ('/proc/divine_dream_send(', '/proc/divine_omen_show(', '/proc/divine_prophecy_speak('):
            self.assertIn('divine_portent_pay(god, "', body(PORTENTS, proc))

    def test_dreams_wait_for_sleep(self):
        self.assertIn('divine_dream()', body(read('code/modules/divine/covenant.dm'), '/mob/living/human/proc/divine_rested()'))
        dream = body(PORTENTS, '/mob/living/human/proc/divine_dream()')
        self.assertIn('D["to"] == account && D["name"] == real_name', dream)
        refusal = body(PORTENTS, '/proc/divine_dream_refusal(')
        for needle in ('god_flock_of(god)', 'divine_is_admin_staff(account)', 'pantheon_player(god) == account', 'magic_key_allowed(account)'):
            self.assertIn(needle, refusal)
        self.assertNotIn('divine_identity_is_staff(', refusal)

    def test_omens_name_no_god_to_strangers(self):
        show = body(PORTENTS, '/proc/divine_omen_show(')
        self.assertEqual(show.count('divine_label_for'), 1)
        self.assertLess(show.index('H.divine_follows(god)'), show.index('divine_label_for'))

    def test_accounts_stay_on_the_server(self):
        self.assertIn('panel_button("Dream", "dream", ref)', WINDOW)
        signs = body(WINDOW, '/datum/god_window/proc/sign_sections(')
        self.assertNotIn('D["to"]', signs)
        self.assertNotIn('god_flock', signs)
        menu = body(MENU, '/client/proc/divine_dream_menu(')
        self.assertIn('divine_staff_client(src) ? "[god_flock_name(one)] ([god_flock_account(one)])" : god_flock_name(one)', menu)

    def test_menus_check_again_after_each_question(self):
        for proc in ('divine_dream_menu', 'divine_omen_menu', 'divine_prophecy_menu', 'divine_prophecy_fulfil_menu'):
            menu = body(MENU, '/client/proc/%s(' % proc)
            questions = menu.count('input(src') + menu.count('alert(src')
            self.assertGreaterEqual(menu.count('divine_claim_of(src) != god'), questions + 1, proc)


if __name__ == '__main__':
    unittest.main()
