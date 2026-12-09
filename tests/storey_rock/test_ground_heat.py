"""Ground heat: earth tubes and heat pumps (code/modules/1713/ground_heat.dm).

Behaviour is in probe.dm; these checks keep the hooks in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class GroundHeatSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\ground_heat.dm"', read('civ13.dme'))

    def test_room_survey_and_temperature_hooks(self):
        insulation = read('code/game/objects/building_insulation.dm')
        self.assertIn('building_room_ground_survey(R)', insulation)
        self.assertIn('text += building_room_ground_text(R)', insulation)
        self.assertIn('loc_temp = ground_heat_room_temperature(room, loc_temp, mob_area.climate)', read('code/modules/1713/weather.dm'))

    def test_recipes(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('RECIPE: /material/clay/,earth tube,/obj/structure/earth_tube,', recipes)
        self.assertIn('RECIPE: /material/steel/,ground-source heat pump,/obj/structure/ground_heat_pump,', recipes)
        self.assertIn('"/obj/structure/ground_heat_pump" = "automation"', read('code/modules/research_tree/research_node.dm'))

    def test_sprites(self):
        source = read('code/modules/1713/ground_heat.dm')
        self.assertEqual(source.count("icon = 'icons/obj/ground_heat.dmi'"), 2)
        self.assertTrue((ROOT / 'icons/obj/ground_heat.dmi').exists())


if __name__ == '__main__':
    unittest.main()
