"""Source contracts for era instruments and shared leisure (cards, football, drinks)."""
from pathlib import Path
import re
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
NODES = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
INSTR = (ROOT / 'code/game/objects/items/devices/era_instruments.dm').read_text(encoding='utf-8')
LEISURE = (ROOT / 'code/modules/1713/leisure_company.dm').read_text(encoding='utf-8')
CARDS = (ROOT / 'code/game/objects/items/cards.dm').read_text(encoding='utf-8')
FOOTBALL = (ROOT / 'code/modules/1713/football.dm').read_text(encoding='utf-8')
ETHANOL = (ROOT / 'code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Compounds.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')

INSTRUMENTS = {
    '/obj/item/shamisen/era/lyre': ('bronze_working', 'lyre'),
    '/obj/item/shamisen/era/lute': ('workshops', 'lute'),
    '/obj/item/shamisen/era/harp': ('workshops', 'harp'),
    '/obj/item/shamisen/era/guitar': ('manufactured_furniture', 'guitar'),
    '/obj/item/shamisen/era/banjo': ('manufactured_furniture', 'banjo'),
    '/obj/item/trombone/cornet': ('machined_tools', 'cornet'),
}


def dmi_description(data):
    """The DMI metadata text from a PNG's zTXt or tEXt Description chunk."""
    pos = 8
    while pos < len(data):
        length = struct.unpack('>I', data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + length]
        if kind in (b'zTXt', b'tEXt') and chunk.startswith(b'Description\x00'):
            body = chunk[len(b'Description\x00'):]
            return (zlib.decompress(body[1:]) if kind == b'zTXt' else body).decode('utf-8')
        pos += 12 + length
    return ''


def node_era(node):
    m = re.search(rf'research_node\("{node}", "[^"]+", "[^"]+", \d+, \d+, \w+, (?:null|list\([^)]*\)), (\d+)', NODES)
    return int(m.group(1))


class LeisureMusicTest(unittest.TestCase):
    def test_instruments_fill_the_middle_and_industrial_eras(self):
        eras = set()
        for path, (node, state) in INSTRUMENTS.items():
            self.assertIn(f'"{path}" = "{node}"', NODES)
            self.assertRegex(RECIPES, rf'(?m)^RECIPE: [^,]+,[^,]+,{re.escape(path)},')
            self.assertIn(f'icon_state = "{state}"', INSTR)
            eras.add(node_era(node))
        self.assertTrue({1, 2, 4} <= eras, eras)

    def test_instrument_sprites_exist(self):
        dmi = ROOT / 'icons/obj/era_instruments.dmi'
        self.assertTrue(dmi.exists())
        text = dmi_description(dmi.read_bytes())
        for _node, state in INSTRUMENTS.values():
            self.assertIn(f'state = "{state}"', text)

    def test_dice_and_cards_open_in_their_eras(self):
        self.assertNotRegex(NODES, r'"/obj/item/weapon/dice[^"]*" = "fine_arts"')
        self.assertIn('"/obj/item/weapon/dice" = "basic_furniture"', NODES)
        self.assertIn('"/obj/item/weapon/deck/cards" = "papermaking"', NODES)

    def test_hooks_are_wired(self):
        self.assertIn('leisure_card_game(user, target)', CARDS)
        self.assertIn('leisure_football(src, NEAR)', FOOTBALL)
        self.assertIn('M.leisure_drink_in_company()', ETHANOL)
        for f in ('era_instruments.dm', 'leisure_company.dm'):
            self.assertIn(f, DME)

    def test_drink_checks_gap_before_scanning(self):
        body = LEISURE.split('/mob/living/human/proc/leisure_drink_in_company()', 1)[1]
        self.assertLess(body.index('world.time < mood_leisure_next'), body.index('range(1, src)'))

    def test_defines_undone(self):
        for name in set(re.findall(r'(?m)^#define (\w+)', LEISURE)):
            self.assertIn(f'#undef {name}', LEISURE)


if __name__ == '__main__':
    unittest.main()
