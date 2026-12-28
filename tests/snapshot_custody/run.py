"""Saves, a crash while loading and damaged files, with live objects copied out, on the real engine.

Builds a temporary copy of civ13.dme with a small real map and probe.dm appended, then runs
fresh DreamDaemon processes on the pinned BYOND, each in its own folder:

  write    a new world: a crate is set out and copied over the operator API, then the world is
           saved; the save's record must match the files on disk
  crash    that save is loaded and the process is killed (SIGKILL) once the map is being replaced
  load     the crashed folder starts again: it must notice, load the same save, and finish the
           record; the crate is copied again and compared with the first copy
  changed  one saved file changed on disk: the default settings warn and load it
  refused  the same with config/snapshot-custody.txt = enforce: the load is refused, untouched
  off      the journal cannot be opened: the world still loads

No client connects and nothing outside the evidence folder is written. Linux only.

    source <byond>/bin/byondsetup
    python3 tests/snapshot_custody/run.py --byond-bin <byond>/bin
"""
import argparse
import json
from pathlib import Path
import shutil
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / 'tests/zone_persistence'), str(ROOT / 'tools/agent-control')]
import extract  # noqa: E402
import real_map  # noqa: E402

MAP = 'maps/nomads/nomads_desert.dmm'
TOKEN = 'probe-token-0123456789-0123456789-abcdef'


def stage(output, name, savestream, before=None, setting=None):
    case = real_map.stage(output, name, savestream)
    if before:
        for folder in ('map_saves', 'map_backups', 'data/snapshot-custody'):
            if (before / folder).is_dir():
                shutil.copytree(before / folder, case / folder)
    (case / 'config/agent-control.txt').write_text(f'agent probe {TOKEN} observe,vars_read\n')
    (case / 'probe-token.txt').write_text(TOKEN)
    if setting:
        (case / 'config/snapshot-custody.txt').write_text(setting + '\n')
    return case


