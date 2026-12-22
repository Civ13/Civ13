"""Headless Backrooms round on each ready-made map (developer evidence, not CI).

For every map in maps/liminal this builds a temporary copy of civ13.dme with the map
selected and round_probe.dm appended, compiles it, plays one round of each type in DreamDaemon
from fresh evidence directories on 127.0.0.1 and checks result.json. No client and no live files.

    python3 tests/liminal_mode/round_probe.py --byond-bin ~/byond-516.1693/byond/bin --output /fresh/dir [--map NAME] [--round team|scattered]
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import shutil
import subprocess
import uuid

ROOT = Path(__file__).resolve().parents[2]
DEADLINE = 600
BEGIN, END = '// BEGIN_SELECTED_MAP', '// END_SELECTED_MAP'
RUNTIME = re.compile(r'runtime error: (.*)\nproc name: (.*)\n\s*source file: ([^,\n]+),(\d+)')
CHECKS = {'team': ['ready', 'joined', 'exit_sealed', 'floor', 'marker', 'creature', 'panel', 'way_out', 'escaped'],
          'scattered': ['vote', 'ready', 'apart', 'played', 'creatures', 'one_out', 'all_out']}


def build(name, byond, output):
    output.mkdir(parents=True)
    dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig')
    dme = dme[:dme.index(BEGIN)] + BEGIN + f'\n#include "maps\\liminal\\{name}.dmm"\n' + dme[dme.index(END):]
    source = ROOT / f'liminal_round_{uuid.uuid4().hex[:8]}.dme'
    source.write_text(dme + '\n#include "tests\\liminal_mode\\round_probe.dm"\n', encoding='utf-8')
    try:
        made = subprocess.run([str(byond / 'DreamMaker'), '-max_errors', '0', source.name], cwd=ROOT, capture_output=True, text=True, timeout=900)
        (output / 'compile.log').write_text(made.stdout + made.stderr, encoding='utf-8')
        if '0 errors, 0 warnings' not in made.stdout:
            return False
        for suffix in ('.dmb', '.rsc'):
            shutil.move(source.with_suffix(suffix), output / ('probe' + suffix))
    finally:
        for suffix in ('.dme', '.dmb', '.rsc', '.int', '.lk'):
            source.with_suffix(suffix).unlink(missing_ok=True)
    return True


def play(name, kind, byond, built):
    output = built / kind
    output.mkdir()
    for suffix in ('.dmb', '.rsc'):
        shutil.copy2(built / ('probe' + suffix), output)
    for path in subprocess.check_output(['git', '-C', str(ROOT), 'ls-files', '--', 'config'], text=True).splitlines():
        (output / path).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / path, output / path)
    with (output / 'stdout.log').open('w') as out:
        try:
            subprocess.run([str(byond / 'DreamDaemon'), 'probe.dmb', '-trusted', '-ip', '127.0.0.1', '-params', f'skip_persistence=1&round={kind}', '-log', 'startup.log'],
                           cwd=output, stdout=out, stderr=out, timeout=DEADLINE)
        except subprocess.TimeoutExpired:
            pass
    text = '\n'.join(p.read_text(errors='replace') for p in output.rglob('*.log'))
    errors = sorted({f'{f}:{line}: {message.strip()} ({proc.strip()})' for message, proc, f, line in RUNTIME.findall(text)})
    result = json.loads((output / 'result.json').read_text()) if (output / 'result.json').exists() else dict(passed=False, failure='no result.json', checks=[])
    done = [c['check'] for c in result['checks']]
    return dict(map=name, round=kind, passed=bool(result['passed']) and done == CHECKS[kind] and not any(name in e for name in ('liminal', 'listener', 'prowler') for e in errors),
                failure=result['failure'], checks={c['check']: c['details'] for c in result['checks']}, runtime_errors=errors)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--byond-bin', type=Path, required=True)
    p.add_argument('--output', type=Path, required=True)
    p.add_argument('--map', action='append')
    p.add_argument('--round', action='append', choices=list(CHECKS))
    a = p.parse_args()
    names = a.map or sorted(q.stem for q in (ROOT / 'maps/liminal').glob('*.dmm'))
    byond, output = a.byond_bin.resolve(), a.output.resolve()
    with ThreadPoolExecutor(3) as pool:
        built = dict(zip(names, pool.map(lambda n: build(n, byond, output / n), names)))
        rows = [dict(map=n, passed=False, failure='compile, see compile.log') for n in names if not built[n]]
        rows += pool.map(lambda job: play(*job, byond, output / job[0]), [(n, kind) for n in names if built[n] for kind in a.round or CHECKS])
    print(json.dumps(rows, indent=2))
    raise SystemExit(0 if all(r['passed'] for r in rows) else 1)


if __name__ == '__main__':
    main()
