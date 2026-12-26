"""Native probe: slow disks hold up one read, copy or save, never the world.

Runs core/core/modules/host/async_files.dm and the stream save sessions in an isolated
Dream Daemon, once without and once with the stream save library, and the
shared player records fixture with it. Linux, needs gcc-multilib and the pinned
BYOND from scripts/cloud_byond_setup.sh; about 15 s.

    python3 tests/async_files/run.py [--byond-bin DIR]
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

ROOT = Path(__file__).resolve().parents[2]
EXPECTED = {False: 5, True: 23}


def pinned_bin():
    pin = json.loads((ROOT / "tools/byond/version.json").read_text(encoding="utf-8"))["version"]
    return Path.home() / f"byond-{pin}/byond/bin"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--byond-bin", type=Path, default=pinned_bin())
    binaries = parser.parse_args().byond_bin.resolve()
    env = dict(os.environ, BYOND_SYSTEM=str(binaries.parent), PATH=f"{binaries}:{os.environ['PATH']}",
               LD_LIBRARY_PATH=f"{binaries}:{os.environ.get('LD_LIBRARY_PATH', '')}")
    subprocess.run(["bash", str(ROOT / "tools/savestream/build.sh"), "linux"], check=True, stdout=subprocess.DEVNULL)
    library = ROOT / "tools/savestream/bin/linux/libsavestream.so"
    with tempfile.TemporaryDirectory(prefix="civ13-async-files-") as folder:
        work = Path(folder)
        shutil.copy(Path(__file__).with_name("probe.dm"), work)
        shutil.copy(ROOT / "core/core/__defines/core.dm", work)
        shutil.copy(ROOT / "core/core/datums/text.dm", work)
        shutil.copy(ROOT / "core/core/datums/hooks.dm", work)
        shutil.copy(ROOT / "core/core/modules/host/async_files.dm", work)
        shutil.copy(ROOT / "core/core/modules/persistence/save_stream.dm", work)
        shutil.copy(ROOT / "tests/savestream/slow_helper.py", work)
        (work / "probe.dme").write_text('#include "probe.dm"\n#include "core.dm"\n#include "text.dm"\n#include "hooks.dm"\n#include "async_files.dm"\n#include "save_stream.dm"\n')
        built = subprocess.run(["DreamMaker", "-max_errors", "0", "probe.dme"], cwd=work, env=env, capture_output=True, text=True, timeout=120)
        if "0 errors, 0 warnings" not in built.stdout:
            raise SystemExit(built.stdout + built.stderr)
        for linked in (False, True):
            if linked:
                shutil.copy(library, work)
            for leftover in ("result.json", "list.txt"):
                (work / leftover).unlink(missing_ok=True)
            ran = subprocess.run(["DreamDaemon", "probe.dmb", "0", "-invisible", "-close", "-trusted"], cwd=work, env=env,
                                 capture_output=True, text=True, timeout=60)
            log = ran.stdout + ran.stderr
            if not (work / "result.json").exists() or re.search(r"runtime error|Bad ref|BUG:", log, re.I):
                raise SystemExit(log)
            result = json.loads((work / "result.json").read_text())
            print("with the library:" if linked else "without the library:", json.dumps(result))
            if result["failed_labels"] or result["checks"] != EXPECTED[linked]:
                raise SystemExit("FAIL")
        subprocess.run([sys.executable, str(ROOT / "tests/shared_records/run.py"), "--output", str(work / "records"),
                        "--byond-bin", str(binaries), "--library", str(library)], check=True)
    print("PASS slow disks do not stop the world")


if __name__ == "__main__":
    main()
