"""Run Dream Seeker probe clients without windows on the maintainer's screen.

Dream Seeker has no headless mode. A probe client started the plain way opens a
window on the maintainer's screen and can steal focus. ClientDesktop keeps it
out of sight and captures its window with PrintWindow:

  offscreen  (default) the real desktop, with every window of the step parked
             past the right edge of all monitors, no taskbar button and never
             activated. The GPU path is the player's, so plane masters, render
             targets and filters draw exactly as on a visible client.
  hidden     a separate, never-shown desktop. Nothing can flash on screen, but
             Dream Seeker skips plane masters and render targets there (checked
             on BYOND 516.1690), so Civ13's map draws wrong. Only for checks
             that do not look at the map.
  visible    the old behaviour: a normal window on the user's desktop.
  auto       offscreen.

Every process the probe starts through ClientDesktop goes into one Job object
that kills its whole process tree when the step ends. Closing the step also
frees the hidden desktop if there is one and, unless told not to, removes the
cache folders Dream Seeker added under Documents\\BYOND\\cache during the step,
so repeated runs leave nothing behind.

Choose the mode with --client-desktop or CIV13_CLIENT_DESKTOP.

Usage:

    with ClientDesktop.from_args(args) as desk:
        client = desk.launch([dreamseeker, f'byond://127.0.0.1:{port}'])
        shot = desk.capture(client.pid, output / 'shots' / 'start.png')

Run `py -3 tests/probe_support/client_desktop_check.py --byond-bin <bin>` on a
machine to see which modes draw the same picture as a visible client there.
"""
import argparse
import os
from pathlib import Path
import queue
import re
import shutil
import struct
import threading
import time
import uuid
import zlib

MODES = ('auto', 'offscreen', 'hidden', 'visible')
ENV_MODE = 'CIV13_CLIENT_DESKTOP'

