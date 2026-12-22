"""Sparse level baselines (docs/sparse-baselines.md) in a running world.

Compiles the production game types with normal startup disabled and runs small
worlds in fresh DreamDaemon processes, each in its own directory:

  the four kinds every build has written (ground, building, orbit, fixture):
      a scene is saved, loaded in a new process, and the saves another build
      wrote (old-saves/) still load;
  a generated baseline: cells rebuilt from their coordinates and a seed;
  an authored baseline over a fill: the shipped cells cost nothing, changed
      cells come back exactly, and a changed map wins on untouched cells.

    python3 tests/sparse_baselines/run.py --byond-bin ~/byond-516.1693/byond/bin

--against REF also builds the revision REF in a temporary copy, writes the four
scenes with both builds and compares every save file byte for byte (the random
generation name and the time of the save are blanked first), then loads the old
build's saves with this one. --write-old-saves keeps those saves in old-saves/.
"""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
OLD_SAVES = HERE / 'old-saves'
KINDS = ('ground', 'fixture', 'orbit')
SAVE_FILES = ('1.sav', '2.sav', 'map.txt', 'round.json', 'save_complete.txt')
GENERATION = re.compile(rb'round-v[12]:[0-9a-f]{32}')

# name: (file, text, replacement, the case that must notice)
CONTROLS = {
    # Something put into a container is then no change to its cell.
    'contents-ignored': ('code/modules/persistence/authored_baseline.dm',
                         'if (A.load_contents && istype(A, /atom))', 'if (A.load_contents && isturf(A))', 'write-authored'),
    # A load clears the things on untouched cells too, which no save brings back.
    'kept-cells-cleared': ('code/modules/persistence/functions.dm',
                           '\treturn kept && kept[(T.y - 1) * world.maxx + T.x]\n', '\treturn kept && FALSE\n', 'read-authored'),
    # A level comes back laid from the wrong seed.
    'seed-unchecked': ('code/modules/persistence/functions.dm',
                       '\tif(header["seed"] != B.seed) throw', '\tif(FALSE) throw', 'refuse-generated'),
}


def load_helper(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / f'scripts/{name}.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


compiler_matches = load_helper('fixture_compiler_output').compiler_matches
isolate_global_initialization = load_helper('fixture_global_initialization').isolate_global_initialization


def need(value, message):
    if not value:
        raise RuntimeError(message)


def build(tree, byond, version, output, sources, control=None):
    """Compiles tree's game with sources added and control's (file, text, replacement) applied; returns output with the .dmb and .rsc in it."""
    stem = '.sparse_baselines_' + uuid.uuid4().hex
    generated = {suffix: tree / (stem + suffix) for suffix in ('.dme', '_world.dm', '_globals.dm', '_control.dm', '.dmb', '.rsc')}
    probes = [tree / f'{stem}_{Path(source).name}' for source in sources]
    output.mkdir(parents=True, exist_ok=True)
    try:
        world = (tree / 'code/world.dm').read_text(encoding='utf-8')
        start = world.index('/world/New()')
        parent = world.index('\n\t..()', start)
        world = world[:parent] + world[parent:].replace('\n\t..()', '', 1)
        world = world.replace('/world/New()', '/world/proc/unused_startup()', 1)
        world = world.replace('/datum/global_init/New()\n', '/datum/global_init/New()\n\treturn\n', 1)
        generated['_world.dm'].write_text(world, encoding='utf-8')
        globals_source = (tree / 'code/controllers/mc/globals.dm').read_text(encoding='utf-8')
        generated['_globals.dm'].write_text(isolate_global_initialization(globals_source), encoding='utf-8')
        dme = (tree / 'civ13.dme').read_text(encoding='utf-8')
        replacements = [('code\\world.dm', '_world.dm'), ('code\\controllers\\mc\\globals.dm', '_globals.dm')]
        if control:
            target, old, new = control[:3]
            text = (tree / target).read_text(encoding='utf-8')
            need(text.count(old) == 1, 'Negative-control target missing or ambiguous')
            generated['_control.dm'].write_text(text.replace(old, new, 1), encoding='utf-8')
            replacements.append((target.replace('/', '\\'), '_control.dm'))
        for original, suffix in replacements:
            need(dme.count(original) == 1, f'Include {original} missing from civ13.dme')
            dme = dme.replace(original, generated[suffix].name)
        dme = re.sub(r'^#include ".*\.dmm"\s*$', '', dme, flags=re.M)
        for source, probe in zip(sources, probes):
            probe.write_text(Path(source).read_text(encoding='utf-8'), encoding='utf-8')
            dme += f'\n#include "{probe.name}"\n'
        generated['.dme'].write_text(dme, encoding='utf-8')
        compiler = byond / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
        result = subprocess.run([str(compiler), '-max_errors', '0', str(generated['.dme'])], cwd=tree,
                                capture_output=True, text=True, timeout=600)
        text = result.stdout + result.stderr
        (output / 'compile.log').write_text(text, encoding='utf-8')
        need(compiler_matches(text, result.returncode, version), 'Pinned production-source compilation failed:\n' + text[-3000:])
        for suffix in ('.dmb', '.rsc'):
            shutil.move(generated[suffix], output / ('probe' + suffix))
    finally:
        for path in [*generated.values(), *probes]:
            path.unlink(missing_ok=True)
    return output


def run(byond, built, case, mode, saves=None, extra='', answer='sparse_baselines_result.txt'):
    """One process in the fresh directory case; returns its result line."""
    case.mkdir(parents=True)
    for suffix in ('.dmb', '.rsc'):
        try:
            os.link(built / ('probe' + suffix), case / ('probe' + suffix))
        except OSError:
            shutil.copy2(built / ('probe' + suffix), case / ('probe' + suffix))
    for rel in subprocess.check_output(['git', 'ls-files', 'config/names'], cwd=ROOT, text=True).splitlines():
        destination = case / rel
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / rel, destination)
    (case / 'data').mkdir()
    if saves:
        (case / 'map_saves').mkdir()
        for name in SAVE_FILES:
            if (saves / name).is_file():
                shutil.copy2(saves / name, case / 'map_saves' / name)
    daemon = byond / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    command = [str(daemon), 'probe.dmb'] + (['-invisible', '-close'] if os.name == 'nt' else [])
    runtime = subprocess.run(command + ['-trusted', '-params', f'mode={mode}{extra}', '-log', 'runtime.log'], cwd=case,
                             capture_output=True, text=True, timeout=900)
    (case / 'daemon.log').write_text(runtime.stdout + runtime.stderr, encoding='utf-8')
    for suffix in ('.dmb', '.rsc'):
        (case / ('probe' + suffix)).unlink(missing_ok=True)
    log = (case / 'runtime.log').read_text(encoding='utf-8', errors='replace')
    path = case / answer
    need(path.is_file(), f'{case.name}: no result; log:\n{log[-3000:]}')
    result = path.read_text(encoding='utf-8').strip()
    for line in log.splitlines():
        if line.startswith('Levels: '):
            result += f' ({line})'
    if result.startswith('PASS:'):
        need(not any(word in log.lower() for word in ('runtime error:', '## error:', 'bug:')), f'{case.name}: errors in the log:\n{log[-3000:]}')
    return result


