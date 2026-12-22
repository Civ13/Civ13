"""The persistent station on her real map: saved, loaded in a new process and saved again.

Builds a temporary copy of civ13.dme with maps/EFT/station_extended.dmm selected
and probe.dm appended, and runs three fresh DreamDaemon processes on the pinned
BYOND, each in its own folder under a temporary evidence folder:

  write  a new station is saved untouched (no cell of her may be written), then
         a known set of things is changed and she is saved again
  read   that save is loaded: the known changes are back exactly, and saving it
         again writes the same cells; then a crew member leaves on the shuttle
         and she is saved with the shuttle away
  away   that save is loaded: the shuttle is out, flies in again and brings the
         crew member back

It prints the size of each save, the cells in it and the save and load times.
No client connects and nothing outside the evidence folder is written.

    source <byond>/bin/byondsetup
    python3 tests/persistent_station/run.py --byond-bin <byond>/bin

--negative-control NAME breaks one thing in the built copy and passes when the
probe notices. --savestream-bin names a folder with libsavestream.so and
savestream_helper (tools/savestream/build.sh linux) to save as a server does;
without it levels are written as BYOND savefiles, which takes longer.
"""
import argparse
import collections
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/zone_persistence'))
import real_map  # noqa: E402

MAP = 'maps/EFT/station_extended.dmm'
MODES = ('write', 'read', 'away')
# name: (file, text, replacement, the case that must notice)
BATTERY = 'code/modules/1713/machinery/batteries.dm'
RECORD = 'code/modules/station_persistence/station_record.dm'
CONTROLS = {
    'batteries-run-on': (BATTERY, '\t\tif (!world_stands_still()) // persistence/map_record.dm\n\t\t\tsettle_tick()\n', '\t\tsettle_tick()\n', 'write'),
    'budget-forgotten': (RECORD, '\tC.budget = text2num(saved["budget"])\n', '', 'read'),
    'count-too-early': ('code/modules/persistence/saving.dm', '\t\t\twhile(base.passed_cells != passed)\n\t\t\tsparse_cells += passed\n', '\t\t\twhile(FALSE)\n\t\t\tsparse_cells += passed\n', 'write'),
    'shuttle-forgets-time': (RECORD, '\tclock_left = station_record_list(record["left"])\n', '\tclock_left = list()\n', 'read'),
}


def words(rows):
    """What a cell says, without what is not kept on purpose.

    References and how fast a thing last slid belong to one process, and a door
    on an upper deck never blocks the view of the decks under it once it is
    loaded (storey_fitting_show). A lazy reference (core/) to something the map
    gives back names it anew, and notes where it is now.
    """
    found = [re.sub(r'\[0x[0-9a-f]+\]', '[]', re.sub(r'^again \d+', 'again', row)) for row in rows or ()]
    left_out = ('glide_size=', 'target_id=', 'last_x=', 'last_y=', 'last_z=')
    if any(row.startswith('storey_fitting=') for row in found):
        left_out += ('opacity=',)
    return collections.Counter(row for row in found if not row.startswith(left_out))


def compare(before, after, cells):
    """The cells among cells whose saved text differs, each with what went and what came.

    A cell with a person on it is left out: a body wakes with its senses and
    signs worked out anew, and the probe checks people by what they own and are.
    """
    different = {}
    for cell in cells:
        old, new = words(before.get(cell)), words(after.get(cell))
        if '/mob/living/human' in old | new:
            continue
        if old != new:
            different[cell] = {'gone': sorted((old - new).elements())[:12], 'came': sorted((new - old).elements())[:12]}
    return different