def copy_of(case, name):
    raw = json.loads((case / f'extract-{name}.json').read_text(encoding='utf-8'))
    return {'format': extract.FORMAT, 'head': raw['head'], 'objects': extract.join(raw['rows'])}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--savestream-bin', type=Path, help='libsavestream.so and savestream_helper, to save as a server does')
    parser.add_argument('--output', type=Path, help='fresh evidence folder (default: a temporary one)')
    parser.add_argument('--deadline', type=int, default=600)
    args = parser.parse_args()
    byond = args.byond_bin.resolve(strict=True)
    savestream = args.savestream_bin.resolve(strict=True) if args.savestream_bin else None
    output = args.output.resolve() if args.output else Path(tempfile.mkdtemp(prefix='civ13-snapshot-custody-'))
    output.mkdir(parents=True, exist_ok=True)
    print('Evidence:', output, flush=True)
    real_map.PROBE = 'tests/snapshot_custody/probe.dm'
    real_map.compile_probe(byond, MAP, output)
    problems = []

    def need(value, text):
        if not value:
            problems.append(text)

    def run(case, mode):
        outcome = real_map.run(byond, case, {'real_mode': mode}, args.deadline)
        result = outcome['result']
        for row in result['failed'] + ([result['failure']] if result['failure'] else []):
            problems.append(f'{case.name}: {row}')
        for row, count in outcome['runtime_errors'].items():
            if 'snapshot_' in row or 'agent_extract' in row or 'agent_control' in row:
                problems.append(f'{case.name}: runtime error {row} x{count}')
        print(case.name, f"{outcome['wall_seconds']} s", *outcome['phase_lines'], sep='\n  ', flush=True)
        return result

    write = stage(output, 'write', savestream)
    result = run(write, 'write')
    if problems:
        sys.exit('\n'.join(['FAIL'] + problems))
    files = real_map.tree(write / 'map_saves')
    save = result['record']['saves'][-1]
    need(save['files'] == len([n for n in files if n not in ('save_complete.txt', 'validated.json')]), 'write: the record does not name every file')
    need(result['verified']['map_saves/']['status'] == 'intact', f"write: {result['verified']}")
    before = copy_of(write, 'before')
    kinds = {thing['type']: thing for thing in before['objects']}
    crate = before['objects'][0]
    need('/obj/item/weapon/reagent_containers/glass/beaker' in kinds and '/datum/reagents' in kinds and '/datum/reagent/water' in kinds, f'write: the copy lacks the contents: {sorted(kinds)}')
    need(crate['saved'] and 'original_target' in crate['dropped'] and 'name' in crate['vars'] and 'name' not in crate['dropped'], f'write: the copy misjudges what a save keeps: {crate}')
    need(result['wide']['objects'] > 1 and result['globals']['objects'] > 100, f"write: small copies: {result['wide']} {result['globals']}")
    print('copies:', result['wide'], result['globals'], result['globals_seconds'], 's')
    if problems:
        sys.exit('\n'.join(['FAIL'] + problems))

    crash = stage(output, 'crash', savestream, write)
    try:
        real_map.run(byond, crash, {'real_mode': 'crash'}, args.deadline)
        problems.append('crash: the process ended by itself')
    except RuntimeError as error:
        need('daemon exit -9' in str(error), f'crash: {error}')
    need(json.loads((crash / 'phase.json').read_text())['phase'] == 'killed part-way', 'crash: it was not killed while loading')
    need(real_map.tree(crash / 'map_saves') == files, 'crash: the load changed the save')

    def damaged(name, setting=None):
        case = stage(output, name, savestream, write, setting)
        with (case / 'map_saves/round.json').open('a') as out:
            out.write(' \n')
        return case

    broken = stage(output, 'off', savestream, write)
    shutil.rmtree(broken / 'data/snapshot-custody')
    (broken / 'data/snapshot-custody').mkdir(parents=True)
    (broken / 'data/snapshot-custody/custody.sqlite').write_text('not a database, and long enough to be read as a broken one\n' * 40)
    cases = {'load': stage(output, 'load', savestream, crash), 'changed': damaged('changed'), 'refused': damaged('refused', 'enforce'), 'off': broken}
    untouched = real_map.tree(cases['refused'] / 'map_saves')
    with ThreadPoolExecutor(2) as pool:
        results = dict(zip(cases, pool.map(lambda name: run(cases[name], 'load'), cases)))

    result = results['load']
    restore = result['record']['restores'][-1]
    need(result['crate'] and result['can_save'] and not result['policy_left'], f'load: the world did not come back: {result}')
    need('stopped part-way' in (result['note'] or ''), f"load: the crash went unnoticed: {result['note']}")
    need(restore['state'] == 'finalized' and restore['decision'] == 'restored' and restore['attempts'] == 2, f'load: {restore}')
    if result['crate']:
        after = copy_of(cases['load'], 'after')
        found = extract.diff(before, after, by_path=True)
        dropped = {(thing['ref'], name) for thing, name in extract.lost(before)['variables']}
        names = {path: ref for ref, path in extract.paths(before).items()}
        (output / 'difference.json').write_text(json.dumps(found, indent=1))
        # A sheet of material calls itself "it" after a load until its amount is next updated.
        surprises = [row for row in found['changed'] if (names[row[0]], row[1]) not in dropped and row[1] != 'gender']
        # A thing held only in a variable that a save drops goes with it.
        owners = {names[path]: thing['from'] for path, thing in zip(extract.paths(before).values(), before['objects']) if thing.get('from')}
        lost = [path for path in found['gone'] if tuple(owners[names[path]]) not in dropped]
        print('after the crash and the load, compared with the first copy:', json.dumps({**found, 'surprises': surprises})[:3000])
        need(not lost and not found['came'], f"load: objects went or came: {lost} {found['came']}")
        need(not surprises, f'load: a value that a save keeps changed: {surprises}')
    result = results['changed']
    need(result['crate'] and 'round.json' in (result['note'] or '') and 'changed after they were written' in result['note'], f"changed: {result['note']}")
    result = results['refused']
    need(not result['crate'] and result['recovery'] == 'unresolved' and 'round.json' in (result['last_error'] or ''), f'refused: {result}')
    need(real_map.tree(cases['refused'] / 'map_saves') == untouched, 'refused: the save was changed')
    result = results['off']
    need(result['crate'] and result['can_save'] and 'journal' in (result['note'] or ''), f'off: {result}')
    if problems:
        sys.exit('\n'.join(['FAIL'] + problems))
    print('PASS')


if __name__ == '__main__':
    main()
