"""Run the surface wall-shadow fixture without ordinary world startup or sockets."""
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
    evidence = args.output.resolve() if args.output else Path(tempfile.mkdtemp(prefix="civ13-wall-sun-native-"))
    if args.output:
        evidence.mkdir(parents=True)
    shutil.copytree(ROOT / "config" / "names", evidence / "config" / "names")
    print(f"Evidence: {evidence}", flush=True)
    pin = json.loads((ROOT / "tools/byond/version.json").read_text())["version"]
    with tempfile.TemporaryDirectory(prefix="civ13-wall-sun-build-") as tmp:
        build = Path(tmp)
        for folder in ("code", "icons", "interface", "sound", "UI", "tests", "html", "config", "maps",
                       *populated_submodules(ROOT)):
            (build / folder).symlink_to(ROOT / folder, target_is_directory=True)
        world = (ROOT / "code/world.dm").read_text(encoding="utf-8-sig")
        marker = "/world/New()"
        offset = world.index(marker)
        world = world[:offset] + re.sub(r"(?m)^\t\.\.\(\)$", "", world[offset:], count=1)
        world = world.replace(marker, "/world/proc/unused_wall_sun_startup()", 1)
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
        dme = re.sub(r'(?m)^#include ".*\.dm[mf]"[ \t]*$', "", dme)
        (build / "probe.dme").write_text(dme + '\n#include "tests/sun_wall_shadows/probe.dm"\n')
        result = subprocess.run([str(binaries / "DreamMaker"), "-max_errors", "0", "probe.dme"],
                                cwd=build, capture_output=True, text=True, timeout=300)
        compile_log = result.stdout + result.stderr
        (evidence / "compile.log").write_text(compile_log)
        if not compiler_matches(compile_log, result.returncode, pin):
            raise RuntimeError(compile_log)

        daemon = subprocess.run(["strace", "-f", "-e", "trace=%network",
                                 "-e", "inject=socket,socketpair:error=EACCES",
                                 "-o", str(evidence / "network.log"),
                                 str(binaries / "DreamDaemon"), str(build / "probe.dmb"),
                                 "none", "-cd", str(evidence), "-invisible", "-trusted"],
                                cwd=evidence, capture_output=True, text=True, timeout=60)
        (evidence / "runtime.log").write_text(daemon.stdout + daemon.stderr)
        network = (evidence / "network.log").read_text()
        if daemon.returncode or not (evidence / "result.json").is_file():
            raise RuntimeError(daemon.stdout + daemon.stderr + network)
        if re.search(r"\b(?:bind|listen|connect|sendto|sendmsg)\(", network):
            raise RuntimeError(daemon.stdout + daemon.stderr + network)
    result = json.loads((evidence / "result.json").read_text())
    print(json.dumps(result))
    return bool(result["error"] or result["runtime_errors"]) or str(result["build"]) != pin.split(".")[1]


if __name__ == "__main__":
    sys.exit(main())
