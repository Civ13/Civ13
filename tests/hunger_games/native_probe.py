"""Headless Hunger Games round probe (developer evidence, not CI).

Builds a temporary copy of civ13.dme with maps/special/hunger_games.dmm
selected and tests/hunger_games/native_probe.dm appended, compiles it with the
pinned compiler, plays one round in DreamDaemon from a fresh evidence
directory and checks result.json. No client and no live server files.
Generated sources are removed afterwards.

    python3 tests/hunger_games/native_probe.py --byond-bin ~/byond-516.1693/byond/bin --output /fresh/dir
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import uuid

ROOT = Path(__file__).resolve().parents[2]
BEGIN, END = "// BEGIN_SELECTED_MAP", "// END_SELECTED_MAP"
RUNTIME = re.compile(r"runtime error: (.*)\nproc name: (.*)\n\s*source file: ([^,\n]+),(\d+)")
REQUIRED_CHECKS = ("arena", "joining", "gong", "supplies", "loot", "closing", "mutts", "fog", "feast", "cage", "sponsors", "deaths", "victory")
MAP = "maps\\special\\hunger_games.dmm"
PROBE = "tests\\hunger_games\\native_probe.dm"
MODE_FILES = ("loot.dm", "hungergames.dm", "gamemaker.dm", "sponsors.dm", "tributes.dm")


def generate(prefix):
    dme = (ROOT / "civ13.dme").read_text(encoding="utf-8-sig")
    start, stop = dme.index(BEGIN), dme.index(END)
    dme = dme[:start] + BEGIN + f'\n#include "{MAP}"\n' + dme[stop:]
    dme += f'\n#include "{PROBE}"\n'
    path = ROOT / (prefix + ".dme")
    path.write_text(dme, encoding="utf-8")
    return path


def runtime_errors(output):
    rows = {}
    for path in sorted(output.rglob("*")):
        if path.is_file() and path.suffix in (".log", ".txt") and path.name not in ("compile.log", "stdout.log"):
            for message, proc, source, line in RUNTIME.findall(path.read_text(errors="replace")):
                key = f"{source.replace(chr(92), '/')}:{line}: {message.strip()} ({proc.strip()})"
                rows[key] = rows.get(key, 0) + 1
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--byond-bin", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True, help="fresh evidence directory")
    parser.add_argument("--deadline", type=int, default=600)
    args = parser.parse_args()
    byond = args.byond_bin.expanduser().resolve()
    output = args.output.resolve()
    if output.exists() and any(output.iterdir()):
        raise SystemExit(f"Evidence directory is not empty: {output}")
    output.mkdir(parents=True, exist_ok=True)
    source = generate("hunger_games_probe_" + uuid.uuid4().hex[:8])
    try:
        build = subprocess.run([str(byond / "DreamMaker"), "-max_errors", "0", source.name], cwd=ROOT,
                               capture_output=True, text=True, timeout=900)
        log = build.stdout + build.stderr
        (output / "compile.log").write_text(log, encoding="utf-8")
        if build.returncode or "0 errors, 0 warnings" not in log:
            raise RuntimeError("Probe compilation failed; see compile.log")
        shutil.copy2(source.with_suffix(".dmb"), output / "probe.dmb")
        shutil.copy2(source.with_suffix(".rsc"), output / "probe.rsc")
        for path in subprocess.check_output(["git", "-C", str(ROOT), "ls-files", "--", "config"], text=True).splitlines():
            dest = output / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / path, dest)
        command = [str(byond / "DreamDaemon"), "probe.dmb", "-trusted", "-ip", "127.0.0.1",
                   "-params", "skip_persistence=1", "-log", "startup.log"]
        with (output / "stdout.log").open("w") as out, (output / "stderr.log").open("w") as err:
            subprocess.run(command, cwd=output, stdout=out, stderr=err, timeout=args.deadline)
        errors = runtime_errors(output)
        (output / "runtime-errors.json").write_text(json.dumps(errors, indent=2), encoding="utf-8")
        if not (output / "result.json").exists():
            raise RuntimeError(f"No result.json; see {output}")
        result = json.loads((output / "result.json").read_text())
        passed = [row["check"] for row in result["checks"]]
        missing = [name for name in REQUIRED_CHECKS if name not in passed]
        mode_errors = {key: count for key, count in errors.items() if key.split(":")[0].split("/")[-1] in MODE_FILES}
        summary = {"passed": bool(result["passed"]) and not missing and not mode_errors, "failure": result["failure"],
                   "checks": result["checks"], "missing_checks": missing, "mode_runtime_errors": mode_errors,
                   "other_runtime_errors": {key: count for key, count in errors.items() if key not in mode_errors}}
        print(json.dumps(summary, indent=2))
        if not summary["passed"]:
            raise SystemExit(1)
    finally:
        for suffix in (".dme", ".dmb", ".rsc", ".int", ".lk"):
            source.with_suffix(suffix).unlink(missing_ok=True)


if __name__ == "__main__":
    main()