if os.name == 'nt':
    import ctypes as c
    from ctypes import wintypes as w

    _k32 = c.WinDLL('kernel32', use_last_error=True)
    _u32 = c.WinDLL('user32', use_last_error=True)
    _g32 = c.WinDLL('gdi32', use_last_error=True)

    class _Startup(c.Structure):
        _fields_ = [('cb', w.DWORD), ('reserved', w.LPWSTR), ('desktop', w.LPWSTR), ('title', w.LPWSTR)] + [
            (n, w.DWORD) for n in ('x', 'y', 'xsize', 'ysize', 'xchars', 'ychars', 'fill', 'flags')] + [
            ('show', w.WORD), ('reserved2size', w.WORD), ('reserved2', c.c_void_p),
            ('stdin', w.HANDLE), ('stdout', w.HANDLE), ('stderr', w.HANDLE)]

    class _ProcessInfo(c.Structure):
        _fields_ = [('process', w.HANDLE), ('thread', w.HANDLE), ('pid', w.DWORD), ('tid', w.DWORD)]

    class _BasicLimits(c.Structure):
        _fields_ = [('process_time', c.c_longlong), ('job_time', c.c_longlong), ('flags', w.DWORD),
                    ('minws', c.c_size_t), ('maxws', c.c_size_t), ('active', w.DWORD),
                    ('affinity', c.c_size_t), ('priority', w.DWORD), ('scheduling', w.DWORD)]

    class _JobLimits(c.Structure):
        _fields_ = [('basic', _BasicLimits), ('io', c.c_ulonglong * 6),
                    ('process_memory', c.c_size_t), ('job_memory', c.c_size_t),
                    ('peak_process', c.c_size_t), ('peak_job', c.c_size_t)]

    _ENUM = c.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)
    _WINEVENT = c.WINFUNCTYPE(None, w.HANDLE, w.DWORD, w.HWND, w.LONG, w.LONG, w.DWORD, w.DWORD)
    for _fn, _res, _argt in (
            (_u32.CreateDesktopW, w.HANDLE, [w.LPCWSTR, w.LPCWSTR, c.c_void_p, w.DWORD, w.DWORD, c.c_void_p]),
            (_u32.CloseDesktop, w.BOOL, [w.HANDLE]),
            (_u32.SetThreadDesktop, w.BOOL, [w.HANDLE]),
            (_u32.EnumDesktopWindows, w.BOOL, [w.HANDLE, _ENUM, w.LPARAM]),
            (_u32.EnumWindows, w.BOOL, [_ENUM, w.LPARAM]),
            (_u32.GetWindowThreadProcessId, w.DWORD, [w.HWND, c.POINTER(w.DWORD)]),
            (_u32.IsWindowVisible, w.BOOL, [w.HWND]),
            (_u32.GetWindowRect, w.BOOL, [w.HWND, c.POINTER(w.RECT)]),
            (_u32.ShowWindow, w.BOOL, [w.HWND, c.c_int]),
            (_u32.MoveWindow, w.BOOL, [w.HWND, c.c_int, c.c_int, c.c_int, c.c_int, w.BOOL]),
            (_u32.SetForegroundWindow, w.BOOL, [w.HWND]),
            (_u32.GetSystemMetrics, c.c_int, [c.c_int]),
            (_u32.GetWindowLongW, w.LONG, [w.HWND, c.c_int]),
            (_u32.SetWindowLongW, w.LONG, [w.HWND, c.c_int, w.LONG]),
            (_u32.SetWindowPos, w.BOOL, [w.HWND, w.HWND, c.c_int, c.c_int, c.c_int, c.c_int, w.UINT]),
            (_u32.IsIconic, w.BOOL, [w.HWND]),
            (_u32.SetLayeredWindowAttributes, w.BOOL, [w.HWND, w.DWORD, w.BYTE, w.DWORD]),
            (_u32.GetAncestor, w.HWND, [w.HWND, w.UINT]),
            (_u32.SetWinEventHook, w.HANDLE, [w.DWORD, w.DWORD, w.HMODULE, _WINEVENT, w.DWORD, w.DWORD, w.DWORD]),
            (_u32.UnhookWinEvent, w.BOOL, [w.HANDLE]),
            (_u32.MsgWaitForMultipleObjects, w.DWORD, [w.DWORD, c.c_void_p, w.BOOL, w.DWORD, w.DWORD]),
            (_u32.PeekMessageW, w.BOOL, [c.POINTER(w.MSG), w.HWND, w.UINT, w.UINT, w.UINT]),
            (_u32.TranslateMessage, w.BOOL, [c.POINTER(w.MSG)]),
            (_u32.DispatchMessageW, w.LPARAM, [c.POINTER(w.MSG)]),
            (_u32.PrintWindow, w.BOOL, [w.HWND, w.HDC, w.UINT]),
            (_u32.GetDC, w.HDC, [w.HWND]),
            (_u32.ReleaseDC, c.c_int, [w.HWND, w.HDC]),
            (_g32.CreateCompatibleDC, w.HDC, [w.HDC]),
            (_g32.CreateCompatibleBitmap, w.HBITMAP, [w.HDC, c.c_int, c.c_int]),
            (_g32.SelectObject, w.HGDIOBJ, [w.HDC, w.HGDIOBJ]),
            (_g32.DeleteObject, w.BOOL, [w.HGDIOBJ]),
            (_g32.DeleteDC, w.BOOL, [w.HDC]),
            (_g32.GetDIBits, c.c_int, [w.HDC, w.HBITMAP, w.UINT, w.UINT, c.c_void_p, c.c_void_p, w.UINT]),
            (_k32.CreateJobObjectW, w.HANDLE, [c.c_void_p, w.LPCWSTR]),
            (_k32.SetInformationJobObject, w.BOOL, [w.HANDLE, c.c_int, c.c_void_p, w.DWORD]),
            (_k32.AssignProcessToJobObject, w.BOOL, [w.HANDLE, w.HANDLE]),
            (_k32.TerminateJobObject, w.BOOL, [w.HANDLE, w.UINT]),
            (_k32.CreateProcessW, w.BOOL, [w.LPCWSTR, w.LPWSTR, c.c_void_p, c.c_void_p, w.BOOL, w.DWORD,
                                            c.c_void_p, w.LPCWSTR, c.POINTER(_Startup), c.POINTER(_ProcessInfo)]),
            (_k32.ResumeThread, w.DWORD, [w.HANDLE]),
            (_k32.WaitForSingleObject, w.DWORD, [w.HANDLE, w.DWORD]),
            (_k32.GetExitCodeProcess, w.BOOL, [w.HANDLE, c.POINTER(w.DWORD)]),
            (_k32.TerminateProcess, w.BOOL, [w.HANDLE, w.UINT]),
            (_k32.CloseHandle, w.BOOL, [w.HANDLE]),
            (_k32.CreateFileW, w.HANDLE, [w.LPCWSTR, w.DWORD, w.DWORD, c.c_void_p, w.DWORD, w.DWORD, w.HANDLE]),
            (_k32.SetHandleInformation, w.BOOL, [w.HANDLE, w.DWORD, w.DWORD])):
        _fn.restype, _fn.argtypes = _res, _argt


