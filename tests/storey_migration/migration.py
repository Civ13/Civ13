"""Migration of a save's upper building levels to storeys, on a real map.

  seed      a fresh world builds rooms, a wall, a rooftop with a body, a ladder
            and a flying airship deck on the levels over the surface, and saves
  migrate   a copy of that save restored with -params migrate_storeys=1
            (code/modules/multiz/storey_upper_migration.dm)
  validate  the same copy with -params validate_save=1 (the outside validator)
  verify    a fresh copy of the migrated save: everything is on storeys of the
            surface and only the airship is left up there

  source <byond>/bin/byondsetup
  python3 -B tests/storey_migration/migration.py --byond-bin <byond>/bin \\
      --map maps/nomads/nomads_desert.dmm --output <fresh dir>
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests' / 'zone_persistence'))
import real_map as zone  # noqa: E402


def plain_run(byond, case, params, deadline):
    """DreamDaemon until the world ends; for runs that write no result.json."""
    env = dict(os.environ, HOME=str(case), LD_LIBRARY_PATH=str(byond) + ':' + str(case))
    command = [str(byond / 'DreamDaemon'), 'probe.dmb', '0', '-trusted', '-invisible', '-params', params,
               '-log', params.split('=')[0] + '.log']
    started = time.monotonic()
    with (case / (params.split('=')[0] + '.out')).open('w') as out:
        process = subprocess.run(command, cwd=case, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                                 env=env, timeout=deadline)
    return {'exit': process.returncode, 'wall_seconds': round(time.monotonic() - started)}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--map', default='maps/nomads/nomads_desert.dmm')
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--deadline', type=int, default=3600)
    args = parser.parse_args()
    byond = args.byond_bin.resolve(strict=True)
    output = args.output.resolve()
    zone.need(not output.exists() or not any(output.iterdir()), 'The output directory must be fresh')
    output.mkdir(parents=True, exist_ok=True)
    summary = {'map': args.map, 'failures': []}

    def record():
        (output / 'summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')

    zone.PROBE = 'tests/storey_migration/migration_probe.dm'
    zone.compile_probe(byond, args.map, output)
    seed = zone.stage(output, 'seed', None)
    outcome = zone.run(byond, seed, {'storey_probe': 'seed'}, args.deadline)
    summary['seed'] = {'result': outcome['result'], 'wall_seconds': outcome['wall_seconds'],
                       'runtime_errors': outcome['runtime_errors']}
    record()
    zone.need(outcome['result'].get('passed'), 'seed failed: %s' % outcome['result'].get('failure'))
    cells = '_'.join(outcome['result']['cells'])

    case = zone.stage(output, 'migrate', None, seed / 'map_saves')
    summary['migrate'] = plain_run(byond, case, 'migrate_storeys=1', args.deadline)
    report = json.loads((case / 'storey_migration.json').read_text(encoding='utf-8')) \
        if (case / 'storey_migration.json').is_file() else {}
    summary['migrate']['report'] = report
    record()
    zone.need(report.get('ok'), 'migration failed: %s' % report.get('error'))
    moved = report.get('result') or {}
    for key, least in (('floors', 2), ('rooftops', 2), ('walls', 1), ('ladders', 1), ('stairs', 1), ('fittings', 1), ('items', 1),
                       ('bodies', 1), ('roofs_moved_down', 1), ('roofs_removed', 1), ('airships_brought_down', 1), ('loose_frames_brought_down', 1), ('loose_items_brought_down', 1)):
        if (moved.get(key) or 0) < least:
            summary['failures'].append('migrate: expected %s >= %d, got %s' % (key, least, moved.get(key)))
    if moved.get('stairs_to_nothing'):
        summary['failures'].append('migrate: stairs lead to nothing: %s' % moved['stairs_to_nothing'])
    if moved.get('left_behind'):
        summary['failures'].append('migrate: left behind %s' % moved['left_behind'])

    summary['validate'] = plain_run(byond, case, 'validate_save=1', args.deadline)
    validation = json.loads((case / 'validation_result.json').read_text(encoding='utf-8')) \
        if (case / 'validation_result.json').is_file() else {}
    summary['validate']['result'] = validation
    if not validation.get('ok') or not validation.get('full'):
        summary['failures'].append('validate: %s' % (validation.get('error') or 'no full result'))
    record()

    check = zone.stage(output, 'verify', None, case / 'map_saves')
    outcome = zone.run(byond, check, {'storey_probe': 'verify', 'cells': cells}, args.deadline)
    summary['verify'] = {'result': outcome['result'], 'wall_seconds': outcome['wall_seconds'],
                         'runtime_errors': outcome['runtime_errors']}
    if not outcome['result'].get('passed'):
        summary['failures'].append('verify: %s' % (outcome['result'].get('failure') or outcome['result'].get('failed_checks')))
    record()
    print('FAILURES: ' + '; '.join(summary['failures']) if summary['failures'] else 'PASS: storey migration')
    return 1 if summary['failures'] else 0


if __name__ == '__main__':
    sys.exit(main())
