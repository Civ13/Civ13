"""Native probe: a faction seat whose character the save cannot write is vacated.

Compiles the production durable_faction_seats.dm and faction_leader_record()
from faction_membership.dm with small stubs into a temporary fixture.
DreamDaemon runs it with -trusted on port 0 (no clients) and the probe writes
result.txt. It does not run the full game or a save/load.
"""
import argparse
import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent

_spec = importlib.util.spec_from_file_location('fixture_source_projection', ROOT / 'scripts/fixture_source_projection.py')
_projection = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_projection)
proc_text = _projection.proc_text
SEATS = 'code/modules/persistence/durable_faction_seats.dm'
MEMBERSHIP = 'code/game/mob/groups/faction_membership.dm'

# Each control breaks one rule; the probe must then fail.
CONTROLS = {
    'deleted': (SEATS, '\treturn !QDELETED(A) && get_turf(A)', '\treturn get_turf(A)'),
    'director': (SEATS, '\t\tif(durable_seat_writable(director))\n', '\t\tif(TRUE)\n'),
}


def read(path, control=None):
    text = (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')
    return _projection.apply_control(text, path, control, CONTROLS)


def build(directory, control):
    (directory / 'seats.dm').write_text(read(SEATS, control), encoding='utf-8')
    (directory / 'record.dm').write_text(proc_text(read(MEMBERSHIP, control), '/obj/map_metadata/proc/faction_leader_record('), encoding='utf-8')
    shutil.copy(HERE / 'probe.dm', directory / 'probe.dm')
    (directory / 'fixture.dme').write_text(''.join(f'#include "{name}"\n' for name in ('probe.dm', 'record.dm', 'seats.dm')), encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--negative-control', choices=CONTROLS)
    args = parser.parse_args()
    exe = '.exe' if os.name == 'nt' else ''
    compiler = args.byond_bin / (('dm' if os.name == 'nt' else 'DreamMaker') + exe)
    daemon = args.byond_bin / (('dd' if os.name == 'nt' else 'DreamDaemon') + exe)
    with tempfile.TemporaryDirectory(prefix='faction_seats_') as temp:
        directory = Path(temp)
        build(directory, args.negative_control)
        compiled = subprocess.run([str(compiler), '-max_errors', '0', 'fixture.dme'], cwd=directory, capture_output=True, text=True, timeout=300)
        if compiled.returncode != 0 or ' 0 errors, 0 warnings' not in compiled.stdout:
            print(compiled.stdout + compiled.stderr)
            return 2
        subprocess.run([str(daemon), 'fixture.dmb', '0', '-trusted', '-invisible', '-close', '-logself'], cwd=directory, capture_output=True, text=True, timeout=120)
        result = directory / 'result.txt'
        text = result.read_text(encoding='utf-8') if result.exists() else 'FAIL: probe wrote no result\n'
    print(text.strip())
    passed = text.strip().endswith('PASS')
    if args.negative_control:
        print('control reached its failure' if not passed else 'CONTROL DID NOT FAIL')
        return 0 if not passed else 1
    return 0 if passed else 1


if __name__ == '__main__':
    sys.exit(main())
