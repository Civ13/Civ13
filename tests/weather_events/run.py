"""Production-source weather event probe: storm boxes, cleanable cells, snowy tiles."""
import argparse, json, os, shutil, subprocess, tempfile, time
from pathlib import Path
# Compile checks follow the canonical compiler pin.
PINNED_BYOND = __import__('json').loads((__import__('pathlib').Path(__file__).resolve().parents[2] / 'tools/byond/version.json').read_text(encoding='utf-8'))['version']
PINNED_BANNER = 'DM compiler version ' + PINNED_BYOND

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--byond-bin', type=Path, required=True)
    a = p.parse_args()
    root = Path(__file__).resolve().parents[2]
    out = Path(tempfile.mkdtemp(prefix='civ13-weather-events-'))
    stem = '.weather_events_probe'
    generated = [root / (stem + s) for s in ('.dme', '_world.dm', '.dmb', '.rsc')]
    if any(x.exists() for x in generated):
        raise RuntimeError('Existing probe artifacts must be preserved')
    flags = subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0
    compiler = a.byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
    daemon = a.byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    print(f'Evidence: {out}', flush=True)
    try:
        world = (root / 'code/world.dm').read_text(encoding="utf-8")
        start = world.index('/world/New()')
        parent = world.index('\n\t..()', start)
        world = world[:parent] + world[parent:].replace('\n\t..()', '', 1)
        world = world.replace('/world/New()', '/world/proc/unused_weather_events_startup()', 1)
        generated[1].write_text(world, encoding="utf-8")
        source = (root / 'civ13.dme').read_text(encoding="utf-8").replace('code\\world.dm', stem + '_world.dm')
        source = "\n".join(line for line in source.splitlines() if not line.strip().startswith('#include "maps\\'))
        generated[0].write_text(source + '\n#include "tests/weather_events/probe.dm"\n')
        head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
        build = subprocess.run([str(compiler), '-max_errors', '0', str(generated[0])], cwd=root, capture_output=True, text=True, timeout=120, creationflags=flags)
        text = build.stdout + build.stderr
        (out / 'compile.log').write_text(text)
        print(text, flush=True)
        if build.returncode or PINNED_BANNER not in text or '0 errors, 0 warnings' not in text:
            raise RuntimeError('Pinned compilation failed')
        for f in generated[2:]: shutil.copy2(f, out / f.name)
        # Only tracked name data; no production config, credentials or saves.
        for rel in subprocess.check_output(['git', 'ls-files', 'config/names'], cwd=root, text=True).splitlines():
            destination = out / rel
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(root / rel, destination)
        (out / 'config/config.txt').write_text('', encoding='utf-8')
        cmd = [str(daemon), str(out / generated[2].name)]
        if os.name == 'nt': cmd += ['-invisible', '-close']
        cmd += ['-trusted', '-params', f'tested_commit={head}', '-log', 'runtime.log']
        with (out / 'daemon.log').open('w') as log:
            proc = subprocess.Popen(cmd, cwd=out, stdout=log, stderr=subprocess.STDOUT, creationflags=flags)
            try:
                proc.wait(timeout=120)
            finally:
                if proc.poll() is None: proc.kill(); proc.wait()
        runtime_text = (out / 'runtime.log').read_text(encoding='utf-8', errors='replace') if (out / 'runtime.log').exists() else ''
        if 'runtime error:' in runtime_text: raise RuntimeError('Uncaught runtime error in isolated log')
        result = (out / 'result.txt').read_text(encoding="utf-8").strip()
        print(result)
        if not result.startswith('PASS:') or proc.returncode:
            raise RuntimeError('Production assertions failed')
    finally:
        for f in generated: f.unlink(missing_ok=True)

if __name__ == '__main__': main()
