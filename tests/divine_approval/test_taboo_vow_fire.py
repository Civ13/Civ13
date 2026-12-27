"""Offline source contract for the Broken Vow and Stolen Fire taboo powers; does not execute DM."""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


TEXT = read('code/modules/divine/taboo_powers_vow_fire.dm')
POWERS = read('code/modules/divine/taboo_powers.dm')


def body(text, header):
    return text.split(header, 1)[1].split('\n/', 1)[0]


class TabooVowFireSource(unittest.TestCase):
    def test_included_and_defines_undone(self):
        self.assertIn('#include "code\\modules\\divine\\taboo_powers_vow_fire.dm"', read('civ13.dme'))
        for line in TEXT.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], TEXT)

    def test_hidden(self):
        self.assertIn('Hidden mechanic', TEXT)
        self.assertNotIn('var/global/list', TEXT)

    def test_draw_within_offers_every_power(self):
        draw = body(POWERS, '/mob/living/human/proc/taboo_draw()')
        for name, key in (('Two faces', 'faces'), ('Cut a thread', 'cut'), ('False allegiance', 'allegiance'),
                          ('Feel the weave', 'weave'), ('Siphon', 'siphon'), ('Burn the hoard', 'burn')):
            self.assertIn(f'choices["{name}"] = "{key}"', draw)
        self.assertIn('taboo_can_pay()', draw)
        refresh = body(POWERS, '/mob/living/human/proc/taboo_refresh_verbs()')
        self.assertIn('list("grave", "vow", "fire")', refresh)

    def test_hoard_pays_in_place_of_the_body(self):
        pay = body(TEXT, '/mob/living/human/proc/taboo_pay()')
        self.assertIn('taboo_has("fire", 3) && taboo_hoard >= TABOO_HOARD_USE', pay)
        self.assertIn('divine_drain(src, magic_era_cost(0.15))', pay)

    def test_two_faces_hides_the_tells(self):
        self.assertIn('taboo_two_faces()', body(read('code/modules/divine/arcane_apostate.dm'), '/mob/living/human/proc/arcane_apostate_examine('))
        self.assertIn('!H.taboo_two_faces()', read('code/modules/divine/repository_ties.dm'))

    def test_cut_a_thread_is_silent(self):
        cut = body(TEXT, '/mob/living/human/proc/taboo_cut_thread()')
        self.assertIn('magic_ties_on(T)', cut)
        self.assertIn('magic_tie_sever(repo, src)', cut)
        self.assertIn('log_admin(', cut)
        self.assertNotIn('magic_repo_is_keeper', cut)

    def test_false_allegiance(self):
        take = body(TEXT, '/mob/living/human/proc/taboo_false_allegiance()')
        self.assertIn('taboo_allegiance_day == today', take)
        self.assertIn('justice_courts_at(get_turf(src))', take)
        fools = body(TEXT, '/mob/living/human/proc/taboo_allegiance_fools(')
        self.assertIn('"everyone but members", "everyone without its papers"', fools)
        crossed = body(TEXT, '/mob/living/human/proc/taboo_allegiance_crossed(')
        self.assertIn('justice_magic_cost("border") * 2', crossed)
        self.assertIn('magic_repo_is_keeper(K)', crossed)
        law = read('code/game/mob/groups/faction_magic_law.dm')
        self.assertIn('offender.taboo_allegiance_fools(court, W["binds"])', body(law, '/proc/justice_magic_check('))
        border = body(law, '/proc/justice_border_stops(')
        self.assertIn('kind != "goods" && H.taboo_allegiance_fools(court, B["binds"])', border)
        self.assertIn('H.taboo_allegiance_crossed(court, at)', border)

    def test_siphon(self):
        siphon = body(TEXT, '/mob/living/human/proc/taboo_siphon()')
        for part in ('do_after(src, TABOO_SIPHON_TIME, repo)', 'taboo_hoard_max()', 'TABOO_SIPHON_SHARE',
                     'taboo_record_act(src, "rob_repository"', 'taboo_used("fire", 2'):
            self.assertIn(part, siphon)
        self.assertIn('#define TABOO_SIPHON_TIME 600', TEXT)
        self.assertIn('#define TABOO_SIPHON_SHARE 0.05', TEXT)
        targets = body(TEXT, '/mob/living/human/proc/taboo_siphon_targets()')
        self.assertIn('magic_registered_repos', targets)
        self.assertIn('magic_repo_is_keeper(src)', targets)
        self.assertEqual(json.loads(read('config/taboo_balance.json'))['hoard_max'], 50)

    def test_burn_the_hoard_works_like_an_unbinding(self):
        burn = body(TEXT, '/mob/living/human/proc/taboo_burn_hoard()')
        for part in ('arcane_fires_beside()', 'arcane_unbind_pick(fire)', 'arcane_unbind_wards(fire)',
                     'ward_drain(repo, magic_era_power(', 'taboo_record_act(src, "unbinding"', 'taboo_used("fire", 3'):
            self.assertIn(part, burn)

    def test_burning_the_written_word(self):
        hooks = read('code/modules/divine/taboo_hooks.dm')
        burned = body(hooks, '/proc/taboo_on_word_burned(')
        self.assertIn('era_capstone_nodes(map.ordinal_age)', burned)
        self.assertIn('era_record_node_ids()', burned)
        self.assertIn('taboo_record_act(H, "burn_word"', burned)
        for rel in ('code/game/objects/items/paper/paper.dm', 'code/game/objects/items/paper/bundle.dm'):
            self.assertIn('taboo_on_word_burned(user, src)', read(rel))
        self.assertIn('taboo_on_word_burned(burner, src)', read('code/modules/1713/book.dm'))

    def test_deed_titles_strengthen_powers(self):
        mult = body(TEXT, '/mob/living/human/proc/taboo_deed_mult(')
        self.assertIn('"deeds[i]_[path]"', mult)
        for path in ('severed', 'grave', 'hunger'):
            self.assertIn(f'taboo_deed_mult("{path}")', POWERS)
        for path in ('vow', 'fire'):
            self.assertIn(f'taboo_deed_mult("{path}")', TEXT)


if __name__ == '__main__':
    unittest.main()
