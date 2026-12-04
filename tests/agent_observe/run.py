"""Pinned BYOND fixture for agent observe change lists, prompts, sounds and queue repeats.

Compiles the production sources with ordinary startup and maps removed, runs
tests/agent_observe/probe.dm in an isolated temporary directory and requires
every assertion to pass with no runtime errors.
"""
import argparse
import json
import os
import re
import shutil
import sys
import tempfile
from threading import Event, Thread
import time
from urllib.parse import parse_qs
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / 'scripts'))
import fixture_toolchain as current  # noqa: E402
sys.path.insert(0, str(ROOT / 'tools/agent-control'))
from civ13_agent import AgentClient, AgentError  # noqa: E402
from inactive_jobs import Worker  # noqa: E402
from sharded_custody import run_sharded_custody  # noqa: E402


def drive_inactive_fixture(target, failures, done):
    """Run the real worker through the native agent handlers in a socket-closed fixture."""
    ready = target / 'inactive-worker-ready'
    gate = Event()
    choices = []
    queued = []

    def model(messages):
        choices.append(messages)
        gate.wait(timeout=2)
        return '{"rock": 2}'

    def transport(host, port, encoded, timeout):
        staged = target / 'inactive-worker-staged'
        staged.write_text(encoded)
        staged.replace(target / 'inactive-worker-request')
        response = target / 'inactive-worker-response'
        deadline = time.monotonic() + timeout
        while True:
            if done.is_set() or time.monotonic() >= deadline:
                raise TimeoutError('Native fixture did not answer the worker')
            try:
                reply = response.read_text()
                result = json.loads(reply)
            except (OSError, ValueError):
                time.sleep(0.02)
                continue
            break
        response.unlink()
        args = parse_qs(encoded)
        if args['action'] == ['character_queue'] and result.get('ok'):
            queued.append(json.loads(args['args'][0])['job'])
            gate.set()
        return reply

    while not ready.exists():
        if done.wait(0.04):
            return
    client = AgentClient('probe', 'fixture-only-token-8671-probe-0001', timeout=1.5, transport=transport, correlated=True)
    worker = Worker(client, ask=model)
    try:
        deadline = time.monotonic() + 4
        while len(set(queued)) < 2 and time.monotonic() < deadline and not done.is_set():
            worker.cycle()
            time.sleep(0.03)
        if len(set(queued)) != 2 or not choices or any('ref' in message['content'] for prompt in choices for message in prompt):
            raise RuntimeError('The deterministic model worker did not advance two independent native jobs')
    except (AgentError, RuntimeError, OSError) as exc:
        failures.append(str(exc))
    finally:
        gate.set()
        worker.close()


