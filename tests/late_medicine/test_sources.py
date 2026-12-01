"""Offline wiring checks for the late hospital machines
(code/modules/medicine/late_machines.dm).

The native cases live in tests/late_medicine/probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/late_medicine/probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/medicine/late_machines.dm'
MACHINES = (
    '/obj/structure/late_medicine/xray',
    '/obj/structure/late_medicine/bedside/ventilator',
    '/obj/structure/late_medicine/bedside/dialysis',
    '/obj/structure/late_medicine/bedside/chemo_pump',
)


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


def block(text, header):
    start = text.index(header)
    end = text.find('\n/', start + len(header))
    return text[start:] if end < 0 else text[start:end]


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\medicine\\late_machines.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path in MACHINES:
            self.assertIn('"%s" = "modern_medicine"' % path, nodes)
            self.assertIn(',%s,' % path, recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/late_medicine.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_late_medicine.py').exists())
        required = json.loads(read('tests/sprites/required-types.json'))
        for path in MACHINES + ('/obj/item/xray_film',):
            self.assertIn(path, required)
        source = read(SOURCE)
        for state in ('xray_machine', 'xray_film', 'ventilator', 'dialysis_machine', 'chemo_pump'):
            self.assertIn('"%s"' % state, source)

    def test_defines_are_file_local(self):
        source = read(SOURCE)
        for line in source.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], source)

    def test_powered_on_the_cable_grid(self):
        source = read(SOURCE)
        powered = block(source, '/obj/structure/late_medicine/proc/machine_powered()')
        self.assertIn('draw_cable_power()', powered)
        self.assertIn('connect_cable(user, W)', source)
        process = block(source, '/obj/structure/late_medicine/bedside/process()')
        self.assertIn('if (!machine_powered())', process)
        self.assertIn('if (!patient_ok(attached))', process)

    def test_nothing_runs_after_a_load(self):
        source = read(SOURCE)
        self.assertIn('key == "on" || key == "icon_state" || key == "powerneeded"', source)
        self.assertIn('var/tmp/mob/living/human/attached', source)
        self.assertIn('return key == "attached" || ..()', source)

    def test_treatments(self):
        source = read(SOURCE)
        self.assertIn('IRRADIATE', block(source, '/obj/structure/late_medicine/xray/proc/take_exposure('))
        self.assertIn('adjustOxyLoss(', block(source, '/obj/structure/late_medicine/bedside/ventilator/treat('))
        dialysis = block(source, '/obj/structure/late_medicine/bedside/dialysis/treat(')
        self.assertIn('adjustToxLoss(', dialysis)
        self.assertIn('remove_reagent(', dialysis)
        pump = block(source, '/obj/structure/late_medicine/bedside/chemo_pump/treat(')
        self.assertIn('trans_to_mob(H, given, CHEM_BLOOD)', pump)
        self.assertIn('H.radiation', pump)

    def test_matrix_lists_them(self):
        matrix = json.loads(read('code/modules/medicine/treatment_matrix.json'))
        for rid in ('xray', 'ventilator', 'dialysis', 'chemo_pump'):
            self.assertEqual(matrix['remedies'][rid]['node'], 'modern_medicine')
        used = {r[0] for a in matrix['ailments'] for r in a['remedies']}
        self.assertTrue({'xray', 'ventilator', 'dialysis', 'chemo_pump'} <= used)


if __name__ == '__main__':
    unittest.main()
