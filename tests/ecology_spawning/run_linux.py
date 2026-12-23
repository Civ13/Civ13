"""Linux port of tests/resource_extraction/run.ps1 for one probe.

Usage: python3 tests/ecology_spawning/run_linux.py . tests/ecology_spawning/probe.dm
       python3 tests/ecology_spawning/run_linux.py . tests/ecology_spawning/perf_probe.dm 900
With --build-only DIR in place of the seconds it only leaves probe.dmb, probe.rsc and config in DIR.
A probe reports through result.json ({"failures": 0, ...} or {"ok": 1, ...}) or, in the
storey_plan style, a result.txt line: PASS or FAIL <why>.
Needs the pinned BYOND from scripts/cloud_byond_setup.sh in ~/byond-<version>.
"""
import os, re, shutil, subprocess, sys, tempfile, uuid, json
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'scripts'))
from fixture_compiler_output import compiler_matches
from source_export import populated_submodules

repo = os.path.abspath(sys.argv[1]); probe = sys.argv[2]; build_only = sys.argv[4] if sys.argv[3:4] == ['--build-only'] else None
timeout = int(sys.argv[3]) if len(sys.argv) > 3 and not build_only else 120
pin = json.loads(Path(repo, 'tools/byond/version.json').read_text())['version']
binp = os.path.expanduser('~/byond-' + pin + '/byond/bin')
env = dict(os.environ, LD_LIBRARY_PATH=binp + ':' + os.environ.get('LD_LIBRARY_PATH', ''), BYOND_SYSTEM=os.path.dirname(binp), PATH=binp + ':' + os.environ['PATH'])
prefix = '.resource_probe_' + uuid.uuid4().hex
tmp = os.path.abspath(build_only) if build_only else tempfile.mkdtemp(prefix='civ13-eco-')
os.chdir(repo)
if os.path.exists('.gitmodules'):
    populated_submodules(repo)  # Refuse a checkout whose submodules are empty.
commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip()
created = []
def w(name, text):
    created.append(name)
    with open(name, 'w', newline='\n') as out:
        out.write(text)
try:
    world = Path('code/world.dm').read_text().replace('/world/New()', '/world/proc/unused_resource_startup()')
    off = world.index('/world/proc/unused_resource_startup()')
    m = re.compile(r'(?m)^\t\.\.\(\)\r?$').search(world, off)
    world = world[:m.start()] + world[m.end():]
    world = world.replace('/datum/global_init/New()', '/datum/global_init/New()\n\treturn')
    w(prefix + '_world.dm', world)
    g = Path('code/controllers/mc/globals.dm').read_text().replace('/datum/controller/global_vars/New()', '/datum/controller/global_vars/New()\n\tGLOB = src\n\treturn')
    w(prefix + '_globals.dm', g)
    src = Path('civ13.dme').read_text().replace('code\\world.dm', prefix + '_world.dm').replace('code\\controllers\\mc\\globals.dm', prefix + '_globals.dm')
    src = re.sub(r'(?m)^#include ".*\.dmm"\s*$', '', src)
    w(prefix + '.dme', src + '\n#include "' + probe + '"\n')
    b = subprocess.run(['DreamMaker', '-max_errors', '0', prefix + '.dme'], env=env, capture_output=True, text=True)
    out = b.stdout + b.stderr
    if not compiler_matches(out, b.returncode, pin):
        print(out[-4000:])
        sys.exit(f'expected a clean DreamMaker {pin} build (exit {b.returncode})')
    for ext in ('.dmb', '.rsc'):
        shutil.copy(prefix + ext, os.path.join(tmp, 'probe' + ext))
    shutil.copytree('config', os.path.join(tmp, 'config'))
    if build_only:
        sys.exit(0)
    r = subprocess.run(['DreamDaemon', 'probe.dmb', '0', '-invisible', '-close', '-trusted', '-params', 'tested_commit=' + commit, '-log', 'runtime.log'], cwd=tmp, env=env, timeout=timeout)
    log = Path(tmp, 'runtime.log')
    if r.returncode:
        sys.exit(f'DreamDaemon exited with status {r.returncode}')
    print(log.read_text())
    if not Path(tmp, 'result.json').exists() and Path(tmp, 'result.txt').exists():
        # Probes in the storey_plan style write one line: PASS or FAIL <why>.
        verdict = Path(tmp, 'result.txt').read_text().strip()
        print(verdict)
        sys.exit(0 if verdict == 'PASS' else 1)
    if not Path(tmp, 'result.json').exists():
        sys.exit('the probe wrote no result.json or result.txt')
    res = json.loads(Path(tmp, 'result.json').read_text())
    print(json.dumps(res))
    if 'failures' not in res and 'ok' in res:
        # Storey slice style: {"ok": 1, "checks": n, "error": null}.
        sys.exit(0 if res.get('ok') and not res.get('error') else 1)
    sys.exit(0 if res.get('failures') == 0 and not res.get('runtime_error') else 1)
finally:
    for f in created + [prefix + ext for ext in ('.dmb', '.rsc', '.int', '.dyn.rsc', '.lk')]:
        if os.path.exists(f): os.remove(f)
    print('evidence:', tmp)
