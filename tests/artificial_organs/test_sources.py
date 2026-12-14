"""Offline wiring checks for artificial organs
(code/modules/medicine/artificial_organs.dm).

The native cases live in tests/artificial_organs/probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/artificial_organs/probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/medicine/artificial_organs.dm'
DEVICES = {
    '/obj/item/organ/eyes/glass': ('surgical_theory', 'glass_eyes'),
    '/obj/item/organ/pacemaker': ('modern_medicine', 'pacemaker'),
    '/obj/item/organ/cochlear_implant': ('emergency_medicine', 'cochlear_implant'),
    '/obj/item/organ/eyes/retinal_implant': ('emergency_medicine', 'retinal_implant'),
    '/obj/item/organ/heart/artificial': ('emergency_medicine', 'artificial_heart'),
    '/obj/item/organ/kidneys/artificial': ('emergency_medicine', 'artificial_kidneys'),
}


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


def block(text, header):
    start = text.index(header)
    end = text.find('\n/', start + len(header))
    return text[start:] if end < 0 else text[start:end]


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\medicine\\artificial_organs.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, (node, _state) in DEVICES.items():
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            self.assertIn(',%s,' % path, recipes)

    def test_every_device_is_artificial_with_its_sprite(self):
        source = read(SOURCE)
        for path, (_node, state) in DEVICES.items():
            body = block(source, path + '\n')
            self.assertIn('artificial = TRUE', body, path)
            self.assertIn("icon = 'icons/obj/artificial_organs.dmi'", body, path)
            self.assertIn('icon_state = "%s"' % state, body, path)
            self.assertIn('%s/New(loc, internal)\n\t..(loc, internal)\n\tartificial_organ_init(internal)' % path, source)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/artificial_organs.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_artificial_organs.py').exists())
        required = json.loads(read('tests/sprites/required-types.json'))
        for path in DEVICES:
            self.assertIn(path, required)

    def test_base_hooks(self):
        organ = read('code/modules/organs/organ.dm')
        self.assertIn('if (!src || artificial)', block(organ, '/obj/item/organ/proc/organ_check()'))
        self.assertIn('if (!owner && artificial)', block(organ, '/obj/item/organ/process()'))
        removed = block(organ, '/obj/item/organ/proc/removed(')
        self.assertIn("!(status & ORGAN_DEAD) && !artificial", removed)
        self.assertIn('if (reagents && !artificial)', removed)
        self.assertIn('|| rejecting || artificial)', block(organ, '/obj/item/organ/proc/recover_internal_damage()'))
        heart = read('code/modules/organs/internal/heart.dm')
        self.assertIn('blood_volume *= damage_pump_factor()', block(heart, '/obj/item/organ/heart/proc/handle_blood()'))
        self.assertIn('pulse = paced_pulse(pulse)', block(heart, '/obj/item/organ/heart/proc/handle_pulse()'))
        surgery = read('code/modules/surgery/organs_internal.dm')
        self.assertIn('target.species.has_organ[O.organ_tag] || O.implant_fits_beside(target)', surgery)

    def test_deaf_trait_untouched(self):
        cochlear = block(read(SOURCE), '/obj/item/organ/cochlear_implant/process()')
        self.assertIn('owner.sdisabilities &= ~DEAF', cochlear)
        self.assertNotIn('Deaf', cochlear.replace('// The Deaf trait', ''))

    def test_fitted_travel(self):
        self.assertIn('#include "code\\modules\\persistence\\region_travel_fitted.dm"', read('civ13.dme'))
        travel = read('code/modules/persistence/region_travel.dm')
        self.assertIn('var/list/fitted = region_travel_fitted()', travel)
        self.assertIn('P["fitted"] = region_travel_fitted_clean(P["fitted"])', travel)
        restore = travel.index('H.region_travel_restore_fitted(P["fitted"])')
        self.assertGreater(restore, travel.index('H.region_travel_restore_limbs(P["limbs"])'))
        fitted = read('code/modules/persistence/region_travel_fitted.dm')
        for path in DEVICES:
            self.assertIn(path, block(fitted, '/proc/region_travel_device_types()'))
        # A vital organ is swapped without removed(), which would kill the body.
        self.assertNotIn('old.removed(', fitted)

    def test_admin_revive_keeps_fitted(self):
        revive = block(read('code/game/mob/living/carbon/human/human.dm'), '/mob/living/human/revive(')
        keep = revive.index('var/list/fitted = region_travel_fitted()')
        rebuild = revive.index('species.create_organs(src)')
        refit = revive.index('region_travel_restore_fitted(fitted, TRUE)')
        self.assertLess(keep, rebuild)
        self.assertLess(rebuild, refit)

    def test_matrix_lists_them(self):
        matrix = json.loads(read('code/modules/medicine/treatment_matrix.json'))
        organ = next(a for a in matrix['ailments'] if a['id'] == 'organ_damage')
        used = {r[0] for r in organ['remedies']}
        for _path, (node, rid) in DEVICES.items():
            self.assertEqual(matrix['remedies'][rid]['node'], node, rid)
            self.assertIn(rid, used)


if __name__ == '__main__':
    unittest.main()
