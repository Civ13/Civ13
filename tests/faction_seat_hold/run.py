"""Native probe: a leader who leaves the land keeps the seat for their house.

Compiles the production faction_seat_hold.dm, faction_membership.dm and
faction_houses.dm (with faction_depart() from factions.dm) with small stubs (offices state, clock, roster account) into
a temporary fixture. DreamDaemon runs it with -trusted on port 0 (no clients)
and the probe writes result.txt. It does not run the full game, region travel
or a save/load.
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
HOLD = 'code/game/mob/groups/faction_seat_hold.dm'
MEMBERSHIP = 'code/game/mob/groups/faction_membership.dm'
HOUSES = 'code/game/mob/groups/faction_houses.dm'
RESEARCH = 'code/modules/research_tree/research_faction.dm'
FACTIONS = 'code/game/mob/groups/factions.dm'

# Each control breaks one rule; the probe must then fail.
CONTROLS = {
    'no_hold': (HOLD, '\tR["away_leader"] = list(house, recruitment_now())\n', '\tR -= "away_leader"\n'),
    'no_block': (HOLD, '\treturn !H || faction_house_key(H) != row[1]\n', '\treturn FALSE\n'),
    'no_kin': (HOLD, '\t\t\t\tciv_data[4] = H\n\t\t\t\treturn\n', '\t\t\t\tbreak\n'),
}


def read(path, control=None):
    text = (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')
    return _projection.apply_control(text, path, control, CONTROLS)


def build(directory, control):
    (directory / 'hold.dm').write_text(read(HOLD, control), encoding='utf-8')
    (directory / 'membership.dm').write_text(read(MEMBERSHIP, control), encoding='utf-8')
    (directory / 'houses.dm').write_text(read(HOUSES, control), encoding='utf-8')
    (directory / 'leader.dm').write_text(_projection.proc_text(read(RESEARCH, control), '/obj/map_metadata/proc/is_faction_leader('), encoding='utf-8')
    factions = read(FACTIONS, control)
    (directory / 'leaving.dm').write_text(_projection.proc_text(factions, '/mob/living/human/proc/faction_leaving_proc()') + '\n' + _projection.proc_text(factions, '/mob/living/human/proc/faction_depart('), encoding='utf-8')
    shutil.copy(HERE / 'probe.dm', directory / 'probe.dm')
    (directory / 'fixture.dme').write_text(''.join(f'#include "{name}"\n' for name in ('probe.dm', 'membership.dm', 'houses.dm', 'leaving.dm', 'leader.dm', 'hold.dm')), encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--negative-control', choices=CONTROLS)
    args = parser.parse_args()
    exe = '.exe' if os.name == 'nt' else ''
    compiler = args.byond_bin / (('dm' if os.name == 'nt' else 'DreamMaker') + exe)
    daemon = args.byond_bin / (('dd' if os.name == 'nt' else 'DreamDaemon') + exe)
    with tempfile.TemporaryDirectory(prefix='faction_seat_hold_') as temp:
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
