"""Record a real Dream Seeker gameplay video of the loft storeys prototype. Windows only.

Builds a temporary copy of civ13.dme with tests/loft_storeys/video_probe.dm,
starts the daemon on a free loopback port and connects one Dream Seeker
client. The probe stages a roofed stone room with the demo loft inside it and
drives the client's body by holding its movement keys; while the probe's phase
is clip_<name>, ffmpeg (gdigrab) records the client's window to <name>.mp4.

Nothing here touches a live server: its own port, its own folder, versioned
sample config, no saves. Generated sources are removed afterwards.

Usage: py -3 tests/loft_storeys/video_run.py --byond-bin "C:/Program Files (x86)/BYOND/bin" --output D:/GitHub/Civ13-loft-video/run1
"""
import argparse
import ctypes
import json
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time
import uuid

PROBE_INCLUDE = '\n#include "tests\\loft_storeys\\video_probe.dm"\n'


def free_port():
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        return probe.getsockname()[1]


def read_json(path):
    try:
        return json.loads(path.read_text(encoding='utf-8'))
    except (FileNotFoundError, json.JSONDecodeError, PermissionError):
        return None


def client_window(pid):
    """The largest visible top-level window of the client process."""
    user32 = ctypes.windll.user32
    found = []

    @ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    def each(hwnd, _):
        owner = ctypes.c_ulong()
        user32.GetWindowThreadProcessId(ctypes.c_void_p(hwnd), ctypes.byref(owner))
        if owner.value == pid and user32.IsWindowVisible(ctypes.c_void_p(hwnd)):
            rect = (ctypes.c_long * 4)()
            user32.GetWindowRect(ctypes.c_void_p(hwnd), rect)
            found.append(((rect[2] - rect[0]) * (rect[3] - rect[1]), hwnd))
        return True

    user32.EnumWindows(each, None)
    return max(found)[1] if found else None


def hide_other_windows(pid):
    """Hides the client's other top-level windows (dialogs left over the map); returns their titles."""
    user32 = ctypes.windll.user32
    main = client_window(pid)
    hidden = []

    @ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    def each(hwnd, _):
        owner = ctypes.c_ulong()
        user32.GetWindowThreadProcessId(ctypes.c_void_p(hwnd), ctypes.byref(owner))
        if owner.value == pid and hwnd != main and user32.IsWindowVisible(ctypes.c_void_p(hwnd)):
            title = ctypes.create_unicode_buffer(200)
            user32.GetWindowTextW(ctypes.c_void_p(hwnd), title, 200)
            user32.ShowWindow(ctypes.c_void_p(hwnd), 0)  # SW_HIDE
            hidden.append(title.value)
        return True

    user32.EnumWindows(each, None)
    return hidden


def place_window(pid, left, top, width, height):
    """Fixes the client window's place and size, on top; returns its screen rectangle."""
    user32 = ctypes.windll.user32
    hwnd = client_window(pid)
    if not hwnd:
        raise RuntimeError('The Dream Seeker window was not found')
    user32.ShowWindow(ctypes.c_void_p(hwnd), 1)  # SW_SHOWNORMAL
    user32.SetWindowPos(ctypes.c_void_p(hwnd), ctypes.c_void_p(-1), left, top, width, height, 0x0040)  # HWND_TOPMOST, SWP_SHOWWINDOW
    time.sleep(1)
    rect = (ctypes.c_long * 4)()
    user32.GetWindowRect(ctypes.c_void_p(hwnd), rect)
    return list(rect)


