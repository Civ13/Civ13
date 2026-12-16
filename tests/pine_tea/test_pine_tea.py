"""Offline source contracts for pine bark tea. Gameplay behaviour is covered by
the native probe: python3 tests/ecology_spawning/run_linux.py . tests/pine_tea/probe.dm 300
"""
from pathlib import Path
import json
import re
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/1713/pine_tea.dm'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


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


class PineTeaSourceTests(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')

    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\pine_tea.dm"', read('civ13.dme'))

    def test_sprite(self):
        self.assertIn('pine_needles', dmi_states(ROOT / 'icons/obj/bark.dmi'))
        self.assertIn('icon_state = "pine_needles"', self.source)

    def test_hooks(self):
        wild = read('code/game/objects/structures/wild.dm')
        # Grab intent with an empty hand climbs trees, so pines strip with a knife;
        # the hook runs before the plain knife chop.
        self.assertLess(wild.index('if (pine_strip_attackby(src, W, user)) // pine_tea.dm'), wild.index('if (is_tool(W, TOOL_KNIFE))', wild.index('/obj/structure/wild/tree/attackby')))
        self.assertNotIn('pine_strip_attack_hand', wild)
        self.assertIn('set name = "Strip Needles and Bark"', self.source)
        oven = read('code/game/objects/structures/kitchen/oven.dm')
        # Brewing runs before the salt step boils the water away.
        self.assertLess(oven.index('I.reagents.brew_pine_tea()'), oven.index('I.reagents.del_reagent("water")'))
        mug = read('code/game/objects/structures/kitchen/stone_boiling.dm')
        self.assertIn('holder.brew_pine_tea()', mug)
        self.assertIn('"pine_needles" = 0, "pine_tea" = 0', mug)
        self.assertIn('handbook_scurvy_lines(user, H)', read('code/modules/1713/doctor_handbook.dm'))
        self.assertIn('/mob/living/human/proc/has_scurvy()', read('code/modules/naval/life_aboard.dm'))

    def test_weaker_than_fresh_food(self):
        # The tea lifts vitamins just past adequate (40), never to plenty.
        cap = int(re.search(r'#define PINE_TEA_VITAMIN_CAP (\d+)', self.source).group(1))
        self.assertGreater(cap, 40)
        self.assertLess(cap, 100)
        tea = self.source.split('/datum/reagent/drink/pine_tea\n', 1)[1].split('\n/', 1)[0]
        self.assertNotIn('nutrition', tea)

    def test_matrix(self):
        matrix = json.loads(read('code/modules/medicine/treatment_matrix.json'))
        scurvy = next(a for a in matrix['ailments'] if a['id'] == 'scurvy')
        remedies = [p[0] for p in scurvy['remedies']]
        self.assertIn('pine_tea', remedies)
        self.assertIsNone(matrix['remedies']['pine_tea']['node'])

    def test_reagents_unique(self):
        for rid in ('pine_needles', 'pine_tea'):
            hits = 0
            for path in (ROOT / 'code').rglob('*.dm'):
                hits += len(re.findall(r'(?m)^\tid = "%s"$' % rid, path.read_text(encoding='utf-8', errors='replace')))
            self.assertEqual(hits, 1, rid)

    def test_no_spawn(self):
        self.assertNotIn('spawn(', self.source)


if __name__ == '__main__':
    unittest.main()
