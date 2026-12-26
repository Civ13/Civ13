"""Compile and run the fastAstar + human_mob_list probe & benchmark on DreamDaemon.

Usage: py -3 tests/fast_astar/run.py --byond-bin <dir with dm.exe/dd.exe>
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
from source_export import export_commit

WANTED = ['civ13.dme', 'code', 'icons', 'sound', 'UI', 'interface', 'config']
OVERLAY_FILES = [
    'code/pathfinding.dm',
    'code/modules/1713/extraction/bosses.dm',
    'code/modules/1713/extraction/city_zombies.dm',
    'code/modules/1713/extraction/npc_extraction.dm',
    'code/modules/1713/extraction/npcs.dm',
    'code/game/jobs/job_controller.dm',
    'code/game/mob/mob.dm',
]


def isolate(stage):
    for rel in OVERLAY_FILES:
        src = ROOT / rel
        dst = stage / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)

    probe_dir = stage / 'tests/fast_astar'
    probe_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(ROOT / 'tests/fast_astar/bench_probe.dm', probe_dir / 'bench_probe.dm')

    world = stage / 'code/world.dm'
    text = world.read_text(encoding='utf-8')
    start = text.index('/world/New()')
    parent = text.index('\n\t..()', start)
    text = text[:parent] + text[parent:].replace('\n\t..()', '', 1)
    text = text.replace('/world/New()', '/world/proc/unused_fast_astar_startup()', 1)
    marker = '/datum/global_init/New()\n'
    if text.count(marker) != 1:
        raise RuntimeError('Startup isolation anchor drift: code/world.dm')
    world.write_text(text.replace(marker, marker + '\treturn\n', 1), encoding='utf-8')

    globals_dm = stage / 'code/controllers/mc/globals.dm'
    text = globals_dm.read_text(encoding='utf-8')
    marker = '/datum/controller/global_vars/New()\n'
    if text.count(marker) != 1:
        raise RuntimeError('Startup isolation anchor drift: globals.dm')
    globals_dm.write_text(text.replace(marker, marker + '\treturn\n', 1), encoding='utf-8')

    dme = stage / 'civ13.dme'
    lines = [line for line in dme.read_text(encoding='utf-8').splitlines()
             if not re.match(r'#include "maps[\\/].*\.dmm"', line)]
    lines.append('#include "tests\\fast_astar\\bench_probe.dm"')
    dme.write_text('\n'.join(lines) + '\n', encoding='utf-8')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--keep', action='store_true')
    args = parser.parse_args()
    args.byond_bin = args.byond_bin.resolve()
    compiler = args.byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
    daemon = args.byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    flags = subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0
    work = Path(tempfile.mkdtemp(prefix='civ13-fast-astar-'))
    try:
        export_commit(ROOT, work, WANTED)
        isolate(work)
        compiled = subprocess.run([str(compiler), '-max_errors', '0', 'civ13.dme'],
                                  cwd=work, capture_output=True, text=True, creationflags=flags)
        if compiled.returncode != 0 or not re.search(r'\b0 errors, 0 warnings', compiled.stdout + compiled.stderr):
            print(compiled.stdout[-4000:], compiled.stderr[-4000:])
            return 1
        subprocess.run([str(daemon), 'civ13.dmb', '-trusted', '-invisible'],
                       cwd=work, capture_output=True, timeout=300, creationflags=flags)
        result = (work / 'result.txt').read_text(encoding='utf-8').strip() if (work / 'result.txt').exists() else 'FAIL no result'
        receipt = json.loads((work / 'receipt.json').read_text(encoding='utf-8')) if (work / 'receipt.json').exists() else {}
        bench = json.loads((work / 'bench.json').read_text(encoding='utf-8')) if (work / 'bench.json').exists() else {}
        print(result, json.dumps(receipt))
        if bench:
            print('BENCHMARK:', json.dumps(bench, indent=2))
            for label, b_key, a_key, tod_b, tod_a in (
                ('Open 40x40', 'cirr_open_tick_usage', 'fast_open_tick_usage', 'cirr_open_tod_ms', 'fast_open_tod_ms'),
                ('Maze 40x40', 'cirr_maze_tick_usage', 'fast_maze_tick_usage', 'cirr_maze_tod_ms', 'fast_maze_tod_ms'),
                ('Human scan 128x128x2', 'world_scan_tick_usage', 'list_scan_tick_usage', 'world_scan_tod_ms', 'list_scan_tod_ms'),
            ):
                b_tu = float(bench[b_key])
                a_tu = float(bench[a_key])
                speedup = (b_tu / a_tu) if a_tu > 0 else float('inf')
                print(f'  {label}: before={b_tu:.2f}ms (tod={bench[tod_b]}ms) -> after={a_tu:.2f}ms (tod={bench[tod_a]}ms) | speedup={speedup:.2f}x')
        return 0 if result == 'PASS' else 1
    finally:
        if args.keep:
            print(f'Kept {work}')
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    raise SystemExit(main())
