"""Offline source contract for the first taboo powers; does not execute DM."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


TEXT = read('code/modules/divine/taboo_powers.dm')


def body(text, header):
    return text.split(header, 1)[1].split('\n/', 1)[0]


class TabooPowersSource(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\divine\\taboo_powers.dm"', read('civ13.dme'))

    def test_hooks_reach_the_powers(self):
        calls = {
            'code/game/mob/living/carbon/human/death.dm': 'taboo_refuse_end(gibbed)',
            'code/modules/1713/battlereport_variables.dm': 'taboo_refuse_end(length(args) ? args[1] : FALSE)',
            'code/game/mob/living/carbon/human/examine.dm': 'taboo_examine(user)',
            'code/processes/human_corpse_decay.dm': 'H.taboo_vessel_kept()',
            'code/game/mob/groups/faction_magic_law.dm': 'taboo_ward_tick()',
            'code/modules/divine/arcane_spirits.dm': 'living.taboo_end_gaze()',
            'code/modules/divine/taboo_hooks.dm': 'H.taboo_feast(F)',
            'code/modules/divine/covenant.dm': 'taboo_refresh_verbs()',
        }
        for path, call in calls.items():
            self.assertIn(call, read(path), path)
        death = read('code/game/mob/living/carbon/human/death.dm')
        self.assertLess(death.index('taboo_refuse_end(gibbed)'), death.index('taboo_on_death(src)'))

    def test_costs(self):
        used = body(TEXT, '/mob/living/human/proc/taboo_used(')
        self.assertIn('tier >= 3 ? 2 : (tier == 2 ? 1 : 0)', used)
        self.assertIn('taboo_stance_stain(path', used)
        self.assertIn('taboo_add_ruin(path)', used)
        self.assertIn('taboo_pay()', TEXT)
        self.assertIn('divine_drain(src, magic_era_cost(0.15))', read('code/modules/divine/taboo_powers_vow_fire.dm'))

    def test_ruin_stays_within_court_caps(self):
        for define, value in (('TABOO_RUIN_HUNGER', '1.5'), ('TABOO_RUIN_POOL', '0.75'), ('TABOO_RUIN_DULL', '20'), ('TABOO_RUIN_MAX', '3')):
            self.assertIn(f'#define {define} {value}', TEXT)
        law = read('code/game/mob/groups/faction_magic_law.dm')
        for define, value in (('JUSTICE_WARD_HUNGER', '1.5'), ('JUSTICE_WARD_POOL_BANE', '0.75'), ('JUSTICE_WARD_DULL', '20')):
            self.assertIn(f'#define {define} {value}', law)
        tick = body(TEXT, '/mob/living/human/proc/taboo_body_tick(')
        self.assertIn('max(justice_ward_hunger, TABOO_RUIN_HUNGER)', tick)
        self.assertIn('min(justice_ward_pool, TABOO_RUIN_POOL)', tick)
        self.assertIn('max(justice_ward_dull, TABOO_RUIN_DULL)', tick)

    def test_refuse_the_end(self):
        refuse = body(TEXT, '/mob/living/human/proc/taboo_refuse_end(')
        self.assertIn('taboo_refused_end_day == today', refuse)
        self.assertIn('justice_death_until > recruitment_now()', refuse)
        self.assertIn('if (gibbed', refuse)

    def test_spirit_must_agree(self):
        eyes = body(TEXT, '/mob/living/human/proc/taboo_borrowed_eyes(')
        self.assertIn('WWinput(G,', eyes)
        self.assertIn('answer != "Yes"', eyes)
        self.assertIn('C.current()', eyes)

    def test_hear_breath_never_names(self):
        breath = body(TEXT, '/mob/living/human/proc/taboo_hear_breath(')
        self.assertNotIn('lastattacker.real_name', breath)
        self.assertNotIn('lastattacker.name', breath)

    def test_file_local_defines_undefined(self):
        for line in TEXT.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], TEXT)


if __name__ == '__main__':
    unittest.main()