def add_arguments(parser):
    """Adds --client-desktop and --keep-client-cache to a probe's argument parser."""
    parser.add_argument('--client-desktop', choices=MODES, default=os.environ.get(ENV_MODE, 'auto'),
                        help='where Dream Seeker windows open: parked off-screen (auto, offscreen), a hidden desktop, or visible')
    parser.add_argument('--keep-client-cache', action='store_true',
                        help='keep the BYOND cache folders Dream Seeker adds during the run')
    return parser


def quote_argument(text):
    """One argument quoted the way CreateProcess and the C runtime split it."""
    text = str(text)
    if text and not any(ch in text for ch in ' \t"'):
        return text
    out, slashes = ['"'], 0
    for ch in text:
        if ch == '\\':
            slashes += 1
            continue
        if ch == '"':
            out.append('\\' * (slashes * 2 + 1) + '"')
        else:
            out.append('\\' * slashes + ch)
        slashes = 0
    out.append('\\' * (slashes * 2) + '"')
    return ''.join(out)


def png(width, height, bgra):
    """Top-down 32-bit BGRA pixels as an RGB PNG."""
    rows = bytearray()
    for y in range(height):
        row = bgra[y * width * 4:(y + 1) * width * 4]
        rows.append(0)
        rgb = bytearray(width * 3)
        rgb[0::3], rgb[1::3], rgb[2::3] = row[2::4], row[1::4], row[0::4]
        rows += rgb

    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)

    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(bytes(rows), 6)) + chunk(b'IEND', b''))


def documents_dir():
    """The user's real Documents folder; it is often redirected (OneDrive)."""
    if os.name == 'nt':
        guid = (c.c_ubyte * 16)(*b'\xd0\x9a\xd3\xfd\x8f\x23\xaf\x46\xad\xb4\x6c\x85\x48\x03\x69\xc7')  # FOLDERID_Documents
        found = c.c_wchar_p()
        shell = c.WinDLL('shell32')
        if shell.SHGetKnownFolderPath(c.byref(guid), 0, None, c.byref(found)) == 0:
            try:
                return Path(found.value)
            finally:
                c.windll.ole32.CoTaskMemFree(found)
    home = os.environ.get('USERPROFILE')
    return Path(home) / 'Documents' if home else None


def park_position():
    """(x, y, width, height) of an off-screen window: just past the right edge of
    all monitors, the primary screen's size."""
    if os.name != 'nt':
        raise RuntimeError('needs Windows')
    left, width = _u32.GetSystemMetrics(76), _u32.GetSystemMetrics(78)  # SM_XVIRTUALSCREEN, SM_CXVIRTUALSCREEN
    return left + width + 400, _u32.GetSystemMetrics(77), _u32.GetSystemMetrics(0), _u32.GetSystemMetrics(1)


