"""Characters travel between two real worlds while the agents' answers get lost.

Two DreamDaemon worlds built from the real transfer_bridge.dm talk to their
agents through a proxy that passes every request on but keeps back a share of
the answers to /escrow, /import, /return and /effect/settle, or the request itself.
Every character must end up in exactly one world. The report also gives how long
each departure took, so two versions of the source can be compared:

    python3 tests/transfer_storage/pilot/lost_reply.py --byond-bin ~/byond-516.1694/byond/bin \\
        --rust-g librust_g.so --trips 40 --lose 0.25
    ... --source-root <another checkout of the game>

Needs what run.py needs, and like it touches nothing outside its own temporary
directory. The exit status is 1 when a character is lost or doubled.
"""
import argparse
from collections import Counter
import http.client
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import importlib.util
import json
from pathlib import Path
import random
import shutil
import statistics
import subprocess
import sys
import tempfile
import threading
import time

HERE = Path(__file__).resolve().parent
SOURCES = ('code/__defines/_rust_g.dm', 'code/datums/http.dm', 'code/modules/persistence/transfer_bridge.dm')
LOSABLE = ('/escrow', '/import', '/return', '/effect/settle')
# Longer than the world waits for an answer (transfer_bridge.dm request()).
KEEP_BACK_SECONDS = 6
GROUP = 'pilot'
TOKEN = 'lost-reply-pilot-token-0123456789abcdef'


def load_pilot(source_root):
    sys.path.insert(0, str(source_root))
    import tools.transfer_storage.agent  # noqa: F401  (run.py then gets this checkout's agent)
    spec = importlib.util.spec_from_file_location('transfer_pilot', HERE / 'run.py')
    pilot = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(pilot)
    pilot.ROOT = source_root
    return pilot


def build(pilot, build_dir, dream_maker):
    build_dir.mkdir()
    shutil.copy(HERE / 'lost_reply_stubs.dm', build_dir)
    shutil.copy(HERE / 'lost_reply_world.dm', build_dir)
    names = []
    for source in SOURCES:
        shutil.copy(pilot.ROOT / source, build_dir)
        names.append(Path(source).name)
    (build_dir / 'pilot.dme').write_text(''.join(
        '#include "%s"\n' % n for n in ['lost_reply_stubs.dm'] + names + ['lost_reply_world.dm']))
    result = subprocess.run([str(dream_maker), 'pilot.dme'], cwd=build_dir, capture_output=True, text=True,
                            env=pilot.byond_env(Path(dream_maker).parent))
    if ' 0 errors' not in result.stdout:
        raise SystemExit('build failed:\n' + result.stdout + result.stderr)
    return build_dir / 'pilot.dmb'


