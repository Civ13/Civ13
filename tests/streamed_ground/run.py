"""Streamed ground on the full game source, headless.

    python3 tests/streamed_ground/run.py --byond-bin ~/byond-516.1694/byond/bin --output /fresh/dir [--part untouched changed]

Compiles civ13.dme with tests/streamed_ground/open_country.dmm and probe.dm,
runs its parts side by side and prints each report.txt. Exits non-zero unless every result.txt says PASS and
no runtime error names streamed_ground. --dmb reuses an earlier build.
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import shutil
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parents[2]
PARTS = ["untouched", "changed", "kept", "person", "light", "homes", "loot", "safehouse"]
# A runtime error whose file or proc has one of these in it fails the run.
GUARDS = ("streamed_ground", "ground_")
BEGIN, END = "// BEGIN_SELECTED_MAP", "// END_SELECTED_MAP"


def byond_tool(byond_bin: Path, kind: str) -> list[str]:
    if kind == "compiler":
        for name, extra in (("dm.exe", []), ("DreamMaker", ["-max_errors", "0"])):
            candidate = byond_bin / name
            if candidate.exists():
                return [str(candidate), *extra]
        raise SystemExit(f"No BYOND compiler found in {byond_bin}")
    for name in ("dd.exe", "dreamdaemon.exe", "DreamDaemon"):
        candidate = byond_bin / name
        if candidate.exists():
            return [str(candidate)]
    raise SystemExit(f"No BYOND daemon found in {byond_bin}")


def build(byond_bin: Path, output: Path, map_file: str = r"tests\streamed_ground\open_country.dmm",
          probe: str = r"tests\streamed_ground\probe.dm") -> Path:
    prefix = ".streamed_ground_" + uuid.uuid4().hex
    dme = (ROOT / "civ13.dme").read_text(encoding="utf-8-sig")
    start, stop = dme.index(BEGIN), dme.index(END)
    dme = dme[:start] + BEGIN + f'\n#include "{map_file}"\n' + dme[stop:]
    dme += f'\n#include "{probe}"\n'
    path = ROOT / (prefix + ".dme")
    path.write_text(dme, encoding="utf-8")
    try:
        cmd = [*byond_tool(byond_bin, "compiler"), path.name]
        result = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=900)
        (output / "compile.log").write_text(result.stdout + result.stderr, encoding="utf-8")
        if result.returncode or "0 errors, 0 warnings" not in result.stdout:
            raise SystemExit("Compile failed:\n" + "\n".join(
                line for line in result.stdout.splitlines() if "error" in line or "warning" in line)[-4000:])
        for suffix in (".dmb", ".rsc"):
            shutil.move(ROOT / (prefix + suffix), output / ("probe" + suffix))
    finally:
        for left in ROOT.glob(prefix + "*"):
            left.unlink()
    return output / "probe.dmb"


def config_files() -> list[str]:
    try:
        out = subprocess.check_output(["git", "-C", str(ROOT), "ls-files", "--", "config"], text=True, stderr=subprocess.DEVNULL)
        files = [line for line in out.splitlines() if line]
        if files:
            return files
    except (OSError, subprocess.CalledProcessError):
        pass
    return [p.relative_to(ROOT).as_posix() for p in sorted((ROOT / "config").rglob("*")) if p.is_file()]


def run(byond_bin: Path, dmb: Path, work: Path, part: str, args: argparse.Namespace) -> tuple[bool, str]:
    """Runs one part in its own folder. Returns whether it passed and what to print."""
    work.mkdir()
    for suffix in (".dmb", ".rsc"):
        shutil.copy2(dmb.with_suffix(suffix), work / ("probe" + suffix))
    for name in config_files():
        (work / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / name, work / name)
    params = f"skip_persistence=1&part={part}&width={args.width}&height={args.height}"
    if args.params:
        params += "&" + args.params
    if part == "sidecar" and "outbreak_shim=" not in params:
        if sys.platform == "win32":
            shim_path = ROOT / "tools/outbreak_world/bin/windows/outbreak_shim.dll"
            world_path = ROOT / "tools/outbreak_world/bin/windows/outbreak_world.exe"
        else:
            shim_path = ROOT / "tools/outbreak_world/bin/linux/liboutbreak_shim.so"
            world_path = ROOT / "tools/outbreak_world/bin/linux/outbreak_world"
        if shim_path.exists() and world_path.exists():
            params += f"&outbreak_shim={shim_path}&outbreak_world={world_path}"
    told = [f"== {part}"]
    with (work / "stdout.log").open("w") as out:
        try:
            subprocess.run([*byond_tool(byond_bin, "daemon"), "probe.dmb", "-trusted", "-invisible", "-close", "-ip", "127.0.0.1",
                            "-params", params, "-log", "startup.log"], cwd=work, stdout=out, stderr=out, timeout=args.deadline)
        except subprocess.TimeoutExpired:
            told.append(f"Stopped after {args.deadline} s")
    if (work / "report.txt").exists():
        told.append((work / "report.txt").read_text(errors="replace").rstrip())
    logs = "\n".join(p.read_text(errors="replace") for p in sorted(work.rglob("*")) if p.is_file() and p.suffix in (".log", ".txt"))
    errors: dict[str, int] = {}
    for message, proc, source, line in re.findall(r"runtime error: (.*)\nproc name: (.*)\n\s*source file: ([^,\n]+),(\d+)", logs):
        key = f"{source}:{line}: {message.strip()} ({proc.strip()})"
        errors[key] = errors.get(key, 0) + 1
    for key, count in sorted(errors.items(), key=lambda row: -row[1])[:25]:
        told.append(f"runtime x{count}: {key}")
    result = (work / "result.txt").read_text().strip() if (work / "result.txt").exists() else "no result"
    told.append(f"{part}: {result}")
    ok = result.startswith("PASS") and not any(guard in key for guard in args.guards for key in errors)
    return ok, "\n".join(told)


def main(about: str = __doc__, parts: list[str] = PARTS, size: int = 2048, build_it=build, guards: tuple[str, ...] = GUARDS) -> int:
    parser = argparse.ArgumentParser(description=about, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--byond-bin", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--dmb", type=Path, help="an earlier build's probe.dmb")
    parser.add_argument("--part", nargs="+", default=parts)
    parser.add_argument("--width", type=int, default=size)
    parser.add_argument("--height", type=int, default=size)
    parser.add_argument("--params", default="", help="more world.params, as a=b&c=d")
    parser.add_argument("--deadline", type=int, default=600)
    parser.add_argument("--workers", type=int, default=0, help="parallel parts (default: 1 for >=16000 grids, else 4)")
    args = parser.parse_args()
    args.guards = guards
    args.output.mkdir(parents=True, exist_ok=True)
    if any(args.output.iterdir()):
        parser.error("Use an empty output directory")
    byond_bin = args.byond_bin.expanduser().resolve()
    dmb = args.dmb or build_it(byond_bin, args.output)
    workers = args.workers or (1 if max(args.width, args.height) >= 16000 or args.width == 0 else 4)
    with ThreadPoolExecutor(max_workers=workers) as pool:
        runs = [pool.submit(run, byond_bin, dmb, args.output / part, part, args) for part in args.part]
        passed = True
        for done in runs:
            ok, text = done.result()
            print(text, flush=True)
            passed = passed and ok
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