def offscreen_skin(text, x, y, width, height):
    """A .dmf with its default main window opening at (x, y), unmaximised, with no
    remembered position. Dream Seeker creates and shows its main window itself, in
    one go, before another process can move it, so this is the only way it never
    appears on a monitor at all. Layout and every other element stay as they are."""
    lines = text.splitlines()
    wanted = {'pos': f'{x},{y}', 'size': f'{width}x{height}', 'is-maximized': 'false', 'saved-params': '""'}
    starts = [i for i, line in enumerate(lines) if re.match(r'\telem\b', line)] + [len(lines)]
    patched = 0
    for begin, end in zip(starts, starts[1:]):
        block = lines[begin + 1:end]
        keys = {line.strip().split(' = ', 1)[0]: n for n, line in enumerate(block) if line.startswith('\t\t') and ' = ' in line}
        if 'type' not in keys or block[keys['type']].strip() != 'type = MAIN':
            continue
        if 'is-default' not in keys or block[keys['is-default']].strip() != 'is-default = true':
            continue
        for key, value in wanted.items():
            if key in keys:
                block[keys[key]] = f'\t\t{key} = {value}'
        block[:0] = [f'\t\t{key} = {value}' for key, value in wanted.items() if key not in keys]
        lines[begin + 1:end] = block
        patched += 1
        break
    if not patched:
        raise ValueError('no default main window in the skin')
    return '\n'.join(lines) + '\n'


def stage_offscreen_skin(dme_text, repo, args, created):
    """For a probe build: when the client will run off-screen, points the temporary
    .dme at a copy of interface/skin.dmf whose main window opens off-screen. The copy
    is added to created (the runner deletes those). Returns the .dme text."""
    if getattr(args, 'client_desktop', 'auto') not in ('auto', 'offscreen'):
        return dme_text
    include = '#include "interface\\skin.dmf"'
    if dme_text.count(include) != 1:
        raise RuntimeError('Cannot find the skin include in civ13.dme')
    skin = Path(repo) / ('.probe_skin_' + uuid.uuid4().hex + '.dmf')
    skin.write_text(offscreen_skin((Path(repo) / 'interface' / 'skin.dmf').read_text(encoding='utf-8-sig'), *park_position()),
                    encoding='utf-8')
    created.append(skin)
    return dme_text.replace(include, f'#include "{skin.name}"')


def byond_cache_dir():
    """Documents\\BYOND\\cache, where Dream Seeker unpacks each server's resources."""
    documents = documents_dir()
    return documents / 'BYOND' / 'cache' if documents else None


class Process:
    """The parts of subprocess.Popen the probes use, for a process ClientDesktop started."""

    def __init__(self, handle, pid, log=None):
        self._handle, self.pid, self._log, self.returncode = handle, pid, log, None

    def poll(self):
        if self.returncode is None and self._handle:
            if _k32.WaitForSingleObject(self._handle, 0) == 0:
                code = w.DWORD()
                _k32.GetExitCodeProcess(self._handle, c.byref(code))
                self.returncode = code.value
        return self.returncode

    def wait(self, timeout=None):
        limit = 0xFFFFFFFF if timeout is None else int(timeout * 1000)
        if self.poll() is None and _k32.WaitForSingleObject(self._handle, limit) != 0:
            raise TimeoutError(f'process {self.pid} did not exit')
        return self.poll()

    def kill(self):
        if self.poll() is None:
            _k32.TerminateProcess(self._handle, 1)

    terminate = kill

    def close(self):
        for handle in (self._handle, self._log):
            if handle:
                _k32.CloseHandle(handle)
        self._handle = self._log = None


class _DesktopThread:
    """One worker thread bound to the hidden desktop. Window calls (finding,
    sizing, PrintWindow) run here, because a thread only sees and paints windows
    of the desktop it is on."""

    def __init__(self, desktop):
        self._jobs = queue.Queue()
        ready = queue.Queue()
        self._thread = threading.Thread(target=self._run, args=(desktop, ready), daemon=True, name='client-desktop')
        self._thread.start()
        error = ready.get()
        if error:
            raise OSError(error)

    def _run(self, desktop, ready):
        if desktop and not _u32.SetThreadDesktop(desktop):
            ready.put(f'SetThreadDesktop failed ({c.get_last_error()})')
            return
        ready.put(None)
        while True:
            job = self._jobs.get()
            if job is None:
                return
            fn, args, answer = job
            try:
                answer.put((True, fn(*args)))
            except BaseException as error:  # handed back to the caller
                answer.put((False, error))

    def call(self, fn, *args):
        answer = queue.Queue()
        self._jobs.put((fn, args, answer))
        ok, value = answer.get()
        if not ok:
            raise value
        return value

    def stop(self):
        self._jobs.put(None)
        self._thread.join(timeout=10)


