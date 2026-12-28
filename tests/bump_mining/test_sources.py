"""Offline source/fixture controls; no compiler, daemon, client or network."""
import importlib.util
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts/gameplay_bridge"))
from gather_context import project
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('bump_mining_runner', Path(__file__).with_name('run.py'))
R = importlib.util.module_from_spec(spec)
spec.loader.exec_module(R)
BASE = 'cc03b199128f8afed58713912c551ad7556e6bc4'


class Sources(unittest.TestCase):
    def test_optional_null_wait_projection_matches_existing_full_helper(self):
        # A null mining context must leave do_after unchanged: the parameter is
        # optional and every use sits inside an `if` that tests the context.
        current = project((ROOT / 'code/_helpers/mobs.dm').read_text(), set())[0]
        self.assertIn('datum/pickaxe_mining_action/mining_context = null', current)
        current = current.replace(', datum/pickaxe_mining_action/mining_context = null', '')
        rows = current.splitlines(keepends=True); projected = []; skip = None; guards = 0
        for row in rows:
            depth = len(row) - len(row.lstrip('\t'))
            if skip is not None:
                if not row.strip():
                    projected.append(row); continue
                if depth > skip: continue
                skip = None
            if row.lstrip().startswith('if ') and 'mining_context' in row:
                self.assertRegex(row, r'^\s*if \((!isnull\(gameplay_context\) && )?!?(isnull\()?mining_context\b')
                skip = depth; guards += 1; continue
            projected.append(row)
        self.assertGreaterEqual(guards, 5)
        # The survival hook receives the (null) context unchanged; that pass-through
        # and the hook's own signature are the only unguarded mentions.
        text = ''.join(projected)
        text = text.replace('user.survival_action_started(target, mining_context)', 'user.survival_action_started(target)')
        text = text.replace('/mob/proc/survival_action_started(atom/target, datum/pickaxe_mining_action/mining_context)', '/mob/proc/survival_action_started(atom/target)')
        self.assertNotIn('mining_context', text)

    def test_exact_held_selection_and_single_canonical_completion(self):
        generated, _, _ = R.source()
        self.assertLess(generated.index('P = get_active_hand()'), generated.index('P = get_inactive_hand()'))
        self.assertNotIn('equip_to_slot', generated)
        self.assertNotIn('swap_hand(', generated)
        self.assertEqual(generated.count('wall.mining_proc(actor, 0, tool)'), 1)
        self.assertLess(generated.index('committed = TRUE'), generated.index('wall.mining_proc(actor, 0, tool)'))
        self.assertIn('work_delay(actor, 120, WORK_MINE, tool)', generated)
        production = (ROOT / 'code/game/turfs/floor_attackby.dm').read_text()
        self.assertIn('start_pickaxe_mining(H, C)', production)
        self.assertIn('spawn(0)\n\t\t\tM.perform()', production)

    def test_bump_mining_consumes_held_movement_key_only_once_started(self):
        generated, _, _ = R.source()
        body = generated[generated.index('/mob/living/human/proc/try_bump_mining('):generated.index('/turf/proc/start_pickaxe_mining(')]
        self.assertIn('if (!T.start_pickaxe_mining(src, P, TRUE))\n\t\treturn FALSE\n\thalt_held_movement_toward(T)', body)
        movement = (ROOT / 'code/game/mob/mob_movement.dm').read_text()
        self.assertIn('/mob/proc/halt_held_movement_toward(atom/A)', movement)

    def test_reservations_are_runtime_only_and_release_only_their_owners(self):
        generated, _, _ = R.source()
        self.assertIn('should_save = FALSE', generated)
        self.assertIn('actor.pickaxe_mining_action == src', generated)
        self.assertIn('wall.pickaxe_mining_owner == src', generated)
        functions = (ROOT / 'code/modules/persistence/functions.dm').read_text()
        for field in ('pickaxe_mining_action', 'pickaxe_mining_owner', 'mining_in_progress'):
            self.assertIn('key == "' + field + '"', functions)
        self.assertIn('if(A.persistence_runtime_var(v))', (ROOT / 'code/modules/persistence/saving.dm').read_text())
        self.assertIn('if(persistence_runtime_field(object, v))', (ROOT / 'code/modules/persistence/loading.dm').read_text())
        self.assertIn('catch (var/exception/mining_error)\n\t\trelease()', generated)

    def test_mutations_change_actual_production_and_name_specific_oracles(self):
        normal, _, _ = R.source()
        for control, label in [('dispatch','bump_starts_once'), ('reservation','different_wall_cannot_queue'), ('position','subtile_motion_cancels'), ('persistence','runtime_import_rejects_busy')]:
            changed, expected, _ = R.source(control)
            self.assertNotEqual(normal, changed)
            self.assertEqual(expected, label)
            self.assertIn(label, Path(__file__).with_name('probe.dm').read_text())

    def test_prepare_only_binds_actual_inputs_and_never_spawns(self):
        with tempfile.TemporaryDirectory() as temp:
            with patch.object(R.subprocess, 'run', side_effect=AssertionError('native forbidden')), patch.object(R.subprocess, 'check_output', return_value=BASE):
                M = R.prepare(Path(temp) / 'probe')
            self.assertEqual(len(M['source_sha256']), 5)
            self.assertEqual(set(M['generated_sha256']), {'support.dm','probe.dm','production.dm','probe.dme','sound/effects/pickaxe.ogg'})
            self.assertEqual(M['generated_sha256']['sound/effects/pickaxe.ogg'], M['resource_sha256']['sound/effects/pickaxe.ogg'])
            self.assertIn('not integrated', M['subtile_3228'])

    def test_ci_selects_new_suite_on_PR_and_retains_diagnostics(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text()
        self.assertIn("contains(fromJSON(needs.changes.outputs.new_tests || '[]'), 'tests/bump_mining')", workflow)
        for control in ('dispatch', 'reservation', 'position', 'persistence'):
            self.assertIn('--negative-control ' + control, workflow)
        runner = Path(__file__).with_name('run.py').read_text()
        self.assertIn(r'\b0 errors,\s*0 warnings', runner)
        self.assertIn("'named negative control escaped'", runner)


if __name__ == '__main__': unittest.main()
