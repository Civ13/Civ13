"""Compile and run the event region probe against the committed sources.

Usage: python3 tests/event_regions/run.py --byond-bin <dir with DreamMaker/DreamDaemon>
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[2]
WANTED = ['civ13.dme', 'code', 'icons', 'sound', 'UI', 'interface', 'config', 'tests/event_regions']


def isolate(stage):
    world = stage / 'code/world.dm'
    text = world.read_text(encoding='utf-8')
    start = text.index('/world/New()')
    parent = text.index('\n\t..()', start)
    text = text[:parent] + text[parent:].replace('\n\t..()', '', 1)
    text = text.replace('/world/New()', '/world/proc/unused_event_regions_startup()', 1)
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
    # Exercise the same link code with a headless client and a controlled relay result.
    event = stage / 'code/modules/persistence/region_event.dm'
    source = event.read_text(encoding='utf-8')
    for message in ('event_stash_status', 'event_reclaimed'):
        source, count = re.subn(rf'\btell\(([^\n,]+), "{message}",', rf'probe_event_deliver(\1, "{message}",', source)
        if count != 1:
            raise RuntimeError(f'Event receipt transport boundary changed: {message}')
    declaration = '/proc/region_event_link(client/C, id, mode = null, departure_slot = null)'
    boundaries = {
        'shard_group.prepare_player_link(C, id, TRUE)': 'C.prepare_link(id)',
        'shard_group.open_player_link(C, url)': 'C?.open_link(url)',
        'region_event.tell(id, "event_return",': 'probe_event_deliver(id, "event_return",',
        'region_event.tell(id, "event_arrive",': 'probe_event_deliver(id, "event_arrive",',
    }
    start = source.index(declaration + '\n')
    end = source.index('\n//', start)
    link = source[start:end]
    link = link.replace(declaration, '/proc/probe_event_link(datum/event_link_probe_client/C, id, mode = null, departure_slot = null)')
    for original, replacement in boundaries.items():
        if link.count(original) != 1:
            raise RuntimeError(f'Event link boundary changed: {original}')
        link = link.replace(original, replacement)
    event.write_text(source[:end] + '\n' + link + source[end:], encoding='utf-8')
    dme = stage / 'civ13.dme'
    lines = [line for line in dme.read_text(encoding='utf-8').splitlines()
             if not re.match(r'#include "maps[\\/].*\.dmm"', line)]
    lines.append('#include "tests\\event_regions\\probe.dm"')
    dme.write_text('\n'.join(lines) + '\n', encoding='utf-8')
    # Drive both admin send loops with headless clients and in-process peer delivery.
    event = stage / 'code/modules/persistence/region_event.dm'
    source = event.read_text(encoding='utf-8')
    for name in ('region_event_send', 'region_event_send_home'):
        start = source.index(f'/proc/{name}(')
        end = source.index('\n\n', start)
        sender = source[start:end].replace(f'/proc/{name}(', f'/proc/probe_{name}(')
        sender = sender.replace('var/client/C in ', 'var/datum/event_trip_client/C in ')
        sender = sender.replace('region_event.tell(', 'probe_event_deliver(')
        sender = sender.replace('region_event_link(C, ', 'probe_event_link(C, ')
        source = source[:end] + '\n\n' + sender + source[end:]
    event.write_text(source, encoding='utf-8')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--keep', action='store_true')
    args = parser.parse_args()
    work = Path(tempfile.mkdtemp(prefix='civ13-tree-climbing-'))
    try:
        archive = subprocess.Popen(['git', '-C', str(ROOT), 'archive', '--format=tar', 'HEAD', '--', *WANTED],
                                   stdout=subprocess.PIPE)
        with tarfile.open(fileobj=archive.stdout, mode='r|') as tar:
            tar.extractall(work, filter='data')
        if archive.wait() != 0:
            raise RuntimeError('git archive failed')
        isolate(work)
        compiled = subprocess.run([str(args.byond_bin / 'DreamMaker'), '-max_errors', '0', 'civ13.dme'],
                                  cwd=work, capture_output=True, text=True)
        if compiled.returncode != 0 or not re.search(r'\b0 errors, 0 warnings', compiled.stdout + compiled.stderr):
            print(compiled.stdout[-4000:], compiled.stderr[-4000:])
            return 1
        for stage in ('initial', 'restart'):
            result_path = work / 'result.txt'
            result_path.unlink(missing_ok=True)
            (work / 'receipt.json').unlink(missing_ok=True)
            subprocess.run([str(args.byond_bin / 'DreamDaemon'), 'civ13.dmb', '-trusted', '-invisible',
                            '-params', f'event_probe_stage={stage}'], cwd=work, capture_output=True, timeout=300)
            result = result_path.read_text(encoding='utf-8').strip() if result_path.exists() else 'FAIL no result'
            receipt = json.loads((work / 'receipt.json').read_text(encoding='utf-8')) if (work / 'receipt.json').exists() else {}
            print(stage, result, json.dumps(receipt), flush=True)
            if result != 'PASS':
                return 1
        return 0
    finally:
        if args.keep:
            print(f'Kept {work}')
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    raise SystemExit(main())
