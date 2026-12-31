"""Compile and run the full-source cooperative mining probe under pinned BYOND.

Usage:
    python3 tests/cooperative_mining/run.py [--byond-bin ~/byond-516.1694/byond/bin]
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from fixture_compiler_output import compiler_matches
from source_export import populated_submodules


def default_byond_bin() -> Path:
    pin = json.loads((ROOT / "tools/byond/version.json").read_text(encoding="utf-8"))["version"]
    return Path(os.path.expanduser(f"~/byond-{pin}/byond/bin"))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--byond-bin", type=Path, default=default_byond_bin())
    parser.add_argument("--keep", action="store_true")
    parser.add_argument("--timeout", type=int, default=180)
    args = parser.parse_args()
    args.byond_bin = args.byond_bin.resolve()  # DreamDaemon runs from a temporary directory.

    pin = json.loads((ROOT / "tools/byond/version.json").read_text(encoding="utf-8"))["version"]
    binp = str(args.byond_bin)
    env = dict(
        os.environ,
        LD_LIBRARY_PATH=binp + ":" + os.environ.get("LD_LIBRARY_PATH", ""),
        BYOND_SYSTEM=str(args.byond_bin.parent),
        PATH=binp + ":" + os.environ.get("PATH", ""),
    )

    if (ROOT / ".gitmodules").exists():
        populated_submodules(str(ROOT))

    prefix = ".coop_mining_probe_" + uuid.uuid4().hex
    work = Path(tempfile.mkdtemp(prefix="civ13-coop-mining-"))
    created = []

    def write_temp(name: str, text: str) -> None:
        path = ROOT / name
        created.append(path)
        path.write_text(text, encoding="utf-8", newline="\n")

    try:
        world = (ROOT / "code/world.dm").read_text(encoding="utf-8").replace(
            "/world/New()", "/world/proc/unused_coop_mining_startup()", 1
        )
        off = world.index("/world/proc/unused_coop_mining_startup()")
        m = re.compile(r"(?m)^\t\.\.\(\)\r?$").search(world, off)
        if not m:
            raise RuntimeError("Startup isolation anchor drift: code/world.dm")
        world = world[: m.start()] + world[m.end() :]
        world = world.replace("/datum/global_init/New()", "/datum/global_init/New()\n\treturn", 1)
        write_temp(prefix + "_world.dm", world)

        glob_src = (ROOT / "code/controllers/mc/globals.dm").read_text(encoding="utf-8").replace(
            "/datum/controller/global_vars/New()",
            "/datum/controller/global_vars/New()\n\tGLOB = src\n\treturn",
            1,
        )
        write_temp(prefix + "_globals.dm", glob_src)

        dme_src = (
            (ROOT / "civ13.dme")
            .read_text(encoding="utf-8")
            .replace("code\\world.dm", prefix + "_world.dm")
            .replace("code\\controllers\\mc\\globals.dm", prefix + "_globals.dm")
        )
        dme_src = re.sub(r'(?m)^#include ".*\.dmm"\s*$', "", dme_src)
        write_temp(prefix + ".dme", dme_src + '\n#include "tests/cooperative_mining/probe.dm"\n')

        compiled = subprocess.run(
            [str(args.byond_bin / "DreamMaker"), "-max_errors", "0", prefix + ".dme"],
            cwd=ROOT,
            env=env,
            capture_output=True,
            text=True,
        )
        out = compiled.stdout + compiled.stderr
        if not compiler_matches(out, compiled.returncode, pin):
            print(out[-4000:])
            raise SystemExit(f"expected a clean DreamMaker {pin} build (exit {compiled.returncode})")

        for ext in (".dmb", ".rsc"):
            shutil.copy2(ROOT / (prefix + ext), work / ("probe" + ext))
        shutil.copytree(ROOT / "config", work / "config")

        daemon = subprocess.run(
            [
                str(args.byond_bin / "DreamDaemon"),
                "probe.dmb",
                "none",
                "-trusted",
                "-invisible",
                "-log",
                "runtime.log",
            ],
            cwd=work,
            env=env,
            capture_output=True,
            text=True,
            timeout=args.timeout,
        )
        if daemon.returncode != 0:
            if (work / "runtime.log").exists():
                print((work / "runtime.log").read_text(encoding="utf-8", errors="replace"))
            raise SystemExit(f"DreamDaemon exited with status {daemon.returncode}")

        verdict = (
            (work / "result.txt").read_text(encoding="utf-8").strip()
            if (work / "result.txt").exists()
            else "FAIL no result.txt"
        )
        receipt = (
            json.loads((work / "result.json").read_text(encoding="utf-8"))
            if (work / "result.json").exists()
            else {}
        )
        print(verdict, json.dumps(receipt))
        return 0 if verdict == "PASS" and receipt.get("ok") == 1 and not receipt.get("error") else 1
    finally:
        for path in created + [ROOT / (prefix + ext) for ext in (".dmb", ".rsc", ".int", ".dyn.rsc", ".lk")]:
            if path.exists():
                path.unlink()
        if args.keep:
            print(f"Kept {work}")
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
