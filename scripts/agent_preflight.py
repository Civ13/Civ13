"""Offline pre-push checks for agent and contributor branches.

Catches the failures that most often sent agent PRs through extra CI rounds:
byte-pinned source files, stale generated crafting files, offline suites that
were not run locally, and player-help wiki guides that went missing. Needs no network.
`compile` (also run by `all` when a compiler is found) builds the game with a
little extra global data, because the engine puts every initialised global into
one proc with a size limit and test probes add globals of their own. It does
not replace the hosted compiler or CI.

    python3 scripts/agent_preflight.py pins            # who pins the files you changed
    python3 scripts/agent_preflight.py generated       # atlas + recipe audit drift
    python3 scripts/agent_preflight.py generated --write
    python3 scripts/agent_preflight.py suites          # every offline CI suite
    python3 scripts/agent_preflight.py suites --affected
    python3 scripts/agent_preflight.py patterns [--write]  # forbidden-pattern ratchet
    python3 scripts/agent_preflight.py wiki-guides     # Help's wiki guide list vs wiki/src
    python3 scripts/agent_preflight.py compile         # full compile plus global-init headroom
    python3 scripts/agent_preflight.py probes          # affected offline BYOND behavior probes
    python3 scripts/agent_preflight.py all             # pins + generated + patterns + suites + compile + probes
"""
import argparse
import hashlib
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PIN_WORDS = re.compile(r'sha256|sha1|hexdigest|blob|frozen|fixture|byte|exact|unchanged|hash', re.I)
SEARCH_DIRS = ('tests', 'scripts', 'docs')
SEARCH_SUFFIXES = {'.py', '.json', '.txt', '.mjs', '.js', '.yml', '.yaml', '.toml'}


def git(*args, check=True):
    return subprocess.run(['git', *args], cwd=ROOT, check=check, capture_output=True, text=True).stdout.strip()


def changed_files(base):
    merge_base = git('merge-base', base, 'HEAD', check=False) or base
    names = set(git('diff', '--name-only', merge_base, check=False).splitlines())
    names |= set(git('ls-files', '--others', '--exclude-standard').splitlines())
    return sorted(name for name in names if name)


