"""Build and run the rust_g probe world on the pinned BYOND with a given rust_g build.

    python3 tests/rust_g_pin/native/run.py --byond-bin <bin> --output <new dir> [--rust-g <dll or so>]

Without --rust-g it uses the repository's rust_g.dll on Windows; on Linux pass
the pinned i686 librust_g.so. A local HTTP echo server stands in for the
webhook, bot and transfer services. Fails on any failed check, a Dream Daemon
runtime error or panic, or Dream Daemon not exiting by itself.
"""
import argparse
import json
import os
import shutil
import socket
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
WINDOWS = os.name == 'nt'


class Echo(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, status, data, kind='application/json'):
        self.send_response(status)
        self.send_header('Content-Type', kind)
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def handle_any(self):
        length = int(self.headers.get('Content-Length') or 0)
        body = self.rfile.read(length).decode('utf-8') if length else ''
        path = self.path.split('?')[0]
        if path == '/echo':
            self.reply(200, json.dumps({'method': self.command, 'body': body, 'x_probe': self.headers.get('X-Probe'),
                                        'query': self.path.partition('?')[2]}).encode('utf-8'))
        elif path == '/refuse':
            self.reply(200, json.dumps({'ok': False, 'held': True, 'error': 'region held'}).encode('utf-8'))
        elif path == '/file':
            self.reply(200, b'downloaded body', 'text/plain')
        elif path == '/slow':
            time.sleep(5)
            self.reply(200, b'{}')
        else:
            self.reply(404, b'{"error":"missing"}')

    do_GET = do_POST = do_PUT = handle_any


def closed_port():
    with socket.socket() as s:
        s.bind(('127.0.0.1', 0))
        return s.getsockname()[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--rust-g', type=Path)
    parser.add_argument('--expect-version', default=json.loads((ROOT / 'tools/rust_g/version.json').read_text())['version'])
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    library = (args.rust_g or (ROOT / 'rust_g.dll' if WINDOWS else None))
    if not library or not library.exists():
        raise SystemExit('pass --rust-g with the rust_g library to test')
    build = out / 'build'
    shutil.copytree(HERE, build / 'tests/rust_g_pin/native', ignore=shutil.ignore_patterns('__pycache__', '*.py'))
    for relative in ('code/__defines/_rust_g.dm', 'code/datums/http.dm'):
        (build / relative).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / relative, build / relative)
    source = build / 'tests/rust_g_pin/native/probe.dme'
    source.write_text('#include "probe.dm"\n', encoding='utf-8')
    compiler = args.byond_bin / ('dm.exe' if WINDOWS else 'DreamMaker')
    compiled = subprocess.run([str(compiler), '-max_errors', '0', str(source)], capture_output=True, text=True, timeout=300)
    log = compiled.stdout + compiled.stderr
    (out / 'compile.log').write_text(log, encoding='utf-8')
    if compiled.returncode or '0 errors, 0 warnings' not in log:
        print(log)
        return 1
    run = out / 'run'
    run.mkdir()
    shutil.copy2(source.with_suffix('.dmb'), run / 'probe.dmb')
    shutil.copy2(library, run / ('rust_g.dll' if WINDOWS else 'librust_g.so'))
    server = ThreadingHTTPServer(('127.0.0.1', 0), Echo)
    server.daemon_threads = True
    threading.Thread(target=server.serve_forever, daemon=True).start()
    (run / 'probe-config.json').write_text(json.dumps({
        'base': 'http://127.0.0.1:%d' % server.server_address[1], 'closed_port': closed_port(),
        'version': args.expect_version, 'now': int(time.time())}), encoding='utf-8')
    daemon = args.byond_bin / ('dd.exe' if WINDOWS else 'DreamDaemon')
    started = time.time()
    try:
        executed = subprocess.run([str(daemon), 'probe.dmb', '-trusted', '-invisible', '-close', '-ip', '127.0.0.1', '-nowebclient'],
                                  cwd=run, capture_output=True, text=True, timeout=180)
    except subprocess.TimeoutExpired as expired:
        print((expired.stdout or b'').decode(errors='replace') if isinstance(expired.stdout, bytes) else expired.stdout)
        print('Dream Daemon did not exit within 180s')
        return 1
    finally:
        server.shutdown()
    log = executed.stdout + executed.stderr
    (out / 'runtime.log').write_text(log, encoding='utf-8')
    print(log)
    results_path = run / 'probe-results.json'
    results = json.loads(results_path.read_text(encoding='utf-8')) if results_path.exists() else {}
    failed = [name for name, result in results.items() if not result['passed']]
    bad_output = [line for line in log.splitlines()
                  if any(s in line.lower() for s in ('runtime error', 'panicked', 'bug:', 'thread \'', 'exception'))]
    summary = {'library': str(library), 'exit_code': executed.returncode, 'seconds': round(time.time() - started, 1),
               'checks': len(results), 'failed': failed, 'bad_output': bad_output}
    (out / 'summary.json').write_text(json.dumps(summary, indent=1), encoding='utf-8')
    print(json.dumps(summary, indent=1))
    return 0 if results and not failed and not bad_output and executed.returncode == 0 else 1


if __name__ == '__main__':
    sys.exit(main())
