"""Offline contracts for cob and adobe walls. Behaviour is covered by the
native probe: python3 tests/ecology_spawning/run_linux.py . tests/earth_building/probe.dm 300
"""
from pathlib import Path
import re
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/modules/1713/earth_building.dm').read_text(encoding='utf-8')
INSULATION = (ROOT / 'code/game/objects/building_insulation.dm').read_text(encoding='utf-8')
DMI = ROOT / 'icons/obj/earth_building.dmi'


def dmi_states(path):
    data = path.read_bytes()
    pos = 8
    while pos < len(data):
        length = int.from_bytes(data[pos:pos + 4], 'big')
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        if kind == b'zTXt':
            key, rest = body.split(b'\0', 1)
            if key == b'Description':
                text = zlib.decompress(rest[1:]).decode('utf-8')
                return re.findall(r'state = "([^"]*)"', text)
        pos += 12 + length
    return []


def material_value(proc, name):
    body = INSULATION.split('/proc/' + proc + '(name)', 1)[1].split('\n/', 1)[0]
    for case, value in re.findall(r'if \(([^)]*)\)\n\t\t\treturn ([0-9.]+)', body):
        if '"' + name + '"' in case:
            return float(value)
    return float(re.search(r'\n\treturn ([0-9.]+)', body)[1])


class EarthBuildingTests(unittest.TestCase):
    def test_every_named_state_is_in_the_sheet(self):
        states = set(dmi_states(DMI))
        named = set(re.findall(r'icon_state = "([^"\[]+)"', SOURCE))
        named |= {'cob2', 'cob3'} | {f'{kind}_wall_inc{n}' for kind in ('cob', 'adobe') for n in (1, 2, 3)}
        self.assertFalse(named - states, f'missing sprite states: {sorted(named - states)}')

    def test_straw_on_clay_reaches_the_mixer(self):
        attack = SOURCE.split('/obj/item/stack/material/straw/attackby(', 1)[1].split('\n/', 1)[0]
        self.assertIn('earth_building_mix(W, src, user)', attack)

    def test_materials_trade_off(self):
        ins = lambda n: material_value('building_insulation_material', n)
        mass = lambda n: material_value('building_thermal_mass_material', n)
        self.assertGreater(ins('cob'), ins('adobe'))
        self.assertGreater(mass('adobe'), mass('cob'))
        self.assertGreater(ins('cob'), ins('stone'))
        self.assertGreater(mass('stone'), mass('wood'))
        self.assertGreater(ins('wood'), ins('metal'))

    def test_mass_reaches_get_temp(self):
        weather = (ROOT / 'code/modules/1713/weather.dm').read_text(encoding='utf-8')
        self.assertIn('building_room_mass_offset(room, A, mob_area)', weather)

    def test_sprite_sheet_states(self):
        # Pillow-free: read the DMI's zTXt "Description" chunk directly. The
        # generator's byte-for-byte --check runs in the sprite-review job.
        data = (ROOT / 'icons/obj/earth_building.dmi').read_bytes()
        self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
        pos, text = 8, ''
        while pos < len(data):
            length = int.from_bytes(data[pos:pos + 4], 'big')
            kind = data[pos + 4:pos + 8]
            body = data[pos + 8:pos + 8 + length]
            if kind == b'zTXt' and body.startswith(b'Description\x00'):
                text = zlib.decompress(body[len(b'Description') + 2:]).decode('utf-8')
            pos += 12 + length
        states = set(re.findall(r'state = "([^"]+)"', text))
        dm = (ROOT / 'code/modules/1713/earth_building.dm').read_text(encoding='utf-8')
        used = set(re.findall(r'icon_state = "([^"\[]+)"', dm)) | {'cob2', 'cob3'}
        used |= {f'{w}_wall_inc{n}' for w in ('cob', 'adobe') for n in range(1, 4)}
        self.assertFalse(used - states, sorted(used - states))


if __name__ == '__main__':
    unittest.main()
