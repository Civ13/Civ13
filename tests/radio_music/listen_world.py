"""Serve the radio music listening test world on 127.0.0.1 for a Dream Seeker check.

Builds tests/radio_music/listen_world.dm from the real sources with an isolated
startup (no saves, maps, skin or ordinary login), runs DreamDaemon with -safe on
127.0.0.1 only, and optionally opens Dream Seeker on it through
tests/probe_support/client_desktop.py (off-screen by default; pass
--client-desktop visible to see the window and click Enable playback). The
build lives in a temporary folder that is removed when the world stops.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from fixture_compiler_output import compiler_matches
from fixture_global_initialization import isolate_global_initialization
from source_export import populated_submodules
sys.path.insert(0, str(ROOT / "tests" / "probe_support"))
import client_desktop  # noqa: E402

FOLDERS = ("code", "icons", "interface", "sound", "UI", "tests", "html", "config", "maps",
           *populated_submodules(ROOT))


def link_folder(target, source):
    if os.name == "nt":
        # Junctions need no administrator rights, unlike symlinks.
        subprocess.run(["cmd", "/c", "mklink", "/J", str(target), str(source)],
                       check=True, capture_output=True)
    else:
        target.symlink_to(source, target_is_directory=True)


def unlink_folder(target):
    if target.is_symlink() or (os.name == "nt" and target.exists()):
        os.rmdir(target) if os.name == "nt" else target.unlink()


def exe(binaries, name):
    if os.name == "nt":
        return str(binaries / {"DreamMaker": "dm.exe", "DreamDaemon": "dreamdaemon.exe",
                               "DreamSeeker": "dreamseeker.exe"}[name])
    return str(binaries / name)


def write_build(build):
    for folder in FOLDERS:
        link_folder(build / folder, ROOT / folder)
    # -safe only reads files inside the world folder, and a link counts as
    # outside, so runtime-read config gets a real copy.
    unlink_folder(build / "config")
    shutil.copytree(ROOT / "config", build / "config")
    world = (ROOT / "code/world.dm").read_text(encoding="utf-8-sig")
    marker = "/world/New()"
    offset = world.index(marker)
    world = world[:offset] + re.sub(r"(?m)^\t\.\.\(\)$", "", world[offset:], count=1)
    world = world.replace(marker, "/world/proc/unused_radio_music_startup()", 1)
    world = world.replace("/datum/global_init/New()", "/datum/global_init/New()\n\treturn", 1)
    (build / "isolated_world.dm").write_text(world)
    globals_source = (ROOT / "code/controllers/mc/globals.dm").read_text(encoding="utf-8-sig")
    globals_source = isolate_global_initialization(globals_source).replace(
        "/datum/controller/global_vars/New()\n\treturn",
        "/datum/controller/global_vars/New()\n\tGLOB = src\n\treturn", 1)
    (build / "isolated_globals.dm").write_text(globals_source)
    dme = (ROOT / "civ13.dme").read_text(encoding="utf-8-sig")
    dme = dme.replace(r"code\world.dm", "isolated_world.dm").replace(
        r"code\controllers\mc\globals.dm", "isolated_globals.dm")
    dme = re.sub(r'(?m)^#include ".*\.(?:dmm|dmf)"\s*$', "", dme)
    (build / "listen.dme").write_text(dme + '\n#include "tests/radio_music/listen_world.dm"\n')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--byond-bin", required=True, type=Path)
    parser.add_argument("--port", type=int, default=51713)
    parser.add_argument("--minutes", type=float, default=30, help="Stop the world after this long")
    parser.add_argument("--open-seeker", action="store_true", help="Open Dream Seeker on the world")
    parser.add_argument("--compile-only", action="store_true")
    client_desktop.add_arguments(parser)
    args = parser.parse_args()
    binaries = args.byond_bin.resolve()
    pin = json.loads((ROOT / "tools/byond/version.json").read_text())["version"]
    tmp = Path(tempfile.mkdtemp(prefix="civ13-radio-listen-"))
    daemon = desk = None
    try:
        write_build(tmp)
        result = subprocess.run([exe(binaries, "DreamMaker"), "-max_errors", "0", "listen.dme"],
                                cwd=tmp, capture_output=True, text=True, timeout=600)
        log = result.stdout + result.stderr
        if not compiler_matches(log, result.returncode, pin):
            print(log)
            return 1
        print("Compiled listen.dmb with 0 errors and 0 warnings.", flush=True)
        if args.compile_only:
            return 0
        world_log = tmp / "listen_world.log"
        daemon = subprocess.Popen([exe(binaries, "DreamDaemon"), "listen.dmb", str(args.port),
                                   "-safe", "-invisible", "-ip", "127.0.0.1", "-log", world_log.name],
                                  cwd=tmp)
        deadline = time.time() + 120
        while time.time() < deadline and daemon.poll() is None:
            if world_log.exists() and "RADIO LISTEN: ready" in world_log.read_text(errors="replace"):
                break
            time.sleep(1)
        print(world_log.read_text(errors="replace") if world_log.exists() else "No world log yet.", flush=True)
        if daemon.poll() is not None:
            return 1
        url = f"byond://127.0.0.1:{args.port}"
        print(f"World is up. Connect Dream Seeker to {url}", flush=True)
        if args.open_seeker:
            desk = client_desktop.ClientDesktop.from_args(args)
            desk.open()
            desk.launch([exe(binaries, "DreamSeeker"), url])
        stop = time.time() + args.minutes * 60
        while time.time() < stop and daemon.poll() is None:
            time.sleep(5)
        print(world_log.read_text(errors="replace"), flush=True)
        return 0
    finally:
        if desk:
            desk.close()
        if daemon and daemon.poll() is None:
            daemon.terminate()
            try:
                daemon.wait(timeout=15)
            except subprocess.TimeoutExpired:
                daemon.kill()
        for folder in FOLDERS:
            unlink_folder(tmp / folder)
        subprocess.run(["cmd", "/c", "rmdir", "/s", "/q", str(tmp)] if os.name == "nt" else ["rm", "-rf", str(tmp)])


if __name__ == "__main__":
    sys.exit(main())