def passed(byond, built, case, mode, **options):
    result = run(byond, built, case, mode, **options)
    need(result.startswith('PASS:'), f'{case.name}: {result}')
    print(f'{case.name}: {result}', flush=True)
    return case


def blanked(path):
    """A save file's bytes with the parts that differ between two saves of one world blanked."""
    data = path.read_bytes()
    if path.name == 'map.txt':
        lines = data.splitlines()
        lines[9] = b''  # the date of the save
        return b'\n'.join(lines)
    if path.name == 'round.json':
        state = json.loads(data)
        for key in ('saved_at', 'metadata', 'elapsed'):
            state.pop(key, None)
        data = json.dumps(state, sort_keys=True).encode()
    return GENERATION.sub(lambda found: b'0' * len(found.group(0)), data)


def older_tree(ref, folder):
    """REF's code with this checkout's assets linked beside it."""
    folder.mkdir(parents=True)
    archive = subprocess.run(['git', 'archive', ref, 'code', 'civ13.dme'], cwd=ROOT, capture_output=True, check=True).stdout
    subprocess.run(['tar', '-x', '-C', str(folder)], input=archive, check=True)
    for path in ROOT.iterdir():
        if path.name in ('.git', 'code', 'civ13.dme') or path.name.startswith('.') or (folder / path.name).exists():
            continue
        (folder / path.name).symlink_to(path)
    return folder


def same_inventory(first, second, message):
    need((first / 'inventory.txt').read_bytes() == (second / 'inventory.txt').read_bytes(), message + f' (compare {first} and {second})')


