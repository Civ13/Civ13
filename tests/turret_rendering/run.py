"""Run a CGI DreamDaemon probe of the turret image publisher without a client."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from fixture_compiler_output import compiler_matches

SHEET = "icons/obj/vehicles/vehicles256x256.dmi"


def source_proc(path, signature):
    source = path.read_text(encoding="utf-8-sig")
    return re.search(rf"^{re.escape(signature)}\n(?:\t[^\n]*\n|\n)*", source, re.M)[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--byond-bin", type=Path, required=True)
    parser.add_argument("--source-root", type=Path, default=ROOT)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    source = args.source_root.resolve()
    bin_dir = args.byond_bin.resolve()
    pin = json.loads((source / "tools/byond/version.json").read_text())["version"]
    output = args.output.resolve() if args.output else Path(tempfile.mkdtemp(prefix="civ13-turret-rendering-"))
    if args.output:
        output.mkdir(parents=True)
    print(f"Evidence: {output}", flush=True)
    proc = source_proc(source / "code/game/mob/living/carbon/human/human_helpers.dm",
                       "/mob/living/human/proc/process_turret_roofs()")
    # Replace the client transport only, and count each attempted image-list write.
    proc = re.sub(r"\bclient\b", "turret_viewer", proc)
    proc, writes = re.subn(r"^(\t+)(turret_viewer\.images(?:\s*[-+|]=|\.Remove\().*)$",
                           r"\1publications++\n\1\2", proc, flags=re.M)
    if not writes:
        raise RuntimeError("Image publication counter did not match")
    # The world's list of turrets and the search that goes through it.
    helpers = (source / "code/game/mob/living/carbon/human/human_helpers.dm").read_text(encoding="utf-8-sig")
    turrets = "".join(re.search(pattern, helpers, re.M)[0] for pattern in (
        r"^#define VEHICLE_PARTS_MANY [^\n]*\n", r"^var/global/list/vehicle_turrets = [^\n]*\n"))
    turrets += source_proc(source / "code/game/mob/living/carbon/human/human_helpers.dm",
                           "/proc/vehicle_parts_near(list/parts, dist, turf/at)")
    view = source_proc(source / "code/_helpers/view.dm", "/proc/getviewsize(view)")
    (output / "probe.dm").write_text((HERE / "probe.dm").read_text() + "\n" + turrets + proc + "\n" + view)
    (output / "probe.dme").write_text('#include "probe.dm"\n')
    (output / SHEET).parent.mkdir(parents=True)
    shutil.copy2(source / SHEET, output / SHEET)
    build = subprocess.run([str(bin_dir / "DreamMaker"), "-max_errors", "0", "probe.dme"],
                           cwd=output, capture_output=True, text=True, timeout=60)
    compile_log = build.stdout + build.stderr
    (output / "compile.log").write_text(compile_log)
    if not compiler_matches(compile_log, build.returncode, pin):
        raise RuntimeError(compile_log)
    runtime = subprocess.run(["strace", "-f", "-e", "trace=%network",
                              "-e", "inject=socket,socketpair:error=EACCES", "-o", "network.log",
                              str(bin_dir / "DreamDaemon"), "probe.dmb", "-cgi", "-invisible", "-trusted"],
                             cwd=output, capture_output=True, text=True, timeout=45)
    runtime_log = runtime.stdout + runtime.stderr
    (output / "runtime.log").write_text(runtime_log)
    network = (output / "network.log").read_text()
    if (runtime.returncode or "runtime error" in runtime_log.lower()
            or re.search(r"\b(?:bind|listen|connect|sendto|sendmsg)\(", network)):
        raise RuntimeError(runtime_log + network)
    result = json.loads((output / "result.json").read_text())
    print(json.dumps(result))
    return bool(result["failures"])


if __name__ == "__main__":
    sys.exit(main())
