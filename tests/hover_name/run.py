"""Exercise production hover callbacks and widget with an injected client boundary."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--byond-bin', type=Path, required=True)
parser.add_argument('--negative-control', choices=['identity', 'exit', 'stale', 'parent', 'storage-viewer', 'storage-origin', 'hud-tile'])
parser.add_argument('--compile-only', action='store_true')
args = parser.parse_args()
repo = Path(__file__).resolve().parents[2]
pinned_version = json.loads((repo / 'tools/byond/version.json').read_text())['version']

def proc(path, declaration):
    text = (repo / path).read_text(encoding='utf-8')
    match = re.search('^' + re.escape(declaration) + r'[^\n]*\n(?:\t[^\n]*\n|\n)*', text, re.M)
    if not match:
        raise RuntimeError('Missing production declaration: ' + declaration)
    return match.group()

widget = (repo / 'code/_onclick/hud/hover_name.dm').read_text()
storage_helper = proc('code/modules/visibility/los_context.dm', '/proc/los_storage_hover_visible(')
events = ''.join(proc('code/modules/client/client_procs.dm', name) for name in [
    '/client/MouseEntered(', '/client/MouseMove(', '/client/MouseDrag(', '/client/proc/UpdateMouseScreenLoc('])
events += proc('code/modules/free_view/hills.dm', '/client/proc/pointed_on_hill(')
viewsize = proc('code/_onclick/hud/hud_layout.dm', '/proc/hud_mouse_pixels(') + proc('code/_helpers/view.dm', '/proc/getviewsize(')
identity = proc('code/game/mob/living/carbon/human/human.dm', '/mob/living/human/proc/get_visible_name(')
weakref = (repo / 'core/core/datums/weakref.dm').read_text()
runtime = ''.join(proc('code/modules/persistence/functions.dm', name) for name in (
    '/datum/proc/persistence_runtime_var(',
    'var/global/list/persistence_builtin_tmp_vars =',
    '/proc/persistence_builtin_tmp_vars_table(',
    '/proc/persistence_declared_tmp(',
    'var/global/list/persistence_type_var_names =',
    '/proc/persistence_type_vars(',
))

def mutate(old, new):
    global widget
    assert widget.count(old) == 1, ('Mutation drift', old)
    widget = widget.replace(old, new)

if args.negative_control == 'identity':
    mutate('label = H.get_visible_name()', 'label = H.real_name')
elif args.negative_control == 'exit':
    mutate('label && label.hover_origin?.resolve() == object', 'label')
elif args.negative_control == 'stale':
    # Keep origin referenced: the pinned compiler's unused_var warning would otherwise fail the build, not the assertion.
    mutate('if (!origin || pointer_target(origin) != target || (hover_inventory && !inventory_target_current(target)) || !target_visible(target))\n\t\tclear_target()', 'if (!origin || !target)\n\t\tclear_target()')
elif args.negative_control == 'parent':
    mutate('|| ..()', '|| FALSE')
elif args.negative_control == 'storage-viewer':
    old = '!(user in S.is_seeing)'
    assert storage_helper.count(old) == 1
    storage_helper = storage_helper.replace(old, 'FALSE', 1)
elif args.negative_control == 'storage-origin':
    mutate('if (hover_storage.resolve() != I.loc)', 'if (FALSE)')
elif args.negative_control == 'hud-tile':
    mutate('if (!(tile in C.screen) || !tile.screen_loc', 'if (!tile.screen_loc')

# The unavailable network-client and LOS-read boundaries are adapted. Event,
# widget and storage-admission decisions, native locations and weakrefs are DM.
pile_source = (repo / 'code/game/objects/items/item_piles.dm').read_text()
pile_menu = pile_source[pile_source.index('/proc/item_pile_other_overrides('):pile_source.index('/// Returns the list of items H can choose')]
production = widget + pile_menu + storage_helper + events + viewsize + identity + weakref + runtime
production = production.replace('/client/', '/datum/hover_client/')
production = production.replace('var/client/C', 'var/datum/hover_client/C').replace('(client/C,', '(datum/hover_client/C,')
production = production.replace('parentmob.client', 'parentmob.hover_client')
production = production.replace('user.client', 'user.hover_client')

# Keep attachment, life dispatch and both persistence entry guards connected to
# production paths. These are wiring assertions, separate from the runtime cases.
hud = (repo / 'code/game/mob/living/carbon/human/human_hud.dm').read_text()
assert 'H.HUDneed["hover name"] = hover_label' in hud
assert 'H.HUDprocess += hover_label' in hud
life = (repo / 'code/game/mob/living/carbon/human/human_life.dm').read_text()
assert re.search(r'for \(var/obj/screen/H in HUDprocess\)\n(?:[^\n]*\n)?\s+H.process\(\)', life)
assert 'client?.clear_hover_name()' in (repo / 'code/game/mob/logout.dm').read_text()
assert 'clear_hover_name()' in proc('code/modules/client/client_procs.dm', '/client/Del(')
for path, guard in [('saving.dm', 'A.persistence_runtime_var(v)'), ('loading.dm', 'persistence_runtime_field(object, v)')]:
    assert guard in (repo / 'code/modules/persistence' / path).read_text()

flags = subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0
with tempfile.TemporaryDirectory(prefix='civ13-hover-name-') as temp:
    root = Path(temp)
    (root / 'production.dm').write_text(production)
    # The panel rectangles scale the production white icon state.
    (root / 'icons/effects').mkdir(parents=True)
    (root / 'icons/effects/effects.dmi').write_bytes((repo / 'icons/effects/effects.dmi').read_bytes())
    fixture = '\n'.join(Path(__file__).with_name(name).read_text() for name in (
        'fixture.dm', 'own_body_probe.dm', 'pointer_sample_probe.dm',
    ))
    (root / 'fixture.dm').write_text(fixture)
    (root / 'probe.dme').write_text('#include "fixture.dm"\n#include "production.dm"\n')
    compiler = args.byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
    daemon = args.byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    build = subprocess.run([str(compiler), 'probe.dme'], cwd=root, capture_output=True, text=True, timeout=30, creationflags=flags)
    print(build.stdout, build.stderr)
    if build.returncode or f'DM compiler version {pinned_version}' not in build.stdout or '0 errors, 0 warnings' not in build.stdout:
        raise RuntimeError('Pinned fixture compilation failed')
    if args.compile_only:
        print('PASS compile only; runtime not run')
        raise SystemExit(0)
    try:
        run = subprocess.run([str(daemon), 'probe.dmb', '-invisible', '-trusted', '-log', 'runtime.log'], cwd=root, capture_output=True, text=True, timeout=20, creationflags=flags)
    except subprocess.TimeoutExpired:
        print((root / 'runtime.log').read_text(errors='replace'))
        raise
    log = (root / 'runtime.log').read_text(errors='replace')
    print(log)
    if run.returncode or re.search(r'runtime error|bad ref|bad index', log, re.I):
        raise RuntimeError('Invalid native execution')
    expected = {'identity': 'masked identity', 'exit': 'late exit', 'stale': 'hidden target', 'parent': 'parent exclusion',
                'storage-viewer': 'closed storage view clears hover', 'storage-origin': 'storage replacement clears hover',
                'hud-tile': 'removed attachment tile clears hover'}
    if args.negative_control:
        if 'FAIL ' + expected[args.negative_control] not in log:
            raise RuntimeError('Negative control did not fail the intended assertion')
        print('PASS negative control:', args.negative_control)
    elif 'FAIL ' in log or 'PASS hover name' not in log:
        raise RuntimeError('Hover-name regression failed')