def compare(byond, version, built, output, ref, keep):
    tree = older_tree(ref, output / 'older')
    old = build(tree, byond, version, output / 'older-build', [HERE / 'scene.dm', HERE / 'before.dm'])
    shutil.rmtree(tree)
    for kind in KINDS:
        before = passed(byond, old, output / f'{kind}-older', f'write-{kind}')
        after = passed(byond, built, output / f'{kind}-now', f'write-{kind}')
        same_inventory(before, after, f'{kind}: the two builds made different scenes')
        for name in SAVE_FILES:
            a, b = blanked(before / 'map_saves' / name), blanked(after / 'map_saves' / name)
            need(a == b, f'{kind}: {name} differs from the one {ref} wrote ({len(a)} and {len(b)} bytes)')
            print(f'{kind}: {name} is the same as {ref} wrote, {len(b)} bytes, sha256 {hashlib.sha256(b).hexdigest()[:16]}', flush=True)
        loaded = passed(byond, built, output / f'{kind}-older-loaded', f'read-{kind}', saves=before / 'map_saves')
        same_inventory(before, loaded, f'{kind}: the save {ref} wrote came back different')
        if keep:
            target = OLD_SAVES / kind
            target.mkdir(parents=True, exist_ok=True)
            for name in SAVE_FILES:
                shutil.copy2(before / 'map_saves' / name, target / name)
            shutil.copy2(before / 'inventory.txt', target / 'inventory.txt')


def rows(path):
    """An inventory's cells: "x,y,z" and what stands there."""
    return dict(line.split(' ', 1) for line in path.read_text(encoding='utf-8').splitlines() if line)


def cases(byond, built, output):
    """Runs every case of this build; each yields its name after it held."""
    for kind in KINDS:
        loaded = passed(byond, built, output / f'{kind}-old-save', f'read-{kind}', saves=OLD_SAVES / kind)
        same_inventory(OLD_SAVES / kind, loaded, f'{kind}: a save of an older build came back different')
        written = passed(byond, built, output / f'write-{kind}', f'write-{kind}')
        loaded = passed(byond, built, output / f'read-{kind}', f'read-{kind}', saves=written / 'map_saves')
        same_inventory(written, loaded, f'{kind}: the save came back different')

    written = passed(byond, built, output / 'write-generated', 'write-generated', extra='&seed=77')
    loaded = passed(byond, built, output / 'read-generated', 'read-generated', saves=written / 'map_saves', extra='&seed=77')
    same_inventory(written, loaded, 'read-generated: the generated level came back different')
    passed(byond, built, output / 'refuse-generated', 'refuse-generated', saves=written / 'map_saves', extra='&seed=78')

    written = passed(byond, built, output / 'write-authored', 'write-authored')
    loaded = passed(byond, built, output / 'read-authored', 'read-authored', saves=written / 'map_saves')
    same_inventory(written, loaded, 'read-authored: the changed map came back different')
    shipped = rows(loaded / 'shipped.txt')
    played = rows(written / 'inventory.txt')
    touched = {cell for cell in shipped if shipped[cell] != played[cell]}
    need(len(touched) == 6, f'write-authored: players changed {len(touched)} cells, not 6: {sorted(touched)}')
    # A later version of the map: players' cells win, the others are as shipped now.
    loaded = passed(byond, built, output / 'read-authored-changed', 'read-authored-changed', saves=written / 'map_saves')
    later = rows(loaded / 'shipped.txt')
    need(sum(later[cell] != shipped[cell] for cell in later) == 6, 'read-authored-changed: the later map does not differ in 6 cells')
    for cell, found in rows(loaded / 'inventory.txt').items():
        wanted = played[cell] if cell in touched else later[cell]
        need(found == wanted, f'read-authored-changed: {cell} is {found}, not {wanted}')
    passed(byond, built, output / 'refuse-authored', 'refuse-authored', saves=written / 'map_saves')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--negative-control', choices=sorted(CONTROLS))
    parser.add_argument('--expected-byond-version', default='516.1693')
    parser.add_argument('--against', metavar='REF')
    parser.add_argument('--write-old-saves', action='store_true')
    args = parser.parse_args()
    byond = args.byond_bin.resolve()
    output = Path(tempfile.mkdtemp(prefix='civ13-sparse-baselines-'))
    print(f'Evidence: {output}', flush=True)
    built = build(ROOT, byond, args.expected_byond_version, output / 'build', [HERE / 'scene.dm', HERE / 'before.dm', HERE / 'probe.dm'], CONTROLS.get(args.negative_control))
    if args.against:
        compare(byond, args.expected_byond_version, built, output, args.against, args.write_old_saves)
        print('PASS: saves of the older kinds are unchanged')
        return
    if args.negative_control:
        wanted = CONTROLS[args.negative_control][3]
        try:
            cases(byond, built, output)
        except RuntimeError as error:
            need(str(error).startswith(wanted), f'{args.negative_control} failed elsewhere: {error}')
            print(f'PASS: control {args.negative_control} was caught by {error}'[:400])
            return
        raise SystemExit(f'FAIL: control {args.negative_control} was missed')
    cases(byond, built, output)
    shutil.rmtree(output, ignore_errors=True)
    print('PASS: sparse baselines')


if __name__ == '__main__':
    main()
