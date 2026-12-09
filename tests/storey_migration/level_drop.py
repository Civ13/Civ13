"""Removal of a save's upper building levels, on a real map.

  seed      a fresh world with two upper levels and two dug caves over them
            (the order Gaia's save has) builds a room up there, opens the
            caves and leaves a shovel, a ruin map and a ladder in them,
            and saves
  dry       a copy restored with -params drop_upper_levels=dry: reports, saves nothing
  drop      a copy restored with -params drop_upper_levels=1
            (code/modules/multiz/storey_level_drop.dm)
  validate  the same copy with -params validate_save=1 (the outside validator)
  verify    a fresh copy of the result: four levels, the caves moved down with
            everything in them, the room a storey of the surface

  source <byond>/bin/byondsetup
  python3 -B tests/storey_migration/level_drop.py --byond-bin <byond>/bin \\
      --map maps/nomads/nomads_desert.dmm --output <fresh dir>
"""
import argparse
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests' / 'zone_persistence'))
sys.path.insert(0, str(ROOT / 'tests' / 'storey_migration'))
import real_map as zone  # noqa: E402
from migration import plain_run  # noqa: E402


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

    def report_of(case):
        path = case / 'storey_level_drop.json'
        return json.loads(path.read_text(encoding='utf-8')) if path.is_file() else {}

    zone.PROBE = 'tests/storey_migration/migration_probe.dm'
    zone.compile_probe(byond, args.map, output)
    seed = zone.stage(output, 'seed', None)
    outcome = zone.run(byond, seed, {'storey_probe': 'drop_seed'}, args.deadline)
    summary['seed'] = {'result': outcome['result'], 'wall_seconds': outcome['wall_seconds'],
                       'runtime_errors': outcome['runtime_errors']}
    record()
    zone.need(outcome['result'].get('passed'), 'seed failed: %s' % outcome['result'].get('failure'))
    cells = '_'.join(outcome['result']['cells'])

    dry = zone.stage(output, 'dry', None, seed / 'map_saves')
    summary['dry'] = plain_run(byond, dry, 'drop_upper_levels=dry&storey_probe=flag', args.deadline)
    summary['dry']['report'] = report_of(dry)
    record()
    if not summary['dry']['report'].get('ok'):
        summary['failures'].append('dry: %s' % summary['dry']['report'].get('error'))
    if (dry / 'map_saves' / 'save_complete.txt').read_text() != (seed / 'map_saves' / 'save_complete.txt').read_text():
        summary['failures'].append('dry: the dry run saved')

    case = zone.stage(output, 'drop', None, seed / 'map_saves')
    summary['drop'] = plain_run(byond, case, 'drop_upper_levels=1&storey_probe=flag', args.deadline)
    report = report_of(case)
    summary['drop']['report'] = report
    record()
    zone.need(report.get('ok'), 'level removal failed: %s' % report.get('error'))
    result = report.get('result') or {}
    if result.get('maxz_before') != 6 or result.get('maxz_after') != 4:
        summary['failures'].append('drop: expected maxz 6 -> 4, got %s -> %s'
                                   % (result.get('maxz_before'), result.get('maxz_after')))
    stale = sorted(path.name for path in (case / 'map_saves').glob('*.sav') if int(path.stem) > 4)
    if stale or sorted(report.get('stale_files_removed') or []) != ['5.sav', '6.sav']:
        summary['failures'].append('drop: stale level files %s, removed %s' % (stale, report.get('stale_files_removed')))
    fields = result.get('fields') or {}
    if not any(key.endswith('.mark_z') for key in fields):
        summary['failures'].append('drop: the ruin map mark was not moved (%s)' % fields)

    summary['validate'] = plain_run(byond, case, 'validate_save=1', args.deadline)
    validation = json.loads((case / 'validation_result.json').read_text(encoding='utf-8')) \
        if (case / 'validation_result.json').is_file() else {}
    summary['validate']['result'] = validation
    if not validation.get('ok') or not validation.get('full'):
        summary['failures'].append('validate: %s' % (validation.get('error') or 'no full result'))
    record()

    check = zone.stage(output, 'verify', None, case / 'map_saves')
    outcome = zone.run(byond, check, {'storey_probe': 'drop_verify', 'cells': cells}, args.deadline)
    summary['verify'] = {'result': outcome['result'], 'wall_seconds': outcome['wall_seconds'],
                         'runtime_errors': outcome['runtime_errors']}
    if not outcome['result'].get('passed'):
        summary['failures'].append('verify: %s' % (outcome['result'].get('failure') or outcome['result'].get('failed_checks')))
    record()
    print('FAILURES: ' + '; '.join(summary['failures']) if summary['failures'] else 'PASS: upper level removal')
    return 1 if summary['failures'] else 0


if __name__ == '__main__':
    sys.exit(main())
