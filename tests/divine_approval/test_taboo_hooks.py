"""Offline source contract for the taboo act hooks; does not execute DM."""
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


HOOKS = read('code/modules/divine/taboo_hooks.dm')
CORE = read('code/modules/divine/taboo_core.dm')
BALANCE = json.loads(read('config/taboo_balance.json'))


class TabooHooksSource(unittest.TestCase):
    def test_included_after_core(self):
        dme = read('civ13.dme')
        core = dme.index('#include "code\\modules\\divine\\taboo_core.dm"')
        hooks = dme.index('#include "code\\modules\\divine\\taboo_hooks.dm"')
        self.assertGreater(hooks, core)

    def test_each_hook_is_called_from_base_code(self):
        calls = {
            'code/game/mob/living/carbon/human/death.dm': 'taboo_on_death(src)',
            'code/game/mob/living/simple_animal/simple_animal.dm': 'taboo_on_animal_death(src)',
            'code/game/objects/structures/religious.dm': 'taboo_on_grave_dug(user, src)',
            'code/modules/reagents/reagent_containers/food/snacks.dm': 'taboo_on_eat(H, src)',
            'code/modules/divine/arcane_altars.dm': 'taboo_record_act(src, "desecrate_altar"',
            'code/modules/divine/arcane_unbind.dm': 'taboo_record_act(src, "unbinding"',
            'code/modules/divine/arcane_apostate.dm': 'taboo_record_act(src, "renounce"',
        }
        for path, call in calls.items():
            self.assertIn(call, read(path), path)

    def test_gnawing_hunger_is_human_meat_only(self):
        core = read('code/modules/divine/taboo_core.dm')
        self.assertIn('"eat_forbidden" = list("hunger", "deed"', core)
        for gone in ('"starvation" = list(', '"survive_poison" = list('):
            self.assertNotIn(gone, core)
        self.assertNotIn('taboo_hunger_tick', read('code/modules/diet/calories.dm'))
        self.assertNotIn('taboo_on_illness_beaten', read('code/game/mob/living/carbon/human/human_disease.dm'))
        self.assertIn('istype(F, /obj/item/weapon/reagent_containers/food/snacks/meat/human)', read('code/modules/divine/taboo_hooks.dm'))
        feast = read('code/modules/divine/taboo_powers.dm').split('/mob/living/human/proc/taboo_feast(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (!istype(F, /obj/item/weapon/reagent_containers/food/snacks/meat/human))', feast)
        self.assertNotIn('F.raw', feast)

    def test_death_hook_runs_before_the_death_mark(self):
        death = read('code/game/mob/living/carbon/human/death.dm')
        self.assertLess(death.index('taboo_on_death(src)'), death.index('justice_on_death(src)'))
        self.assertIn('V.justice_death_until > recruitment_now()', HOOKS)

    def test_npcs_count_only_as_sacrifices(self):
        body = HOOKS.split('/proc/taboo_on_death(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (!taboo_victim_ckey(V))\n\t\ttaboo_try_sacrifice(K, V)', body)
        sacrifice = HOOKS.split('/proc/taboo_try_sacrifice(', 1)[1].split('\n/', 1)[0]
        self.assertIn('arcane_altar_live()', sacrifice)
        self.assertIn('"ritual_sacrifice"', sacrifice)

    def test_own_burials_never_count(self):
        self.assertIn('G.taboo_buried_by == user.ckey', HOOKS)
        self.assertIn('taboo_buried_by = user.ckey', read('code/game/objects/structures/religious.dm'))

    def test_desecration_is_a_great_taboo(self):
        self.assertIn('"desecrate_dead" = list("grave", "victim", "desecrated the dead")', CORE)
        self.assertEqual(BALANCE['act_stain']['desecrate_dead'], 20)
        self.assertIn('desecrate_dead', BALANCE['stance_exempt'])
        self.assertIn('H.taboo_stain_by = list("ckey" = victim_note, "act" = act, "at" = world.realtime)', CORE)
        self.assertIn('&& H.taboo_follower()', CORE)

    def test_corpses_resolve_to_their_account(self):
        self.assertIn('key = victim.lastKnownCkey', CORE)
        self.assertNotIn('|| !victim.client)', CORE)


if __name__ == '__main__':
    unittest.main()
