"""Away workers in a whole world: the real Gaia map, or a copy of a land's save.

Builds a temporary copy of civ13.dme with tests/npc_live_world/probe.dm and runs
DreamDaemon twice from a fresh directory outside the repository:

  work    the world boots (and restores the save copy, when one is given), sleeping
          members are set to work and the game's own away-work process drives them;
          the world is saved while they are up
  resume  a new daemon restores that save by itself; the workers carry on and are
          asleep in their beds after nightfall

Give --save a COPY of a land's map_saves folder, never the live one. Results name
characters by number only. Needs the pinned BYOND (scripts/cloud_byond_setup.sh)
and gcc-multilib for the save library (tools/savestream/build.sh linux).
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
from fixture_compiler_output import compiler_matches  # noqa: E402
from source_export import populated_submodules  # noqa: E402

PROBE = 'tests/npc_live_world/probe.dm'


def configure(output):
    """The repository's config as a persistent world with no reboot hour."""
    for path in subprocess.check_output(['git', '-C', str(ROOT), 'ls-files', '--', 'config'], text=True).splitlines():
        dest = output / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / path, dest)
    config = output / 'config' / 'config.txt'
    text = config.read_text(encoding='utf-8', errors='replace')
    for old, new in (('\nALLOWED_GAMEMODES ALL', '\nALLOWED_GAMEMODES PERSISTENCE'),
                     ('\nPERSISTENCE_REBOOT_HOUR ', '\n#PERSISTENCE_REBOOT_HOUR ')):
        if text.count(old) != 1:
            sys.exit(f'config.txt no longer has one {old.strip()} line')
        text = text.replace(old, new)
    config.write_text(text, encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--save', type=Path, help='a copy of a map_saves folder of Gaia')
    parser.add_argument('--output', type=Path)
    parser.add_argument('--stage', choices=('both', 'work', 'resume'), default='both')
    parser.add_argument('--timeout', type=int, default=3000, help='seconds for each daemon')
    args = parser.parse_args()
    pin = json.loads((ROOT / 'tools/byond/version.json').read_text())['version']
    byond = Path.home() / f'byond-{pin}' / 'byond'
    env = dict(os.environ, BYOND_SYSTEM=str(byond), PATH=f'{byond}/bin:{os.environ["PATH"]}',
               LD_LIBRARY_PATH=f'{byond}/bin:{os.environ.get("LD_LIBRARY_PATH", "")}')
    output = (args.output or Path(tempfile.gettempdir()) / ('civ13-npc-live-' + uuid.uuid4().hex)).resolve()
    if ROOT in output.parents:
        sys.exit('the output holds a copy of a save: keep it outside the repository')
    if args.stage != 'resume' and output.exists() and any(output.iterdir()):
        sys.exit('the output directory must be empty')
    output.mkdir(parents=True, exist_ok=True)
    populated_submodules(str(ROOT))
    library = ROOT / 'tools/savestream/bin/linux'
    if not (library / 'libsavestream.so').exists():
        subprocess.run(['bash', str(ROOT / 'tools/savestream/build.sh'), 'linux'], check=True)

    name = '.npc_live_' + uuid.uuid4().hex
    source = ROOT / (name + '.dme')
    try:
        source.write_text((ROOT / 'civ13.dme').read_text(encoding='utf-8-sig') + f'\n#include "{PROBE}"\n', encoding='utf-8')
        build = subprocess.run(['DreamMaker', '-max_errors', '0', source.name], cwd=ROOT, env=env, capture_output=True, text=True)
        if not compiler_matches(build.stdout + build.stderr, build.returncode, pin):
            print((build.stdout + build.stderr)[-4000:])
            sys.exit(f'expected a clean DreamMaker {pin} build')
        for ext in ('.dmb', '.rsc'):
            shutil.copy2(source.with_suffix(ext), output / ('probe' + ext))
    finally:
        for ext in ('.dme', '.dmb', '.rsc', '.int', '.dyn.rsc', '.lk'):
            (ROOT / (name + ext)).unlink(missing_ok=True)
    for file in library.iterdir():
        shutil.copy2(file, output / file.name)
    if args.stage != 'resume':
        configure(output)
        if args.save:
            shutil.copytree(args.save, output / 'map_saves')
            for path in (output / 'map_saves').iterdir():
                path.chmod(0o644)

    failed = False
    for stage in ('work', 'resume'):
        if args.stage not in ('both', stage):
            continue
        params = f'stage={stage}&restored={1 if args.save or stage == "resume" else 0}'
        result = output / f'result-{stage}.json'
        result.unlink(missing_ok=True)
        try:
            subprocess.run(['DreamDaemon', 'probe.dmb', '-trusted', '-invisible', '-ip', '127.0.0.1', '-params', params, '-log', f'{stage}.log'],
                           cwd=output, env=env, timeout=args.timeout, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except subprocess.TimeoutExpired:
            print(f'{stage}: no end after {args.timeout} s')
        if not result.exists():
            print(f'{stage}: no result; see {output}/{stage}.log')
            return 1
        data = json.loads(result.read_text())
        print(json.dumps(data, indent=1))
        failed = failed or data['failures'] > 0
        if failed:
            break
    print('evidence:', output)
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