def build_source(root, prefix):
    """Production DME without maps or the normal world/global start-up."""
    source = (root / 'civ13.dme').read_text(encoding='utf-8')
    world = (root / 'code/world.dm').read_text(encoding='utf-8')
    start = world.index('/world/New()')
    parent = world.index('\n\t..()', start)
    world = world[:parent] + world[parent:].replace('\n\t..()', '', 1)
    world = world.replace('/world/New()', '/world/proc/unused_agent_observe_startup()', 1)
    world = world.replace('/datum/global_init/New()\n', '/datum/global_init/New()\n\treturn\n', 1)
    globals_text = (root / 'code/controllers/mc/globals.dm').read_text(encoding='utf-8')
    marker = '/datum/controller/global_vars/New()\n'
    if globals_text.count(marker) != 1:
        raise RuntimeError('Global startup isolation marker changed')
    files = {
        prefix + '_world.dm': world,
        prefix + '_globals.dm': globals_text.replace(marker, marker + '\treturn\n'),
    }
    source = source.replace('code\\world.dm', prefix + '_world.dm')
    source = source.replace('code\\controllers\\mc\\globals.dm', prefix + '_globals.dm')
    source = re.sub(r'^#include ".*\.dmm"\s*$', '', source, flags=re.M)
    source += '\n#include "tests/agent_observe/probe.dm"\n'
    files[prefix + '.dme'] = source
    return files


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--view-out', type=Path, help='copy the character_view dump the probe made here')
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--sharded-custody', action='store_true', help='run the closed two-region inactive-job fixture')
    modes.add_argument('--sharded-work-orders', action='store_true', help='run the closed two-region workshop fixture')
    modes.add_argument('--work-orders', action='store_true', help='run only the standalone wood orders')
    modes.add_argument('--sharded-faction-orders', action='store_true', help='run only faction work-order dispatch and reclaim across two regions')
    args = parser.parse_args()
    compiler = args.byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
    daemon = args.byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    prefix = '.agent_observe_' + uuid.uuid4().hex
    files = build_source(ROOT, prefix)
    generated = [ROOT / name for name in files] + [ROOT / (prefix + '.dmb'), ROOT / (prefix + '.rsc')]
    try:
        for name, text in files.items():
            (ROOT / name).write_text(text, encoding='utf-8')
        built = current.run_compiler([str(compiler), '-max_errors', '0', prefix + '.dme'], cwd=ROOT,
                                     capture_output=True, text=True, timeout=180)
        print(built.stdout[-400:])
        with tempfile.TemporaryDirectory(prefix='civ13-agent-observe-') as temp:
            target = Path(temp)
            platform = ['-invisible', '-close'] if os.name == 'nt' else []

            def stage_world(folder):
                shutil.copy2(ROOT / (prefix + '.dmb'), folder / 'probe.dmb')
                shutil.copy2(ROOT / (prefix + '.rsc'), folder / 'probe.rsc')
                shutil.copytree(ROOT / 'config/names', folder / 'config/names')
                (folder / 'data').mkdir()
                (folder / 'SQL').mkdir()

            def run_world(folder, phase, worker_failures):
                log_path = folder / f'{phase}.log'
                timeout = 270 if phase == 'before restart' or args.sharded_work_orders else 120
                ran = current.run_daemon([str(daemon), 'probe.dmb', '-ip', '127.0.0.1', '-nowebclient', *platform,
                                          '-trusted', '-log', log_path.name], cwd=folder,
                                         capture_output=True, text=True, timeout=timeout)
                log = log_path.read_text(errors='replace') if log_path.exists() else ''
                print(log[-12000:])
                result_path = folder / 'result.json'
                result = json.loads(result_path.read_text()) if result_path.exists() else None
                if (ran.returncode or not result or result.get('failures') != 0 or result.get('checks', 0) < 1
                        or result.get('runtime_error') or current.DIAGNOSTIC.search(log) or worker_failures):
                    raise RuntimeError(f'Agent observe fixture failed {phase}: {result} {worker_failures} {ran.stderr}')
                if phase == 'after restart' and "keeps slot 2's opaque memory identity" not in log:
                    raise RuntimeError('Agent observe fixture missed the persisted-body restart checks')
                return result['checks']

            if args.sharded_custody or args.sharded_work_orders or args.sharded_faction_orders:
                def run_region(folder):
                    stage_world(folder)
                    return run_world(folder, folder.name, [])

                checks = run_sharded_custody(target, run_region, workshop=args.sharded_work_orders, faction_only=args.sharded_faction_orders)
                label = 'faction work-order' if args.sharded_faction_orders else 'inactive custody'
                print(f'PASS: {checks} {label} checks across two isolated regions')
                return

            stage_world(target)
            if args.work_orders:
                (target / 'inactive-work-only').touch()
                checks = run_world(target, 'work orders', [])
                print(f'PASS: {checks} standalone work order checks')
                return
            checks = 0
            for phase in ("before restart", "after restart"):
                (target / 'result.json').unlink(missing_ok=True)
                done, failures = Event(), []
                worker = Thread(target=drive_inactive_fixture, args=(target, failures, done)) if phase == 'before restart' else None
                if worker:
                    worker.start()
                try:
                    checks += run_world(target, phase, failures)
                finally:
                    done.set()
                    if worker:
                        worker.join()
                if failures:
                    raise RuntimeError(f'Agent observe worker failed {phase}: {failures}')
            if args.view_out and (target / 'view.json').exists():
                shutil.copy2(target / 'view.json', args.view_out)
            print(f"PASS: {checks} agent observe checks across two daemon processes")
    finally:
        for path in generated:
            path.unlink(missing_ok=True)


if __name__ == '__main__':
    main()
