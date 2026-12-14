"""Offline source contracts for sealed food. Gameplay behaviour is covered by the
native probe: python3 tests/ecology_spawning/run_linux.py . tests/sealed_food/probe.dm 300
"""
from pathlib import Path
import re
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/1713/sealed_food.dm'
ICON = ROOT / 'icons/obj/sealed_food.dmi'
RECIPES = ROOT / 'config/crafting/material_recipes_global.txt'
NODES = ROOT / 'code/modules/research_tree/research_node.dm'
FOOD = ROOT / 'code/modules/reagents/reagent_containers/food.dm'
SNACKS = ROOT / 'code/modules/reagents/reagent_containers/food/snacks.dm'
BEES = ROOT / 'code/modules/1713/wild_bees.dm'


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


class SealedFoodTest(unittest.TestCase):
    def test_sprites(self):
        states = dmi_states(ICON)
        source = read(SOURCE)
        for state in re.findall(r'(?:icon_state|seal_overlay) = "(\w+)"', source) + ['vacuum_sealer_on']:
            self.assertIn(state, states)

    def test_included_once(self):
        dme = read(ROOT / 'civ13.dme')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\sealed_food.dm"'), 1)

    def test_decay_hook(self):
        food = read(FOOD)
        self.assertIn('return P.sealed_step(food_decay_step_at(P.loc))', food)
        self.assertIn('/obj/item/weapon/reagent_containers/food/proc/food_decay_step_at(atom/loc)', food)
        self.assertIn('P.sealed_recheck()', food)
        # The old branches keep reading loc, now the place being asked about.
        self.assertIn('if (civil_defence_rations_keep(loc))', food)
        self.assertIn('return food_temperature_step(src, step, own_cold)', food)

    def test_slows_never_stops(self):
        source = read(SOURCE)
        self.assertIn('#define WAX_SEAL_FACTOR 2', source)
        self.assertIn('#define VACUUM_SEAL_FACTOR 4', source)
        self.assertIn('return max(1, round(outer_step / seal_factor))', source)
        for define in re.findall(r'(?m)^#define (\w+)', source):
            self.assertIn('#undef %s' % define, source)

    def test_hooks(self):
        self.assertIn('if (seal_food_attackby(W, user)) // sealed_food.dm', read(SNACKS))
        self.assertIn('wax_seal_food(W, src, user) // sealed_food.dm', read(BEES))

    def test_recipes_and_research(self):
        recipes = read(RECIPES)
        nodes = read(NODES)
        for name, path in (('vacuum sealer', '/obj/structure/vacuum_sealer'), ('roll of vacuum bags', '/obj/item/vacuum_bag_roll')):
            self.assertIn('RECIPE: /material/plastic/,%s,%s,' % (name, path), recipes)
            self.assertIn('"%s" = "industrial_plastics"' % path, nodes)

    def test_no_sleeping_timers(self):
        self.assertIsNone(re.search(r'(?<!\w)(spawn|addtimer|sleep) ?\(', read(SOURCE)))


if __name__ == '__main__':
    unittest.main()
