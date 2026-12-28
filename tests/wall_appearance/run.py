"""Pinned native production-wall appearance and neighbor-work comparison."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
# Compile checks follow the canonical compiler pin.
PINNED_BYOND = __import__('json').loads((__import__('pathlib').Path(__file__).resolve().parents[2] / 'tools/byond/version.json').read_text(encoding='utf-8'))['version']

BASELINE = 'e3c8d02f31f1a23c1320eaec949fb4af56e964f3'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--byond-bin', type=Path, required=True)
parser.add_argument('--output', type=Path, required=True)
parser.add_argument('--negative-control', choices=['smoothing', 'duplicate', 'overlay', 'deferred'])
args = parser.parse_args()
repo = Path(__file__).resolve().parents[2]
path = 'code/game/turfs/wall_icon_exp.dm'
# Frozen copy of the file at BASELINE, so the runner never reads Git history.
baseline = (Path(__file__).with_name('baseline') / (Path(path).name + '.txt')).read_text()
current = (repo / path).read_text()
# Keep the frozen baseline and allow only the documented source changes.
expected = baseline
for old, new in (
    ('\tupdate_material()\n\tcheck_relatives(1,1)\n', '\tif (!newmaterial)\n\t\tinitial_material = null\n\tupdate_material()\n'),
    ('\n//Smoothwall code.', '\n///Smoothwall code.'),
    ('\t\tif (update_self)\n\t\t\tif (can_join_with(T))\n\t\t\t\tjunction |= get_dir(src,T)\n',
     '\t\tif (update_self)\n\t\t\tjunction |= get_dir(src,T)\n'),
    ('/turf/wall/proc/update_material()\n\n\tif (!material)\n\t\treturn\n\n\tif (!material)\n\t\tmaterial = get_material_by_name(DEFAULT_WALL_MATERIAL)\n\tif (material)\n\t\texplosion_resistance = material.explosion_resistance\n\n\tname = "[material.display_name] wall"\n\tdesc = "It seems to be a [material.display_name] wall."\n\n\tset_wall_state("[material.icon_base]0")\n\n\n\tif (material.opacity > 0.5 && !opacity)\n\t\tset_light(1)\n\telse if (material.opacity < 0.5 && opacity)\n\t\tset_light(0)\n',
     '/turf/wall/proc/update_material()\n\n\tvar/material/M = effective_material()\n\tif (!M)\n\t\treturn\n\n\tif (explosion_resistance != M.explosion_resistance)\n\t\texplosion_resistance = M.explosion_resistance\n\n\tvar/want_name = "[M.display_name] wall"\n\tif (name != want_name)\n\t\tname = want_name\n\tvar/want_desc = "It seems to be a [M.display_name] wall."\n\tif (desc != want_desc)\n\t\tdesc = want_desc\n\n\tset_wall_state("[M.icon_base]0")\n\n\tif (M.opacity > 0.5 && !opacity)\n\t\tset_light(1)\n\telse if (M.opacity < 0.5 && opacity)\n\t\tset_light(0)\n'),
    ('/turf/wall/proc/set_wall_state(var/new_state)\n\n\tif (!material)\n\t\treturn\n\n\tif (new_state)\n\t\tlast_state = new_state\n\telse if (last_state)\n\t\tnew_state = last_state\n\telse\n\t\treturn\n\n\toverlays.Cut()\n\tdamage_overlay = FALSE\n\n\tif (!wall_cache["[new_state]-[material.icon_colour]"])\n\t\tvar/image/I = image(icon=\'icons/turf/wall_masks.dmi\',icon_state="[new_state]")\n\t\tif (material.icon_colour)\n\t\t\tI.color = material.icon_colour\n\t\twall_cache["[new_state]-[material.icon_colour]"] = I\n\toverlays |= wall_cache["[new_state]-[material.icon_colour]"]\n',
     '/turf/wall/proc/set_wall_state(var/new_state)\n\n\tvar/material/M = effective_material()\n\tif (!M)\n\t\treturn\n\n\tif (!new_state)\n\t\tnew_state = last_state || icon_state\n\tif (!new_state)\n\t\treturn\n\n\t// Untinted walls on wall_masks.dmi draw directly via icon_state with zero overlays allocation.\n\tif (!M.icon_colour && icon == \'icons/turf/wall_masks.dmi\')\n\t\tif (overlays.len)\n\t\t\toverlays.Cut()\n\t\tif (damage_overlay != FALSE)\n\t\t\tdamage_overlay = FALSE\n\t\tif (icon_state != new_state)\n\t\t\ticon_state = new_state\n\t\treturn\n\n\tlast_state = new_state\n\tif (icon_state && icon_state != "blank")\n\t\ticon_state = "blank"\n\toverlays.Cut()\n\tdamage_overlay = FALSE\n\n\tvar/ckey = "[new_state]-[M.icon_colour]"\n\tvar/image/I = wall_cache[ckey]\n\tif (!I)\n\t\tI = image(icon=\'icons/turf/wall_masks.dmi\',icon_state="[new_state]")\n\t\tif (M.icon_colour)\n\t\t\tI.color = M.icon_colour\n\t\twall_cache[ckey] = I\n\toverlays |= I\n'),
    ('/turf/wall/update_icon()\n\tif (!material)\n\t\treturn\n\n\tif (!damage_overlays.len || !damage_overlays[1]) //list hasn\'t been populated\n\t\tgenerate_overlays()\n\n\tif (density)\n\t\tcheck_relatives(1,1)\n\telse\n\t\tset_wall_state("[material.icon_base]fwall_open")\n\n\tif (damage == FALSE)\n\t\tif (damage_overlay != FALSE)\n\t\t\toverlays -= damage_overlays[damage_overlay]\n\t\tdamage_overlay = FALSE\n\telse if (density)\n\t\tvar/integrity = material.integrity\n',
     '/turf/wall/update_icon()\n\tvar/material/M = effective_material()\n\tif (!M)\n\t\treturn\n\n\tif (!damage_overlays.len || !damage_overlays[1]) //list hasn\'t been populated\n\t\tgenerate_overlays()\n\n\tif (density)\n\t\tcheck_relatives(1,1)\n\telse\n\t\tset_wall_state("[M.icon_base]fwall_open")\n\n\tif (damage == FALSE)\n\t\tif (damage_overlay != FALSE)\n\t\t\toverlays -= damage_overlays[damage_overlay]\n\t\t\tdamage_overlay = FALSE\n\telse if (density)\n\t\tvar/integrity = M.integrity\n'),
    ('/turf/wall/check_relatives(var/update_self = FALSE, var/update_others = FALSE)\n\tif (!material)\n\t\treturn\n\tvar/junction\n\tif (update_self)\n\t\tjunction = FALSE\n\tfor (var/checkdir in cardinal)\n\t\tvar/turf/wall/T = get_step(src, checkdir)\n\t\tif (!istype(T) || !T.material)\n\t\t\tcontinue\n\t\tif (!can_join_with(T))\n\t\t\tcontinue\n\t\tif (update_self)\n\t\t\tjunction |= get_dir(src,T)\n\t\tif (update_others)\n\t\t\tT.check_relatives(1,0)\n\tif (!isnull(junction))\n\t\tset_wall_state("[material.icon_base][junction]")\n',
     '/turf/wall/check_relatives(var/update_self = FALSE, var/update_others = FALSE)\n\tvar/material/M = effective_material()\n\tif (!M)\n\t\treturn\n\tvar/junction\n\tif (update_self)\n\t\tjunction = FALSE\n\tfor (var/checkdir in cardinal)\n\t\tvar/turf/wall/T = get_step(src, checkdir)\n\t\tif (!istype(T) || !T.effective_material())\n\t\t\tcontinue\n\t\tif (!can_join_with(T))\n\t\t\tcontinue\n\t\tif (update_self)\n\t\t\tjunction |= get_dir(src,T)\n\t\tif (update_others)\n\t\t\tT.check_relatives(1,0)\n\tif (!isnull(junction))\n\t\tset_wall_state("[M.icon_base][junction]")\n'),
    ('/turf/wall/check_relatives(var/update_self = FALSE, var/update_others = FALSE)\n',
     '/turf/wall/check_relatives(var/update_self = FALSE, var/update_others = FALSE)\n\tif (wall_joins_deferred)\n\t\tLAZYSET(wall_joins_waiting, src, TRUE)\n\t\treturn\n'),
):
    assert expected.count(old) == 1
    expected = expected.replace(old, new)
# DM doc comments (whole /// lines) are text only and never count as drift.
def undocumented(text):
    return re.sub(r'^///[^\n]*\n', '', text, flags=re.M)
assert undocumented(current) == undocumented(expected), 'Unexpected production drift'
candidate = current
if args.negative_control == 'duplicate':
    needle = '\tupdate_material()\n\n/turf/wall/update_icon()\n'
    assert candidate.count(needle) == 1
    candidate = candidate.replace(needle, '\tupdate_material()\n\tcheck_relatives(1,1)\n\n/turf/wall/update_icon()\n')
elif args.negative_control == 'smoothing':
    needle = '\tupdate_icon()\n\tcheck_relatives(1,1)\n'
    assert candidate.count(needle) == 1
    candidate = candidate.replace(needle, '\tupdate_icon()\n')
elif args.negative_control == 'overlay':
    needle = '\t\t\t\toverlays += line_ov\n'
    assert candidate.count(needle) == 1
    candidate = candidate.replace(needle, '\t\t\t\tvar/list/reordered = list(line_ov)\n\t\t\t\treordered += overlays\n\t\t\t\toverlays = reordered\n')

def variant(text, name):
    text = re.sub(r'/turf/wall(?=[/\s)]|$)', '/turf/wall/' + name, text)
    text = text.replace('\tvar/junction\n', '\tprobe_checks++\n\tvar/junction\n')
    text = re.sub(r'^(\t+)overlays\.Cut\(\)$', r'\1probe_rebuilds++\n\1overlays.Cut()', text, flags=re.M)
    return text

types = (repo / 'code/game/turfs/wall_types.dm').read_text()
abashiri = re.search(r'^/turf/wall/abashiri/update_icon\(\)\n[\s\S]*?(?=^/turf/wall/abashiri/New)', types, re.M).group()
old_stone = re.search(r'^/turf/wall/old_stone/update_icon\(\)\n\treturn\n', types, re.M).group()
walls = (repo / 'code/game/turfs/walls.dm').read_text()
constructor = re.search(r'^/turf/wall/New\([\s\S]*?(?=^/turf/wall/Destroy)', walls, re.M).group()
abashiri_new = re.search(r'^/turf/wall/abashiri/New\(\)\n[\s\S]*?(?=^/turf/wall/abashiri/Destroy)', types, re.M).group()
old_new = re.search(r'^/turf/wall/old_stone/New\(\)\n\treturn\n', types, re.M).group()
source = ''.join(variant(body + abashiri + old_stone + constructor + abashiri_new + old_new, name) for name, body in [('baseline', baseline), ('candidate', candidate)])
# Joining once after the map is placed (release_wall_joins), against joining as each wall is placed.
release = re.search(r'^/proc/release_wall_joins\(\)\n(?:\t[^\n]*\n)+', walls, re.M).group()
if args.negative_control == 'deferred':
    needle = 'if (istype(T) && !waiting[T] && W.can_join_with(T))'
    assert release.count(needle) == 1
    release = release.replace(needle, 'if (istype(T) && !W)')
source += variant(release, 'candidate')
building_levels = (repo / 'code/game/objects/building_levels.dm').read_text()
source += re.search(r'^/proc/building_recheck_storeys_above\([^\n]*\)\n(?:\t[^\n]*\n|\n)+', building_levels, re.M).group()
probe = Path(__file__).with_name('probe.dm').read_text()
head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=repo, text=True).strip()
if args.output.exists():
    parser.error('Evidence output must be fresh')
args.output.parent.mkdir(parents=True, exist_ok=True)
logs = args.output.with_suffix('.logs')
logs.mkdir(exist_ok=False)
flags = subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0
with tempfile.TemporaryDirectory(prefix='civ13-wall-appearance-') as temp:
    root = Path(temp)
    (root / 'icons/turf').mkdir(parents=True)
    for asset in ('wall_masks.dmi', 'walls.dmi'):
        shutil.copyfile(repo / 'icons/turf' / asset, root / 'icons/turf' / asset)
    support = ['code/predefines.dm', 'tests/world_save/stubs.dm', 'code/modules/multiz/world_z_budget.dm', 'code/modules/persistence/functions.dm', 'code/modules/persistence/debug_lossy.dm', 'code/modules/persistence/player_reclaim.dm', 'code/modules/persistence/saving.dm', 'code/modules/persistence/loading.dm', 'tests/world_save/stream_stubs.dm', 'code/modules/persistence/stream/save_stream.dm']
    for i, support_path in enumerate(support):
        shutil.copyfile(repo / support_path, root / f'support-{i}.dm')
    (root / 'probe.dm').write_text(probe)
    (root / 'production.dm').write_text(source)
    includes = '#define TRUE 1\n#define FALSE 0\n#define TICK_CHECK fixture_tick_check()\n#define TICK_LIMIT_TO_RUN 100\n#define EXCEPTION(message) new /exception(message)\n'
    includes += ''.join(f'#include "support-{i}.dm"\n' for i in range(len(support)))
    # Collaborators the wall constructor/Del gained later: the bulk-placement flag
    # (off, as in ordinary play), and roofs, loft storeys and lighting overlays, of
    # which this fixture builds none.
    (root / 'adapters.dm').write_text('#define LAZYSET(L, A, I) if(!L) { L = list(); } L[A] = I;\nvar/global/wall_joins_deferred = FALSE\nvar/global/list/wall_joins_waiting = null\nvar/global/wall_bulk_placement = FALSE\nvar/global/ground_placing = FALSE\n'
                                      '/turf/proc/turf_base_new()\n\treturn\n'
                                      '/turf/wall/var/initial_material = DEFAULT_WALL_MATERIAL\n'
                                      '/turf/wall/proc/effective_material()\n\treturn material ? material : (initial_material ? get_material_by_name(initial_material) : null)\n'
                                      '/obj/roof/proc/collapse_check()\n\treturn\n'
                                      '/proc/storey_recheck_around(turf/T, radius = 3, storey = 0)\n\treturn 0\n'
                                      '/atom/movable/lighting_overlay/proc/queue_update()\n\treturn\n')
    (root / 'probe.dme').write_text(includes + '#include "adapters.dm"\n#include "probe.dm"\n#include "production.dm"\n')
    compiler = args.byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
    daemon = args.byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    build = subprocess.run([str(compiler), '-max_errors', '0', 'probe.dme'], cwd=root, capture_output=True, text=True, timeout=60, creationflags=flags)
    build_log = build.stdout + build.stderr
    (logs / 'compile.log').write_text(build_log)
    if build.returncode or PINNED_BYOND not in build_log or '0 errors, 0 warnings' not in build_log:
        raise SystemExit(build_log)
    run = subprocess.run([str(daemon), 'probe.dmb', '-invisible', '-close', '-trusted', '-log', 'runtime.log'], cwd=root, capture_output=True, timeout=60, creationflags=flags)
    runtime_log = (root / 'runtime.log').read_text(errors='replace') + (run.stdout + run.stderr).decode(errors='replace')
    (logs / 'runtime.log').write_text(runtime_log)
    if run.returncode or re.search(r'runtime error|Bad ref|Bad loc|Cannot read null|Cannot execute null', runtime_log, re.I):
        raise SystemExit(runtime_log)
    result = json.loads((root / 'result.json').read_text())
    result.update(head_sha=head, baseline_sha=BASELINE, source_sha256=hashlib.sha256(current.encode()).hexdigest(), compiled_sha256=hashlib.sha256(source.encode()).hexdigest(), probe_sha256=hashlib.sha256(probe.encode()).hexdigest(), byond=PINNED_BYOND, platform=os.name, dimensions=[32,32,1], negative_control=args.negative_control, support_sha256={p: hashlib.sha256((repo / p).read_bytes()).hexdigest() for p in support}, resource_sha256={p: hashlib.sha256((repo / 'icons/turf' / p).read_bytes()).hexdigest() for p in ('wall_masks.dmi','walls.dmi')})
    args.output.write_text(json.dumps(result, indent=2))
    (logs / 'dirty.patch').write_bytes(subprocess.check_output(['git', 'diff', 'HEAD'], cwd=repo))
    assert result['scenes'] == 1536 and result['comparisons'] == 4608, 'Incomplete fixture'
    assert result['deferred_walls'] > 400, 'Incomplete deferred placement'
    if args.negative_control == 'deferred':
        assert result['deferred_failures'] > 0, 'Deferred control escaped detection'
    else:
        assert result['deferred_failures'] == 0, 'Walls joined after placement differ'
    if args.negative_control in ('smoothing', 'duplicate', 'overlay'):
        assert result['appearance_failures'] + result['count_failures'] > 0, 'Control escaped detection'
        if args.negative_control in ('smoothing','overlay'):
            assert result['appearance_failures'] > 0, 'Visual control escaped appearance comparison'
        if args.negative_control == 'duplicate':
            assert result['appearance_failures'] == 0 and result['count_failures'] > 0
    else:
        assert result['appearance_failures'] == result['count_failures'] == 0, 'Comparison failed'
    assert result['save_comparisons'] == 4, 'Incomplete native save/load work'
    if not args.negative_control:
        assert result['save_failures'] == 0, 'Save parity failed'
    print(json.dumps({k: v for k, v in result.items() if k != 'failure_samples'}))
