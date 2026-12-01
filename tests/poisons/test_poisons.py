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



class CoatingSourceTests(unittest.TestCase):
    def setUp(self):
        self.source = (ROOT / 'code/modules/reagents/poison_coatings.dm').read_text(encoding='utf-8')

    def test_hooks_are_called(self):
        hooks = {
            'code/modules/reagents/reagent_containers/glass.dm': 'poison_coat_from_container(src, attacked, user)',
            'code/game/mob/living/carbon/human/human_defense.dm': 'poison_coating_strike(I, user, blocked)',
            'code/game/mob/living/living_defense.dm': 'poison_coating_strike(P, P.firer, 0)',
            'code/game/objects/items.dm': 'coating_examine(user)',
        }
        for path, call in hooks.items():
            self.assertIn(call, (ROOT / path).read_text(encoding='utf-8'), path)

    def test_bullets_are_never_coated(self):
        # Val, 2026-12-01: blades, spears, arrows, bolts and darts only.
        self.assertIn('/obj/item/ammo_casing/coating_capacity()\n\treturn null', self.source)
        coated = set(re.findall(r'^(/obj/item/ammo_casing/\w+)/coating_capacity\(\)', self.source, re.M))
        self.assertEqual(coated, {'/obj/item/ammo_casing/arrow', '/obj/item/ammo_casing/bolt', '/obj/item/ammo_casing/chemdart'})

    def test_coating_is_verified_only_and_logged(self):
        start = self.source.index('/proc/poison_coat_from_container(')
        body = self.source[start:self.source.find('\n/', start + 1)]
        self.assertIn('poison_prep_allowed(user)', body)
        self.assertIn('poison_prep_log(', body)
        self.assertIn('log_attack(', self.source)

    def test_coating_dries_on_real_time(self):
        # world.time restarts at boot; a saved coating must not last forever.
        self.assertIn('world.realtime < coating_dries_at', self.source)
        self.assertNotIn('world.time', self.source)



class PoisonFoodTests(unittest.TestCase):
    """Poisoned food and drink (code/modules/reagents/poison_food.dm)."""

    def setUp(self):
        self.source = (ROOT / 'code/modules/reagents/poison_food.dm').read_text(encoding='utf-8')

    def body(self, signature):
        start = self.source.index(signature)
        return self.source[start:self.source.find('\n/', start + 1)]

    def test_file_is_included(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\reagents\\poison_food.dm"', dme)

    def test_hooks_are_called(self):
        hooks = {
            'code/game/mob/living/carbon/taste.dm': 'poison_taste_notice(temp)',
            'code/modules/reagents/reagent_containers.dm': 'if (!poison_pour_check(src, target, user))',
            'code/modules/1713/siege/castle_pour.dm': 'poison_smell_examine(user)',
            'code/modules/reagents/reagent_containers/food/snacks.dm': 'silver_poison_test(W, src, user)',
            'code/modules/reagents/reagent_containers/food/drinks.dm': 'silver_poison_test(W, src, user)',
            'code/modules/reagents/reagent_containers/glass.dm': 'silver_poison_test(W, src, user)',
            'code/modules/reagents/poison_coatings.dm': 'return poison_lace_food(C, target, user)',
        }
        for path, call in hooks.items():
            self.assertIn(call, (ROOT / path).read_text(encoding='utf-8'), path)

    def test_poisoning_food_is_verified_and_recorded(self):
        for signature in ('/proc/poison_pour_check(', '/proc/poison_lace_food('):
            body = self.body(signature)
            self.assertIn('poison_prep_allowed(user)', body, signature)
            self.assertIn('poison_food_record(', body, signature)
        record = self.body('/proc/poison_food_record(')
        self.assertIn('note_food_toxin(', record)
        self.assertIn('key_name(user)', record)
        self.assertIn('poison_prep_log(', record)

    def test_classic_tasteless_poisons(self):
        tasteless = self.body('/proc/poison_is_tasteless(')
        for poison in ('arsenic', 'lead_acetate', 'rat_poison'):
            self.assertIn(f'"{poison}"', tasteless)

    def test_silver_darkens_for_the_metal_poisons(self):
        tarnish = self.body('/proc/poison_tarnishes_silver(')
        self.assertIn('list("arsenic", "lead_acetate", "mercury")', tarnish)
        test = self.body('/proc/silver_poison_test(')
        self.assertIn('get_material_name() != "silver"', test)
        self.assertNotIn('return TRUE\n\treturn TRUE', test)

    def test_arsenic_is_logged_when_swallowed(self):
        log = (ROOT / 'code/modules/reagents/food_toxin_log.dm').read_text(encoding='utf-8')
        self.assertIn('if (T.volume > 0 && medicine_is_poison(T))', log)

    def test_defines_are_file_local(self):
        for name in re.findall(r'^#define (\w+)', self.source, re.M):
            self.assertIn(f'#undef {name}', self.source)


if __name__ == '__main__':
    unittest.main()