def make_proxy(agent_port, rng, lose, lose_request):
    """Pass requests to the agent; lose some answers. Returns (server, counts)."""
    lost, lock = Counter(), threading.Lock()

    class Proxy(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_POST(self):
            body = self.rfile.read(int(self.headers.get('Content-Length', '0')))
            with lock:
                roll = rng.random() if self.path in LOSABLE else 1
            if roll < lose_request:
                lost['request ' + self.path] += 1
                time.sleep(KEEP_BACK_SECONDS)
                return
            link = http.client.HTTPConnection('127.0.0.1', agent_port, timeout=30)
            link.request('POST', self.path, body, {k: self.headers[k] for k in ('Content-Type', 'X-Transfer-Token')})
            answer = link.getresponse()
            data = answer.read()
            link.close()
            if roll < lose_request + lose and json.loads(data).get('ok'):
                lost['answer ' + self.path] += 1
                time.sleep(KEEP_BACK_SECONDS)
                return
            self.send_response(answer.status)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Content-Length', str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    server = ThreadingHTTPServer(('127.0.0.1', 0), Proxy)
    server.daemon_threads = True
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server, lost


def people(directory):
    try:
        return json.loads((directory / 'people.json').read_text())
    except (OSError, ValueError):
        return None  # being rewritten


def run(args):
    source_root = Path(args.source_root).resolve()
    pilot = load_pilot(source_root)
    bin_dir = Path(args.byond_bin).expanduser()
    windows = sys.platform == 'win32'
    rust_g = pilot.check_rust_g(args.rust_g)
    rng = random.Random(args.seed)
    names = ['person%d' % i for i in range(args.trips)]
    regions = {'alpha': ('beta', names), 'beta': ('alpha', [])}
    with tempfile.TemporaryDirectory(prefix='lost-reply-') as tmp:
        tmp = Path(tmp)
        dmb = build(pilot, tmp / 'build', bin_dir / ('dm.exe' if windows else 'DreamMaker'))
        stores, servers, urls, counts, worlds, logs = {}, [], {}, {}, [], []
        stop = threading.Event()
        relay_thread = None
        try:
            for name, (peer, here) in regions.items():
                store = stores[name] = pilot.RegionStore(str(tmp / (name + '.sqlite')), name, GROUP)
                store.enroll(peer, pilot.OUT)
                store.enroll(peer, pilot.IN)
                agent = pilot.make_server(store, TOKEN)
                threading.Thread(target=agent.serve_forever, daemon=True).start()
                port = agent.server_address[1]
                urls[name] = 'http://127.0.0.1:%d' % port
                proxy, counts[name] = make_proxy(port, rng, args.lose, args.lose_request)
                servers += [agent, proxy]
                folder = tmp / name
                (folder / 'config').mkdir(parents=True)
                shutil.copy(dmb, folder / 'pilot.dmb')
                shutil.copy(rust_g, folder / Path(rust_g).name)
                (folder / 'token.txt').write_text(TOKEN)
                (folder / 'config' / 'transfer_agent.json').write_text(json.dumps(
                    {'port': proxy.server_address[1], 'token_file': 'token.txt', 'peers': [peer], 'poll_seconds': 1}))
                (folder / 'config.json').write_text(json.dumps({'peer': peer, 'people': here}))

            def relay():
                coordinator = pilot.Coordinator(str(tmp / 'coordinator.sqlite'), GROUP)
                for name in urls:
                    coordinator.enroll(name, urls[name], TOKEN)
                while not stop.is_set():
                    coordinator.relay_once()
                    stop.wait(0.05)
                coordinator.close()

            relay_thread = threading.Thread(target=relay, daemon=True)
            relay_thread.start()
            for name in regions:
                logs.append(open(tmp / name / 'world.log', 'w', encoding='utf-8'))
                worlds.append(subprocess.Popen(
                    [str(bin_dir / ('dd.exe' if windows else 'DreamDaemon')), 'pilot.dmb', '-trusted', '-invisible'],
                    cwd=tmp / name, stdout=logs[-1], stderr=subprocess.STDOUT, env=pilot.byond_env(bin_dir)))
            started = time.monotonic()
            deadline = started + args.timeout
            quiet_since, last = None, None
            timing = tmp / 'alpha' / 'timing.json'
            # Done once everyone has tried, nothing is on its way and both worlds have settled down.
            while time.monotonic() < deadline:
                time.sleep(0.25)
                now = (people(tmp / 'alpha'), people(tmp / 'beta'))
                if None in now or not timing.exists() or now != last or not pilot.idle(urls, dict.fromkeys(urls, TOKEN)):
                    quiet_since, last = time.monotonic(), now
                elif time.monotonic() - quiet_since > args.quiet_seconds:
                    break
            else:
                raise SystemExit('the trips did not finish in time')
            wall = time.monotonic() - started - args.quiet_seconds
            here, there = last
            seen = Counter(here + there)
            took = json.loads(timing.read_text())
            text = ''.join((tmp / n / 'world.log').read_text(encoding='utf-8', errors='replace') for n in regions)
        finally:
            stop.set()
            for world in worlds:
                world.kill()
                world.wait()
            for log in logs:
                log.close()
            if relay_thread:
                relay_thread.join(10)
            for server in servers:
                server.shutdown()
                server.server_close()
            for store in stores.values():
                store.close()
    prompt = sorted(t for t in took if t < 4000)
    report = {
        'source': str(source_root), 'people': len(names), 'lost': {n: dict(c) for n, c in counts.items()},
        'arrived': len(set(there)), 'stayed': len(set(here) - set(there)),
        'doubled': sorted(n for n in names if seen[n] > 1), 'missing': sorted(n for n in names if not seen[n]),
        'departure_ms': {'count': len(prompt), 'median': round(statistics.median(prompt), 1),
                         'p95': round(prompt[int(len(prompt) * 0.95)], 1)} if prompt else None,
        'wall_seconds': round(wall, 1), 'runtime_errors': text.count('runtime error')}
    print(json.dumps(report, indent=2))
    return 1 if report['doubled'] or report['missing'] or report['runtime_errors'] else 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', required=True, help='directory with DreamMaker and DreamDaemon')
    parser.add_argument('--rust-g', required=True, help='rust_g library (Linux: rust-g 7.1.0 librust_g.so)')
    parser.add_argument('--source-root', default=str(HERE.parents[2]), help='the checkout to test (default: this one)')
    parser.add_argument('--trips', type=int, default=40)
    parser.add_argument('--lose', type=float, default=0.25, help='share of recorded trips whose answer is lost')
    parser.add_argument('--lose-request', type=float, default=0.05, help='share of requests that never reach the agent')
    parser.add_argument('--quiet-seconds', type=float, default=12, help='stillness that counts as finished')
    parser.add_argument('--timeout', type=float, default=900)
    parser.add_argument('--seed', type=int, default=1)
    return run(parser.parse_args(argv))


if __name__ == '__main__':
    sys.exit(main())
