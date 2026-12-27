"""Compiles and runs tests/ship_draught/design_planner_probe.dm under DreamDaemon."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_BYOND_BIN = Path(r"C:\Program Files (x86)\BYOND\bin")


def main() -> int:
    byond_bin = Path(os.environ.get("BYOND_BIN", DEFAULT_BYOND_BIN))
    dm = byond_bin / ("dm.exe" if os.name == "nt" else "DreamMaker")
    dd = byond_bin / ("dd.exe" if os.name == "nt" else "DreamDaemon")
    with tempfile.TemporaryDirectory(prefix="civ13_dp_probe_") as tmp:
        work = Path(tmp)
        dme_text = (ROOT / "civ13.dme").read_text(encoding="utf-8", errors="replace")
        wrapper = ROOT / "_dp_probe_tmp.dme"
        dmb = ROOT / "_dp_probe_tmp.dmb"
        rsc = ROOT / "_dp_probe_tmp.rsc"
        wrapper_int = ROOT / "_dp_probe_tmp.int"
        wrapper_lk = ROOT / "_dp_probe_tmp.lk"
        try:
            # Put the probe wrapper in ROOT so relative FILE_DIR/icon/sound paths resolve cleanly,
            # and strip the map include so DreamDaemon runs only the probe world.
            lines = [line for line in dme_text.splitlines() if not line.startswith('#include "maps\\')]
            lines.append('#include "tests\\ship_draught\\design_planner_probe.dm"')
            wrapper.write_text("\n".join(lines) + "\n", encoding="utf-8")

            comp = subprocess.run([str(dm), "-max_errors", "0", wrapper.name], cwd=str(ROOT), capture_output=True, text=True, timeout=180)
            print(comp.stdout)
            if comp.returncode != 0:
                print(comp.stderr, file=sys.stderr)
                return comp.returncode

            shutil.move(str(dmb), str(work / "dp_probe.dmb"))
            if rsc.exists():
                shutil.move(str(rsc), str(work / "dp_probe.rsc"))
            run = subprocess.run([str(dd), str(work / "dp_probe.dmb"), "-trusted", "-invisible"], cwd=str(work), capture_output=True, text=True, timeout=60)
            print(run.stdout)
            if run.stderr:
                print(run.stderr, file=sys.stderr)
            res_file = work / "dp_result.json"
            if not res_file.exists():
                print("ERROR: dp_result.json not produced", file=sys.stderr)
                return 2
            res = json.loads(res_file.read_text(encoding="utf-8"))
            print("RESULT:", json.dumps(res))
            if res.get("failures", 1) != 0 or res.get("runtime_error"):
                return 1
            return 0
        finally:
            for p in (wrapper, dmb, rsc, wrapper_int, wrapper_lk):
                try:
                    p.unlink(missing_ok=True)
                except OSError:
                    pass


if __name__ == "__main__":
    raise SystemExit(main())
