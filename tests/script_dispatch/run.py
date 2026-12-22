"""Exercise production shell dispatch with counted offline adapters."""
import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--byond-bin", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--negative-control", choices=("dispatch",))
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[2]
    pin = json.loads((repo / "tools/byond/version.json").read_text(encoding="utf-8"))["version"]
    args.output.mkdir(parents=True, exist_ok=True)
    python = (repo / "code/processes/python.dm").read_text(encoding="utf-8")
    dispatch = python[python.index("/process/python/proc/execute("):python.index("/process/python/proc/getScriptDir()")]
    if args.negative_control == "dispatch":
        marker = "if (world.realtime - last < 300)"
        if marker not in dispatch:
            raise RuntimeError("Dispatch control marker changed")
        # Without the cooldown a second script starts right after the first.
        dispatch = dispatch.replace(marker, "if (FALSE)", 1).replace("if(world.realtime > last+300)", "if (TRUE)", 1)
    dispatch = dispatch.replace("shell(", "compat_shell(")
    probe = (Path(__file__).with_name("probe.dm")).read_text(encoding="utf-8")
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repo, text=True).strip()
    results = []
    for mode in ("dispatch",):
        with tempfile.TemporaryDirectory(prefix="civ13-shell-") as temporary:
            root = Path(temporary)
            fixture = "\n" + dispatch + probe
            (root / "probe.dme").write_text(fixture, encoding="utf-8")
            (args.output / (mode + "-probe.dme")).write_text(fixture, encoding="utf-8")
            compiler = args.byond_bin / ("dm.exe" if (args.byond_bin / "dm.exe").exists() else "DreamMaker")
            daemon = args.byond_bin / ("dd.exe" if (args.byond_bin / "dd.exe").exists() else "DreamDaemon")
            build = subprocess.run([str(compiler.resolve()), "-max_errors", "0", "probe.dme"],
                                   cwd=root, capture_output=True, text=True, timeout=30)
            build_log = build.stdout + build.stderr
            (args.output / (mode + "-compile.log")).write_text(build_log, encoding="utf-8")
            if build.returncode or pin not in build_log or "0 errors, 0 warnings" not in build_log:
                raise RuntimeError(build_log)
            runtime = subprocess.run([str(daemon.resolve()), "probe.dmb", "0", "-invisible", "-close", "-log", "runtime.log"],
                                     cwd=root, capture_output=True, text=True, timeout=15)
            log = (root / "runtime.log").read_text(encoding="utf-8", errors="replace")
            log += runtime.stdout + runtime.stderr
            (args.output / (mode + "-runtime.log")).write_text(log, encoding="utf-8")
            if runtime.returncode or re.search(r"runtime error:|Bad ref|DM runtime", log, re.I) or log.count("DONE script dispatch") != 1:
                raise RuntimeError(log)
            failures = re.findall(r"^FAIL (.+)$", log, re.M)
            expected = {
                "dispatch": ["cooldown refuses a second script", "shell adapter calls preserved"],
            }.get(args.negative_control, [])
            if failures != expected or (not failures and log.count("PASS script dispatch") != 1):
                raise RuntimeError(log)
            results.append({"mode": mode, "expected_failures": failures, "status": "passed"})
    receipt = {"head_sha": commit, "negative_control": args.negative_control, "checks": results,
               "scope": "Pinned native compiler runs the production dispatch with a counted shell adapter; not a live-game test."}
    (args.output / "result.json").write_text(json.dumps(receipt, indent=2), encoding="utf-8")
    print(json.dumps(receipt))


if __name__ == "__main__":
    main()
