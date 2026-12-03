"""Animal fat as light fuel: source contracts. Behaviour is in probe.dm:

    python3 tests/fat_lights/test_source.py
    python3 tests/ecology_spawning/run_linux.py . tests/fat_lights/probe.dm
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def dmi_states(path):
    from PIL import Image
    with Image.open(ROOT / path) as image:
        meta = image.info['Description']
    return {line.split('"')[1] for line in meta.splitlines() if line.startswith('state = ')}


def rates(block_owner, text):
    block = re.search(r'^' + re.escape(block_owner) + r'\n((?:\t[^\n]*\n|\n)*)', text, re.M)[1]
    listed = re.search(r'refuel_reagents = list\(([^)]*)\)', block)[1]
    return {name: int(value) for name, value in re.findall(r'"(\w+)" = (\d+)', listed)}


class FatLightsSource(unittest.TestCase):
    def test_states(self):
        self.assertEqual({'grease_horn', 'grease_horn_open', 'fat_lamp', 'fat_lamp-on'},
                         dmi_states('icons/obj/fat_lights.dmi'))

    def test_bronze_lantern_world_and_hand_states_exist(self):
        source = read('code/modules/1713/lantern.dm')
        bronze = source.split('/obj/item/flashlight/lantern/bronze\n', 1)[1].split('\n\n', 1)[0]
        update = source.split('/obj/item/flashlight/lantern/bronze/update_icon()\n', 1)[1].split('\n\n', 1)[0]
        world_lit = re.search(r'^\ton_state = "([^"]+)"$', bronze, re.M)[1]
        world_unlit = re.search(r'^\toff_state = "([^"]+)"$', bronze, re.M)[1]
        held_lit = re.search(r'\tif \(on\)\n\t\titem_state = "([^"]+)"', update)[1]
        held_unlit = re.search(r'\telse\n\t\titem_state = "([^"]+)"', update)[1]

        self.assertNotEqual(world_lit, world_unlit)
        self.assertTrue({world_lit, world_unlit} <= dmi_states('icons/obj/lighting.dmi'))
        self.assertNotEqual(held_lit, held_unlit)
        for hand in ('left', 'right'):
            path = f'icons/mob/items/{hand}hand.dmi'
            with self.subTest(hand=hand):
                states = dmi_states(path)
                self.assertTrue({held_lit, held_unlit} <= states,
                                f'Missing bronze lamp states {sorted({held_lit, held_unlit} - states)} in {path}')
        self.assertTrue(update.endswith('\n\tupdate_held_icon()'))

    def test_held_torch_resolves_lit_and_unlit_sprites_in_both_hands(self):
        source = read('code/modules/1713/lantern.dm')
        torch = source.split('/obj/item/flashlight/torch\n', 1)[1].split('\n\n', 1)[0]
        update = source.split('/obj/item/flashlight/torch/update_icon()\n', 1)[1].split('\n\n', 1)[0]
        lit = re.search(r'\tif \(on\)\n\t\titem_state = "([^"]+)"', update)[1]
        unlit = re.search(r'\telse\n\t\titem_state = "([^"]+)"', update)[1]

        self.assertNotEqual(lit, unlit)
        for slot, hand in (('l', 'left'), ('r', 'right')):
            with self.subTest(hand=hand):
                mapping = re.search(rf"^\t\tslot_{slot}_hand_str = '([^']+)'", torch, re.M)
                path = mapping[1] if mapping else f'icons/mob/items/{hand}hand.dmi'
                states = dmi_states(path)
                self.assertEqual(set(), {lit, unlit} - states, path)
        self.assertTrue(update.endswith('\n\tupdate_held_icon()'))

    def test_rendered_oil_is_worth_the_fat_it_came_from(self):
        # A piece of fat is 10 lard and renders to 5 fat oil, so oil burns twice as long a unit.
        self.assertIn('reagents.add_reagent("lard", 10)', read('code/modules/reagents/reagent_containers/food/snacks/meat.dm'))
        self.assertIn('I.reagents.add_reagent("fat_oil", lard_amnt/2)', read('code/game/objects/structures/kitchen/oven.dm'))
        lantern = read('code/modules/1713/lantern.dm')
        lamp = read('code/modules/1713/fat_lights.dm')
        seconds = {}
        for owner, text in (('/obj/item/flashlight/torch', lantern), ('/obj/item/flashlight/tiki_torch', lantern),
                            ('/obj/item/flashlight/lantern', lantern), ('/obj/item/flashlight/lantern/fat_lamp', lamp)):
            listed = rates(owner, text)
            self.assertEqual(listed['fat_oil'], 2 * listed['lard'], owner)
            seconds[owner] = 10 * listed['lard']
        # Seconds of light from one piece: torch 10 min, lantern 20, the wick lamp 30.
        self.assertEqual(seconds, {'/obj/item/flashlight/torch': 600, '/obj/item/flashlight/tiki_torch': 600,
                                   '/obj/item/flashlight/lantern': 1200, '/obj/item/flashlight/lantern/fat_lamp': 1800})

    def test_a_piece_of_fat_is_used_in_part(self):
        fuel = read('code/modules/1713/light_fuel.dm')
        self.assertIn('light_fuel_fat_used(C)', fuel)
        self.assertNotIn('TORCH_FAT_FUEL', fuel)
        body = fuel.split('/obj/item/flashlight/proc/try_refuel_from_animal_fat(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (!istype(W, /obj/item/weapon/reagent_containers/food/snacks/animalfat))\n\t\treturn FALSE', body)
        self.assertIn('if (unlimited || fuel >= max_fuel)', body)
        self.assertIn('else\n\t\trefuel_from_container(W, user)\n\treturn TRUE', body)
        self.assertNotIn('qdel(W)', body)
        for kind, full_description in (('torch', 'well soaked'), ('tiki_torch', 'full')):
            handler = fuel.split(f'/obj/item/flashlight/{kind}/attackby(', 1)[1].split('\n/', 1)[0]
            self.assertIn(f'if (try_refuel_from_animal_fat(W, user, "{full_description}"))\n\t\treturn TRUE', handler)
            self.assertIn('\n\treturn ..()', handler)

    def test_fat_by_species_is_not_capped_at_two(self):
        harvest = read('code/modules/1713/animal_harvest.dm')
        self.assertIn('harvest_skill_amount(harvest_fat_pieces(size), harvest_bonus)', harvest)
        body = harvest.split('/mob/living/simple_animal/proc/harvest_fat_pieces(size)\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('/mob/living/simple_animal/hostile/mammoth))\n\t\treturn 8', body)
        self.assertIn('if (!has_fat)\n\t\treturn 0', body)

    def test_fat_lamp_makes_a_torch_from_a_handle(self):
        light = read('code/modules/1713/light_fuel.dm')
        block = light.split('/obj/item/flashlight/lantern/fat_lamp))\n', 1)[1].split('\n\tif (istype(W, /obj/item/weapon/reagent_containers)', 1)[0]
        self.assertIn('TORCH_NEW_FUEL * FAT_LAMP_BURN_RATIO', block)
        self.assertIn('lamp.fuel -= lamp_fuel_needed', block)
        self.assertIn('does not hold enough fat', block)
        self.assertEqual('3', re.search(r'#define FAT_LAMP_BURN_RATIO (\d+)', light)[1])

    def test_recipes_are_researched(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        research = read('code/modules/research_tree/research_node.dm')
        for path, node in (('/obj/item/weapon/reagent_containers/glass/grease_horn', 'basic_tools'),
                           ('/obj/item/flashlight/lantern/fat_lamp', 'primitive_construction')):
            self.assertIn(f',{path},', recipes)
            self.assertIn(f'"{path}" = "{node}"', research)


if __name__ == '__main__':
    unittest.main()
