"""Compile and run the native runtime diagnostics probe in an isolated temp dir.

Usage: py -3 tests/native_runtime/run.py --byond-bin <dir with dm/DreamMaker and dd/DreamDaemon>
"""
from __future__ import annotations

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
sys.path.insert(0, str(ROOT / "scripts"))
from source_export import export_commit

WANTED = ["civ13.dme", "code", "icons", "sound", "UI", "interface", "config"]


def overlay_local_changes(stage: Path) -> None:
    """Overlay modified/untracked files inside WANTED so local edits run before commit."""
    status = subprocess.run(
        ["git", "-C", str(ROOT), "status", "--porcelain", "--untracked-files=all"],
        check=True,
        capture_output=True,
        text=True,
    ).stdout.splitlines()
    prefixes = tuple(w + "/" for w in WANTED) + ("civ13.dme",)
    for line in status:
        if len(line) < 4:
            continue
        code = line[:2]
        rel = line[3:].strip().strip('"')
        if " -> " in rel:
            rel = rel.split(" -> ", 1)[1].strip('"')
        if not (rel == "civ13.dme" or rel.startswith(prefixes)):
            continue
        src = ROOT / rel
        dst = stage / rel
        if "D" in code and not src.exists():
            if dst.exists():
                dst.unlink()
            continue
        if src.is_file():
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)


def isolate(stage: Path) -> None:
    world = stage / "code/world.dm"
    text = world.read_text(encoding="utf-8")
    start = text.index("/world/New()")
    parent = text.index("\n\t..()", start)
    text = text[:parent] + text[parent:].replace("\n\t..()", "", 1)
    text = text.replace("/world/New()", "/world/proc/unused_native_runtime_startup()", 1)
    marker = "/datum/global_init/New()\n"
    if text.count(marker) != 1:
        raise RuntimeError("Startup isolation anchor drift: code/world.dm")
    world.write_text(text.replace(marker, marker + "\treturn\n", 1), encoding="utf-8")

    globals_dm = stage / "code/controllers/mc/globals.dm"
    text = globals_dm.read_text(encoding="utf-8")
    marker = "/datum/controller/global_vars/New()\n"
    if text.count(marker) != 1:
        raise RuntimeError("Startup isolation anchor drift: globals.dm")
    globals_dm.write_text(text.replace(marker, marker + "\treturn\n", 1), encoding="utf-8")

    dme = stage / "civ13.dme"
    lines = [
        line for line in dme.read_text(encoding="utf-8").splitlines()
        if not re.match(r'#include "maps[\\/].*\.dmm"', line)
    ]
    lines.append('#include "tests\\native_runtime\\probe.dm"')
    dme.write_text("\n".join(lines) + "\n", encoding="utf-8")


def find_native_binary() -> Path:
    if os.name == "nt":
        candidate = ROOT / "tools/native_runtime/bin/windows/civ13_runtime.dll"
        if not candidate.is_file():
            raise FileNotFoundError(
                f"Missing {candidate}; build it first with tools/native_runtime/build.ps1"
            )
        return candidate
    candidate = ROOT / "tools/native_runtime/bin/linux/libciv13_runtime.so"
    if not candidate.is_file():
        raise FileNotFoundError(
            f"Missing {candidate}; build it first with tools/native_runtime/build.sh"
        )
    return candidate


def resolve_byond_tools(byond_bin: Path) -> tuple[Path, Path]:
    if os.name == "nt":
        dm = byond_bin / "dm.exe"
        dd = byond_bin / "dd.exe"
        if not dm.is_file():
            dm = byond_bin / "DreamMaker.exe"
        if not dd.is_file():
            dd = byond_bin / "DreamDaemon.exe"
    else:
        dm = byond_bin / "DreamMaker"
        dd = byond_bin / "DreamDaemon"
    if not dm.is_file() or not dd.is_file():
        raise FileNotFoundError(f"BYOND compiler/daemon not found in {byond_bin}")
    return dm, dd


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--byond-bin", required=True, type=Path)
    parser.add_argument("--keep", action="store_true")
    args = parser.parse_args()

    byond_bin = args.byond_bin.resolve()
    dm_exe, dd_exe = resolve_byond_tools(byond_bin)
    native_bin = find_native_binary()

    env = dict(os.environ)
    env["BYOND_SYSTEM"] = str(byond_bin.parent)
    if os.name != "nt":
        env["LD_LIBRARY_PATH"] = f"{byond_bin}:{env.get('LD_LIBRARY_PATH', '')}"

    work = Path(tempfile.mkdtemp(prefix="civ13-native-runtime-"))
    try:
        export_commit(ROOT, work, WANTED)
        overlay_local_changes(work)
        (work / "tests/native_runtime").mkdir(parents=True, exist_ok=True)
        shutil.copy2(Path(__file__).resolve().parent / "probe.dm", work / "tests/native_runtime/probe.dm")
        isolate(work)
        shutil.copy2(native_bin, work / native_bin.name)

        compiled = subprocess.run(
            [str(dm_exe), "-max_errors", "0", "civ13.dme"],
            cwd=work,
            env=env,
            capture_output=True,
            text=True,
        )
        compile_out = compiled.stdout + compiled.stderr
        if compiled.returncode != 0 or not re.search(r"\b0 errors, 0 warnings", compile_out):
            print(compile_out[-4000:])
            return 1

        daemon = subprocess.run(
            [str(dd_exe), "civ13.dmb", "-trusted", "-invisible", "-close"],
            cwd=work,
            env=env,
            capture_output=True,
            text=True,
            timeout=300,
        )
        result = (work / "result.txt").read_text(encoding="utf-8").strip() if (work / "result.txt").exists() else "FAIL no result"
        receipt = json.loads((work / "receipt.json").read_text(encoding="utf-8")) if (work / "receipt.json").exists() else {}
        print(result)
        print(json.dumps(receipt, indent=2))
        engine_bugs = [
            line for line in (daemon.stdout + daemon.stderr).splitlines()
            if "Bad ref" in line or "BUG:" in line
        ]
        if engine_bugs:
            print("\n".join(engine_bugs))
            return 1
        return 0 if result == "PASS" else 1
    finally:
        if args.keep:
            print(f"Kept {work}")
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
