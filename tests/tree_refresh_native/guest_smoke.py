"""Run the bound guest/input fixture only as the gated smoke controller's child."""
import ctypes
from ctypes import wintypes
from contextlib import ExitStack
import json
import os
from pathlib import Path
import sys
import time
import uuid

from client_prerequisites import validate_inventory
from dependency_audit import admit_source
from prepare import ROOT, once, prepare
from protocol import require
from supervisor import OwnedRun, facade

sys.path.insert(0, str(ROOT / "scripts"))
from native_fixture import Session, run_native

PORT = 59479


def owned_job(stack, output, hashes):
    output.mkdir()
    job = OwnedRun(output, hashes, wall=110)
    job.port = PORT
    job.open()
    stack.callback(job.cleanup)
    # Each executable gets a separate job with exactly one process slot.
    limits = job.w.JobLimits()
    size = ctypes.sizeof(limits)
    job.a.check(job.a.k.QueryInformationJobObject(job.a.job, 9, ctypes.byref(limits), size, None))
    limits.basic.active = 1
    job.a.check(job.a.k.SetInformationJobObject(job.a.job, 9, ctypes.byref(limits), size))
    return job


def send_right_to_client(pid):
    class GuiInfo(ctypes.Structure):
        _fields_ = [("size", wintypes.DWORD), ("flags", wintypes.DWORD),
                    *((name, wintypes.HWND) for name in
                      ("active", "focus", "capture", "menu", "move", "caret")),
                    ("rect", wintypes.RECT)]

    ui = ctypes.WinDLL("user32", use_last_error=True)
    ui.GetForegroundWindow.restype = wintypes.HWND
    ui.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
    ui.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]
    owner = wintypes.DWORD()
    thread = ui.GetWindowThreadProcessId(ui.GetForegroundWindow(), ctypes.byref(owner))
    require(owner.value == pid and thread, "Guest does not own the foreground window")
    info = GuiInfo()
    info.size = ctypes.sizeof(info)
    require(ui.GetGUIThreadInfo(thread, ctypes.byref(info)) and info.focus, "No focused guest control")
    require(ui.GetWindowThreadProcessId(info.focus, ctypes.byref(owner)) == thread and owner.value == pid,
            "Focused control is not owned by the guest")
    require(ui.PostMessageW(info.focus, 0x100, 0x27, 0x014D0001), "Right-arrow keydown failed")
    time.sleep(0.5)
    require(ui.PostMessageW(info.focus, 0x101, 0x27, 0xC14D0001), "Right-arrow keyup failed")


def main():
    head = os.environ["SOURCE_SHA"]
    admit_source(head, os.environ, os.name)
    require(os.environ.get("GITHUB_JOB") == "client-setup" and os.environ.get("SMOKE_MODE") == "client-smoke",
            "Only the Windows smoke job admits this fixture")
    ticket = sys.stdin.readline().strip()
    require(ticket == f"verified-{os.environ['GITHUB_RUN_ID']}-{head}", "Missing same-job proof")
    tmp = Path(os.environ["RUNNER_TEMP"])
    engine = tmp / "civ13-client"
    manifest = json.loads((engine / "toolchain.json").read_text())
    validate_inventory(manifest, json.loads((ROOT / "tools/byond/d3dx-package.json").read_text())["byond"])
    binary = Path((engine / "bin-path.txt").read_text())
    scratch = tmp / "civ13-guest"
    fixture = prepare(ROOT, scratch, head, manifest)
    dme = scratch / fixture["dme"]
    stage = dme.parent
    probe = stage / "tests/tree_refresh_native/probe.dm"
    probe.write_text(once(probe.read_text(encoding="utf-8"), "\n\t\t\ttree_native_execute()",
                          "\n\t\t\ttree_native_guest_smoke()") +
                     (ROOT / "tests/tree_refresh_native/guest_smoke.dm").read_text(), encoding="utf-8")
    session = Session(scratch / "compiler", head, backend_factory=facade)
    result = run_native(session, [str(binary / "dm.exe"), "-max_errors", "0", str(dme)],
                        cwd=stage, phase="compile", timeout=120,
                        artifacts=[dme.with_suffix(".dmb"), dme.with_suffix(".rsc")])
    require(result.returncode == 0 and "0 errors, 0 warnings" in result.stdout + result.stderr,
            "Guest fixture did not compile cleanly")
    binding = uuid.uuid4().hex
    (stage / "binding.json").write_text(json.dumps(dict(head=head, binding=binding)))
    with ExitStack() as stack:
        server = owned_job(stack, scratch / "server", manifest["binary_hashes"])
        client = owned_job(stack, scratch / "client", manifest["binary_hashes"])

        def wait_for(name, seconds):
            path = stage / name
            deadline = time.monotonic() + seconds
            while time.monotonic() < deadline:
                server.poll()
                client.poll()
                if path.is_file():
                    row = json.loads(path.read_text())
                    require(row["binding"] == binding, "Wrong guest receipt binding")
                    return row
                time.sleep(0.25)
            raise ValueError("Timed out waiting for " + name)

        server.launch([binary / "dd.exe", dme.with_suffix(".dmb"), PORT, "-trusted", "-invisible",
                       "-close", "-ip", "127.0.0.1", "-nowebclient", "-logself"], stage, "daemon")
        ready = wait_for("ready.json", 25)
        require(ready["port"] == PORT and ready["head"] == head, "Wrong ready world")
        guest = client.launch([binary / "dreamseeker.exe", f"byond://127.0.0.1:{PORT}"], stage, "client1")
        start = wait_for("guest-joined.json", 40)
        print("::notice title=Guest handshake::The isolated Civ13 fixture admitted a loopback 516.1689 guest.", flush=True)
        require(not (stage / "guest-moved.json").exists(), "Guest moved before keyboard input")
        send_right_to_client(guest.pid)
        end = wait_for("guest-moved.json", 10)
        require(end["x"] > start["x"] and (end["y"], end["z"]) == (start["y"], start["z"]), "Unexpected movement")
        print(f"::notice title=Guest keyboard input::Right arrow moved guest from "
              f"({start['x']},{start['y']},{start['z']}) to ({end['x']},{end['y']},{end['z']}).")


if __name__ == "__main__":
    main()
