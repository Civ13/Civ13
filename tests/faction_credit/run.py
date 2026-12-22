"""Pay for work in tally-stick credit, honour a stick, save, and honour the change in a second socket-confined DreamDaemon."""
import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from fixture_compiler_output import compiler_matches
from fixture_global_initialization import isolate_global_initialization
from source_export import populated_submodules


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--byond-bin", required=True, type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    binaries = args.byond_bin.resolve()
    evidence = args.output.resolve() if args.output else Path(tempfile.mkdtemp(prefix="civ13-faction-credit-native-"))
    if args.output:
        evidence.mkdir(parents=True, exist_ok=True)
        if any(evidence.iterdir()):
            parser.error("--output must be empty so the first launch creates a fresh save")
    shutil.copytree(ROOT / "config/names", evidence / "config/names")
    shutil.copy2(ROOT / "config/region_look_around.json", evidence / "config/region_look_around.json")
    (evidence / "data").mkdir()
    (evidence / "SQL").mkdir()
    print(f"Evidence: {evidence}", flush=True)
    pin = json.loads((ROOT / "tools/byond/version.json").read_text())["version"]
    with tempfile.TemporaryDirectory(prefix="civ13-faction-credit-build-") as tmp:
        build = Path(tmp)
        for folder in ("code", "icons", "interface", "sound", "UI", "tests", "html", "config", "maps",
                       *populated_submodules(ROOT)):
            (build / folder).symlink_to(ROOT / folder, target_is_directory=True)
        world = (ROOT / "code/world.dm").read_text(encoding="utf-8-sig")
        marker = "/world/New()"
        offset = world.index(marker)
        world = world[:offset] + re.sub(r"(?m)^\t\.\.\(\)$", "", world[offset:], count=1)
        world = world.replace(marker, "/world/proc/unused_faction_credit_startup()", 1)
        world = world.replace("/datum/global_init/New()", "/datum/global_init/New()\n\treturn", 1)
        globals_source = (ROOT / "code/controllers/mc/globals.dm").read_text(encoding="utf-8-sig")
        (build / "isolated_world.dm").write_text(world)
        globals_source = isolate_global_initialization(globals_source).replace(
            "/datum/controller/global_vars/New()\n\treturn",
            "/datum/controller/global_vars/New()\n\tGLOB = src\n\treturn", 1)
        (build / "isolated_globals.dm").write_text(globals_source)
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8-sig")
        dme = dme.replace(r"code\world.dm", "isolated_world.dm").replace(
            r"code\controllers\mc\globals.dm", "isolated_globals.dm")
        # This fixture never opens a client. Compile without the skin and maps.
        dme = re.sub(r'(?m)^#include ".*\.(?:dmm|dmf)"\s*$', "", dme)
        (build / "probe.dme").write_text(dme + '\n#include "tests/faction_credit/probe.dm"\n')
        result = subprocess.run([str(binaries / "DreamMaker"), "-max_errors", "0", "probe.dme"],
                                cwd=build, capture_output=True, text=True, timeout=300)
        compile_log = result.stdout + result.stderr
        (evidence / "compile.log").write_text(compile_log)
        if not compiler_matches(compile_log, result.returncode, pin):
            raise RuntimeError(compile_log)

        created = check_phase(build, binaries, evidence, "create", pin)
        restored = (evidence / "credit.sav").is_file() and check_phase(build, binaries, evidence, "restore", pin)
    return not (created and restored)


def check_phase(build, binaries, evidence, phase, pin):
    daemon = subprocess.run(["strace", "-f", "-e", "trace=%network",
                             "-e", "inject=socket,socketpair:error=EACCES",
                             "-o", str(evidence / f"{phase}.network.log"),
                             str(binaries / "DreamDaemon"), str(build / "probe.dmb"),
                             "none", "-cd", str(evidence), "-invisible", "-trusted"],
                            cwd=evidence, capture_output=True, text=True, timeout=100)
    (evidence / f"{phase}.runtime.log").write_text(daemon.stdout + daemon.stderr)
    network = (evidence / f"{phase}.network.log").read_text()
    if daemon.returncode or re.search(r"\b(?:bind|listen|connect|sendto|sendmsg)\(", network):
        raise RuntimeError(daemon.stdout + daemon.stderr + network)
    report = evidence / "result.json"
    result = json.loads(report.read_text())
    report.replace(evidence / f"{phase}.json")
    print(json.dumps({"phase": phase, **result}), flush=True)
    return result["checks"] > 0 and not result["failures"] and str(result["build"]) == pin.split(".")[1]


if __name__ == "__main__":
    sys.exit(main())
