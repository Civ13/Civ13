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
        self.assertEqual(len(used), 14)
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

    def test_ricin_needs_apothecary(self):
        start = self.source.index('/obj/item/stack/medical/wild_herb/poison/castor/steep(')
        body = self.source[start:self.source.find('\n/', start + 1)]
        self.assertIn('crafting_node_allowed_or_warn(user, "apothecary")', body)
        self.assertIn('return ..()', body)  # the shared verified-only, logged steep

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
            'code/modules/1713/siege/castle_pour.dm': 'poison_smell_examine(user)',
            'code/_onclick/item_attack.dm': 'silver_poison_test(src, A, user)',
            'code/modules/reagents/poison_coatings.dm': 'return poison_lace_food(C, target, user)',
        }
        for path, call in hooks.items():
            self.assertIn(call, (ROOT / path).read_text(encoding='utf-8'), path)
        # Both the pour and the barrel refill paths check poison.
        containers = (ROOT / 'code/modules/reagents/reagent_containers.dm').read_text(encoding='utf-8')
        self.assertEqual(containers.count('if (!poison_pour_check(src, target, user))'), 2)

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



class PoisonTreatmentTests(unittest.TestCase):
    """Poison treatment and detection (code/modules/reagents/poison_treatment.dm)."""

    def setUp(self):
        self.source = (ROOT / 'code/modules/reagents/poison_treatment.dm').read_text(encoding='utf-8')

    def test_file_is_included(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\reagents\\poison_treatment.dm"', dme)

    def test_hooks_are_called(self):
        hooks = {
            'code/modules/1713/doctor_handbook.dm': 'poison_sign_lines(user, H)',
            'code/modules/reagents/poisons.dm': 'if (poison_sedated(M))',
            'code/modules/ecology/wild_herbs.dm': 'milk_thistle_bind_amatoxin(M, removed)',
            'code/modules/1713/forensics.dm': 'swab_poison_residue(src, A)',
        }
        for path, call in hooks.items():
            self.assertIn(call, (ROOT / path).read_text(encoding='utf-8'), path)
        self.assertIn('report.info += swab_poison_report(swab)', (ROOT / 'code/modules/1713/forensics.dm').read_text(encoding='utf-8'))

    def test_every_poison_has_signs(self):
        for poison in ('hemlock', 'aconite', 'nightshade', 'foxglove', 'curare', 'snake_venom', 'lead_acetate',
                       'strychnine', 'rat_poison', 'cyanide', 'batrachotoxin', 'arsenic', 'amatoxin', 'mercury', 'ricin'):
            self.assertIn(f'if ("{poison}")', self.source)

    def test_handbook_names_the_poison_only_with_pharmacology(self):
        self.assertIn('medicine_can_supply(user, "pharmacology")', self.source)

    def test_antidotes_are_research_gated(self):
        self.assertRegex(self.source, r'/datum/chemical_reaction/antivenom\n(?:\t.*\n)*\trequired_node = "pharmacology"')
        self.assertRegex(self.source, r'/datum/chemical_reaction/vitamin_k\n(?:\t.*\n)*\trequired_node = "modern_medicine"')

    def test_matrix_lists_the_new_care(self):
        import json
        matrix = json.loads((ROOT / 'code/modules/medicine/treatment_matrix.json').read_text(encoding='utf-8'))
        for remedy in ('antivenom', 'vitamin_k', 'sedative', 'poison_swab'):
            self.assertIn(remedy, matrix['remedies'])
        ailments = {a['id'] for a in matrix['ailments']}
        for ailment in ('snake_bite', 'convulsions', 'poison_paralysis', 'poison_bleeding'):
            self.assertIn(ailment, ailments)

    def test_defines_are_file_local(self):
        for name in re.findall(r'^#define (\w+)', self.source, re.M):
            self.assertIn(f'#undef {name}', self.source)



class PoisonEvidenceTests(unittest.TestCase):
    """Lab reports that name a poison are court evidence (poisons plan, PR 5)."""

    def test_lab_reports_become_court_evidence(self):
        reports = {
            'code/modules/reagents/Chemistry-Machinery.dm': 'justice_forensic_evidence(report, "blood test")',
            'code/modules/medicine/stomach_samples.dm': 'justice_forensic_evidence(report, "stomach test")',
            'code/modules/1713/forensics.dm': 'justice_forensic_evidence(report, "microscope analysis")',
        }
        for path, call in reports.items():
            self.assertIn(call, (ROOT / path).read_text(encoding='utf-8'), path)

    def test_residue_reaches_the_microscope_report(self):
        forensics = (ROOT / 'code/modules/1713/forensics.dm').read_text(encoding='utf-8')
        self.assertLess(forensics.index('report.info += swab_poison_report(swab)'), forensics.index('justice_forensic_evidence(report, "microscope analysis")'))

    def test_poisoner_records_stay_admin_only(self):
        # The food's poisoner note is for admin logs; no player-facing report reads it.
        for path in ('code/modules/reagents/Chemistry-Machinery.dm', 'code/modules/medicine/stomach_samples.dm',
                     'code/modules/1713/forensics.dm', 'code/modules/reagents/poison_treatment.dm'):
            self.assertNotIn('food_toxin_origin', (ROOT / path).read_text(encoding='utf-8'), path)


class PoisonCropTests(unittest.TestCase):
    """code/modules/reagents/poison_crops.dm: farmed poison plants."""

    def setUp(self):
        self.source = (ROOT / 'code/modules/reagents/poison_crops.dm').read_text(encoding='utf-8')

    def test_file_is_included(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\reagents\\poison_crops.dm"', dme)

    def test_every_icon_state_exists(self):
        states = dmi_states(ICON)
        used = set(re.findall(r'icon_state = "([^"]*)"', self.source))
        self.assertEqual(len(used), 14)
        self.assertLessEqual(used, states)
        for sprite in ('hemlock', 'aconite', 'nightshade', 'foxglove', 'death_cap', 'strychnos', 'castor'):
            for stage in [f'grow{n}' for n in range(1, 7)] + ['harvest', 'dead']:
                self.assertIn(f'{sprite}-{stage}', states)

    def test_harvest_is_the_picked_part(self):
        for crop in ('hemlock', 'aconite', 'nightshade', 'foxglove', 'death_cap', 'strychnos', 'castor'):
            self.assertIn(f'stack = "medical/wild_herb/poison/{crop}"', self.source)

    def test_every_patch_gives_seeds(self):
        for seed in re.findall(r'\tseed_type = (\S+)', self.source):
            self.assertIn(f'\t\t{seed}', self.source)  # listed in poison_seed_types()
        self.assertEqual(len(re.findall(r'\tseed_type = /obj/item/stack/farming/seeds/', self.source)), 7)

    def test_wild_bushes_never_drop_poison_seeds(self):
        wild = (ROOT / 'code/game/objects/structures/wild.dm').read_text(encoding='utf-8')
        self.assertIn('s_list -= poison_seed_types()', wild)

    def test_death_cap_is_a_mushroom(self):
        self.assertIn('/obj/structure/farming/plant/deathcap\n\tparent_type = /obj/structure/farming/plant/mushroom', self.source)

    def test_preparing_stays_verified_only(self):
        # Growing is open; nothing here may make a poison reagent directly.
        self.assertNotIn('add_reagent(', self.source)

    def test_defines_are_file_local(self):
        for name in re.findall(r'^#define (\w+)', self.source, re.M):
            self.assertIn(f'#undef {name}', self.source)


class VenomKeepingTests(unittest.TestCase):
    """code/modules/reagents/venom_keeping.dm: kept snakes and poison frogs."""

    def setUp(self):
        self.source = (ROOT / 'code/modules/reagents/venom_keeping.dm').read_text(encoding='utf-8')

    def test_file_is_included(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\reagents\\venom_keeping.dm"', dme)

    def test_every_icon_state_exists(self):
        states = dmi_states(ROOT / 'icons/obj/venom_keeping.dmi')
        self.assertEqual(len(states), 8)
        for state in states:
            self.assertIn(f'"{state}"', self.source)

    def test_sprites_match_generator(self):
        result = subprocess.run([sys.executable, 'tests/sprites/create_venom_keeping.py', '--check'], cwd=ROOT,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_milking_and_wiping_are_verified_only(self):
        for proc in ('/proc/milk(', '/proc/wipe('):
            start = self.source.index(proc)
            body = self.source[start:self.source.find('\n/', start + 1)]
            self.assertIn('poison_prep_allowed(', body, proc)
            self.assertIn('poison_prep_log(', body, proc)

    def test_snake_hook_is_called(self):
        poisons = SOURCE.read_text(encoding='utf-8')
        self.assertIn('if (snake_hook_click(O, user))', poisons)

    def test_recipes(self):
        recipes = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
        for path in ('/obj/item/weapon/snake_hook,', '/obj/structure/snake_box,', '/obj/structure/frog_terrarium,'):
            self.assertIn(path, recipes)

    def test_timers_not_spawn(self):
        self.assertNotIn('spawn(', self.source)
        self.assertIn('persistence_runtime_var(key)', self.source)

    def test_defines_are_file_local(self):
        for name in re.findall(r'^#define (\w+)', self.source, re.M):
            self.assertIn(f'#undef {name}', self.source)


if __name__ == '__main__':
    unittest.main()