def start_recording(ffmpeg, rect, target, fps, inset):
    left, top, right, bottom = rect
    left, top, right, bottom = left + inset, top, right - inset, bottom - inset
    width = (right - left) // 2 * 2
    height = (bottom - top) // 2 * 2
    return subprocess.Popen([ffmpeg, '-y', '-loglevel', 'error', '-f', 'gdigrab', '-draw_mouse', '0', '-framerate', str(fps),
                             '-offset_x', str(left), '-offset_y', str(top), '-video_size', f'{width}x{height}', '-i', 'desktop',
                             '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '18', '-pix_fmt', 'yuv420p', str(target)],
                            stdin=subprocess.PIPE)


def stop_recording(recorder):
    """Stops ffmpeg; returns True only if it finished the file cleanly."""
    try:
        recorder.communicate(b'q', timeout=30)
    except subprocess.TimeoutExpired:
        recorder.kill()
        recorder.wait(timeout=15)
        return False
    return recorder.returncode == 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path)
    parser.add_argument('--ffmpeg', default='ffmpeg')
    parser.add_argument('--fps', type=int, default=30)
    parser.add_argument('--window', default='60,40,1500,960', help='left,top,width,height of the client window')
    parser.add_argument('--inset', type=int, default=8, help='pixels of invisible window border left out at the sides and bottom')
    parser.add_argument('--settle', type=int, default=150, help='deciseconds the probe waits with the body in place before the first clip')
    parser.add_argument('--deadline', type=int, default=3600, help='seconds for the whole run')
    args = parser.parse_args()
    if sys.platform != 'win32':
        raise SystemExit('This recording needs a Windows Dream Seeker client')
    ctypes.windll.shcore.SetProcessDpiAwareness(2)  # Window rectangles in real pixels.
    repo = Path(__file__).resolve().parents[2]
    output = (args.output or Path(tempfile.gettempdir()) / ('civ13-loft-video-' + uuid.uuid4().hex)).resolve()
    if output.exists() and any(output.iterdir()):
        raise RuntimeError('Output directory must be fresh')
    output.mkdir(parents=True, exist_ok=True)
    port = free_port()
    head = subprocess.check_output(['git', '-C', str(repo), 'rev-parse', 'HEAD'], text=True).strip()
    source = repo / ('.loft_video_' + uuid.uuid4().hex + '.dme')
    created = [source.with_suffix(suffix) for suffix in ('.dme', '.dmb', '.rsc', '.int', '.lk')]
    daemon = client = recorder = None
    try:
        dme = (repo / 'civ13.dme').read_text(encoding='utf-8-sig')
        source.write_text(dme + PROBE_INCLUDE, encoding='utf-8')
        build = subprocess.run([str(args.byond_bin / 'dm.exe'), '-max_errors', '0', source.name], cwd=repo, capture_output=True, text=True, timeout=1800)
        log = build.stdout + build.stderr
        (output / 'compile.log').write_text(log, encoding='utf-8')
        if build.returncode or '0 errors, 0 warnings' not in log:
            raise RuntimeError('Probe compilation failed; see compile.log')
        source.with_suffix('.dmb').replace(output / 'probe.dmb')
        source.with_suffix('.rsc').replace(output / 'probe.rsc')
        for path in subprocess.check_output(['git', '-C', str(repo), 'ls-files', '--', 'config', 'maps/heights'], text=True).splitlines():
            target = output / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((repo / path).read_bytes())
        with (output / 'daemon-output.log').open('w') as out:
            daemon = subprocess.Popen([str(args.byond_bin / 'dd.exe'), 'probe.dmb', str(port), '-trusted', '-invisible', '-ip', '127.0.0.1',
                                       '-params', f'tested_commit={head}&settle={args.settle}', '-log', 'startup.log'], cwd=output, stdout=out, stderr=subprocess.STDOUT)
        print(f'Daemon PID {daemon.pid} on 127.0.0.1:{port}; output in {output}', flush=True)
        started = time.monotonic()
        last_phase = None
        bad_recordings = []
        last_recorded = None
        rect = None
        while not (output / 'result.json').exists():
            if time.monotonic() - started > args.deadline:
                raise RuntimeError(f'Whole-run {args.deadline}-second deadline')
            if daemon.poll() is not None:
                break
            phase = (read_json(output / 'phase.json') or {}).get('phase')
            if phase and phase != last_phase:
                print(f'[{round(time.monotonic() - started)} s] {phase}', flush=True)
                last_phase = phase
                if recorder:
                    if not stop_recording(recorder):
                        bad_recordings.append(last_recorded)
                    recorder = None
                if phase == 'waiting_for_client' and client is None:
                    client = subprocess.Popen([str(args.byond_bin / 'dreamseeker.exe'), f'byond://127.0.0.1:{port}'])
                if phase == 'settle':
                    rect = place_window(client.pid, *[int(n) for n in args.window.split(',')])
                    print(f'Client window at {rect}', flush=True)
                if phase.startswith('clip_') and not phase.endswith('_done'):
                    rect = place_window(client.pid, *[int(n) for n in args.window.split(',')])
                    # The pointer off the map: no hover tooltip in the recording.
                    ctypes.windll.user32.SetCursorPos(rect[2] + 120, rect[1] + 300)
                    print(f'Hidden client windows: {hide_other_windows(client.pid)}', flush=True)
                    recorder = start_recording(args.ffmpeg, rect, output / (phase[5:] + '.mp4'), args.fps, args.inset)
                    last_recorded = phase[5:] + '.mp4'
            time.sleep(0.05)
        time.sleep(2)
        # A clip still recording when the run ended is finished and checked here, not in cleanup.
        if recorder:
            if not stop_recording(recorder):
                bad_recordings.append(last_recorded)
            recorder = None
        result = read_json(output / 'result.json')
        if not result:
            raise RuntimeError(f'No result.json (daemon exit {daemon.poll()}); see {output}')
        print(json.dumps({key: result.get(key) for key in ('passed', 'failure', 'failed_phase', 'metrics')}, indent=2))
        if not result.get('passed'):
            raise SystemExit(1)
        if bad_recordings:
            raise SystemExit(f'Recording failed for: {", ".join(bad_recordings)}')
    finally:
        if recorder:
            try:
                stop_recording(recorder)
            except Exception as error:  # cleanup below must still run
                print(f'Stopping the recorder failed: {error}', flush=True)
        for process in (client, daemon):
            if process and process.poll() is None:
                process.kill()
                process.wait(timeout=15)
        for path in created:
            if path.exists():
                path.unlink()


if __name__ == '__main__':
    main()
