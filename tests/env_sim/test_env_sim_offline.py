"""Offline source and contract checks for the unified env_sim system.

Stdlib-only; runs without BYOND and is registered as the 'env_sim' suite in
scripts/ci_baseline.py.
"""
import importlib.util
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
ENV_SIM_DIR = ROOT / 'code/modules/env_sim'
CORE_ENV_SIM_DIR = ROOT / 'core/core/modules/env_sim'
CORE_ENV_DEFINES_DIR = ROOT / 'core/core/__defines'

EXPECTED_CIV13_ENV_FILES = (
    'code/modules/env_sim/env_airlock.dm',
    'code/modules/env_sim/env_canister.dm',
    'code/modules/env_sim/env_dosimeter.dm',
    'code/modules/env_sim/env_gravity_gen.dm',
    'code/modules/env_sim/env_life_support.dm',
    'code/modules/env_sim/env_mob_exposure.dm',
)

REQUIRED_CORE_HOOK_VIRTUALS = (
    'env_sim_enabled',
    'env_ambient_id_at',
    'env_cell_sealed',
    'env_cell_is_exterior',
    'env_cell_has_floor',
    'env_cell_hull_rating_kpa',
    'env_cell_rad_shield',
    'env_cell_rad_wall_atten',
    'env_atom_breach_pull',
    'env_rad_profile_at',
    'env_gravity_base_at',
    'env_movable_has_traction',
)


def strip_comments_and_strings(text):
    """Strip // and /* */ comments and blank string contents while keeping line breaks."""
    out = []
    i = 0
    n = len(text)
    in_block = False
    quote = None
    while i < n:
        ch = text[i]
        if in_block:
            if ch == '*' and i + 1 < n and text[i + 1] == '/':
                in_block = False
                i += 2
            else:
                if ch == '\n':
                    out.append('\n')
                i += 1
            continue
        if quote:
            if ch == '\\' and i + 1 < n:
                if text[i + 1] == '\n':
                    out.append('\n')
                i += 2
                continue
            if ch == quote:
                quote = None
                out.append(ch)
            elif ch == '\n':
                out.append('\n')
            else:
                out.append(' ')
            i += 1
            continue
        if ch == '/' and i + 1 < n and text[i + 1] == '/':
            while i < n and text[i] != '\n':
                i += 1
            continue
        if ch == '/' and i + 1 < n and text[i + 1] == '*':
            in_block = True
            i += 2
            continue
        if ch in ('"', "'"):
            quote = ch
            out.append(ch)
            i += 1
            continue
        out.append(ch)
        i += 1
    return ''.join(out)


def env_sim_dm_files():
    """Return all Civ13 env_sim .dm files (and core env_sim files when checked out)."""
    files = sorted(ENV_SIM_DIR.glob('*.dm')) if ENV_SIM_DIR.is_dir() else []
    if CORE_ENV_SIM_DIR.is_dir():
        files += sorted(CORE_ENV_SIM_DIR.glob('*.dm'))
    if CORE_ENV_DEFINES_DIR.is_dir():
        files += sorted(CORE_ENV_DEFINES_DIR.glob('env_*.dm'))
    return files


def extract_proc_body(text, signature_regex):
    """Return the indented body of a DM proc matching signature_regex, or None."""
    lines = text.splitlines()
    for idx, line in enumerate(lines):
        if re.match(signature_regex, line):
            body = [line]
            for j in range(idx + 1, len(lines)):
                nxt = lines[j]
                if nxt.strip() and not nxt[0].isspace() and not nxt.startswith('#'):
                    break
                body.append(nxt)
            return '\n'.join(body)
    return None


