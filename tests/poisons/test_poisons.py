"""Offline source contracts for poisons (code/modules/reagents/poisons.dm).
Gameplay is covered by the native probe:
python3 tests/ecology_spawning/run_linux.py . tests/poisons/probe.dm 300
"""
from pathlib import Path
import re
import struct
import subprocess
import sys
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/reagents/poisons.dm'
HERBS = ROOT / 'code/modules/ecology/wild_herbs.dm'
ICON = ROOT / 'icons/farming/poison_plants.dmi'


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


class PoisonSourceTests(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')

    def test_included(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\reagents\\poisons.dm"', dme)

    def test_every_icon_state_exists(self):
        used = set(re.findall(r'icon_state = "([^"]*)"', self.source))
        self.assertEqual(len(used), 12)
        self.assertLessEqual(used, dmi_states(ICON))

    def test_sprites_match_generator(self):
        result = subprocess.run([sys.executable, 'tests/sprites/create_poison_plants.py', '--check'], cwd=ROOT,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_every_poison_is_a_toxin(self):
        # medicine_is_poison() names /datum/reagent/toxin subtypes in lab reports.
        for name in re.findall(r'^/datum/reagent/(\S+)\n', self.source, re.M):
            self.assertTrue(name.startswith('toxin/'), name)

    def test_steeped_poisons_are_defined(self):
        steeped = set(re.findall(r'steep_reagent = "([^"]*)"', self.source))
        ids = set(re.findall(r'\tid = "([^"]*)"', self.source)) | {'amatoxin'}
        self.assertLessEqual(steeped, ids)

    def test_preparation_is_verified_only(self):
        # Every way to prepare a poison checks the verified soft whitelist.
        for proc in ('/steep(obj/vessel, mob/user)', 'proc/steep_strychnine', 'proc/milk_venom', 'proc/wipe_poison', 'proc/roast_galena'):
            start = self.source.index(proc)
            body = self.source[start:self.source.find('\n/', start + 1)]
            self.assertIn('poison_prep_allowed(', body, proc)
        self.assertIn('account_verified(user.ckey)', self.source)

    def test_poison_plants_have_climates(self):
        herbs = HERBS.read_text(encoding='utf-8')
        for path in re.findall(r'^(/obj/structure/wild/flowers/wild_herb/poison/\w+)\n', self.source, re.M):
            self.assertIn(f'if ({path})', herbs)
        self.assertIn('wild_herb_pick(wild_herb_types_for(', herbs)

    def test_no_instant_kills(self):
        toxins = (ROOT / 'code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Toxins.dm').read_text(encoding='utf-8')
        self.assertNotIn('metabolism = REM * 1\n\n/datum/reagent/toxin/cyanide/affect_blood', toxins)
        self.assertIn('CURARE_MAX_WEAKEN 60', self.source)
        self.assertIn('M.curare_resist_until = M.curare_weaken_until + CURARE_RESIST', self.source)

    def test_no_spawn(self):
        self.assertNotIn('spawn(', self.source)


if __name__ == '__main__':
    unittest.main()
