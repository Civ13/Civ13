"""Native probe for player houses in factions (faction_houses.dm).

Builds the faction recruitment fixture (tests/faction_recruitment/run.py: the
production recruitment, membership, roster, owner-key and leaving code with
small stubs), adds faction_houses.dm through it, and swaps in this probe's
scenarios: characters of one account join, leave and lead as one house, older
roster rows are merged into houses, and a lone character is a house of one.
DreamDaemon runs it with -trusted on port 0 (no clients) and the probe writes
result.txt.
"""
import argparse
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent

_spec = importlib.util.spec_from_file_location('faction_recruitment_run', ROOT / 'tests/faction_recruitment/run.py')
recruitment = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(recruitment)
HOUSES = recruitment.HOUSES
RESEARCH = recruitment.RESEARCH

# Each control breaks one house rule; the probe must then fail.
CONTROLS = {
    'kin': (HOUSES, '\t\tif (!QDELETED(H) && H.stat != DEAD && faction_house_key(H) == house)\n', '\t\tif (FALSE)\n'),
    'one-roster': (HOUSES, '\t\t\tif (islist(best_row) && best_row[1] != faction)\n', '\t\t\tif (FALSE)\n'),
    'slot-merge': (HOUSES, '\t\t\tif (!house || house == key)\n\t\t\t\tcontinue\n', '\t\t\tif (TRUE)\n\t\t\t\tcontinue\n'),
    'shared-seat': (RESEARCH, '(istype(seat) && !QDELETED(seat) && faction_house_shares(seat, H))', '(FALSE)'),
    'captive': (HOUSES, '\t\tif (H.restrained())\n', '\t\tif (FALSE)\n'),
    'house-cooldown': (HOUSES, '\treturn islist(row) && isnum(row[faction]) && row[faction] > world.realtime\n', '\treturn FALSE\n'),
    'follow': (HOUSES, '\tif (pledge && H.civilization != pledge)\n', '\tif (FALSE)\n'),
}
# 'follow' lives in faction_roster.dm.
CONTROLS['follow'] = (recruitment.ROSTER, CONTROLS['follow'][1], CONTROLS['follow'][2])


def build(directory, control):
    # The recruitment fixture applies its own controls; ours are applied here.
    saved = recruitment.CONTROLS
    recruitment.CONTROLS = CONTROLS
    try:
        recruitment.build(directory, control)
    finally:
        recruitment.CONTROLS = saved
    stubs = (ROOT / 'tests/faction_recruitment/probe.dm').read_text(encoding='utf-8').replace('\r\n', '\n')
    stubs = stubs.split('/world/New()', 1)[0]
    scenarios = (HERE / 'probe.dm').read_text(encoding='utf-8').replace('\r\n', '\n')
    (directory / 'probe.dm').write_text(stubs + scenarios, encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--negative-control', choices=CONTROLS)
    args = parser.parse_args()
    exe = '.exe' if os.name == 'nt' else ''
    compiler = args.byond_bin / (('dm' if os.name == 'nt' else 'DreamMaker') + exe)
    daemon = args.byond_bin / (('dd' if os.name == 'nt' else 'DreamDaemon') + exe)
    with tempfile.TemporaryDirectory(prefix='faction_houses_') as temp:
        directory = Path(temp)
        build(directory, args.negative_control)
        compiled = subprocess.run([str(compiler), '-max_errors', '0', 'fixture.dme'], cwd=directory, capture_output=True, text=True, timeout=300)
        if compiled.returncode != 0 or ' 0 errors' not in compiled.stdout:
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
