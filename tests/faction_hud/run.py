"""Run the production faction HUD selector against a counted image sink."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from fixture_compiler_output import compiler_matches

SOURCE = "code/game/mob/living/carbon/human/human_hud.dm"
SHEET = "icons/mob/hud_1713.dmi"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--byond-bin", type=Path, required=True)
    parser.add_argument("--source-root", type=Path, default=ROOT)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True)
    binaries = args.byond_bin.resolve()
    source = (args.source_root / SOURCE).read_text(encoding="utf-8-sig")
    start = source.index("/proc/process_faction_hud(")
    end = source.index("/datum/arranged_hud_process", start)
    admission = source[source.index("/proc/can_process_hud("):source.index("/// Returns the mobs in view")]
    projected = (source[start:end] + admission).replace("var/client/", "var/datum/faction_image_sink/")
    projected = re.sub(r"\bclient\b", "faction_image_sink", projected)
    projected, writes = re.subn(r"^(\t+)(viewer_client\.images\s*[-+|]=.*)$",
                                r"\1publications++\n\1\2", projected, flags=re.M)
    if not writes:
        raise RuntimeError("Faction image publication counter did not match")
    (output / "probe.dm").write_text((HERE / "probe.dm").read_text() + "\n" + projected)
    (output / "probe.dme").write_text('#include "probe.dm"\n')
    (output / SHEET).parent.mkdir(parents=True)
    shutil.copy2(args.source_root / SHEET, output / SHEET)
    pin = json.loads((args.source_root / "tools/byond/version.json").read_text())["version"]
    compile_result = subprocess.run([str(binaries / "DreamMaker"), "-max_errors", "0", "probe.dme"],
                                    cwd=output, capture_output=True, text=True, timeout=60)
    compile_log = compile_result.stdout + compile_result.stderr
    (output / "compile.log").write_text(compile_log)
    if not compiler_matches(compile_log, compile_result.returncode, pin):
        raise RuntimeError(compile_log)
    run = subprocess.run(["strace", "-f", "-e", "trace=%network",
                          "-e", "inject=socket,socketpair:error=EACCES", "-o", "network.log",
                          str(binaries / "DreamDaemon"), "probe.dmb", "-cgi", "-invisible", "-trusted"],
                         cwd=output, capture_output=True, text=True, timeout=45)
    log = run.stdout + run.stderr
    (output / "runtime.log").write_text(log)
    if (run.returncode or "runtime error" in log.lower()
            or re.search(r"\b(?:bind|listen|connect|sendto|sendmsg)\(", (output / "network.log").read_text())):
        raise RuntimeError(log)
    result = json.loads((output / "result.json").read_text())
    print(json.dumps(result))
    return bool(result["failures"])


if __name__ == "__main__":
    sys.exit(main())
