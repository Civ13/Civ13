"""Headless region travel round-trip probe.

Builds a temporary copy of civ13.dme with maps/EFT/crossroads_mall.dmm selected and
tests/travel_roundtrip/native_probe.dm appended, compiles it with the pinned
compiler, runs it once in DreamDaemon from a fresh evidence directory and
checks result.json: every item type and every gunsmithed gun is sent through
the generic region travel record, and each saved field that comes back
different is a loss. Losses must match known_losses.txt exactly, so a new
loss fails and a fixed one must be removed from the list. No client, no live
server files, no ports opened to anything but the local daemon.

    python3 tests/travel_roundtrip/run.py --byond-bin ~/byond-516.1689/byond/bin --output /fresh/dir
"""
import argparse
import fnmatch
import json
from pathlib import Path
import re
import shutil
import subprocess
import time
import uuid

ROOT = Path(__file__).resolve().parents[2]
BEGIN, END = "// BEGIN_SELECTED_MAP", "// END_SELECTED_MAP"
RUNTIME = re.compile(r"runtime error: (.*)\nproc name: (.*)\n\s*source file: ([^,\n]+),(\d+)")
KNOWN = Path(__file__).resolve().parent / "known_losses.txt"


def loss_key(row):
    """'<label> <field>' without the values, which may hold random picks."""
    return row.split(": ", 1)[0]


def known_losses():
    """(always, sometimes): a pair ending in " ?" depends on a random pick
    and may or may not differ in a run; it may use * for any text."""
    rows, sometimes = set(), set()
    for line in KNOWN.read_text(encoding="utf-8").splitlines():
        line = line.split("#", 1)[0].strip()
        if line.endswith(" ?"):
            sometimes.add(line[:-2].strip())
        elif line:
            rows.add(line)
    return rows, sometimes


def generate(prefix):
    dme = (ROOT / "civ13.dme").read_text(encoding="utf-8-sig")
    start, stop = dme.index(BEGIN), dme.index(END)
    dme = dme[:start] + BEGIN + '\n#include "maps\\EFT\\crossroads_mall.dmm"\n' + dme[stop:]
    dme += '\n#include "tests\\travel_roundtrip\\native_probe.dm"\n'
    path = ROOT / (prefix + ".dme")
    path.write_text(dme, encoding="utf-8")
    return path


def runtime_errors(output):
    text = ""
    for path in sorted(output.rglob("*")):
        if path.is_file() and path.suffix in (".log", ".txt") and path.name not in ("compile.log", "stdout.log"):
            text += path.read_text(errors="replace") + "\n"
    rows = {}
    for message, proc, source, line in RUNTIME.findall(text):
        key = f"{source.replace(chr(92), '/')}:{line}: {message.strip()} ({proc.strip()})"
        rows[key] = rows.get(key, 0) + 1
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--byond-bin", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True, help="fresh evidence directory")
    parser.add_argument("--deadline", type=int, default=1800)
    parser.add_argument("--only", help="check only labels containing this text (no known-loss comparison)")
    parser.add_argument("--write", action="store_true", help="rewrite known_losses.txt from this run")
    args = parser.parse_args()
    if args.only and args.write:
        parser.error("--write needs a full run; it cannot be combined with --only")
    args.byond_bin = args.byond_bin.resolve()
    output = args.output.resolve()
    if output.exists() and any(output.iterdir()):
        raise SystemExit(f"Evidence directory is not empty: {output}")
    output.mkdir(parents=True, exist_ok=True)
    prefix = "travel_roundtrip_probe_" + uuid.uuid4().hex[:8]
    source = generate(prefix)
    created = [source, source.with_suffix(".dmb"), source.with_suffix(".rsc"), source.with_suffix(".int"), source.with_suffix(".lk")]
    try:
        build = subprocess.run([str(args.byond_bin / "DreamMaker"), "-max_errors", "0", source.name], cwd=ROOT,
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
        command = [str(args.byond_bin / "DreamDaemon"), "probe.dmb", "-trusted", "-ip", "127.0.0.1",
                   "-params", "skip_persistence=1" + (f"&only={args.only}" if args.only else ""), "-log", "startup.log"]
        started = time.monotonic()
        with (output / "stdout.log").open("w") as out, (output / "stderr.log").open("w") as err:
            process = subprocess.Popen(command, cwd=output, stdout=out, stderr=err)
            try:
                while process.poll() is None:
                    if time.monotonic() - started > args.deadline:
                        raise RuntimeError(f"Whole-daemon {args.deadline}-second deadline")
                    time.sleep(2)
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait(timeout=10)
        errors = runtime_errors(output)
        (output / "runtime-errors.json").write_text(json.dumps(errors, indent=2), encoding="utf-8")
        if not (output / "result.json").exists():
            raise RuntimeError(f"No result.json (daemon exit {process.returncode}); see {output}")
        result = json.loads((output / "result.json").read_text())
        found = sorted({loss_key(row) for row in result.get("losses", [])})
        (output / "losses.txt").write_text("\n".join(result.get("losses", [])) + "\n", encoding="utf-8")
        if args.only:
            print("\n".join(result.get("losses", [])))
            (output / "records.txt").write_text("\n".join(result.get("records", [])) + "\n", encoding="utf-8")
            if not result.get("passed"):
                raise SystemExit(f"Probe failed in {result.get('failed_phase')}: {result.get('failure')}")
            return
        known, sometimes = known_losses()
        if args.write and result.get("passed"):
            # Random pairs stay as they were written; only the fixed list is rebuilt.
            fixed_rows = [row for row in found if not any(fnmatch.fnmatchcase(row, pattern) for pattern in sometimes)]
            KNOWN.write_text("# Written by run.py --write: add the reason for each group by hand.\n"
                             + "".join(row + " ?\n" for row in sorted(sometimes))
                             + "".join(row + "\n" for row in fixed_rows), encoding="utf-8")
            known, sometimes = known_losses()
        new_losses = [row for row in found if row not in known
                      and not any(fnmatch.fnmatchcase(row, pattern) for pattern in sometimes)]
        fixed = sorted(known - set(found))
        mode_errors = {key: count for key, count in errors.items() if "region_travel" in key or "gunsmith" in key}
        summary = {"passed": bool(result.get("passed")) and not new_losses and not fixed and not mode_errors,
                   "failure": result.get("failure"), "failed_phase": result.get("failed_phase"),
                   "tried": result.get("tried"), "travelled": result.get("travelled"), "skipped": result.get("skipped"),
                   "losses": len(found), "new_losses": new_losses, "fixed_but_still_listed": fixed,
                   "mode_runtime_errors": mode_errors, "other_runtime_error_sites": len(errors) - len(mode_errors),
                   "wall_seconds": round(time.monotonic() - started), "daemon_exit": process.returncode, "output": str(output)}
        (output / "summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
        print(json.dumps(summary, indent=2))
        if not summary["passed"]:
            raise SystemExit(1)
    finally:
        for path in created:
            if path.exists():
                path.unlink()


if __name__ == "__main__":
    main()
