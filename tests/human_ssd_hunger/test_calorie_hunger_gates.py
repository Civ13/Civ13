"""Offline contracts and source-projected tests for calorie-gated SSD/away hunger, doctor handbook, and safehouse rooms."""
import importlib.util
from pathlib import Path
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('calorie_gate_adapter', ROOT / 'tests/save_movement/source_adapter.py')
ADAPTER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ADAPTER)


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


class CalorieHungerGateTests(unittest.TestCase):
    def test_disconnect_tend_hunger_requires_low_calories_and_low_nutrition(self):
        source = read('code/modules/agent_control/disconnect_needs.dm')
        body = ADAPTER.extract(source, '/datum/agent_character/disconnect/proc/tend_hunger')
        self.assertIn('if (H.calories >= CALORIE_HEALTHY || H.nutrition >= H.max_nutrition * hungry_at)', body)
        self.assertIn('carried_item(/obj/item/weapon/reagent_containers/food/snacks)', body)
        self.assertIn('return I ? consume(I) : FALSE', body)
        patched = (
            source
            .replace('carried_item(/obj/item/weapon/reagent_containers/food/snacks)', 'carried_item("/obj/item/weapon/reagent_containers/food/snacks")')
            .replace('return I ? consume(I) : FALSE', 'return consume(I) if I else FALSE')
        )
        consumed = []
        env = {
            'CALORIE_HEALTHY': 8000,
            'hungry_at': 0.75,
            'carried_item': lambda kind: 'snack',
            'consume': lambda item: consumed.append(item) or True,
        }
        fn = ADAPTER.project(patched, '/datum/agent_character/disconnect/proc/tend_hunger', 'body', env)

        # Negative control: empty stomach with healthy calories must not eat.
        self.assertFalse(fn(SimpleNamespace(calories=10000, nutrition=0, max_nutrition=600)))
        self.assertFalse(fn(SimpleNamespace(calories=8000, nutrition=0, max_nutrition=600)))
        # Full stomach with low calories does not force-eat either.
        self.assertFalse(fn(SimpleNamespace(calories=7999, nutrition=600, max_nutrition=600)))
        self.assertEqual(consumed, [])

        # Low calories + low stomach triggers eating.
        self.assertTrue(fn(SimpleNamespace(calories=7999, nutrition=0, max_nutrition=600)))
        self.assertEqual(consumed, ['snack'])

    def test_faction_away_work_fit_and_tend_meal_use_calories(self):
        source = read('code/modules/agent_control/faction_away_work.dm')
        env = {'AWAY_HEALTHY': 0.8, 'CALORIE_HEALTHY': 8000}
        away_fit = ADAPTER.project(source, '/proc/away_fit', 'H, level', env)

        healthy_empty_stomach = SimpleNamespace(
            health=100, maxHealth=100, disease=False, on_fire=False,
            character_slot_body_refusal=lambda: None,
            calories=10000, nutrition=0, max_nutrition=600, water=500, max_water=500,
        )
        self.assertTrue(away_fit(healthy_empty_stomach, 0.5))

        low_cal_full_stomach = SimpleNamespace(
            health=100, maxHealth=100, disease=False, on_fire=False,
            character_slot_body_refusal=lambda: None,
            calories=3999, nutrition=600, max_nutrition=600, water=500, max_water=500,
        )
        self.assertFalse(away_fit(low_cal_full_stomach, 0.5))

        tend_meal = ADAPTER.extract(source, '/datum/agent_character/disconnect/away/proc/tend_meal')
        self.assertIn('var/hungry = H.calories < CALORIE_HEALTHY && H.nutrition < H.max_nutrition * hungry_at', tend_meal)

    def test_doctor_handbook_and_safehouse_rooms_use_calories(self):
        handbook = read('code/modules/1713/doctor_handbook.dm')
        self.assertIn('var/hunger_coeff = clamp(C.calories / CALORIE_HEALTHY, 0, 1)', handbook)
        self.assertIn('if (C.calories < CALORIE_LEAN || thirst_coeff < 0.4)', handbook)
        self.assertIn('C.calorie_word()', handbook)

        rooms = read('code/modules/1713/extraction/safehouse_rooms.dm')
        raid = ADAPTER.extract(rooms, '/obj/map_metadata/extraction_survival/proc/room_raid_benefits')
        self.assertIn('H.nutrition = H.max_nutrition', raid)
        self.assertIn('H.calories = max(H.calories, CALORIE_HEALTHY)', raid)


if __name__ == '__main__':
    unittest.main()
