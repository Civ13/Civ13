"""Removal of a save's underground levels once its caves are on storeys, on a real map.

  seed      a fresh world with its compiled cave (z 1) and a deeper cave added
            over it opens a cell under one surface tile on each, leaves shovels,
            a ruin map and a ladder down there, and saves
  early     a copy restored with -params drop_underground_levels=dry before the
            cave migration: refuses, naming what is still down there
  migrate   a copy restored with -params migrate_caves=1
            (code/modules/multiz/storey_cave_migration.dm)
  dry       that copy with -params drop_underground_levels=dry: reports, saves nothing
  drop      that copy with -params drop_underground_levels=1
            (code/modules/multiz/storey_underground_drop.dm)
  validate  the same copy with -params validate_save=1 (the outside validator)
  verify    a fresh copy of the result: no cave level, the caves retired and
            staying so, everything on rock storeys of the surface

  source <byond>/bin/byondsetup
  python3 -B tests/storey_migration/underground_drop.py --byond-bin <byond>/bin \\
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

    def report_of(case, name):
        path = case / name
        return json.loads(path.read_text(encoding='utf-8')) if path.is_file() else {}

    def generation(case):
        return (case / 'map_saves' / 'save_complete.txt').read_text()

    zone.PROBE = 'tests/storey_migration/migration_probe.dm'
    zone.compile_probe(byond, args.map, output)
    seed = zone.stage(output, 'seed', None)
    outcome = zone.run(byond, seed, {'storey_probe': 'cave_seed'}, args.deadline)
    summary['seed'] = {'result': outcome['result'], 'wall_seconds': outcome['wall_seconds'],
                       'runtime_errors': outcome['runtime_errors']}
    record()
    zone.need(outcome['result'].get('passed'), 'seed failed: %s' % outcome['result'].get('failure'))
    cells = '_'.join(outcome['result']['cells'])
    seed_maxz = outcome['result']['seed_levels']['maxz']

    early = zone.stage(output, 'early', None, seed / 'map_saves')
    summary['early'] = plain_run(byond, early, 'drop_underground_levels=dry', args.deadline)
    summary['early']['report'] = report_of(early, 'underground_level_drop.json')
    record()
    if summary['early']['report'].get('ok') or 'migrate_caves' not in (summary['early']['report'].get('error') or ''):
        summary['failures'].append('early: the drop did not refuse unmigrated caves: %s' % summary['early']['report'])

    case = zone.stage(output, 'drop', None, seed / 'map_saves')
    summary['migrate'] = plain_run(byond, case, 'migrate_caves=1', args.deadline)
    migrated = report_of(case, 'cave_migration.json')
    summary['migrate']['report'] = migrated
    record()
    zone.need(migrated.get('ok'), 'cave migration failed: %s' % migrated.get('error'))

    dry = zone.stage(output, 'dry', None, case / 'map_saves')
    summary['dry'] = plain_run(byond, dry, 'drop_underground_levels=dry', args.deadline)
    summary['dry']['report'] = report_of(dry, 'underground_level_drop.json')
    record()
    if not summary['dry']['report'].get('ok'):
        summary['failures'].append('dry: %s' % summary['dry']['report'].get('error'))
    if generation(dry) != generation(case):
        summary['failures'].append('dry: the dry run saved')

    summary['drop'] = plain_run(byond, case, 'drop_underground_levels=1', args.deadline)
    report = report_of(case, 'underground_level_drop.json')
    summary['drop']['report'] = report
    record()
    zone.need(report.get('ok'), 'underground level removal failed: %s' % report.get('error'))
    result = report.get('result') or {}
    if result.get('maxz_before') != seed_maxz or result.get('maxz_after') != seed_maxz - 1:
        summary['failures'].append('drop: expected maxz %s -> %s, got %s -> %s'
                                   % (seed_maxz, seed_maxz - 1, result.get('maxz_before'), result.get('maxz_after')))
    if result.get('compiled_level_retired') != 1 or (result.get('caves_after') or []) != []:
        summary['failures'].append('drop: the compiled cave was not retired: %s' % result)
    stale = sorted(path.name for path in (case / 'map_saves').glob('*.sav') if int(path.stem) > seed_maxz - 1)
    if stale or not report.get('stale_files_removed'):
        summary['failures'].append('drop: stale level files %s, removed %s' % (stale, report.get('stale_files_removed')))
    fields = result.get('fields') or {}
    if not any(key.endswith('.mark_z') for key in fields):
        summary['failures'].append('drop: the ruin map mark was not moved (%s)' % fields)

    summary['validate'] = plain_run(byond, case, 'validate_save=1', args.deadline)
    validation = report_of(case, 'validation_result.json')
    summary['validate']['result'] = validation
    if not validation.get('ok') or not validation.get('full'):
        summary['failures'].append('validate: %s' % (validation.get('error') or 'no full result'))
    record()

    check = zone.stage(output, 'verify', None, case / 'map_saves')
    outcome = zone.run(byond, check, {'storey_probe': 'cave_verify', 'cells': cells}, args.deadline)
    summary['verify'] = {'result': outcome['result'], 'wall_seconds': outcome['wall_seconds'],
                         'runtime_errors': outcome['runtime_errors']}
    if not outcome['result'].get('passed'):
        summary['failures'].append('verify: %s' % (outcome['result'].get('failure') or outcome['result'].get('failed_checks')))
    record()
    print('FAILURES: ' + '; '.join(summary['failures']) if summary['failures'] else 'PASS: underground level removal')
    return 1 if summary['failures'] else 0


if __name__ == '__main__':
    sys.exit(main())