def baseline_module():
    spec = importlib.util.spec_from_file_location('ci_baseline_for_preflight', ROOT / 'scripts/ci_baseline.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def offline_probes_module():
    spec = importlib.util.spec_from_file_location('offline_probes_for_preflight', ROOT / 'scripts/offline_probes.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def pins(args):
    paths = args.paths or changed_files(args.base)
    if not paths:
        print('No changed files against', args.base)
        return 0
    candidates = [p for d in SEARCH_DIRS for p in (ROOT / d).rglob('*')
                  if p.is_file() and p.suffix in SEARCH_SUFFIXES]
    texts = {}
    for path in candidates:
        try:
            texts[path] = path.read_text(encoding='utf-8', errors='ignore')
        except OSError:
            continue
    flagged = 0
    for changed in paths:
        if not changed.endswith(('.dm', '.dme', '.txt', '.json', '.py', '.html', '.tsx', '.js')):
            continue
        hits = []
        for path, text in texts.items():
            relative = path.relative_to(ROOT).as_posix()
            if relative == changed or changed not in text:
                continue
            pinned = any(PIN_WORDS.search(line) for line in text.splitlines() if changed in line) or \
                bool(PIN_WORDS.search(text[:4000]))
            hits.append((pinned, relative))
        if hits:
            flagged += 1
            print(f'\n{changed} is referenced by:')
            for pinned, relative in sorted(hits, reverse=True):
                print(('  [likely pinned] ' if pinned else '  ') + relative)
    suites = baseline_module().impact(paths)
    selected = sorted(name for name, data in suites['suites'].items() if data['selected'])
    print('\nCI would select these offline suites:', ', '.join(selected) or 'none')
    if suites['fallback_reasons']:
        print('CI falls back to every offline suite because of:', '; '.join(suites['fallback_reasons'][:5]))
    probe_mod = offline_probes_module()
    probe_suites = probe_mod.select_suites(probe_mod.load_manifest(ROOT), paths)
    if probe_suites:
        print('Offline BYOND probes selected locally:', ', '.join(probe_suites))
    if flagged:
        print('\nIf a pinned test fails: revert a cosmetic edit to that file, or refresh the fixture/hash'
              ' the test names in the same commit and say so in the PR. Never weaken the test.')
    return 0


def help_context_check(atlas):
    """Fail when a recognised Atlas recipe's conditions no longer fit Help's context.

    Help (scripts/player_help_bridge.py) drops the gate clauses of a material
    recipe whose formatted conditions pass its 500-character limit, which is what
    tests/player_help/test_recipe_context.py guards. Checking it here means a
    recipe or Atlas note change fails at the step every recipe PR already runs.
    """
    bridge = ROOT / 'scripts/player_help_bridge.py'
    spec = importlib.util.spec_from_file_location('player_help_bridge_for_context', bridge)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    data = json.loads(atlas.read_text(encoding='utf-8'))
    recipes = data.get('recipes', []) if isinstance(data, dict) else data
    over = []
    for recipe in recipes:
        conditions = recipe.get('conditions') if isinstance(recipe, dict) else None
        if not isinstance(conditions, str) or not module.MATERIAL_CONDITIONS.fullmatch(conditions):
            continue
        formatted = module.recipe_conditions(recipe)
        if 'exceed the context limit' in formatted or len(formatted) > 500:
            over.append(f"{recipe.get('name')} ({len(conditions)} characters)")
    if over:
        print('Help recipe context: TOO LONG for ' + ', '.join(sorted(set(over))[:20]) +
              ' - shorten the Atlas notes for these recipes (tests/player_help/test_recipe_context.py)')
        return 1
    print('Help recipe context: every recognised recipe fits')
    return 0


def generated(args):
    status = 0
    atlas = ROOT / 'UI/crafting-atlas.json'
    command = [sys.executable, 'scripts/build-crafting-atlas.py', '--catalog-only']
    result = subprocess.run(command + ['--check-game-catalog', str(atlas)], cwd=ROOT, capture_output=True, text=True)
    if result.returncode == 0:
        print('UI/crafting-atlas.json: current')
    elif args.write:
        subprocess.run(command + ['--game-catalog', str(atlas)], cwd=ROOT, check=True)
        print('UI/crafting-atlas.json: regenerated')
    else:
        print('UI/crafting-atlas.json: STALE (rerun with --write)')
        status = 1
    status = help_context_check(atlas) or status
    index = ROOT / 'docs/crafting-recipe-audit-index.json'
    with tempfile.TemporaryDirectory() as folder:
        scratch = Path(folder) / index.name
        shutil.copyfile(index, scratch)
        subprocess.run([sys.executable, 'scripts/audit-crafting-recipes.py', '--summary', '--output', str(scratch)],
                       cwd=ROOT, check=True)
        if scratch.read_bytes().replace(b'\r\n', b'\n') == index.read_bytes().replace(b'\r\n', b'\n'):
            print('docs/crafting-recipe-audit-index.json: current')
        elif args.write:
            shutil.copyfile(scratch, index)
            print('docs/crafting-recipe-audit-index.json: counts refreshed (hand-reviewed metadata kept)')
        else:
            print('docs/crafting-recipe-audit-index.json: STALE (rerun with --write)')
            status = 1
    # The admin proc browser's description index follows the source doc comments.
    command = [sys.executable, '-B', 'scripts/build_proc_index.py']
    result = subprocess.run(command + ([] if args.write else ['--check']), cwd=ROOT, capture_output=True, text=True)
    print(result.stdout.strip() or result.stderr.strip())
    status = status or result.returncode
    # The committed tgui bundle follows tgui/src; the build is skipped when nothing changed.
    command = [sys.executable, '-B', 'scripts/tgui_build.py', 'build' if args.write else 'check']
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    print((result.stdout.strip().splitlines() or [result.stderr.strip()])[-1])
    status = status or result.returncode
    # The CI digest must watch every pull_request workflow (docs/agent-ci-digest.md).
    command = [sys.executable, '-B', 'scripts/ci_digest.py', 'sync-workflows'] + (['--write'] if args.write else [])
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    print(result.stdout.strip() or result.stderr.strip())
    return status or result.returncode


TGUI_CHECKS = (
    ('tgui', ('-m', 'unittest', 'discover', '-s', 'tests/tgui', '-p', 'test_*.py')),
    ('tgui_flavor_negative_controls', ('tests/tgui/flavor_negative_controls.py',)),
    ('tgui_notes_negative_controls', ('tests/tgui/notes_negative_controls.py',)),
)


def suites(args):
    module = baseline_module()
    names = list(module.SUITES)
    if args.affected:
        selection = module.impact(changed_files(args.base))
        names = [n for n, data in selection['suites'].items() if data['selected']]
    head = git('rev-parse', 'HEAD')
    base = git('merge-base', args.base, 'HEAD', check=False) or head
    # PYTHONUTF8: Windows defaults text I/O to cp1252; every suite reads UTF-8.
    environment = dict(os.environ, LOS_EVENT_BASE=base, LOS_EVENT_HEAD=head, PYTHONUTF8='1')
    failed = []
    with tempfile.TemporaryDirectory() as folder:
        for name in names:
            output = Path(folder) / (name + '.json')
            result = subprocess.run([sys.executable, '-B', 'scripts/ci_baseline.py', 'unit', '--suite', name,
                                     '--output', str(output)], cwd=ROOT, env=environment,
                                    capture_output=True, text=True)
            counts = json.loads(output.read_text()) if output.exists() else {}
            line = f"{name}: {counts.get('status', 'error')} ({counts.get('tests', 0)} tests)"
            print(line, flush=True)
            if result.returncode:
                failed.append(name)
                if args.verbose:
                    print(result.stderr[-4000:])
    # The tgui window tests have their own workflow (.github/workflows/tgui.yml)
    # and are not a ci_baseline suite; they take a few seconds, so run them here.
    for name, command in TGUI_CHECKS:
        names.append(name)
        result = subprocess.run([sys.executable, '-B', *command], cwd=ROOT, env=environment,
                                capture_output=True, text=True)
        ran = re.search(r'Ran (\d+) tests?', result.stderr)
        print(f"{name}: {'failed' if result.returncode else 'passed'}" + (f' ({ran.group(1)} tests)' if ran else ''),
              flush=True)
        if result.returncode:
            failed.append(name)
            if args.verbose:
                print((result.stderr or result.stdout)[-4000:])
    print(f'\n{len(names) - len(failed)}/{len(names)} suites passed.')
    if failed:
        print('Failed:', ', '.join(failed))
        print('Compare with master before blaming your change: git stash; rerun the suite; git stash pop.')
    return 1 if failed else 0


def wiki_guides(args):
    """List player guides Help does not read yet and listed guides that are missing.

    Help reads the guides in WIKI_GUIDES straight from wiki/src in the same commit, so
    there is nothing to re-pin; this only keeps the list honest.
    """
    bridge = ROOT / 'scripts/player_help_bridge.py'
    spec = importlib.util.spec_from_file_location('player_help_bridge_for_preflight', bridge)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    source = ROOT / module.WIKI_SOURCE
    missing = [relative for relative in module.WIKI_GUIDES if not (source / relative).is_file()]
    unread = sorted(str(path.relative_to(source)).replace(os.sep, '/')
                    for folder in ('guides', 'gamemodes', 'regions') for path in (source / folder).glob('*.md'))
    unread = [relative for relative in unread if relative not in module.WIKI_GUIDES and relative not in module.WIKI_UNPINNED]
    print(f'{len(module.WIKI_GUIDES) - len(missing)} listed guides found, {len(missing)} missing, {len(unread)} not read by Help')
    for relative in missing:
        print('  missing (fix the path in WIKI_GUIDES or restore the page):', relative)
    for relative in unread:
        print('  not read by Help (add it and its search words to WIKI_GUIDES if players should get it):', relative)
    return 1 if missing else 0


def patterns(args):
    """Forbidden source patterns against tools/lint/forbidden_patterns_baseline.json."""
    command = [sys.executable, '-B', str(ROOT / 'scripts/check_forbidden_patterns.py')]
    if args.write:
        command.append('--write')
    return subprocess.run(command, cwd=ROOT).returncode


def text(args):
    """Player-facing text this branch adds or edits; advisory, never fails the preflight."""
    command = [sys.executable, '-B', str(ROOT / 'scripts/check_player_text.py'), '--base', args.base]
    if subprocess.run(command, cwd=ROOT).returncode:
        print('Player text review did not run to completion; see the message above.')
    return 0


# Extra initialised globals the compile check adds: probes declare their own
# globals, so a branch that only just fits breaks every probe build in CI.
HEADROOM_ENTRIES = 1000


def find_compiler():
    """The pinned DreamMaker (or dm.exe) if one is installed, else None."""
    names = ('dm.exe',) if os.name == 'nt' else ('DreamMaker',)
    dirs = [os.environ.get('BYOND_BIN')]
    version = json.loads((ROOT / 'tools/byond/version.json').read_text())['version']
    home = os.environ.get('BYOND_HOME') or str(Path.home() / f'byond-{version}')
    dirs.append(str(Path(home) / 'byond' / 'bin'))
    for folder in dirs:
        for name in names:
            if folder and (Path(folder) / name).is_file():
                return Path(folder) / name
    for name in names:
        found = shutil.which(name)
        if found:
            return Path(found)
    return None


def compile_check(args):
    """Compile civ13.dme plus HEADROOM_ENTRIES extra global list entries."""
    compiler = find_compiler()
    if not compiler:
        print('compile: skipped, no DreamMaker found (bash scripts/cloud_byond_setup.sh installs the pin)')
        return 0
    prefix = 'zz_preflight_headroom'
    entries = ','.join(f'"k{i}" = {i}' for i in range(HEADROOM_ENTRIES))
    created = [ROOT / f'{prefix}{ext}' for ext in ('.dme', '.dm', '.dmb', '.rsc', '.int', '.lk', '.dyn.rsc')]
    try:
        (ROOT / f'{prefix}.dm').write_text(f'var/global/list/{prefix} = list({entries})\n')
        dme = (ROOT / 'civ13.dme').read_text(encoding='latin-1')
        (ROOT / f'{prefix}.dme').write_text(dme + f'\n#include "{prefix}.dm"\n', encoding='latin-1')
        env = dict(os.environ)
        env['LD_LIBRARY_PATH'] = str(compiler.parent) + os.pathsep + env.get('LD_LIBRARY_PATH', '')
        run = subprocess.run([str(compiler), '-max_errors', '0', f'{prefix}.dme'], cwd=ROOT, env=env,
                             capture_output=True, text=True, errors='replace')
        output = run.stdout + run.stderr
        problems = [line for line in output.splitlines() if re.search(r':\s?(error|warning):', line)]
        for line in problems[:40]:
            print(line)
        if any('Procedure is too large' in line for line in problems):
            print(f'compile: FAILED - the global initialiser has no room for {HEADROOM_ENTRIES} more entries. '
                  'Build large global lists in a proc (var/global/list/x = x_table()) instead of inline.')
            return 1
        if run.returncode != 0 or '0 errors, 0 warnings' not in output:
            print('compile: FAILED')
            return 1
        print(f'compile: passed (0 errors, 0 warnings, room for {HEADROOM_ENTRIES} more global entries)')
        return 0
    finally:
        for path in created:
            if path.exists():
                path.unlink()


def probes(args):
    """Run affected (or explicitly selected) native BYOND behavior probes offline."""
    compiler = find_compiler()
    argv = ['run', '--base', args.base, '--include-worktree', '--skip-missing-byond']
    if compiler:
        argv += ['--dm', str(compiler)]
    if getattr(args, 'all_probes', False):
        argv.append('--all')
    elif getattr(args, 'suite', None):
        for name in args.suite:
            argv += ['--suite', name]
    else:
        argv.append('--affected')
    if getattr(args, 'jobs', None):
        argv += ['--jobs', str(args.jobs)]
    if getattr(args, 'timeout', None):
        argv += ['--timeout', str(args.timeout)]
    return offline_probes_module().main(argv)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--base', default='origin/master', help='Comparison ref (default origin/master)')
    sub = parser.add_subparsers(dest='command', required=True)
    p = sub.add_parser('pins', help='List tests/manifests that reference changed files')
    p.add_argument('paths', nargs='*')
    p = sub.add_parser('generated', help='Check generated crafting files and the proc browser index')
    p.add_argument('--write', action='store_true')
    p = sub.add_parser('suites', help='Run offline CI suites exactly as CI does')
    p.add_argument('--affected', action='store_true', help='Only suites CI maps to the changed files')
    p.add_argument('--verbose', action='store_true')
    sub.add_parser('wiki-guides', help="Check Player Help's wiki guide list against wiki/src")
    p = sub.add_parser('patterns', help='Forbidden source patterns (spawn, in world, untyped WWinput results)')
    p.add_argument('--write', action='store_true', help='Record lowered counts in the baseline')
    sub.add_parser('text', help='Review player-facing text this branch adds (advisory)')
    sub.add_parser('compile', help='Compile with global-initialiser headroom (skipped without a compiler)')
    p = sub.add_parser('probes', help='Run affected offline BYOND behavior probes (skipped without BYOND)')
    p.add_argument('--affected', action='store_true', help='Run probes affected by changed files (default)')
    p.add_argument('--all', dest='all_probes', action='store_true', help='Run every registered offline probe')
    p.add_argument('--suite', action='append', default=[], help='Run specific probe suite ID (repeatable)')
    p.add_argument('--jobs', type=int, help='Parallel probe workers')
    p.add_argument('--timeout', type=int, default=120, help='Per-probe runtime deadline in seconds')
    p = sub.add_parser('all', help='pins, generated, patterns, player text, all suites, compile and affected probes')
    p.add_argument('--write', action='store_true')
    args = parser.parse_args()
    if args.command == 'all':
        args.paths, args.affected, args.verbose = [], False, False
        pins(args)
        print()
        status = generated(args)
        print()
        status = patterns(args) or status
        print()
        text(args)
        print()
        status = suites(args) or status
        print()
        status = compile_check(args) or status
        print()
        return probes(args) or status
    return {'pins': pins, 'generated': generated, 'patterns': patterns, 'text': text, 'suites': suites,
            'wiki-guides': wiki_guides, 'compile': compile_check, 'probes': probes}[args.command](args)


if __name__ == '__main__':
    sys.exit(main())
