"""Offline checks for the coffee mill and the turnspit (clockwork_kitchen.dm)."""
from pathlib import Path
import json
import re
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
KITCHEN = 'code/modules/1713/clockwork_kitchen.dm'
OVEN = 'code/game/objects/structures/kitchen/oven.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, header):
    return source.split(header, 1)[1].split('\n/', 1)[0]


class CoffeeMillTest(unittest.TestCase):
    def test_included_crafted_and_gated(self):
        self.assertIn('#include "code\\modules\\1713\\clockwork_kitchen.dm"', read('civ13.dme'))
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('RECIPE: /material/wood/,coffee mill,/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill,2,', recipes)
        self.assertIn('RECIPE: /material/iron/,turnspit,/obj/item/weapon/turnspit,4,', recipes)
        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('"/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill" = "basic_tools"', nodes)
        self.assertIn('"/obj/item/weapon/turnspit" = "iron_tools"', nodes)
        needs = json.loads(read('config/craft_needs.json'))
        part = '/obj/item/machine_part/'
        self.assertEqual(needs['/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill']['inputs'],
                         {part + 'gear': 1, part + 'shaft': 1})
        self.assertEqual(needs['/obj/item/weapon/turnspit']['inputs'], {part + 'gear': 1, part + 'spring': 1})

    def test_mill_beats_the_mortar_on_coffee_only(self):
        registry = read('code/modules/1713/processing_recipes.dm')
        mortar = re.search(r'"mortar", null, /obj/item/weapon/reagent_containers/food/snacks/roasted_coffee, "coffee_grounds", (\d+)', registry)
        mill = re.findall(r'new /datum/processing_recipe\("coffee mill", null, ([^,]+), "([^"]+)", (\d+)\)', registry)
        self.assertEqual(mill, [('/obj/item/weapon/reagent_containers/food/snacks/roasted_coffee', 'coffee_grounds', '4')])
        self.assertGreater(int(mill[0][2]), int(mortar[1]))
        herbs = read('code/modules/1713/herbalism.dm')
        kitchen = read(KITCHEN)
        mortar_time = int(re.search(r'#define MORTAR_GRIND_TIME (\d+)', herbs)[1])
        mill_time = int(re.search(r'#define COFFEE_MILL_GRIND_TIME (\d+)', kitchen)[1])
        self.assertLess(mill_time, mortar_time)
        self.assertIn('do_after(user, COFFEE_MILL_GRIND_TIME, src)', kitchen)
        # The mortar's shared steps ask the grinder for its rows.
        for header in ('/obj/item/weapon/reagent_containers/glass/mortar/attackby(',
                       '/obj/item/weapon/reagent_containers/glass/mortar/proc/can_grind(',
                       '/obj/item/weapon/reagent_containers/glass/mortar/proc/finish_grinding('):
            body = proc(herbs, header)
            self.assertIn('grind_result(W)', body)
            self.assertNotIn('mortar_grind_result(W)', body)
        self.assertIn('processing_recipe_for_input("coffee mill", W)',
                      proc(kitchen, '/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill/grind_result('))
        self.assertIn('return FALSE', proc(kitchen, '/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill/grind_pigment('))


class TurnspitTest(unittest.TestCase):
    def test_oven_hooks(self):
        oven = read(OVEN)
        self.assertIn('var/space = max_space + turnspit_space()', oven)
        roast = oven.split('F.satisfaction *= 0.75', 1)[1]
        self.assertTrue(roast.lstrip().startswith('turnspit_roast(F)'))
        process = proc(oven, '/obj/structure/oven/process()')
        self.assertLess(process.index('turnspit_turned()'), process.index('for (var/obj/item/I in contents)\n\t\tI.loc = get_turf(src)'))
        fire = proc(oven, '/obj/structure/oven/fireplace/attackby(')
        self.assertLess(fire.index('set_up_turnspit(I, H)'), fire.index('..()'))

    def test_only_fires_and_only_wound(self):
        kitchen = read(KITCHEN)
        self.assertIn('if (!istype(src, /obj/structure/oven/fireplace))\n\t\treturn null',
                      proc(kitchen, '/obj/structure/oven/proc/turnspit()'))
        roast = proc(kitchen, '/obj/structure/oven/proc/turnspit_roast(')
        self.assertIn('if (!T || T.turns_left <= 0 || !istype(F))\n\t\treturn', roast)
        self.assertIn('F.satisfaction *= 1.5', roast)
        turned = proc(kitchen, '/obj/structure/oven/proc/turnspit_turned()')
        self.assertIn('T.turns_left--', turned)
        wind = proc(kitchen, '/obj/structure/turnspit/attack_hand(')
        self.assertLess(wind.index('do_after(H, TURNSPIT_WIND_TIME, src)'), wind.index('turns_left = TURNSPIT_TURNS'))
        self.assertIn('return key == "winding" || ..()', kitchen)
        # Taking it down and setting it up again keeps the winding.
        self.assertIn('T.turns_left = turns_left', proc(kitchen, '/obj/structure/turnspit/attackby('))
        self.assertIn('T.turns_left = I.turns_left', proc(kitchen, '/obj/structure/oven/fireplace/proc/set_up_turnspit('))

    def test_sprites_have_their_states(self):
        for icon, states in (('icons/obj/coffee_mill.dmi', ('coffee_mill', 'coffee_mill_full')),
                             ('icons/obj/turnspit.dmi', ('turnspit', 'turnspit_turning', 'turnspit_meat', 'turnspit_meat_turning'))):
            raw = (ROOT / icon).read_bytes()
            chunk = raw[raw.index(b'zTXtDescription\x00\x00') + len(b'zTXtDescription\x00\x00'):]
            data = zlib.decompressobj().decompress(chunk)
            for state in states:
                self.assertIn(f'state = "{state}"'.encode(), data, icon)


if __name__ == '__main__':
    unittest.main()
