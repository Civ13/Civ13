"""Offline cross-level link codec contracts for #3407. Never launches BYOND.

The native round trip is tests/persistence_pointers/level_links/run.py; these
checks keep its declarations, production anchors and packet staging honest.
"""
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from inventory import ROOT
sys.path.insert(0, str(ROOT / 'tests/save_movement'))
from source_adapter import extract, project

NPC = 'code/game/mob/living/simple_animal/subtile_movement.dm'
MULTIZ = 'code/modules/multiz/structures.dm'
SAVING = 'code/modules/persistence/saving.dm'
LOADING = 'code/modules/persistence/loading.dm'
FUNCTIONS = 'code/modules/persistence/functions.dm'
_spec = importlib.util.spec_from_file_location('level_link_runner', HERE / 'level_links/run.py')
RUNNER = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(RUNNER)


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class LevelLinkContracts(unittest.TestCase):
    def test_reviewed_link_fields_match_their_declared_hooks(self):
        # Production links moved to lazy references (core/core/datums/lazy_ref.dm).
        # The codec stays so saves written before that still load.
        rows = [r for r in json.loads(read('tests/persistence_pointers/classifications.json')) if r['policy'] == 'level_link']
        self.assertEqual(rows, [])
        self.assertNotIn('persistence_level_link_var', read(NPC))
        multiz = read(MULTIZ)
        block = multiz[multiz.index('/obj/structure/multiz\n'):multiz.index('////LADDER////')]
        self.assertNotIn('persistence_level_link_var', block)
        # The generic default declares no link; ambiguous names stay per type.
        default = extract(read(FUNCTIONS), '/datum/proc/persistence_level_link_var')
        self.assertEqual(default.strip().splitlines()[-1].strip(), 'return FALSE')

    def test_links_are_lazy_references_bound_after_load(self):
        runtime = extract(read(NPC), '/mob/living/simple_animal/persistence_runtime_var')
        self.assertIn('if (key == "following_mob")', runtime)
        after = extract(read(NPC), '/mob/living/simple_animal/after_load')
        self.assertIn('following_ref.bind(src, "following_mob")', after)
        npc = read('code/game/mob/living/simple_animal/simple_animal.dm')
        self.assertIn('var/datum/lazy_ref/following_ref', npc)
        setter = extract(npc, '/mob/living/simple_animal/proc/npc_set_following')
        self.assertIn('lazy_ref(new_following)', setter)
        multiz = read(MULTIZ)
        block = multiz[multiz.index('/obj/structure/multiz\n'):multiz.index('////LADDER////')]
        self.assertIn('var/datum/lazy_ref/target_ref', block)
        self.assertIn('\tpersistence_runtime_var(key)\n\t\treturn key == "target" || ..()\n', block)
        self.assertIn('target_ref.bind(src, "target")', block)
        # Nothing assigns a pair's target except set_target, which keeps the reference.
        for path in (MULTIZ, 'code/modules/multiz/edge_climbing.dm', 'code/modules/multiz/hole_ladder.dm'):
            for line in read(path).splitlines():
                code = line.split('//')[0]
                if code.strip() == 'target = new_target':
                    continue  # set_target itself
                self.assertNotRegex(code, r'(^|[\s.])target = ', path)

    def test_export_keeps_the_per_level_guard_for_everything_else(self):
        saving = read(SAVING)
        self.assertEqual(saving.count('if(movable.z && movable.z != saving_z)'), 1)
        self.assertEqual(saving.count('value = encode_level_link(A.vars[v])'), 1)
        check = extract(saving, '/map_storage/proc/level_link_target')
        self.assertIn('source.persistence_level_link_var(field)', check)
        self.assertIn('T.z != saving_z', check)
        # Unbound saved targets fail closed and are recorded for the admin alert.
        finish = extract(saving, '/map_storage/proc/finish_level_links')
        self.assertIn('record_save_reference_failure("unbound_level_link"', finish)
        self.assertNotIn('\\ref[', finish.split('rows += ')[1])
        body = extract(saving, '/map_storage/proc/save_world_contents')
        self.assertLess(body.index('finish_level_links()'), body.index('validate_captured_world_save(round_state)'))

    def test_import_resolves_after_every_level_and_preflight_admits_rows(self):
        loading = read(LOADING)
        load = extract(loading, '/map_storage/proc/load_world_contents')
        self.assertLess(load.index('begin_level_link_import()'), load.index('for(var/B = 1, B <= world.maxz, B++)'))
        self.assertLess(load.index('restore_level_links()'), load.index('verify_restored_roof_areas()'))
        self.assertIn('object.vars[v] = decode_saved_value(savefile, savefile[v])', loading)
        for enabled in (False, True):
            from source_adapter import DEFAULT_DEFINES
            defines = {**DEFAULT_DEFINES, 'CIV13_HUMAN_SPATIAL_EXPERIMENTAL': enabled}
            validate = extract(loading, '/map_storage/proc/validate_world_save', defines=defines)
            self.assertIn('validate_level_link_targets(level_links, round_state["generation"])', validate)
            self.assertIn('if(!candidate)\n\t\t\tvalidated_level_links = level_links ? level_links.Copy() : list()', validate)
        # Nested values never carry links; the generic validator rejects them.
        self.assertNotIn('level_link', extract(loading, '/map_storage/proc/validate_saved_value'))
        self.assertIn('has_level_links', extract(read(FUNCTIONS), '/map_storage/proc/read_round_state'))

    def test_native_packet_stages_unchanged_production_sources(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory)
            receipt = RUNNER.prepare(output)
            for path in RUNNER.CROSS.PRODUCTION:
                self.assertEqual((output / Path(path).name).read_text(), read(path))
            self.assertFalse((output / 'cross_level_probe.dm').exists())
            self.assertIn('#include "level_links_probe.dm"', (output / 'probe.dme').read_text())
            self.assertFalse(receipt['native_verified'])

    def test_controls_mutate_only_their_named_source(self):
        for control, (name, before, after, case, minimum, expected) in RUNNER.CONTROLS.items():
            with self.subTest(control=control), tempfile.TemporaryDirectory() as directory:
                output = Path(directory)
                RUNNER.prepare(output, control)
                for path in RUNNER.CROSS.PRODUCTION:
                    original = read(path)
                    actual = (output / Path(path).name).read_text()
                    self.assertEqual(actual, original.replace(before, after, 1) if Path(path).name == name else original)
                self.assertIn(case, RUNNER.CASES)
                self.assertTrue((expected['pattern'] if isinstance(expected, dict) else expected).startswith('FAIL: '))


if __name__ == '__main__':
    unittest.main()
