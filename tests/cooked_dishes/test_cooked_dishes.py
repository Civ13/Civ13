"""Offline source contracts for cooked dishes. Gameplay behaviour is covered by the
native probe: python3 tests/ecology_spawning/run_linux.py . tests/cooked_dishes/probe.dm 300
"""
from pathlib import Path
import re
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/game/objects/structures/kitchen/cooked_dishes.dm'
ROW = re.compile(r'new /datum/station_dish\("(\w+)", (/[\w/]+), (/[\w/]+)(?:, TRUE)?\)')


def read(path):
    return path.read_text(encoding='utf-8')


def dmi_states(path):
    data = path.read_bytes()
    pos = 8
    while pos < len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        chunk = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b'zTXt' and chunk.startswith(b'Description\0'):
            text = zlib.decompress(chunk[len(b'Description\0') + 1:]).decode('utf-8')
            return set(re.findall(r'state = "([^"]*)"', text))
    return set()


def dish_blocks(source):
    """Each dish type with its own variables."""
    blocks = {}
    for match in re.finditer(r'(?m)^(/obj/item/weapon/reagent_containers/food/snacks/cooked_dish(?:/\w+)?)\n((?:\t.*\n)+)', source):
        blocks[match.group(1)] = dict(re.findall(r'(?m)^\t(\w+) = (.+?)(?:\s*//.*)?$', match.group(2)))
    return blocks


