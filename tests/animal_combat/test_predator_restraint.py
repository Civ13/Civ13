"""Offline source-projected checks for predator restraint, retreat, stalking, and
choreographed territorial warning behavior; does not execute BYOND.
"""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = spec_from_file_location('source_adapter', ROOT / 'tests/save_movement/source_adapter.py')
ADAPTER = module_from_spec(SPEC)
SPEC.loader.exec_module(ADAPTER)

GAME_DEFINES = ROOT / 'code/__defines/__game.dm'
TACTICAL_AI = ROOT / 'code/game/mob/living/simple_animal/hostile/tactical_ai.dm'
SIMPLE_AI = ROOT / 'code/game/mob/living/simple_animal/simple_ai.dm'
BEAR_DM = ROOT / 'code/game/mob/living/simple_animal/hostile/bear.dm'
SABERTOOTH_DM = ROOT / 'code/game/mob/living/simple_animal/hostile/sabertooth.dm'


def block(source, header):
    start = source.index(header + '\n') + len(header) + 1
    end = source.find('\n/', start)
    return source[start:end if end >= 0 else None]


class PredatorRestraintTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.defines = GAME_DEFINES.read_text(encoding='utf-8-sig')
        cls.tactical = TACTICAL_AI.read_text(encoding='utf-8-sig')
        cls.simple_ai = SIMPLE_AI.read_text(encoding='utf-8-sig')
        cls.bear = BEAR_DM.read_text(encoding='utf-8-sig')
        cls.sabertooth = SABERTOOTH_DM.read_text(encoding='utf-8-sig')

    def test_stance_define_and_species_flags(self):
        self.assertIn('#define HOSTILE_STANCE_STALK 4', self.defines)
        self.assertIn('predator_territorial_exception = TRUE', self.bear)
        glad = block(self.sabertooth, '/mob/living/simple_animal/hostile/sabertooth/lion/gladiator')
        self.assertIn('predator_avoids_humans = FALSE', glad)

    def test_handle_ai_unthrottles_stalk_and_alert_without_touching_check_food(self):
        handle_ai = ADAPTER.extract(self.simple_ai, '/mob/living/simple_animal/proc/handle_ai')
        self.assertIn('stance == HOSTILE_STANCE_ATTACK || stance == HOSTILE_STANCE_ALERT || stance == HOSTILE_STANCE_STALK', handle_ai)
        self.assertIn('turns_since_move < move_to_delay && stance != HOSTILE_STANCE_ALERT && stance != HOSTILE_STANCE_STALK', handle_ai)
        check_food = ADAPTER.extract(self.simple_ai, '/mob/living/simple_animal/proc/check_food')
        self.assertEqual(check_food.count('npc_subtile_stop_continuous_walk()'), 8)
        self.assertEqual(check_food.count('ML.mob_size <= mob_size'), 2)
        self.assertEqual(check_food.count('if (ishuman(ML) && !predator_will_hunt(ML))'), 2)

    def test_predator_will_hunt_projection_and_mutations(self):
        decl = '/mob/living/simple_animal/proc/predator_will_hunt'
        def run_hunt(source, *, is_human=True, natural=True, provoked=False,
                     wilds_gift=False, distracted=False, avoids=True,
                     territorial=False, dist=5, starves=True, hunger=100, alt_food=False):
            actor = SimpleNamespace(type='predator')
            target = SimpleNamespace(type='human', divine_gift=lambda name: wilds_gift and name == 'wilds')
            env = {
                'src': actor,
                'provoked_by': target if provoked else None,
                'predator_avoids_humans': avoids,
                'predator_territorial_exception': territorial,
                'predator_encroach_range': 3,
                'starves': starves,
                'simplehunger': hunger,
                'predator_starving_hunger': 150,
                'ishuman': lambda x: is_human,
                'uses_paced_bites': lambda: True,
                'is_natural_predator': lambda: natural,
                'is_food_distracted': lambda: distracted,
                'get_dist': lambda a, b: dist,
                'predator_has_alternative_food': lambda: alt_food,
            }
            return ADAPTER.project(source, decl, 'L', env)(target)

        # Fed predator avoids humans even at close range unless territorial or gladiator.
        self.assertFalse(run_hunt(self.tactical, hunger=1000, dist=2))
        self.assertTrue(run_hunt(self.tactical, hunger=1000, dist=2, avoids=False))
        self.assertTrue(run_hunt(self.tactical, hunger=1000, dist=3, territorial=True))
        self.assertFalse(run_hunt(self.tactical, hunger=1000, dist=4, territorial=True))

        # Desperate predator hunts humans ONLY when no alternative food is available.
        self.assertFalse(run_hunt(self.tactical, hunger=100, alt_food=True))
        self.assertTrue(run_hunt(self.tactical, hunger=100, alt_food=False))

        # Provoked overrides avoidance; non-human prey and wilds gift preserved.
        self.assertTrue(run_hunt(self.tactical, hunger=1000, dist=6, provoked=True))
        self.assertFalse(run_hunt(self.tactical, hunger=100, alt_food=False, wilds_gift=True))
        self.assertTrue(run_hunt(self.tactical, is_human=False, hunger=1000))

        # Mutation controls (scoped to predator_will_hunt).
        hunt_header = '/mob/living/simple_animal/proc/predator_will_hunt(mob/living/L)\n'
        hunt_src = hunt_header + ADAPTER.extract(self.tactical, decl)
        no_alt = hunt_src.replace('&& !predator_has_alternative_food()', '', 1)
        self.assertNotEqual(hunt_src, no_alt)
        self.assertTrue(run_hunt(no_alt, hunger=100, alt_food=True))

        no_terr = hunt_src.replace('if (predator_territorial_exception && get_dist(src, L) <= predator_encroach_range)', 'if (FALSE)', 1)
        self.assertNotEqual(hunt_src, no_terr)
        self.assertFalse(run_hunt(no_terr, hunger=1000, dist=2, territorial=True))

    def test_predator_should_retreat_projection(self):
        decl = '/mob/living/simple_animal/proc/predator_should_retreat'
        def run_retreat(source, *, same_z=True, natural=True, avoids=True,
                        health=100, max_health=100, territorial=False,
                        will_hunt=False, is_friend=False, provoked=False):
            target = SimpleNamespace(stat=0, loc='turf', z=1 if same_z else 2, wolfman=False, lizard=False)
            env = {
                'src': SimpleNamespace(),
                'DEAD': 1,
                'CONSCIOUS': 0,
                'loc': 'turf',
                'z': 1,
                'client': None,
                'stat': 0,
                'feeding_on': None,
                'canmove': True,
                'resting': False,
                'buckled': False,
                'friends': [target] if is_friend else [],
                'provoked_by': target if provoked else None,
                'health': health,
                'maxHealth': max_health,
                'predator_avoids_humans': avoids,
                'predator_territorial_exception': territorial,
                'istype': lambda x, *_t: x is not None,
                'isturf': lambda l: l == 'turf',
                'ishuman': lambda x: True,
                'is_natural_predator': lambda: natural,
                'is_food_distracted': lambda: False,
                'predator_will_hunt': lambda h: will_hunt,
            }
            projected_src = (source
                             .replace('/mob/living/simple_animal/hostile/wolf', '"wolf"')
                             .replace('/mob/living/simple_animal/hostile/alligator', '"alligator"'))
            return ADAPTER.project(projected_src, decl, 'H', env)(target)

        self.assertTrue(run_retreat(self.tactical, will_hunt=False))
        self.assertFalse(run_retreat(self.tactical, will_hunt=True))
        self.assertTrue(run_retreat(self.tactical, will_hunt=True, health=30, max_health=100, territorial=False))
        self.assertFalse(run_retreat(self.tactical, will_hunt=True, health=30, max_health=100, territorial=True))
        self.assertFalse(run_retreat(self.tactical, will_hunt=False, is_friend=True))
        self.assertFalse(run_retreat(self.tactical, will_hunt=False, avoids=False))
        self.assertFalse(run_retreat(self.tactical, will_hunt=False, provoked=True))
        self.assertFalse(run_retreat(self.tactical, will_hunt=False, same_z=False))

    def test_stalk_and_alert_dispatched_in_both_combat_branches(self):
        combat = block(self.tactical, '/mob/living/simple_animal/handle_combat_behaviour(t_behaviour)')
        self.assertGreaterEqual(combat.count('HOSTILE_STANCE_STALK'), 2)
        self.assertGreaterEqual(combat.count('handle_predator_combat_stance()'), 4)


if __name__ == '__main__':
    unittest.main()