class EnvSimOfflineTests(unittest.TestCase):
    def test_expected_civ13_env_sim_files_exist(self):
        for rel in EXPECTED_CIV13_ENV_FILES:
            path = ROOT / rel
            self.assertTrue(path.is_file(), f'Missing Civ13 env_sim source file: {rel}')

    def test_map_metadata_opt_in_defaults_disabled(self):
        path = ROOT / 'code/game/objects/map_metadata/_map_metadata.dm'
        text = strip_comments_and_strings(path.read_text(encoding='utf-8', errors='replace'))
        body = extract_proc_body(text, r'^/obj/map_metadata/proc/env_sim_enabled\s*\(')
        self.assertIsNotNone(body, 'Missing /obj/map_metadata/proc/env_sim_enabled()')
        self.assertRegex(body, r'\breturn\s+(?:FALSE|0)\b',
                         'env_sim_enabled() must default to FALSE for non-breaking opt-in')
        for hook in ('env_ambient_profile_at', 'env_rad_profile_at', 'env_gravity_at'):
            self.assertRegex(text, re.compile(r'^/obj/map_metadata/proc/' + re.escape(hook) + r'\s*\(', re.M),
                             f'Missing /obj/map_metadata/proc/{hook}()')

    def test_core_hooks_civ13_covers_all_12_virtuals(self):
        path = ROOT / 'code/datums/core_hooks_civ13.dm'
        text = strip_comments_and_strings(path.read_text(encoding='utf-8', errors='replace'))
        missing = []
        for hook in REQUIRED_CORE_HOOK_VIRTUALS:
            if not re.search(r'^/datum/core_hooks/civ13/' + re.escape(hook) + r'\s*\(', text, re.M):
                missing.append(hook)
        self.assertEqual(missing, [], f'Missing /datum/core_hooks/civ13 env virtuals: {missing}')

    def test_surgical_hooks_wired_cleanly(self):
        compartments = strip_comments_and_strings(
            (ROOT / 'code/modules/compartments/compartments.dm').read_text(encoding='utf-8', errors='replace'))
        barrier_body = extract_proc_body(compartments, r'^/proc/compartment_barrier_changed\s*\(')
        self.assertIsNotNone(barrier_body, 'compartment_barrier_changed proc missing')
        pos_env = barrier_body.find('env_atmos_barrier_changed(')
        pos_comp = barrier_body.find('if (!compartments_enabled())')
        self.assertGreater(pos_env, -1, 'compartment_barrier_changed must call env_atmos_barrier_changed()')
        if pos_comp != -1:
            self.assertLess(pos_env, pos_comp,
                            'env_atmos_barrier_changed() must run before !compartments_enabled() early return')

        exposure = strip_comments_and_strings(
            (ROOT / 'code/modules/space/outside_exposure.dm').read_text(encoding='utf-8', errors='replace'))
        for proc_name in ('env_atmos_temperature_c(', 'env_atmos_exposure_step(', 'env_radiation_exposure_step('):
            self.assertIn(proc_name, exposure, f'outside_exposure.dm must invoke {proc_name}')

        areas = strip_comments_and_strings(
            (ROOT / 'code/game/area/areas.dm').read_text(encoding='utf-8', errors='replace'))
        self.assertRegex(areas, re.compile(r'^\s*var/env_ambient_id\b', re.M), 'areas.dm must define /area/var/env_ambient_id')
        self.assertRegex(areas, re.compile(r'^\s*var/env_gravity\b', re.M), 'areas.dm must define /area/var/env_gravity')
        has_grav_body = extract_proc_body(areas, r'^/proc/has_gravity\s*\(')
        self.assertIsNotNone(has_grav_body, '/proc/has_gravity missing from areas.dm')
        self.assertIn('env_sim_enabled(', has_grav_body,
                      '/proc/has_gravity must guard env_gravity_at() behind env_sim_enabled()')
        self.assertIn('env_gravity_at(', has_grav_body,
                      '/proc/has_gravity must delegate to env_gravity_at() when env_sim is enabled')

    def test_zero_eager_globals_in_env_sim(self):
        eager_list = re.compile(r'^var/(?:global/)?(?:tmp/)?list(?:/\w+)*\s*=\s*list\s*\(', re.M)
        eager_new = re.compile(r'^var/global(?:/\w+)*\s*=\s*new\b', re.M)
        global_list_macro = re.compile(r'GLOBAL_LIST_(?:INIT|EMPTY)\s*\(')
        violations = []
        for path in env_sim_dm_files():
            clean = strip_comments_and_strings(path.read_text(encoding='utf-8', errors='replace'))
            rel = path.relative_to(ROOT).as_posix()
            for lineno, line in enumerate(clean.splitlines(), 1):
                if eager_list.search(line) or eager_new.search(line) or global_list_macro.search(line):
                    violations.append(f'{rel}:{lineno}: {line.strip()}')
        self.assertEqual(violations, [], 'Eager global initializers found in env_sim:\n' + '\n'.join(violations))

    def test_zero_spawn_and_in_world_in_env_sim(self):
        spawn_re = re.compile(r'(?<![\w.])spawn\s*\(')
        in_world_re = re.compile(r'\bin\s+world\b')
        hard_del_re = re.compile(r'(?<![\w.])del\s*\(')
        violations = []
        for path in env_sim_dm_files():
            clean = strip_comments_and_strings(path.read_text(encoding='utf-8', errors='replace'))
            rel = path.relative_to(ROOT).as_posix()
            for lineno, line in enumerate(clean.splitlines(), 1):
                if spawn_re.search(line):
                    violations.append(f'{rel}:{lineno}: spawn() forbidden: {line.strip()}')
                if in_world_re.search(line):
                    violations.append(f'{rel}:{lineno}: "in world" forbidden: {line.strip()}')
                if hard_del_re.search(line):
                    violations.append(f'{rel}:{lineno}: hard del() forbidden: {line.strip()}')
        self.assertEqual(violations, [], 'Forbidden patterns in env_sim:\n' + '\n'.join(violations))

    def test_dme_includes_core_and_alphabetical_env_sim_entries(self):
        dme_text = (ROOT / 'civ13.dme').read_text(encoding='utf-8', errors='replace')
        self.assertIn('// BEGIN_INCLUDE', dme_text)
        self.assertIn('// END_INCLUDE', dme_text)
        above, rest = dme_text.split('// BEGIN_INCLUDE', 1)
        block = rest.split('// END_INCLUDE', 1)[0]

        above_includes = [m.group(1).replace('\\', '/')
                          for m in re.finditer(r'^#include\s+"([^"]+)"', above, re.M)]
        self.assertIn('core/core_env_sim.dme', above_includes,
                      'civ13.dme must include core\\core_env_sim.dme above // BEGIN_INCLUDE')

        block_includes = [m.group(1).replace('\\', '/')
                          for m in re.finditer(r'^#include\s+"([^"]+)"', block, re.M)]
        env_includes = [p for p in block_includes if p.startswith('code/modules/env_sim/')]
        disk_env_files = sorted(p.relative_to(ROOT).as_posix() for p in ENV_SIM_DIR.glob('*.dm'))
        self.assertEqual(env_includes, disk_env_files,
                         'code/modules/env_sim/*.dm entries in civ13.dme must match disk in alphabetical order')
        self.assertEqual(env_includes, sorted(env_includes, key=str.lower),
                         'code/modules/env_sim/*.dm entries in civ13.dme must be strictly alphabetical')

        # Verify the env_sim block sits in alphabetical order among code/modules/ subfolders.
        module_indices = [i for i, p in enumerate(block_includes) if p.startswith('code/modules/env_sim/')]
        self.assertTrue(module_indices, 'No env_sim entries found inside // BEGIN_INCLUDE')
        self.assertEqual(module_indices, list(range(module_indices[0], module_indices[-1] + 1)),
                         'code/modules/env_sim/ entries should be contiguous in civ13.dme')
        first_idx, last_idx = module_indices[0], module_indices[-1]
        if first_idx > 0 and block_includes[first_idx - 1].startswith('code/modules/'):
            self.assertLess(block_includes[first_idx - 1].lower(), block_includes[first_idx].lower(),
                            'env_sim entries out of alphabetical order with preceding code/modules/ entry')
        if last_idx + 1 < len(block_includes) and block_includes[last_idx + 1].startswith('code/modules/'):
            self.assertLess(block_includes[last_idx].lower(), block_includes[last_idx + 1].lower(),
                            'env_sim entries out of alphabetical order with following code/modules/ entry')

    def test_zero_canpass_checkexit_regressions(self):
        decl_re = re.compile(r'^\s*(?:(?:/[A-Za-z0-9_]+)+/)?(?:proc/)?(CanPass|CheckExit)\s*\(')
        parent_re = re.compile(r'^\s*parent_type\s*=')
        hits = []
        for path in env_sim_dm_files():
            clean = strip_comments_and_strings(path.read_text(encoding='utf-8', errors='replace'))
            rel = path.relative_to(ROOT).as_posix()
            for lineno, line in enumerate(clean.splitlines(), 1):
                if decl_re.match(line) or parent_re.match(line):
                    hits.append(f'{rel}:{lineno}: {line.strip()}')
        self.assertEqual(hits, [], 'env_sim must not add CanPass/CheckExit/parent_type overrides:\n' + '\n'.join(hits))

        # Confirm collision_overrides.json inventory remains exact when core/ is initialized.
        manifest_path = ROOT / 'tests/movement_save_chunks/collision_manifest.py'
        overrides_path = ROOT / 'tests/movement_save_chunks/collision_overrides.json'
        if manifest_path.is_file() and overrides_path.is_file() and (ROOT / 'core/core_env_sim.dme').is_file():
            spec = importlib.util.spec_from_file_location('env_sim_collision_manifest', manifest_path)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            expected = json.loads(overrides_path.read_text(encoding='utf-8'))
            self.assertEqual(module.inventory(ROOT), expected,
                             'collision_overrides.json drifted from production collision inventory')

    def test_probe_uses_probe_guard_without_spawn(self):
        probe_path = ROOT / 'tests/env_sim/probe_env_sim.dm'
        self.assertTrue(probe_path.is_file(), 'Missing tests/env_sim/probe_env_sim.dm')
        text = probe_path.read_text(encoding='utf-8', errors='replace')
        self.assertIn('#include "../probe_support/probe_guard.dm"', text)
        for symbol in ('probe_guard_check(', 'probe_guard_fail(', 'probe_guard_finish()', 'probe_guard_verdict('):
            self.assertIn(symbol, text, f'probe_env_sim.dm must use {symbol}')
        clean = strip_comments_and_strings(text)
        self.assertNotRegex(clean, r'(?<![\w.])spawn\s*\(', 'probe_env_sim.dm must not use spawn()')

    def test_ci_baseline_suite_registration(self):
        spec = importlib.util.spec_from_file_location('env_sim_ci_baseline', ROOT / 'scripts/ci_baseline.py')
        ci = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ci)
        self.assertIn('env_sim', ci.SUITES)
        entry = ci.SUITES['env_sim']
        self.assertIn('tests/env_sim/test_env_sim_offline.py', entry['files'])
        self.assertIn('tests/env_sim/', entry['paths'])
        self.assertIn('code/modules/env_sim/', entry['paths'])
        for forbidden in ('code/modules/reagents/Chemistry-Holder.dm', 'code/game/objects/items/stacks/stack.dm'):
            self.assertNotIn(forbidden, entry['paths'])


if __name__ == '__main__':
    unittest.main()