class ClientDesktop:
    """A probe step's client windows: hidden desktop, one kill-on-close Job, cache clean-up."""

    def __init__(self, mode='auto', keep_cache=False, log=print):
        if mode not in MODES:
            raise ValueError(f'client desktop mode must be one of {MODES}')
        if os.name != 'nt':
            raise RuntimeError('Dream Seeker clients need Windows')
        self.requested, self.keep_cache, self._log = mode, keep_cache, log
        self.mode = None
        self.name = None
        self._desktop = self._job = self._worker = None
        self._processes = []
        self._pids = set()
        self._cache_before = None

    @classmethod
    def from_args(cls, args, log=print):
        return cls(getattr(args, 'client_desktop', 'auto'), getattr(args, 'keep_client_cache', False), log)

    # -- life cycle -----------------------------------------------------------------
    def __enter__(self):
        self.open()
        return self

    def __exit__(self, *_):
        self.close()

    def open(self):
        cache = byond_cache_dir()
        if cache and cache.is_dir() and not self.keep_cache:
            self._cache_before = {entry.name for entry in cache.iterdir()}
        self._job = _k32.CreateJobObjectW(None, None)
        if not self._job:
            raise OSError(f'CreateJobObject failed ({c.get_last_error()})')
        limits = _JobLimits()
        limits.basic.flags = 0x2000  # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        if not _k32.SetInformationJobObject(self._job, 9, c.byref(limits), c.sizeof(limits)):
            raise OSError(f'SetInformationJobObject failed ({c.get_last_error()})')
        if self.requested in ('auto', 'offscreen'):
            self._open_offscreen()
        elif self.requested == 'hidden':
            try:
                self._open_hidden()
            except OSError as error:
                self.close()
                raise OSError(f'Hidden desktop unavailable: {error}') from error
        if not self.mode:
            self.mode = 'visible'
            self._worker = _DesktopThread(None)
        return self

    def _open_offscreen(self):
        """The real desktop, so the GPU path matches a player's client exactly, with
        every window of the step parked past the right edge of all monitors: no
        taskbar button, never activated. PrintWindow still reads the window."""
        x, y, width, height = park_position()
        self._park, self._size = (x, y), (width, height)
        self.mode = 'offscreen'
        self._worker = _DesktopThread(None)
        self._keeping = True
        self._keeper = threading.Thread(target=self._keep_parked, daemon=True, name='client-park')
        self._keeper.start()

    def _park_window(self, hwnd, width=None, height=None):
        style = _u32.GetWindowLongW(hwnd, -20)  # GWL_EXSTYLE
        wanted = (style | 0x80 | 0x08000000) & ~0x40000  # TOOLWINDOW | NOACTIVATE, not APPWINDOW
        if wanted != style:
            _u32.SetWindowLongW(hwnd, -20, wanted)
        if _u32.IsIconic(hwnd):
            _u32.ShowWindow(hwnd, 4)  # SW_SHOWNOACTIVATE: minimised windows stop drawing
        flags = 0x0010 | 0x0004 | 0x0020 | 0x4000  # NOACTIVATE | NOZORDER | FRAMECHANGED | ASYNCWINDOWPOS
        if not (width and height):
            flags |= 0x0001  # NOSIZE
        _u32.SetWindowPos(hwnd, None, self._park[0], self._park[1], width or 0, height or 0, flags)

    def _parked(self, rect):
        return rect[0] >= self._park[0] - 8 and rect[1] == self._park[1]

    def _tend(self, hwnd):
        """One window of the step: transparent and taskbar-less until it is shown
        off-screen, then opaque (for a true capture) but still taskbar-less."""
        if _u32.GetAncestor(hwnd, 2) != hwnd:  # GA_ROOT: top-level windows only
            return
        rect = w.RECT()
        _u32.GetWindowRect(hwnd, c.byref(rect))
        parked = self._parked((rect.left, rect.top))
        style = _u32.GetWindowLongW(hwnd, -20)  # GWL_EXSTYLE
        wanted = (style | 0x80 | 0x08000000) & ~0x40000  # TOOLWINDOW | NOACTIVATE, not APPWINDOW
        if parked and _u32.IsWindowVisible(hwnd):
            wanted &= ~0x80000
        else:
            wanted |= 0x80000  # LAYERED
        if wanted != style:
            _u32.SetWindowLongW(hwnd, -20, wanted)
            if wanted & 0x80000 and not style & 0x80000:
                _u32.SetLayeredWindowAttributes(hwnd, 0, 0, 0x2)  # alpha 0
        if not parked:
            self._park_window(hwnd)

    def _keep_parked(self):
        """Keeps every top-level window of the step's processes (the client, its
        dialogs and error boxes) off-screen. Dream Seeker creates its windows
        hidden, then resets their styles and shows them maximised onto a monitor
        whatever position it was given. A WinEvent hook catches each window as it
        is created, restyled into place or shown, and a fast poll backs it up."""
        @_WINEVENT
        def on_event(_hook, _event, hwnd, id_object, id_child, _thread, _time):
            if hwnd and id_object == 0 and id_child == 0 and self._keeping:
                owner = w.DWORD()
                _u32.GetWindowThreadProcessId(hwnd, c.byref(owner))
                if owner.value in self._pids:
                    self._tend(hwnd)

        # EVENT_OBJECT_CREATE .. EVENT_OBJECT_LOCATIONCHANGE (show, hide, reorder,
        # focus, state, location), out of context, not this process.
        hook = _u32.SetWinEventHook(0x8000, 0x800B, None, on_event, 0, 0, 0x0000 | 0x0002)
        message = w.MSG()
        try:
            while self._keeping:
                _u32.MsgWaitForMultipleObjects(0, None, False, 10, 0x04FF)  # QS_ALLINPUT
                while _u32.PeekMessageW(c.byref(message), None, 0, 0, 1):  # PM_REMOVE
                    _u32.TranslateMessage(c.byref(message))
                    _u32.DispatchMessageW(c.byref(message))
                for pid in list(self._pids):
                    for _, hwnd, _rect in self._windows(pid, hidden_too=True):
                        self._tend(hwnd)
        finally:
            if hook:
                _u32.UnhookWinEvent(hook)

    def _open_hidden(self):
        name = 'civ13-probe-' + uuid.uuid4().hex[:12]
        # Read/create windows, enumerate, switch threads, and the generic rights a
        # process started on the desktop needs.
        access = 0x0001 | 0x0002 | 0x0004 | 0x0040 | 0x0080 | 0x0100 | 0x10000000
        desktop = _u32.CreateDesktopW(name, None, None, 0, access, None)
        if not desktop:
            raise OSError(f'CreateDesktop failed ({c.get_last_error()})')
        try:
            worker = _DesktopThread(desktop)
        except OSError:
            _u32.CloseDesktop(desktop)
            raise
        self._desktop, self._worker, self.name, self.mode = desktop, worker, name, 'hidden'

    def close(self):
        """Kills everything the step started, frees the desktop and cleans the cache."""
        if self._job:
            _k32.TerminateJobObject(self._job, 1)
        for process in self._processes:
            try:
                process.wait(timeout=15)
            except TimeoutError:
                self._log(f'Process {process.pid} still running after its job was killed')
            process.close()
        self._processes.clear()
        if getattr(self, '_keeper', None):
            self._keeping = False
            self._keeper.join(timeout=5)
            self._keeper = None
        if self._job:
            _k32.CloseHandle(self._job)
            self._job = None
        if self._worker:
            self._worker.stop()
            self._worker = None
        if self._desktop:
            _u32.CloseDesktop(self._desktop)
            self._desktop = None
        self._clean_cache()

    def _clean_cache(self):
        cache, before = byond_cache_dir(), self._cache_before
        self._cache_before = None
        if before is None or not cache or not cache.is_dir():
            return
        for entry in cache.iterdir():
            if entry.name in before:
                continue
            for attempt in range(5):
                try:
                    shutil.rmtree(entry) if entry.is_dir() else entry.unlink()
                    break
                except FileNotFoundError:
                    break
                except OSError:
                    time.sleep(1)  # Dream Seeker may still be letting go of the files.
            else:
                self._log(f'Could not remove BYOND cache entry {entry}')

    # -- processes -----------------------------------------------------------------
    def launch(self, argv, cwd=None, stdout=None):
        """Starts argv on this step's desktop inside its Job. stdout may be a path:
        output and errors are appended there. Returns a Popen-like Process."""
        startup = _Startup()
        startup.cb = c.sizeof(_Startup)
        desktop = f'WinSta0\\{self.name}' if self.mode == 'hidden' else None
        startup.desktop = desktop
        if self.mode == 'offscreen':
            startup.flags = 0x1 | 0x4  # STARTF_USESHOWWINDOW | STARTF_USEPOSITION
            startup.show = 4  # SW_SHOWNOACTIVATE
            startup.x, startup.y = self._park
        log = None
        inherit = False
        if stdout is not None:
            log = _k32.CreateFileW(str(stdout), 0x0004 | 0x0100, 0x1 | 0x2, None, 4, 0x80, None)  # append, OPEN_ALWAYS
            if log in (None, w.HANDLE(-1).value):
                raise OSError(f'Could not open {stdout} ({c.get_last_error()})')
            _k32.SetHandleInformation(log, 1, 1)  # HANDLE_FLAG_INHERIT
            startup.flags |= 0x100  # STARTF_USESTDHANDLES
            startup.stdout = startup.stderr = log
            inherit = True
        info = _ProcessInfo()
        command = c.create_unicode_buffer(' '.join(quote_argument(a) for a in argv))
        flags = 0x00000004 | 0x00000400 | 0x08000000  # CREATE_SUSPENDED | UNICODE_ENVIRONMENT | CREATE_NO_WINDOW
        if not _k32.CreateProcessW(None, command, None, None, inherit, flags, None,
                                   str(cwd) if cwd else None, c.byref(startup), c.byref(info)):
            error = c.get_last_error()
            if log:
                _k32.CloseHandle(log)
            raise OSError(f'CreateProcess failed for {argv[0]} ({error})')
        if not _k32.AssignProcessToJobObject(self._job, info.process):
            error = c.get_last_error()
            _k32.TerminateProcess(info.process, 1)
            _k32.CloseHandle(info.thread)
            _k32.CloseHandle(info.process)
            if log:
                _k32.CloseHandle(log)
            raise OSError(f'AssignProcessToJobObject failed ({error})')
        self._pids.add(info.pid)  # tended from its first window on
        _k32.ResumeThread(info.thread)
        _k32.CloseHandle(info.thread)
        process = Process(info.process, info.pid, log)
        self._processes.append(process)
        return process

    # -- windows -------------------------------------------------------------------
    def _windows(self, pid, hidden_too=False):
        found = []

        @_ENUM
        def visit(hwnd, _):
            owner = w.DWORD()
            _u32.GetWindowThreadProcessId(hwnd, c.byref(owner))
            if owner.value == pid and (hidden_too or _u32.IsWindowVisible(hwnd)):
                rect = w.RECT()
                _u32.GetWindowRect(hwnd, c.byref(rect))
                found.append(((rect.right - rect.left) * (rect.bottom - rect.top), hwnd,
                              (rect.left, rect.top, rect.right, rect.bottom)))
            return True

        if self._desktop:
            _u32.EnumDesktopWindows(self._desktop, visit, 0)
        else:
            _u32.EnumWindows(visit, 0)
        return found

    def window(self, pid):
        """(hwnd, (left, top, right, bottom)) of the process's largest visible window, or (None, None)."""
        found = self._worker.call(self._windows, pid)
        return max(found)[1:] if found else (None, None)

    def wait_window(self, pid, timeout=120):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            hwnd, rect = self.window(pid)
            if hwnd:
                return hwnd, rect
            time.sleep(0.5)
        raise RuntimeError('The Dream Seeker window was not found')

    def place(self, hwnd, width=None, height=None):
        """Maximises the window, or gives it an exact outer size at the top left.
        Off-screen, "maximised" is the primary screen's size, still parked."""
        def run():
            if self.mode == 'offscreen':
                _u32.ShowWindow(hwnd, 4) if _u32.IsIconic(hwnd) else None
                size = (width, height) if width and height else self._size
                self._park_window(hwnd, *size)
            elif width and height:
                _u32.ShowWindow(hwnd, 9)  # SW_RESTORE
                _u32.MoveWindow(hwnd, 0, 0, width, height, True)
            else:
                _u32.ShowWindow(hwnd, 3)  # SW_MAXIMIZE
            if self.mode == 'visible':
                _u32.SetForegroundWindow(hwnd)
        self._worker.call(run)

    def _grab(self, hwnd):
        rect = w.RECT()
        _u32.GetWindowRect(hwnd, c.byref(rect))
        width, height = rect.right - rect.left, rect.bottom - rect.top
        if width < 200 or height < 200:
            raise RuntimeError(f'Client window is too small to capture: {(rect.left, rect.top, rect.right, rect.bottom)}')
        screen = _u32.GetDC(None)
        memory = _g32.CreateCompatibleDC(screen)
        bitmap = _g32.CreateCompatibleBitmap(screen, width, height)
        previous = _g32.SelectObject(memory, bitmap)
        try:
            # The window draws itself into the bitmap: windows covering it, or a
            # desktop nobody is looking at, cannot end up in the picture.
            if not _u32.PrintWindow(hwnd, memory, 2):  # PW_RENDERFULLCONTENT
                raise RuntimeError(f'PrintWindow failed ({c.get_last_error()})')
            header = c.create_string_buffer(struct.pack('<IiiHHIIiiII', 40, width, -height, 1, 32, 0, 0, 0, 0, 0, 0), 44)
            pixels = c.create_string_buffer(width * height * 4)
            _g32.SelectObject(memory, previous)
            previous = None
            if _g32.GetDIBits(memory, bitmap, 0, height, pixels, header, 0) != height:
                raise RuntimeError('GetDIBits failed')
        finally:
            if previous:
                _g32.SelectObject(memory, previous)
            _g32.DeleteObject(bitmap)
            _g32.DeleteDC(memory)
            _u32.ReleaseDC(None, screen)
        return width, height, pixels.raw

    def grab(self, pid, maximise=True, settle=1.5):
        """(width, height, top-down BGRA bytes) of the client window as the player sees it."""
        hwnd, _ = self.window(pid)
        if not hwnd:
            raise RuntimeError('The Dream Seeker window was not found')
        if maximise:
            self.place(hwnd)
            time.sleep(settle)
            hwnd, _ = self.window(pid)
        return self._worker.call(self._grab, hwnd)

    def capture(self, pid, path, maximise=True, settle=1.5):
        """Writes the client window to a PNG (atomically) and returns {width, height, raw}."""
        width, height, raw = self.grab(pid, maximise, settle)
        if len(set(raw[0:len(raw):4097])) < 4:
            raise RuntimeError('Captured picture is blank')
        path = Path(path)
        temporary = path.with_suffix('.tmp')
        temporary.write_bytes(png(width, height, raw))
        temporary.replace(path)  # Probes wait for the finished file.
        return {'width': width, 'height': height, 'raw': raw, 'desktop': self.mode}


def main():
    parser = add_arguments(argparse.ArgumentParser(description='Open and close an empty hidden desktop.'))
    args = parser.parse_args()
    with ClientDesktop.from_args(args) as desk:
        print(f'client desktop: {desk.mode} {desk.name or ""}'.strip())


if __name__ == '__main__':
    main()
