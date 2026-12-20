"""Real-client measure of free-movement walking smoothness. Windows only.

Builds a temporary copy of civ13.dme with walk_client_probe.dm, starts the
daemon on a loopback port from a fresh evidence directory, connects one Dream
Seeker client through client_desktop.py and, for each clip the probe asks for,
grabs the client window as fast as PrintWindow allows while the body walks.

Per clip it reports: new frames per second, the share of 50 Hz frames with no
camera (background) motion while walking, judder, and how far the magenta body
swings from where it stood (screen px). Writes an MP4 of each clip.

Nothing here touches a live server: its own port, its own folder, versioned
sample config only. Generated sources are removed afterwards.
"""
import argparse
import ctypes
import json
import re
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time
import uuid

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'probe_support'))
import client_desktop  # noqa: E402

PROBE_INCLUDE = '\n#include "tests\\human_subtile\\glide_probe\\walk_client_probe.dm"\n'
CROP = 400
SERIES = {}


def free_port():
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        return probe.getsockname()[1]


def read_text(path):
    try:
        return path.read_text().strip()
    except (PermissionError, FileNotFoundError):
        return ''


def read_json(path):
    try:
        return json.loads(path.read_text(encoding='utf-8'))
    except (FileNotFoundError, json.JSONDecodeError, PermissionError):
        return None


def to_rgb(width, height, raw):
    return np.frombuffer(raw, np.uint8).reshape(height, width, 4)[:, :, 2::-1]


def magenta(rgb):
    r, g, b = (rgb[..., i].astype(np.int16) for i in range(3))
    return (r > 90) & (b > 70) & (g < 40) & (np.abs(r - b) < 70)


def window_title(hwnd):
    buf = ctypes.create_unicode_buffer(512)
    ctypes.windll.user32.GetWindowTextW(hwnd, buf, 512)
    return buf.value


