"""Native gateway region fixture: compiles the full DME without maps, runs probe.dm.

python3 tests/region_gateway/run.py --byond-bin <pinned bin> --evidence-dir <fresh dir>
--prepare-only writes the generated sources without invoking BYOND.
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/gameplay_bridge'))
from prepare_native import isolated_startup  # noqa: E402

PREFIX = '.region_gateway_ci'
EXPECTED_CHECKS = 134
EXPECTED_FIRST_JOIN_CHECKS = 15
EXPECTED_COLD_JOIN_CHECKS = 8
EXPECTED_DEATH_CHECKS = 8
EXPECTED_REENTRY_CHECKS = 13


def replace_once(source, old, new):
    if source.count(old) != 1:
        raise ValueError('Missing or ambiguous source anchor: ' + old)
    return source.replace(old, new, 1)


def sources(root=ROOT):
    world, globals_source = isolated_startup(
        (root / 'code/world.dm').read_text(encoding='utf-8'),
        (root / 'code/controllers/mc/globals.dm').read_text(encoding='utf-8'))
    dme = (root / 'civ13.dme').read_text(encoding='utf-8')
    for old, new in [('code\\world.dm', PREFIX + '_world.dm'),
                     ('code\\controllers\\mc\\globals.dm', PREFIX + '_globals.dm')]:
        dme = replace_once(dme, old, new)
    dme = re.sub(r'^#include ".*\.dmm".*$', '', dme, flags=re.M)
    dme += ('\n#include "tests/region_gateway/probe.dm"\n#include "tests/region_gateway/managed_travel.dm"\n'
            '#include "tests/region_gateway/managed_sea.dm"\n#include "tests/region_gateway/managed_reentry.dm"\n'
            '#include "tests/region_gateway/managed_away_reentry.dm"\n')
    return {PREFIX + '_world.dm': world, PREFIX + '_globals.dm': globals_source, PREFIX + '.dme': dme}


def verify_result(result, expected):
    checks = result.get('checks', [])
    if result.get('runtime_error') or len(checks) != expected or len({c['label'] for c in checks}) != expected:
        raise ValueError('Incomplete fixture or unexpected native runtime error')
    failed = [c['label'] for c in checks if not c['passed']]
    if failed != result.get('failed_labels') or failed:
        raise ValueError('Gateway checks failed: ' + ', '.join(failed))


def run_fixture(daemon, evidence, flags, head, mode, expected):
    suffix = '-cold' if mode in ('cold', 'reentry') else ''
    params = 'tested_commit=' + head + (f'&managed_first_join={mode}' if mode else '')
    log = f'runtime{suffix}.log'
    runtime = subprocess.run([str(daemon), PREFIX + '.dmb', '-ip', '127.0.0.1', '-nowebclient', '-invisible', '-close', '-trusted',
                              '-params', params, '-log', log], cwd=evidence, capture_output=True,
                             timeout=120, creationflags=flags)
    (evidence / f'daemon{suffix}.log').write_bytes(runtime.stdout + runtime.stderr)
    check_native(evidence, runtime.returncode, head, expected, suffix)


def check_native(evidence, returncode, head, expected, suffix=''):
    diagnostics = (evidence / f'runtime{suffix}.log').read_text(encoding='utf-8', errors='replace')
    diagnostics += (evidence / f'daemon{suffix}.log').read_text(encoding='utf-8', errors='replace')
    if returncode or re.search(r'runtime error|Bad ref|Bad loc|BUG:|## ERROR:', diagnostics, re.I):
        raise ValueError('Unexpected native diagnostics; inspect retained logs')
    result = json.loads((evidence / f'result{suffix}.json').read_text(encoding='utf-8'))
    print(json.dumps(result, sort_keys=True), flush=True)
    if result.get('commit') != head or 'COMPLETE gateway region fixture' not in diagnostics:
        raise ValueError('Wrong source or missing terminal oracle')
    verify_result(result, expected)
    print('PASS gateway region%s fixture (%d checks)' % (suffix, expected), flush=True)


def run_reentry(daemon, evidence, flags, head):
    from memory_fixture import check_disk_memory

    run_fixture(daemon, evidence, flags, head, 'death', EXPECTED_DEATH_CHECKS)
    run_fixture(daemon, evidence, flags, head, 'reentry', EXPECTED_REENTRY_CHECKS)
    check_disk_memory(evidence, 'first-life-observation.json', 'new-life-observation.json', same_life=False)


def prepare_fixture_copy(evidence, destination):
    destination.mkdir()
    for ext in ('.dmb', '.rsc'):
        shutil.copy2(evidence / (PREFIX + ext), destination / (PREFIX + ext))
    (destination / 'data').mkdir()
    (destination / 'SQL').mkdir()
    shutil.copytree(evidence / 'config/names', destination / 'config/names')
    shutil.copy2(evidence / 'config/config.txt', destination / 'config/config.txt')


def run_source_death(daemon, evidence, flags, head):
    from travel_fixture import verify_source_death_transport

    unsaved = evidence / 'source-unsaved'
    prepare_fixture_copy(evidence, unsaved)
    shutil.copytree(evidence / 'map_saves', unsaved / 'map_saves')
    run_fixture(daemon, unsaved, flags, head, 'source-unsaved', 3)

    committed = evidence / 'source-commit'
    prepare_fixture_copy(evidence, committed)
    shutil.copytree(unsaved / 'map_saves', committed / 'map_saves')
    shutil.copy2(unsaved / 'source-life.json', committed / 'source-life.json')
    run_fixture(daemon, committed, flags, head, 'source-commit', 5)

    for mode, save in (('source-dead', 'map_backups'), ('source-revived', 'map_saves'),
                       ('source-other-land', 'map_backups'), ('source-revived-during-lookup', 'map_backups')):
        cold = evidence / mode
        prepare_fixture_copy(evidence, cold)
        shutil.copytree(committed / save, cold / 'map_saves')
        for name in ('source-life.json', 'source-death.json'):
            shutil.copy2(committed / name, cold / name)
        run_fixture(daemon, cold, flags, head, mode, 2 if mode == 'source-dead' else 1)
    verify_source_death_transport(evidence / 'source-dead')
    retired = evidence / 'source-retired'
    prepare_fixture_copy(evidence, retired)
    shutil.copytree(committed / 'map_backups', retired / 'map_saves')
    for name in ('source-life.json', 'source-death.json'):
        shutil.copy2(committed / name, retired / name)
    shutil.copy2(evidence / 'source-dead/source-retired-revival.json', retired)
    run_fixture(daemon, retired, flags, head, 'source-retired', 3)


def run_away_reentry(daemon, evidence, flags, head):
    from memory_fixture import check_disk_memory
    from travel_fixture import run_managed_travel

    children = run_managed_travel(daemon, evidence, PREFIX, flags, head, away_reentry=True)
    for region, count in (('northamerica', 13), ('southamerica', 17), ('northamerica-cold', 2),
                          ('bedless-source', 1), ('bedless-before-save', 3), ('bedless-after-save', 5),
                          ('bedless-replay', 2), ('bedless-retired-source', 2)):
        check_native(evidence / region, children[region].returncode, head, count)
    check_disk_memory(evidence / 'southamerica', 'away-first-observation.json', 'away-new-observation.json',
                      same_life=False, port=1745)
    live = evidence / 'running-source'
    prepare_fixture_copy(evidence, live)
    children = run_managed_travel(daemon, live, PREFIX, flags, head, away_reentry=True, live_death=True)
    for region, count in (('northamerica', 17), ('southamerica', 21)):
        check_native(live / region, children[region].returncode, head, count)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path)
    parser.add_argument('--evidence-dir', type=Path, required=True)
    parser.add_argument('--prepare-only', action='store_true')
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--first-join', action='store_true', help='run the dedicated first-Join and disk roundtrip fixture')
    modes.add_argument('--managed-travel', action='store_true', help='run the managed on-foot round trip in two native worlds')
    modes.add_argument('--managed-sea', action='store_true', help='run the Gaia sea round trip and automatic managed resume')
    modes.add_argument('--managed-reentry', action='store_true', help='run normal managed death and re-entry across a cold restart')
    modes.add_argument('--managed-away-reentry', action='store_true', help='run managed death and assigned-bed re-entry in another region')
    args = parser.parse_args()
    if not args.prepare_only and not args.byond_bin:
        parser.error('Explicit pinned BYOND bin required for native execution')
    evidence = args.evidence_dir.resolve()
    if evidence.exists() and any(evidence.iterdir()):
        raise ValueError('Preserve existing evidence')
    evidence.mkdir(parents=True, exist_ok=True)
    generated = sources()
    for name, value in generated.items():
        (evidence / name).write_text(value, encoding='utf-8', newline='\n')
    if args.prepare_only:
        print('PASS source preparation; native compilation/runtime UNRUN')
        return
    owned = [ROOT / p for p in generated] + [ROOT / (PREFIX + ext) for ext in ('.dmb', '.rsc')]
    if any(p.exists() for p in owned):
        raise ValueError('Preserve existing generated probe files')
    binary = args.byond_bin.resolve()
    flags = subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0
    head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    pin = json.loads((ROOT / 'tools/byond/version.json').read_text(encoding='utf-8'))
    version = '%s.%s' % (pin['major'], pin['minor']) if 'major' in pin else str(pin.get('version', ''))
    try:
        for name, value in generated.items():
            (ROOT / name).write_text(value, encoding='utf-8', newline='\n')
        compiler = binary / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
        build = subprocess.run([str(compiler), '-max_errors', '0', PREFIX + '.dme'], cwd=ROOT,
                               capture_output=True, text=True, timeout=300, creationflags=flags)
        log = build.stdout + build.stderr
        (evidence / 'compile.log').write_text(log, encoding='utf-8')
        print(log, flush=True)
        if build.returncode or (version and version not in log) or '0 errors, 0 warnings' not in log:
            raise ValueError('Pinned compilation failed')
        for ext in ('.dmb', '.rsc'):
            shutil.copy2(ROOT / (PREFIX + ext), evidence / (PREFIX + ext))
        shutil.copytree(ROOT / 'config/names', evidence / 'config/names')
        (evidence / 'config/config.txt').write_text('# Offline gateway region fixture\n', encoding='utf-8')
        (evidence / 'SQL').mkdir()
        (evidence / 'data').mkdir()
        daemon = binary / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
        if args.first_join:
            from memory_fixture import check_disk_memory

            run_fixture(daemon, evidence, flags, head, '1', EXPECTED_FIRST_JOIN_CHECKS)
            run_fixture(daemon, evidence, flags, head, 'cold', EXPECTED_COLD_JOIN_CHECKS)
            check_disk_memory(evidence, 'first-life-observation.json', 'restored-life-observation.json', same_life=True)
            reentry = evidence / 'managed-reentry'
            prepare_fixture_copy(evidence, reentry)
            run_reentry(daemon, reentry, flags, head)
            run_source_death(daemon, evidence, flags, head)
        elif args.managed_reentry:
            run_reentry(daemon, evidence, flags, head)
        elif args.managed_away_reentry:
            run_away_reentry(daemon, evidence, flags, head)
        elif args.managed_travel or args.managed_sea:
            from travel_fixture import run_managed_travel
            children = run_managed_travel(daemon, evidence, PREFIX, flags, head, sea=args.managed_sea)
            checks = (('gaia', 9), ('atlantic', 9)) if args.managed_sea else (('northamerica', 12), ('southamerica', 8))
            for region, count in checks:
                check_native(evidence / region, children[region].returncode, head, count)
            if args.managed_travel:
                away = evidence / 'away-reentry'
                away.mkdir()
                for ext in ('.dmb', '.rsc'):
                    shutil.copy2(evidence / (PREFIX + ext), away / (PREFIX + ext))
                shutil.copytree(evidence / 'config', away / 'config')
                run_away_reentry(daemon, away, flags, head)
        else:
            run_fixture(daemon, evidence, flags, head, '', EXPECTED_CHECKS)
    finally:
        for path in owned:
            path.unlink(missing_ok=True)


if __name__ == '__main__':
    main()
