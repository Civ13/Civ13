"""Offline wiring checks for postwar home appliances and music
(code/modules/1713/postwar_home.dm).

The native cases live in tests/postwar_home/probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/postwar_home/probe.dm 300
"""
from pathlib import Path
import re
import struct
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/1713/postwar_home.dm'

GATES = {
    '/obj/structure/postwar_appliance/air_conditioner': 'automation',
    '/obj/structure/postwar_appliance/dishwasher': 'automation',
    '/obj/item/vacuum_cleaner': 'automation',
    '/obj/structure/postwar_appliance/music_player/record_player': 'automation',
    '/obj/item/vinyl_record': 'automation',
    '/obj/structure/postwar_appliance/music_player/jukebox': 'automation',
    '/obj/structure/postwar_appliance/film_projector': 'automation',
    '/obj/structure/cinema_screen': 'automation',
    '/obj/structure/oven/microwave': 'electronic_computing',
    '/obj/item/shamisen/era/guitar/electric': 'electronic_computing',
    '/obj/structure/postwar_appliance/guitar_amp': 'electronic_computing',
}


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


def ogg_seconds(path):
    data = path.read_bytes()
    header = data.find(b'\x01vorbis')
    rate = struct.unpack('<I', data[header + 12:header + 16])[0]
    last = data.rfind(b'OggS')
    granule = struct.unpack('<q', data[last + 6:last + 14])[0]
    return granule / rate


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\postwar_home.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, node in GATES.items():
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            self.assertIn(',%s,' % path, recipes)
        self.assertFalse((ROOT / 'code/modules/research_tree/research_node.dm').read_bytes().startswith(b'\xef\xbb\xbf'))

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/postwar_home.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_postwar_home.py').exists())

    def test_hooks(self):
        feels = read('code/modules/1713/feels_like.dm')
        self.assertIn('return air_conditioner_feels_like(T, loc_temp) // postwar_home.dm', feels)
        self.assertIn('return air_conditioner_feels_like(T, loc_temp - chill + humid + sun)', feels)
        song = read('code/game/objects/items/devices/instrument_song.dm')
        self.assertIn('listeners = instrument_amplified_listeners(I, source, listeners)', song)
        source = read(SOURCE)
        self.assertIn('/proc/air_conditioner_feels_like(turf/T, temp_c)', source)
        self.assertIn('/proc/instrument_amplified_listeners(obj/I, turf/source, list/listeners)', source)

    def test_microwave_reuses_the_oven(self):
        source = read(SOURCE)
        self.assertIn('/obj/structure/oven/microwave\n', source)
        self.assertIn("process() // the oven's cooking pass", source)

    def test_no_eager_globals_and_defines_undefined(self):
        source = read(SOURCE)
        self.assertIn('var/global/list/postwar_air_conditioners\n', source)
        self.assertNotRegex(source, r'var/global/list/\w+\s*=')
        for name in re.findall(r'(?m)^#define (\w+)', source):
            self.assertIn('#undef %s' % name, source)
        self.assertNotIn('spawn(', source)
        self.assertNotIn('—', source)

    def test_records_use_existing_tracks(self):
        source = read(SOURCE)
        catalog = re.findall(r'list\("([^"]+)", "(sound/music/[^"]+\.ogg)", (\d+)\)', source)
        self.assertGreaterEqual(len(catalog), 6)
        for title, track, length in catalog:
            path = ROOT / track
            self.assertTrue(path.exists(), track)
            # The stored length is the track's own, to the second or so.
            self.assertLess(abs(ogg_seconds(path) * 10 - int(length)), 20, title)
        # Tracks are loaded at play time, not packed into the resource file.
        self.assertIn('sound(file(now_playing.track)', source)
        self.assertNotIn("'sound/music/", source)

    def test_probe_present(self):
        probe = read('tests/postwar_home/probe.dm')
        for proc in ('ph_air_conditioner', 'ph_dishwasher', 'ph_microwave', 'ph_vacuum', 'ph_records', 'ph_guitar', 'ph_cinema'):
            self.assertIn('/proc/%s()' % proc, probe)


if __name__ == '__main__':
    unittest.main()
