"""A shared build lays a land as its own build does, and each loads the other's save, on the engine.

Compiles civ13.dme twice with the live handover's probe appended: once with one map compiled in,
once as a shared build (scripts/shard-group/region_maps.py) that holds it and a second map. Then

  switch   a world on its own build is filled and hands over to a standby on the shared build
  back     a world on the shared build is filled and hands over to a standby on its own build
  loads    each of those saves is loaded by both builds; what stands in them must be the same,
           apart from what also differs between loads by one build (chance; a value that only one thing has
           can still differ by chance, so look at difference.json before you blame the build)
  refuse   a shared build whose config.txt names no known land ends at once

No client connects. Linux only, by hand, about four minutes.

    source <byond>/bin/byondsetup
    python3 tests/region_maps/run.py --byond-bin <byond>/bin --savestream-bin core/tools/savestream/bin/linux
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import importlib.util
from pathlib import Path
import shutil
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/shard-group'))
spec = importlib.util.spec_from_file_location('live_handoff_run', ROOT / 'tests/live_handoff/run.py')
handoff = importlib.util.module_from_spec(spec)
spec.loader.exec_module(handoff)
import region_maps  # noqa: E402

real_map, need = handoff.real_map, handoff.need
LAND = 'tested-land'


def compile_builds(byond, land_map, other_map, output):
    """The folders of both builds, compiled one after the other."""
    real_map.PROBE = 'tests/live_handoff/probe.dm'
    folders = {name: output / name for name in ('own', 'shared')}
    generated = ROOT / region_maps.FOLDER
    need(not generated.exists(), f'{generated} is in the way')
    for folder in folders.values():
        folder.mkdir()
    real_map.compile_probe(byond, land_map, folders['own'])
    try:
        lands, own = region_maps.write_sources(ROOT, {LAND: ROOT / land_map, 'other-land': ROOT / other_map})
        need(LAND in lands and not own, f'the maps need builds of their own: {own}')
        real_map.compile_probe(byond, region_maps.includes(), folders['shared'])
    finally:
        shutil.rmtree(generated)
    return folders


class Bench(handoff.Bench):
    def use(self, case, build):
        """Put a build in a world's folder for the next world that starts there."""
        for suffix in ('.dmb', '.rsc'):
            target = case / ('region' + suffix)
            target.unlink(missing_ok=True)  # a running world keeps the file it has open
            shutil.copy2(self.builds[build] / ('probe' + suffix), target)

    def stage(self, name, build, saves=None, land=LAND):
        self.output_for(build)
        case = handoff.stage(self.output, name, self.savestream, saves)
        self.use(case, build)
        with (case / 'config/config.txt').open('a') as config:
            config.write(f'REGION_MAP {land}\n')
        return case

    def output_for(self, build):
        for suffix in ('.dmb', '.rsc'):  # real_map.stage takes the probe from the output folder
            if not (self.output / ('probe' + suffix)).exists():
                shutil.copy2(self.builds[build] / ('probe' + suffix), self.output)

    def switch(self, name, before, after):
        case = self.stage(name, before)
        old = self.start(case, 'old', things=self.args.things)
        handoff.file_when_there(case / 'old-filled.json', self.args.deadline, old)
        self.use(case, after)
        new = self.start(case, 'new', standby=True)
        self.waiting(new)
        print(f'{name}: {before} build to {after} build', self.handover(old, new, False), flush=True)
        handoff.file_when_there(case / 'new-surveyed.json', self.args.deadline, new)
        old.kill()
        new.kill()
        return case

    def load(self, name, build, before):
        case = self.stage(name, build, before / 'finished-save')
        intent = (case / 'map_saves/restart_intent.json').rename(case / 'intent.json')
        new = self.start(case, 'load', standby=True, seed=sum(name.encode()))  # each load has its own chance
        self.waiting(new)
        intent.rename(case / 'map_saves/restart_intent.json')
        new.ask('standby_load', operation=handoff.os.urandom(16).hex(), session=new.ask()['session'])
        self.loaded_at(new)
        handoff.file_when_there(case / 'load-surveyed.json', self.args.deadline, new)
        new.kill()
        return handoff.rows(case, 'load')

    def check(self, name, before, after):
        case = self.switch(name, before, after)
        # Fields that chance fills anew at each load show in loads by one build: three and two of them.
        with ThreadPoolExecutor(5) as pool:
            own = [pool.submit(self.load, f'{name}-own{n}', 'own', case) for n in range(3)]
            shared = [pool.submit(self.load, f'{name}-shared{n}', 'shared', case) for n in range(2)]
            own, shared = [job.result() for job in own], [job.result() for job in shared]
        folder = self.output / f'{name}-compared'
        folder.mkdir()
        only, values = handoff.compare(folder, shared[0], *own, more=shared[1:])
        need(not only and not values, f'{name}: the two builds load the save differently; see {folder}/difference.json')

    def refuse(self):
        case = self.stage('refuse', 'shared', land='no-such-land')
        world = self.start(case, 'refused')
        wanted = 'has no map for "no-such-land"'
        until = time.monotonic() + 60
        while wanted not in world.text() and time.monotonic() < until:
            time.sleep(0.5)
        time.sleep(3)
        need(wanted in world.text(), 'refuse: the log does not say why')
        need(world.ask() is None and 'Map: laid' not in world.text(), 'refuse: the world went on without a land')
        world.kill()  # del(world) can leave the process behind in a container


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--savestream-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path, help='fresh evidence folder (default: a temporary one)')
    parser.add_argument('--map', default='maps/nomads/nomads_gaia.dmm')
    parser.add_argument('--other-map', default='maps/special/gateway.dmm')
    parser.add_argument('--builds', type=Path, help='folder with own/ and shared/ probes from an earlier run')
    parser.add_argument('--things', type=int, default=2000)
    parser.add_argument('--prepare', type=int, default=5)
    parser.add_argument('--port', type=int, default=23910)
    parser.add_argument('--deadline', type=int, default=600)
    args = parser.parse_args()
    byond = args.byond_bin.resolve(strict=True)
    output = args.output.resolve() if args.output else Path(tempfile.mkdtemp(prefix='civ13-region-maps-'))
    output.mkdir(parents=True, exist_ok=True)
    print('Evidence:', output, flush=True)
    bench = Bench(args, output, byond, args.savestream_bin.resolve(strict=True))
    bench.builds = ({name: args.builds.resolve() / name for name in ('own', 'shared')} if args.builds
                    else compile_builds(byond, args.map, args.other_map, output))
    try:
        bench.refuse()
        bench.check('switch', 'own', 'shared')
        bench.check('back', 'shared', 'own')
    finally:
        bench.close()
    for world in bench.worlds:
        for row, count in handoff.errors(world).items():
            need(False, f'{world.case.name}/{world.role}: {count} runtime errors: {row}')
    if handoff.problems:
        sys.exit('\n'.join(['FAIL'] + handoff.problems))
    print('PASS')


if __name__ == '__main__':
    main()
