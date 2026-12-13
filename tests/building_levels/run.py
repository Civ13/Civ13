"""Production-path building regressions with fixture startup.

Probes close the native port in world.New(); this is not OS network isolation.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[2]
PINNED = json.loads((ROOT / 'tools/byond/version.json').read_text(encoding='utf-8'))['version']
CORE = 'code/game/objects/building_levels.dm'
STANDING = 'code/modules/multiz/standing_building_level.dm'
# Mutations of the standing level source, run with --standing.
STANDING_CONTROLS = {
    'standing-import': ('\tif (persistence_startup_recovery_status)\n\t\treturn FALSE\n', '', 'FAIL: startup import pending: wait'),
}
# Mutations of the underground source, run with --cave or --cave-first.
CAVE = 'code/modules/multiz/dug_underground.dm'
COLUMN_RULE = '\t\tif (z != practice_room_z && !(z in caves) && !underground_retired_level(z))\n'
CAVE_CONTROLS = {
    'cave-step-over': (COLUMN_RULE, '\t\tif (z != practice_room_z && !underground_retired_level(z))\n',
                       'FAIL: the open air lies over the surface'),
    'cave-retired-column': (COLUMN_RULE, '\t\tif (z != practice_room_z && !(z in caves))\n',
                            'FAIL: the retired cave is out of the column'),
    'cave-roof-count': ('\treturn base_z + underground_added_count()\n', '\treturn base_z\n', 'FAIL: storey 10 is within the roof limit'),
}
CONTROLS = {
    'lighting-gravity': ('\t// Lighting renderers belong to their turf; they are not falling cargo.\n\tif (istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright))\n\t\treturn\n', '', 'FAIL: lighting renderer stays on upper level'),
    'removal': ('\t\tqdel(C)', '\t\treturn', 'FAIL: roof removal removes floor'),
    'foundation': ('var/cap = min(tier, under[2])', 'var/cap = tier', 'FAIL: strong upper pillar cannot bypass weaker foundation'),
    'persistence': ('"building_pair_id", "building_floor_z", "health"', '"building_floor_z", "health"', 'FAIL: disk restored slab links'),
    'pair': ('R.building_pair_id = id', 'R.building_pair_id = null', 'FAIL: pair resolves both faces'),
    'unfounded': ('return building_assume_founded || building_founded(A) ? BUILDING_GROUND_STRENGTH : BUILDING_UNFOUNDED_STOREYS', 'return BUILDING_GROUND_STRENGTH', 'FAIL: soft ground carries two storeys'),
    'span': ('(h < 2 && sides.len)', 'sides.len', 'FAIL: one distant pillar cannot hold an upper storey'),
    'column': ('if (!building_column_carries(A, h))', 'if (FALSE)', 'FAIL: upper support needs a support beneath it'),
    'support': ('\t\tif (h > cap)\n\t\t\tcontinue\n', '', 'FAIL: wood height limit'),
}



def source_for(control, allocation_interleave=False):
    source = (ROOT / CORE).read_text(encoding='utf-8')
    if control:
        old, new, _ = CONTROLS[control]
        if source.count(old) != 1:
            raise RuntimeError('Mutation target missing or ambiguous')
        source = source.replace(old, new, 1)
    if allocation_interleave:
        marker = '\t\tworld.maxz = target_z\n'
        if source.count(marker) != 1:
            raise RuntimeError('Allocation scheduling marker changed')
        # Diagnostic scheduling adapter only: allow the real deferred dirt
        # lighting constructor to run before real raw sky replacement.
        source = source.replace(marker, marker + '\t\tsleep(6)\n', 1)
    return source


def standing_source_for(control):
    source = (ROOT / STANDING).read_text(encoding='utf-8')
    if control:
        old, new, _ = STANDING_CONTROLS[control]
        if source.count(old) != 1:
            raise RuntimeError('Standing mutation target missing or ambiguous')
        source = source.replace(old, new, 1)
    return source


def cave_source_for(control):
    source = (ROOT / CAVE).read_text(encoding='utf-8')
    if control:
        old, new, _ = CAVE_CONTROLS[control]
        if source.count(old) != 1:
            raise RuntimeError('Cave mutation target missing or ambiguous')
        source = source.replace(old, new, 1)
    return source


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument('--byond-bin', type=Path)
    parser.add_argument('--output', type=Path)
    parser.add_argument('--negative-control', choices=[*CONTROLS, *STANDING_CONTROLS, *CAVE_CONTROLS])
    parser.add_argument('--source-check', action='store_true')
    parser.add_argument('--lighting-gravity', action='store_true',
                        help='Actual lighting startup and renderer/item/mob sky entry; no client rendering')
    parser.add_argument('--lighting-roof', action='store_true',
                        help='Actual first-roof allocation, distant ground and torch lifecycle')
    parser.add_argument('--standing', action='store_true',
                        help='Standing building level: added only after the startup import settles')
    parser.add_argument('--allocation-interleave', action='store_true',
                        help='Diagnostic six-tick pause after native expansion; not unadapted timing')
    parser.add_argument('--cave', action='store_true',
                        help='Underground floors beside building levels, standing level first')
    parser.add_argument('--cave-first', action='store_true',
                        help='Underground floors beside building levels, second floor dug first')
    args = parser.parse_args()
    cave = args.cave or args.cave_first
    if cave and (args.cave and args.cave_first or args.standing or args.lighting_gravity or args.lighting_roof
                 or args.allocation_interleave or args.negative_control not in (None, *CAVE_CONTROLS)):
        parser.error('--cave and --cave-first run on their own, with cave controls only')
    if args.negative_control in CAVE_CONTROLS and not cave:
        parser.error('Cave controls run only with --cave or --cave-first')
    if args.negative_control == 'cave-step-over' and args.cave_first:
        # The control is checked with the added floor between two open-air levels.
        parser.error('cave-step-over needs the added floor between two open-air levels: use --cave')
    if args.lighting_gravity and args.lighting_roof:
        parser.error('Choose one focused lighting probe')
    if args.standing and (args.lighting_gravity or args.lighting_roof or args.allocation_interleave):
        parser.error('--standing runs on its own')
    if not cave and (args.negative_control in STANDING_CONTROLS) != bool(args.standing and args.negative_control):
        parser.error('Standing controls run only with --standing')
    if args.allocation_interleave and not args.lighting_roof:
        parser.error('--allocation-interleave requires --lighting-roof')
    if args.negative_control == 'lighting-gravity' and not (args.lighting_gravity or args.lighting_roof):
        parser.error('lighting-gravity control requires a focused lighting probe')
    if (args.lighting_gravity or args.lighting_roof) and args.negative_control not in (None, 'lighting-gravity'):
        parser.error('Use only lighting-gravity control with this probe')
    if args.lighting_roof and args.negative_control and not args.allocation_interleave:
        parser.error('Roof negative control requires explicit diagnostic --allocation-interleave')
    probe = ('tests/building_levels/cave_probe.dm' if cave else
             'tests/building_levels/standing_probe.dm' if args.standing else
             'tests/building_levels/lighting_gravity_probe.dm' if args.lighting_gravity else
             'tests/building_levels/lighting_roof_probe.dm' if args.lighting_roof else
             'tests/building_levels/probe.dm')
    if args.source_check:
        for control in (None, *CONTROLS):
            source_for(control)
        for control in CAVE_CONTROLS:
            cave_source_for(control)
        for control in STANDING_CONTROLS:
            standing_source_for(control)
            if args.lighting_roof:
                source_for(control, True)
        print('PASS: source and unique mutation targets; no compiler/runtime launched')
        return
    if not args.byond_bin or not args.output:
        parser.error('--byond-bin and --output are required for native verification')
    args.output.mkdir(parents=True, exist_ok=True)
    if any(args.output.iterdir()):
        parser.error('Preserve existing evidence; use an empty output directory')
    binary = args.byond_bin.resolve()
    compiler = binary / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
    daemon = binary / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    flags = subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0
    prefix = '.building_probe_' + uuid.uuid4().hex
    generated = [ROOT / (prefix + suffix) for suffix in
                 ('.dme', '_world.dm', '_globals.dm', '_building.dm', '.dmb', '.rsc', '_standing.dm', '_cave.dm')]
    commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    paths = [CORE, STANDING, CAVE, 'civ13.dme', 'tests/new_z_budget/fixture_admission.dm', 'code/modules/multiz/world_z_budget.dm', 'code/game/objects/roof_stuff.dm',
             'code/game/objects/covers.dm', 'code/game/objects/covers_types/cover_walltypes.dm',
             'code/game/objects/items/stacks/stack.dm', 'code/game/turfs/floor_attackby.dm',
             'code/game/turfs/flooring/flooring_premade.dm',
             'code/modules/persistence/saving.dm', 'code/modules/persistence/loading.dm',
             'code/modules/persistence/functions.dm',
             probe, 'tests/building_levels/run.py',
             'code/modules/lighting/lighting_system.dm', 'code/modules/lighting/lighting_turf.dm',
             'code/modules/lighting/lighting_overlay.dm', 'code/modules/lighting/lighting_corner.dm',
             'code/game/turfs/turf.dm', 'code/game/atoms_movable.dm']
    metadata = {'head_sha': commit, 'control': args.negative_control, 'probe': probe,
                'allocation_pause_ticks': 6 if args.allocation_interleave else 0,
                'source_sha256': {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in paths}}
    (args.output / 'metadata.json').write_text(json.dumps(metadata, indent=2), encoding='utf-8')
    (args.output / 'tested.patch').write_bytes(subprocess.check_output(['git', 'diff', 'HEAD'], cwd=ROOT))
    try:
        world = (ROOT / 'code/world.dm').read_text(encoding='utf-8')
        start = world.index('/world/New()')
        parent = world.index('\n\t..()', start)
        world = world[:parent] + world[parent:].replace('\n\t..()', '', 1)
        world = world.replace('/world/New()', '/world/proc/unused_building_startup()', 1)
        marker = '/datum/global_init/New()\n'
        if world.count(marker) != 1:
            raise RuntimeError('World isolation marker changed')
        generated[1].write_text(world.replace(marker, marker + '\treturn\n', 1), encoding='utf-8')
        globals_source = (ROOT / 'code/controllers/mc/globals.dm').read_text(encoding='utf-8')
        marker = '/datum/controller/global_vars/New()\n'
        if globals_source.count(marker) != 1:
            raise RuntimeError('Controller isolation marker changed')
        generated[2].write_text(globals_source.replace(marker, marker + '\treturn\n', 1), encoding='utf-8')
        standing_control = args.negative_control if args.negative_control in STANDING_CONTROLS else None
        cave_control = args.negative_control if args.negative_control in CAVE_CONTROLS else None
        generated[3].write_text(source_for(None if standing_control or cave_control else args.negative_control, args.allocation_interleave), encoding='utf-8')
        generated[7].write_text(cave_source_for(cave_control), encoding='utf-8')
        generated[6].write_text(standing_source_for(standing_control), encoding='utf-8')
        source = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        source = source.replace('code\\world.dm', generated[1].name)
        source = source.replace('code\\controllers\\mc\\globals.dm', generated[2].name)
        include = '#include "code\\game\\objects\\building_levels.dm"'
        if include in source:
            source = source.replace(include, '#include "' + generated[3].name + '"')
        else:
            source += '\n#include "' + generated[3].name + '"\n'
        standing_include = '#include "code\\modules\\multiz\\standing_building_level.dm"'
        if source.count(standing_include) != 1:
            raise RuntimeError('Standing level include changed')
        source = source.replace(standing_include, '#include "' + generated[6].name + '"')
        cave_include = '#include "code\\modules\\multiz\\dug_underground.dm"'
        if source.count(cave_include) != 1:
            raise RuntimeError('Dug cave include changed')
        source = source.replace(cave_include, '#include "' + generated[7].name + '"')
        source = re.sub(r'^#include ".*\.dmm".*$', '', source, flags=re.M)
        order = '#define CAVE_PROBE_CAVE_FIRST\n' if args.cave_first else ''
        generated[0].write_text(source + '\n#include "tests/new_z_budget/fixture_admission.dm"\n' + order + '#include "' + probe + '"\n', encoding='utf-8')
        build = subprocess.run([str(compiler), '-max_errors', '0', str(generated[0])],
                               cwd=ROOT, capture_output=True, text=True, timeout=180, creationflags=flags)
        output = build.stdout + build.stderr
        (args.output / 'compile.log').write_text(output, encoding='utf-8')
        if build.returncode or 'DM compiler version ' + PINNED not in output or '0 errors, 0 warnings' not in output:
            raise RuntimeError('Pinned compile failed: ' + output[-4000:])
        with tempfile.TemporaryDirectory(prefix='civ13-building-runtime-') as temporary:
            work = Path(temporary)
            for path in generated[4:6]:
                shutil.copy2(path, work / path.name)
            shutil.copytree(ROOT / 'config/names', work / 'config/names')
            (work / 'config/crafting').mkdir(parents=True)
            shutil.copy2(ROOT / 'config/crafting/material_recipes_global.txt', work / 'config/crafting/material_recipes_global.txt')
            result = subprocess.run([str(daemon), str(work / generated[4].name),
                                     *(['-invisible', '-close'] if os.name == 'nt' else []),
                                     '-trusted', '-log', 'runtime.log'], cwd=work,
                                    capture_output=True, text=True, timeout=90, creationflags=flags)
            diagnostics = result.stdout + result.stderr
            for filename in ('runtime.log', 'errors.txt', 'result.txt', 'fixture.json', 'fixture.jsonl'):
                path = work / filename
                if path.exists():
                    shutil.copy2(path, args.output / filename)
                    if filename in ('runtime.log', 'errors.txt'):
                        diagnostics += path.read_text(encoding='utf-8', errors='replace')
            (args.output / 'daemon.log').write_text(result.stdout + result.stderr, encoding='utf-8')
            actual = (work / 'result.txt').read_text(encoding='utf-8').strip() if (work / 'result.txt').exists() else ''
            controls = {**CONTROLS, **STANDING_CONTROLS, **CAVE_CONTROLS}
            expected = controls[args.negative_control][2] if args.negative_control else ('PASS: cave with building levels' if cave else 'PASS: standing building level' if args.standing else 'PASS: lighting gravity' if args.lighting_gravity else 'PASS: first roof lighting' if args.lighting_roof else 'PASS: linked building levels')
            if args.lighting_roof and args.negative_control:
                expected = 'FAIL: distant unroofed tile keeps one lighting overlay'
            if result.returncode or actual != expected or any(marker in diagnostics.lower() for marker in ('runtime error:', 'bug:', '## error:')):
                raise RuntimeError(f'Expected {expected!r}, got {actual!r}; diagnostics: {diagnostics[-2500:]}')
            print(('PASS expected mutation: ' if args.negative_control else '') + actual)
    finally:
        for path in generated:
            path.unlink(missing_ok=True)


if __name__ == '__main__':
    main()
