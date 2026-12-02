"""Offline source contract for Stain bands, Absolution, renouncing and the Unspoken; does not execute DM."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


TEXT = read('code/modules/divine/taboo_stain.dm')
COVENANT = read('code/modules/divine/covenant.dm')


def body(text, header):
    return text.split(header, 1)[1].split('\n/', 1)[0]


class TabooStainSource(unittest.TestCase):
    def test_included_and_defines_undone(self):
        self.assertIn('#include "code\\modules\\divine\\taboo_stain.dm"', read('civ13.dme'))
        for line in TEXT.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], TEXT)
        self.assertIn('Hidden mechanic', TEXT)
        self.assertNotIn('var/global/list', TEXT)

    def test_bands(self):
        self.assertIn('taboo_stain >= 50 ? 0.5 : 1', body(TEXT, '/mob/living/human/proc/taboo_mercy_mult()'))
        self.assertIn('taboo_stain >= 50 ? 0.5 : 1', body(TEXT, '/mob/living/human/proc/taboo_feed_mult()'))
        self.assertIn('taboo_stain >= 75', body(TEXT, '/mob/living/human/proc/taboo_shunned()'))
        tick = body(TEXT, '/mob/living/human/proc/taboo_stain_tick()')
        self.assertIn('set_flee_target(src)', tick)
        self.assertIn('justice_ward_hunger = max(1, justice_ward_hunger)', tick)
        self.assertIn('taboo_stain_tick()', read('code/modules/divine/taboo_powers.dm'))
        self.assertIn('bonus *= target.taboo_mercy_mult()', COVENANT)
        self.assertIn('amount *= by.taboo_feed_mult()', read('code/modules/divine/repository.dm'))
        self.assertIn('taboo_shunned() && !(key in O.magic_repo_registrants)', read('code/modules/divine/repository.dm'))
        self.assertIn('|| taboo_shunned())', read('code/modules/divine/repository_ties.dm'))
        self.assertIn('H.taboo_shunned()', body(read('code/game/mob/groups/faction_magic_law.dm'), '/proc/justice_magic_binds_on('))
        self.assertIn('taboo_eyes_examine(H)', read('code/modules/divine/taboo_powers.dm'))
        self.assertIn('taboo_use_noticed(path, tier, what)', read('code/modules/divine/taboo_powers.dm'))
        self.assertIn('taboo_stain_changed(before)', read('code/modules/divine/taboo_core.dm'))

    def test_absolve_contract(self):
        self.assertIn('/proc/taboo_absolve(mob/living/human/H, amount, floor = null, source = "absolve", by_ckey = null, obj/repo = null)', TEXT)
        absolve = body(TEXT, '/proc/taboo_absolve(')
        for part in ('max(low, H.taboo_stain - round(amount))', 'ward_spend(repo, cost, "blessings", by_ckey)', 'taboo_grant_title("return")', 'H.taboo_journal('):
            self.assertIn(part, absolve)
        self.assertIn('TABOO_ABSOLVE_SHARE', body(TEXT, '/proc/taboo_absolve_cost('))
        self.assertIn('#define TABOO_ABSOLVE_STAIN 25', TEXT)
        self.assertIn('"absolve" = "Absolve"', COVENANT)
        self.assertIn('return taboo_absolve_problem()', COVENANT)
        self.assertIn('taboo_absolve_target(caster, target)', COVENANT)
        self.assertIn('caster.taboo_absolve_granted(target)', COVENANT)
        self.assertIn('arcane_altar_live() == god', body(TEXT, '/mob/living/human/proc/taboo_absolve_problem()'))
        target = body(TEXT, '/proc/taboo_absolve_target(')
        self.assertIn('!target.arcane_apostate_of', target)
        self.assertIn('divine_book_key(target.divine_patron) == divine_book_key(caster.divine_patron)', target)

    def test_renounce_a_follower(self):
        self.assertIn('"Renounce a follower"', read('code/modules/admin/verbs/divine_patron.dm'))
        renounce = body(read('code/modules/admin/verbs/taboo_admin.dm'), '/client/proc/taboo_renounce_follower(')
        self.assertIn('H.divine_patron = null', renounce)
        self.assertNotIn('divine_known', renounce)
        self.assertNotIn('taboo_stain =', renounce)

    def test_unspoken(self):
        ready = body(TEXT, '/mob/living/human/proc/taboo_unspoken_ready()')
        self.assertIn('taboo_stain >= 100 || taboo_dominions() >= 3', ready)
        self.assertIn('"unspoken" = "The Unspoken"', read('code/modules/divine/taboo_core.dm'))
        self.assertIn('taboo_offer_unspoken()', read('code/modules/divine/taboo_core.dm'))
        powers = read('code/modules/divine/taboo_powers.dm')
        self.assertIn('choices["Name no god"] = "unnamed"', powers)
        self.assertIn('tier >= 3 && !taboo_unnamed()', powers)
        self.assertIn('if (taboo_unnamed())', read('code/modules/divine/taboo_powers_vow_fire.dm'))
        self.assertIn('taboo_unnamed_day == today', body(TEXT, '/mob/living/human/proc/taboo_name_no_god()'))


if __name__ == '__main__':
    unittest.main()