def inventory(case, name):
    return json.loads((case / f'inventory-{name}.json').read_text(encoding='utf-8', errors='replace'))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--savestream-bin', type=Path)
    parser.add_argument('--negative-control', choices=sorted(CONTROLS))
    parser.add_argument('--why', action='store_true', help='only save the untouched station, and say what changed in each cell it wrote')
    parser.add_argument('--output', type=Path, help='fresh evidence folder (default: a temporary one)')
    parser.add_argument('--deadline', type=int, default=900)
    args = parser.parse_args()
    byond = args.byond_bin.resolve(strict=True)
    savestream = args.savestream_bin.resolve(strict=True) if args.savestream_bin else None
    output = args.output.resolve() if args.output else Path(tempfile.mkdtemp(prefix='civ13-persistent-station-'))
    output.mkdir(parents=True, exist_ok=True)
    print('Evidence:', output, flush=True)
    real_map.PROBE = 'tests/persistent_station/probe.dm'
    changed = None
    if args.negative_control:
        file, text, replacement, _ = CONTROLS[args.negative_control]
        changed = ROOT / file
        original = changed.read_bytes()
        source = original.decode('utf-8')
        if source.count(text) != 1:
            raise SystemExit(f'{args.negative_control}: its text is not once in {file}')
        changed.write_bytes(source.replace(text, replacement).encode('utf-8'))
    try:
        real_map.compile_probe(byond, MAP, output)
    finally:
        if changed:
            changed.write_bytes(original)
    problems = []
    saves = None
    if args.why:
        case = real_map.stage(output, 'write', savestream)
        result = real_map.run(byond, case, {'real_mode': 'write', 'why': 1}, args.deadline)['result']
        print(json.dumps({key: result.get(key) for key in ('failure', 'failed', 'fresh_cells', 'drift', 'unsaved', 'links')}, indent=1))
        return
    before = {}
    results = {}
    for mode in MODES:
        case = real_map.stage(output, mode, savestream, saves)
        (case / 'before.json').write_text(json.dumps(before), encoding='utf-8')
        outcome = real_map.run(byond, case, {'real_mode': mode}, args.deadline)
        result = results[mode] = outcome['result']
        found = [f'{mode}: {row}' for row in result['failed']]
        if result['failure']:
            found.append(f"{mode}: {result['failure']}")
        found += [f'{mode}: runtime error {row} x{count}' for row, count in outcome['runtime_errors'].items()]
        if mode == 'write' and not result['failure']:
            if result['fresh_cells'] or result['fresh_plain']:
                drift = sorted(result['fresh_cells'])
                found.append(f"write: an untouched station wrote {len(drift)} cells ({' '.join(drift[:12])})")
            unknown = sorted(set(result['changed_cells']) - set(result['known']))
            if unknown:
                found.append(f"write: cells nobody changed were written: {' '.join(unknown[:20])}")
            missed = sorted(set(result['known']) - set(result['changed_cells']) - {result['built']})
            if missed:
                found.append(f"write: changed cells were not written: {' '.join(missed)}")
            if result['changed_vacuum']:
                found.append(f"write: {result['changed_vacuum']} cells of empty space were written")
        if mode == 'read' and not result['failure']:
            old = results['write']
            saved = inventory(output / 'write', 'changed')
            for name, rows in (('loaded', old['changed_cells']), ('again', old['changed_cells'])):
                different = compare(saved, inventory(case, name), rows)
                (output / f'different-{name}.json').write_text(json.dumps(different, indent=1), encoding='utf-8')
                for cell, row in list(different.items())[:12]:
                    found.append(f'read: cell {cell} is not as saved when {name}: {json.dumps(row)[:400]}')
            extra = set(result['again_cells']) ^ set(old['changed_cells'])
            if extra:
                found.append(f"read: saving the loaded station again wrote other cells: {' '.join(sorted(extra)[:20])}")
        if mode == 'away' and not result['failure']:
            left = inventory(output / 'read', 'away')
            different = compare(left, inventory(case, 'loaded'), results['read']['away_cells'])
            (output / 'different-away.json').write_text(json.dumps(different, indent=1), encoding='utf-8')
            for cell, row in list(different.items())[:12]:
                found.append(f'away: cell {cell} is not as saved: {json.dumps(row)[:400]}')
        for line in found:
            print('  ' + line, flush=True)
        for name in ('fresh', 'changed', 'again', 'away', 'drifting'):
            if f'{name}_bytes' in result:
                print(f"  {name}: {len(result[f'{name}_cells'])} cells and {result[f'{name}_plain']} as templates, "
                      f"{result[f'{name}_bytes']} bytes (level {result[f'{name}_level_bytes']}, round {result[f'{name}_round_bytes']}), "
                      f"saved in {result[f'{name}_seconds']} s", flush=True)
        for line in outcome['phase_lines']:
            print('  ' + line)
        print(f"{'FAIL' if found else 'PASS'} {mode}: {len(result['checks'])} checks, {outcome['wall_seconds']} s, "
              f"peak {outcome['peak_mib']} MiB", flush=True)
        problems += found
        saves = case / 'map_saves'
        before = {key: value for key, value in {**before, **result}.items() if not key.endswith('_cells')}
        if result['failure'] or (args.negative_control and found):
            break
    (output / 'summary.json').write_text(json.dumps({'problems': problems, 'results': results}, indent=1), encoding='utf-8')
    if args.negative_control:
        wanted = CONTROLS[args.negative_control][3]
        caught = any(line.startswith(wanted + ':') for line in problems)
        print(f"{'PASS' if caught else 'FAIL'}: control {args.negative_control} was {'caught' if caught else 'missed'}")
        raise SystemExit(0 if caught else 1)
    if problems:
        raise SystemExit(f'FAIL: {len(problems)} problems; see {output}')
    if not args.output:
        shutil.rmtree(output, ignore_errors=True)
    print('PASS: persistent station')


if __name__ == '__main__':
    main()