class Recorder:
    """ffmpeg gdigrab of the client window (it must be on screen: visible mode)."""
    def __init__(self, hwnd, path, fps):
        self.path = path
        ctypes.windll.user32.SetForegroundWindow(hwnd)
        self.proc = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'gdigrab', '-framerate', str(fps), '-draw_mouse', '0',
                                      '-i', f'hwnd={hwnd}', '-c:v', 'libx264rgb', '-crf', '0', '-preset', 'ultrafast', str(path)],
                                     stdin=subprocess.PIPE)

    def finish(self):
        self.proc.communicate(b'q', timeout=60)

    def load(self):
        dec = subprocess.run(['ffmpeg', '-v', 'info', '-i', str(self.path), '-vf', 'showinfo', '-fps_mode', 'passthrough',
                              '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], capture_output=True)
        info = dec.stderr.decode('utf-8', 'replace')
        times = [float(x) for x in re.findall(r'pts_time:([0-9.]+)', info)]
        size = re.search(r'Stream #0:0.*?, (\d+)x(\d+)', info)
        w, h = int(size.group(1)), int(size.group(2))
        a = np.frombuffer(dec.stdout, np.uint8).reshape(-1, h, w, 3)
        return a, times[:len(a)]


def crop_frames(a, name=''):
    """Crops around the magenta body of the first frame. A fixed-camera agent
    walk crosses about 8 tiles, so its crop reaches ahead along the walk."""
    ys, xs = np.nonzero(magenta(a[0]))
    h, w = a.shape[1:3]
    cy, cx = (int(ys.mean()), int(xs.mean())) if len(xs) else (h // 2, w // 2)
    ch = cw = CROP
    if name.startswith('agent') and '_fixed_' in name:
        ahead = {'east': (180, 0), 'west': (-180, 0), 'north': (0, -180), 'south': (0, 180)}[name.rsplit('_', 1)[1]]
        cx, cy = cx + ahead[0], cy + ahead[1]
        if ahead[0]:
            cw, ch = min(w, 600), 240
        else:
            cw, ch = 240, min(h, 600)
    top = max(0, min(h - ch, cy - ch // 2))
    left = max(0, min(w - cw, cx - cw // 2))
    return a[:, top:top + ch, left:left + cw], (top, left, w, h, (cx, cy))


def camera_position(frames, axis):
    """Background position along the walk axis from the checkerboard's phase."""
    lum = frames.astype(np.float32).mean(axis=3)
    if axis == 'x':
        prof = np.concatenate([lum[:, 0:60, :], lum[:, -60:, :]], axis=1).mean(axis=1)
    else:
        prof = np.concatenate([lum[:, :, 0:60], lum[:, :, -60:]], axis=2).mean(axis=2)
    spec = np.fft.rfft(prof - prof.mean(axis=1, keepdims=True), axis=1)
    n = prof.shape[1]
    lo, hi = max(2, int(n / 50)), int(n / 30) + 1  # one floor tile: 30-50 px
    k = np.abs(spec).mean(axis=0)[lo:hi + 1].argmax() + lo
    period = prof.shape[1] / k
    return -np.unwrap(np.angle(spec[:, k])) / (2 * np.pi) * period, period


def analyse(name, frames, times):
    frames = np.stack(frames)
    t = np.array(times) - times[0]
    axis = 'x' if name.endswith(('east', 'west')) else 'y'
    pos, period = camera_position(frames, axis)
    body = []
    for fr in frames:
        ys, xs = np.nonzero(magenta(fr))
        body.append((xs.mean(), ys.mean()) if len(xs) > 20 else (np.nan, np.nan))
    body = np.array(body)
    along = body[:, 0] if axis == 'x' else body[:, 1]
    new = [0] + [i for i in range(1, len(frames)) if np.any(frames[i] != frames[i - 1])]
    SERIES[name] = {'t': t.round(4).tolist(), 'camera': pos.round(2).tolist(), 'body_x': np.round(body[:, 0], 2).tolist(),
                    'body_y': np.round(body[:, 1], 2).tolist(), 'new': new}
    moving = np.nonzero(np.abs(pos - pos[0]) > 3)[0]
    if name.startswith(('camtest', 'hop', 'agent')) or not len(moving):
        return {'name': name, 'note': 'series only' if len(moving) else 'camera never moved', 'captures': len(frames),
                'duration_s': round(float(t[-1]), 2), 'checker_period_px': round(float(period), 1)}, frames, t
    changes = np.nonzero(np.abs(np.diff(pos)) > 0.2)[0]
    t0, t1 = t[moving[0]] + 0.5, t[changes[-1]] - 0.5
    steady = (t >= t0) & (t <= t1)
    grid = np.arange(t0, t1, 0.02)
    held = pos[np.searchsorted(t, grid, side='right') - 1]
    step = np.diff(held)
    speed = np.polyfit(t[steady], pos[steady], 1)[0]
    devs = []
    for s0 in np.arange(t0, t1 - 0.5, 0.25):
        m = (t >= s0) & (t < s0 + 0.5)
        if m.sum() < 3:
            continue
        c = np.polyfit(t[m], pos[m], 1)
        devs += list(pos[m] - np.polyval(c, t[m]))
    rest = np.nanmedian(along[:max(3, moving[0])])
    swing = along - rest
    new_t = t[new]
    return {
        'name': name, 'axis': axis, 'captures': len(frames), 'duration_s': round(float(t[-1]), 2),
        'capture_fps': round(len(frames) / float(t[-1]), 1),
        'new_frames_per_s_walking': round(float(((new_t >= t0) & (new_t <= t1)).sum() / (t1 - t0)), 1),
        'checker_period_px': round(float(period), 1),
        'camera_speed_px_s': round(float(abs(speed)), 1),
        'still_50hz_frames_walking': round(float(np.mean(np.abs(step) < 0.2)), 3),
        'speed_jitter': round(float(np.std(step / 0.02) / abs(speed)), 2) if speed else None,
        'judder_rms_px': round(float(np.sqrt(np.mean(np.square(devs)))), 2) if devs else None,
        'judder_max_px': round(float(np.max(np.abs(devs))), 2) if devs else None,
        'body_swing_max_px_walking': round(float(np.nanmax(np.abs(swing[steady]))), 2),
        'body_swing_max_px_clip': round(float(np.nanmax(np.abs(swing))), 2),
        'body_swing_rms_px_walking': round(float(np.sqrt(np.nanmean(np.square(swing[steady])))), 2),
        'body_found_share': round(float(np.mean(~np.isnan(along))), 3),
    }, frames, t


def write_clip(path, frames, t, fps=100):
    grid = np.arange(0, t[-1], 1 / fps)
    idx = np.searchsorted(t, grid, side='right') - 1
    h, w = frames.shape[1:3]
    enc = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{w}x{h}', '-r', str(fps), '-i', '-',
                            '-c:v', 'libx264', '-crf', '12', '-preset', 'fast', '-pix_fmt', 'yuv444p', str(path)], stdin=subprocess.PIPE)
    for i in idx:
        enc.stdin.write(frames[i].tobytes())
    enc.stdin.close()
    enc.wait(timeout=300)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path)
    parser.add_argument('--port', type=int, default=0)
    parser.add_argument('--clips', default='walk,run')
    parser.add_argument('--window', default='1024x768')
    parser.add_argument('--fps', type=int, default=100)
    parser.add_argument('--deadline', type=int, default=3600)
    client_desktop.add_arguments(parser)
    # ffmpeg grabs the window by handle, which needs it on screen: offscreen
    # PrintWindow reached only about 15 fps here.
    parser.set_defaults(client_desktop='visible')
    args = parser.parse_args()
    try:
        ctypes.windll.shcore.SetProcessDpiAwareness(2)
    except (AttributeError, OSError):
        pass
    repo = Path(__file__).resolve().parents[3]
    output = (args.output or Path(tempfile.gettempdir()) / ('civ13-walk-client-' + uuid.uuid4().hex)).resolve()
    if output.exists() and any(output.iterdir()):
        raise RuntimeError('Output evidence directory must be fresh')
    (output / 'clips').mkdir(parents=True)
    port = args.port or free_port()
    head = subprocess.check_output(['git', '-C', str(repo), 'rev-parse', 'HEAD'], text=True).strip()
    status = subprocess.check_output(['git', '-C', str(repo), 'status', '--porcelain'], text=True)
    source = repo / ('.walk_client_' + uuid.uuid4().hex + '.dme')
    created = [source.with_suffix(s) for s in ('.dme', '.dmb', '.rsc', '.int', '.lk')]
    daemon = client = desk = None
    results = []
    win_w, win_h = (int(v) for v in args.window.split('x'))
    try:
        dme = (repo / 'civ13.dme').read_text(encoding='utf-8-sig')
        source.write_text(dme + PROBE_INCLUDE, encoding='utf-8')
        build = subprocess.run([str(args.byond_bin / 'dm.exe'), '-max_errors', '0', source.name], cwd=repo, capture_output=True, text=True, timeout=1200)
        log = build.stdout + build.stderr
        (output / 'compile.log').write_text(log, encoding='utf-8')
        if build.returncode or '0 errors' not in log:
            raise RuntimeError('Probe compilation failed; see compile.log')
        source.with_suffix('.dmb').replace(output / 'probe.dmb')
        source.with_suffix('.rsc').replace(output / 'probe.rsc')
        for path in subprocess.check_output(['git', '-C', str(repo), 'ls-files', '--', 'config', 'maps/heights'], text=True).splitlines():
            target = output / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((repo / path).read_bytes())
        (output / 'manifest.json').write_text(json.dumps({'tested_commit': head, 'working_tree_status': status, 'port': port, 'clips': args.clips}, indent=2), encoding='utf-8')
        with (output / 'daemon-output.log').open('w') as out:
            daemon = subprocess.Popen([str(args.byond_bin / 'dd.exe'), 'probe.dmb', str(port), '-trusted', '-ip', '127.0.0.1',
                                       '-params', f'tested_commit={head}&clips={args.clips}', '-log', 'startup.log'],
                                      cwd=output, stdout=out, stderr=subprocess.STDOUT)
        print(f'Daemon PID {daemon.pid} on 127.0.0.1:{port}; evidence in {output}', flush=True)
        started = time.monotonic()
        last_phase = None
        done = set()
        while not (output / 'result.json').exists():
            if time.monotonic() - started > args.deadline:
                raise RuntimeError(f'Whole-run {args.deadline}-second deadline')
            if daemon.poll() is not None:
                break
            phase = (read_json(output / 'phase.json') or {}).get('phase')
            if phase != last_phase:
                print(f'[{round(time.monotonic() - started)} s] {phase}', flush=True)
                last_phase = phase
            if phase == 'waiting_for_client' and client is None:
                desk = client_desktop.ClientDesktop.from_args(args).open()
                print(f'Client desktop: {desk.mode}', flush=True)
                client = desk.launch([str(args.byond_bin / 'dreamseeker.exe'), f'byond://127.0.0.1:{port}'])
                hwnd, _ = desk.wait_window(client.pid)
                desk.place(hwnd, win_w, win_h)
            request = output / 'rec-request.txt'
            if client and request.exists():
                try:
                    name = request.read_text().strip()
                except (PermissionError, FileNotFoundError):
                    name = ''
                if name and name not in done:
                    hwnd, rect = desk.window(client.pid)
                    rec = Recorder(hwnd, output / 'clips' / f'{name}.mkv', args.fps)
                    time.sleep(0.5)
                    (output / f'rec-ack-{name}.txt').write_text('ok')
                    stop = output / 'rec-stop.txt'
                    until = time.monotonic() + 60
                    while not (stop.exists() and read_text(stop) == name) and time.monotonic() < until:
                        time.sleep(0.01)
                    rec.finish()
                    box = None
                    try:
                        full, times = rec.load()
                        cropped, box = crop_frames(full, name)
                        del full
                        row, frames, t = analyse(name, list(cropped), times)
                        write_clip(output / 'clips' / f'{name}.mp4', frames, t)
                    except Exception as exc:  # keep going; record why
                        row = {'name': name, 'error': repr(exc)}
                    row['window_rect'] = rect
                    row['crop_box'] = box
                    results.append(row)
                    print(json.dumps(row), flush=True)
                    done.add(name)
                    (output / f'rec-done-{name}.txt').write_text('ok')
            time.sleep(0.05)
        time.sleep(3)
        result = read_json(output / 'result.json')
        summary = {'probe': result, 'clips': results, 'output': str(output), 'tested_commit': head}
        (output / 'summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
        (output / 'series.json').write_text(json.dumps(SERIES), encoding='utf-8')
        print(json.dumps({'passed': bool(result and result.get('passed')), 'failure': result and result.get('failure'), 'output': str(output)}))
    finally:
        for process in (client, daemon):
            if process and process.poll() is None:
                process.kill()
                process.wait(timeout=15)
        if desk:
            desk.close()
        for path in created:
            if path.exists():
                path.unlink()


if __name__ == '__main__':
    main()
