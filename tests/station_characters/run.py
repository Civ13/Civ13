"""Characters of the persistent station in a running world.

Builds the production game types with normal startup disabled and runs
tests/station_characters/probe.dm on a small world: a crew member with a post,
a badge, a headset, things in a satchel and wounds leaves on the station
shuttle, is built from the record in a region of the main world and compared
part by part, and comes back aboard the station with the same post and badge.

    python3 tests/station_characters/run.py --byond-bin ~/byond-516.1693/byond/bin

The build and run steps are those of tests/sparse_baselines/run.py.
"""
import argparse
import importlib.util
from pathlib import Path
import shutil
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
PEOPLE = 'code/modules/station_persistence/station_characters.dm'
RECORD = 'code/modules/persistence/region_travel.dm'
# Each control breaks one part and must fail its own assertion.
CONTROLS = {
    'not-put-away': (PEOPLE, '\taway_crew[key] = row\n', '', 'FAIL: the character is put away'),
    'badge-forgotten': (PEOPLE, '\t\tif (B.saved_owner == key && !B.owner)\n', '\t\tif (FALSE)\n', 'FAIL: the badge is theirs again'),
    'post-forgotten': (PEOPLE, '\tM.post = M.head ?', '\tM.post = TRUE ?', 'FAIL: the post is theirs again'),
}

spec = importlib.util.spec_from_file_location('sparse_baselines_run', ROOT / 'tests/sparse_baselines/run.py')
harness = importlib.util.module_from_spec(spec)
spec.loader.exec_module(harness)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--negative-control', choices=sorted(CONTROLS))
    parser.add_argument('--expected-byond-version', default='516.1693')
    args = parser.parse_args()
    byond = args.byond_bin.resolve()
    output = Path(tempfile.mkdtemp(prefix='civ13-station-characters-'))
    print(f'Evidence: {output}', flush=True)
    control = CONTROLS.get(args.negative_control)
    built = harness.build(ROOT, byond, args.expected_byond_version, output / 'build', [HERE / 'probe.dm'], control)
    result = harness.run(byond, built, output / 'run', 'characters', answer='station_characters_result.txt')
    print(result, flush=True)
    if not result.startswith(control[3] if control else 'PASS:'):
        raise SystemExit('Station characters probe failed')
    if control:
        print('PASS: negative control failed as expected')
    shutil.rmtree(output, ignore_errors=True)


if __name__ == '__main__':
    main()
