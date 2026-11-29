"""Native faction membership and recruitment-authority probe (#4237 stage 1).

Compiles the production faction_membership.dm, faction_houses.dm,
faction_leaving_proc() and faction_depart() from factions.dm and is_faction_leader() from research_faction.dm with small stubs
into a temporary fixture. DreamDaemon runs it with -trusted on port 0 (no
clients) and the probe writes result.txt.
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
MEMBERSHIP = 'code/game/mob/groups/faction_membership.dm'
FACTIONS = 'code/game/mob/groups/factions.dm'
RESEARCH = 'code/modules/research_tree/research_faction.dm'
HOUSES = 'code/game/mob/groups/faction_houses.dm'

# Each control breaks one rule; the probe must then fail.
CONTROLS = {
    'cooldown': (MEMBERSHIP, '\tif (faction_rejoin_blocked(faction))\n', '\tif (FALSE)\n'),
    'privileges': (HOUSES, '\t\tH.clear_faction_privileges()\n\t\tH.civilization = faction\n', '\t\tH.civilization = faction\n'),
    'leader_flag': (MEMBERSHIP, '\tif (perm == FACTION_PERM_MANAGEMENT || perm == FACTION_PERM_RECRUITMENT)\n\t\treturn FALSE\n', '\tif (H.leader)\n\t\treturn TRUE\n'),
    'switch': (MEMBERSHIP, '\tif (civilization && civilization != "none" && !allow_switch)\n', '\tif (FALSE)\n'),
}


def read(path, control=None):
    text = (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')
    return _projection.apply_control(text, path, control, CONTROLS)


def build(directory, control):
    (directory / 'membership.dm').write_text(read(MEMBERSHIP, control), encoding='utf-8')
    factions = read(FACTIONS, control)
    (directory / 'leaving.dm').write_text(proc_text(factions, '/mob/living/human/proc/faction_leaving_proc()') + '\n' + proc_text(factions, '/mob/living/human/proc/faction_depart('), encoding='utf-8')
    (directory / 'houses.dm').write_text(read(HOUSES, control), encoding='utf-8')
    (directory / 'leader.dm').write_text(proc_text(read(RESEARCH, control), '/obj/map_metadata/proc/is_faction_leader('), encoding='utf-8')
    shutil.copy(HERE / 'probe.dm', directory / 'probe.dm')
    (directory / 'fixture.dme').write_text(''.join(f'#include "{name}"\n' for name in ('probe.dm', 'membership.dm', 'houses.dm', 'leaving.dm', 'leader.dm')), encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--negative-control', choices=CONTROLS)
    args = parser.parse_args()
    exe = '.exe' if os.name == 'nt' else ''
    compiler = args.byond_bin / (('dm' if os.name == 'nt' else 'DreamMaker') + exe)
    daemon = args.byond_bin / (('dd' if os.name == 'nt' else 'DreamDaemon') + exe)
    with tempfile.TemporaryDirectory(prefix='faction_membership_') as temp:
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