class CookedDishSourceTests(unittest.TestCase):
    def setUp(self):
        self.source = read(SOURCE)

    def test_included(self):
        self.assertIn('#include "code\\game\\objects\\structures\\kitchen\\cooked_dishes.dm"', read(ROOT / 'civ13.dme'))

    def test_rows_name_real_dishes_on_every_station(self):
        rows = ROW.findall(self.source)
        self.assertGreaterEqual(len(rows), 10)
        self.assertEqual({station for station, _, _ in rows}, {'grill', 'griddle', 'fryer', 'oven'})
        blocks = dish_blocks(self.source)
        for _, _, output in rows:
            self.assertIn(output, blocks)

    def test_dishes_reuse_existing_art(self):
        blocks = dish_blocks(self.source)
        base = blocks.pop('/obj/item/weapon/reagent_containers/food/snacks/cooked_dish')
        for path, values in blocks.items():
            icon = values.get('icon', "'icons/obj/food/food.dmi'").strip("'")
            states = dmi_states(ROOT / icon)
            for var in ('icon_state', 'rotten_icon_state'):
                state = values.get(var, base.get(var)).strip('"')
                self.assertIn(state, states, f'{path} {var}')

    def test_lazy_global(self):
        self.assertIn('var/global/list/station_dishes = null', self.source)
        self.assertNotRegex(self.source, r'var/global/list/\w+ = list\(')
        self.assertNotIn('spawn(', self.source)

    def test_defines_shared_and_local_undefined(self):
        defines = read(ROOT / 'code/__defines/cooking.dm')
        for name in ('DISH_SALT', 'DISH_PEPPER', 'DISH_HERBS', 'DISH_VINEGAR', 'DISH_OIL'):
            self.assertIn(f'#define {name} ', defines)
        for name in re.findall(r'(?m)^#define (\w+)', self.source):
            self.assertIn(f'#undef {name}', self.source)

    def test_hooks(self):
        oven = read(ROOT / 'code/game/objects/structures/kitchen/oven.dm')
        self.assertLess(oven.index('cook_station_dish(I)'), oven.index('/obj/item/weapon/reagent_containers/food/snacks/badrecipe(src)'))
        snacks = read(ROOT / 'code/modules/reagents/reagent_containers/food/snacks.dm')
        self.assertIn('if (dish_attackby(W, user))', snacks)
        self.assertIn('dish_examine(user)', snacks)
        self.assertIn('dish_bite_credit(H,', read(ROOT / 'code/game/objects/structures/kitchen/cooked_meals.dm'))
        self.assertIn('S.pickled = TRUE', read(ROOT / 'code/modules/1713/preserves.dm'))

    def test_bite_credit_uses_food_removed_by_transfer(self):
        meals = read(ROOT / 'code/game/objects/structures/kitchen/cooked_meals.dm')
        bite = meals.split('/proc/take_food_bite(', 1)[1].split('\n/', 1)[0]
        before = bite.find('var/before = reagents.get_reagent_amount("nutriment")'
                           ' + reagents.get_reagent_amount("protein")')
        transfer = bite.find('reagents.trans_to_mob(H, amount, CHEM_INGEST)')
        measure = bite.find('var/food_eaten = max(0, before - reagents.get_reagent_amount("nutriment")'
                            ' - reagents.get_reagent_amount("protein"))')
        reward_choice = bite.find('if (istype(src, /obj/item/weapon/reagent_containers/food/snacks/prepared_meal))')
        self.assertGreaterEqual(before, 0)
        self.assertLess(before, transfer)
        self.assertLess(transfer, measure)
        self.assertLess(measure, reward_choice)
        self.assertIn('min(food_eaten, max(0, M.meal_reward_food))', bite)
        self.assertIn('max(0, M.meal_reward_food - food_eaten)', bite)
        self.assertIn('dish_bite_credit(H, food_eaten, diet_flavours)', bite)

    def test_electric_cookers_are_craftable(self):
        recipes = read(ROOT / 'config/crafting/material_recipes_global.txt')
        nodes = read(ROOT / 'code/modules/research_tree/research_node.dm')
        for path in ('/obj/structure/oven/stove', '/obj/structure/oven/griddle', '/obj/structure/oven/fryer'):
            self.assertRegex(recipes, r'(?m)^RECIPE: /material/steel/,[^,]+,' + re.escape(path) + ',')
            self.assertIn(f'"{path}" = "electricity"', nodes)
        cookers = read(ROOT / 'code/game/objects/structures/kitchen/electric_cookers.dm')
        self.assertIn('electric_cooker_charge(H)', read(ROOT / 'code/game/objects/structures/kitchen/oven.dm'))
        self.assertIn('#undef ELECTRIC_COOKER_POWER', cookers)
        self.assertIn('#include "code\\game\\objects\\structures\\kitchen\\electric_cookers.dm"', read(ROOT / 'civ13.dme'))

    def test_raw_cutlet_makes_schnitzel(self):
        snacks = read(ROOT / 'code/modules/reagents/reagent_containers/food/snacks.dm')
        self.assertIn('/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/attack_self(mob/user)\n\tif (flour_into_schnitzel(user))', snacks)
        self.assertIn('new /datum/station_dish("griddle", /obj/item/weapon/reagent_containers/food/snacks/rawschnitzel,', self.source)

    def test_dishes_count_as_roasted(self):
        base = dish_blocks(self.source)['/obj/item/weapon/reagent_containers/food/snacks/cooked_dish']
        self.assertEqual(base.get('roasted'), 'TRUE')
        self.assertIn('D.reagents.multiply_reagent("nutriment", 5)', self.source)
        self.assertIn('D.reagents.multiply_reagent("protein", 3)', self.source)
        self.assertIn('S.type != D.input', self.source)

    def test_red_pepper_and_paprika_season_dishes(self):
        self.assertIn('if ("blackpepper", "paprika", "capsaicin")', self.source)
        self.assertIn('istype(S, /obj/item/weapon/reagent_containers/food/snacks/grown/redpepper) && !S.pickled', self.source)
        self.assertIn('min(DISH_SEASON_UNITS, S.reagents.get_reagent_amount("capsaicin"))', self.source)
        registry = read(ROOT / 'code/modules/1713/processing_recipes.dm')
        self.assertIn('new /datum/processing_recipe("mortar", null, /obj/item/weapon/reagent_containers/food/snacks/grown/redpepper, "paprika", 5)', registry)
        condiment = read(ROOT / 'code/modules/reagents/reagent_containers/food/condiment.dm')
        self.assertIn('if ("paprika")\n\t\t\t\t\tname = "Paprika"', condiment)


if __name__ == '__main__':
    unittest.main()
