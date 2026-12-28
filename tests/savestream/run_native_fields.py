#!/usr/bin/env python3
"""The stream save library's field exports in a real Dream Daemon (Linux, pinned BYOND).

    python3 tests/savestream/run_native_fields.py
"""
from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from run_native import ROOT, byond_bin


def main() -> int:
    bin_dir = byond_bin()
    env = dict(os.environ, BYOND_SYSTEM=str(bin_dir.parent))
    env["LD_LIBRARY_PATH"] = f"{bin_dir}:{env.get('LD_LIBRARY_PATH', '')}"
    env["PATH"] = f"{bin_dir}:{env['PATH']}"
    subprocess.run(["bash", str(ROOT / "tools/savestream/build.sh"), "linux"], check=True, stdout=subprocess.DEVNULL)
    with tempfile.TemporaryDirectory(prefix="savestream-fields-") as name:
        run = Path(name)
        shutil.copy(ROOT / "tests/savestream/native/native.dme", run)
        for built in ("libsavestream.so", "savestream_helper"):
            shutil.copy(ROOT / "tools/savestream/bin/linux" / built, run)
        log = subprocess.run(["DreamMaker", "-max_errors", "0", "native.dme"], cwd=run, env=env, capture_output=True, text=True)
        if "0 errors, 0 warnings" not in log.stdout:
            print(log.stdout)
            return 1
        subprocess.run(["DreamDaemon", "native.dmb", "-trusted", "-invisible", "-close"], cwd=run, env=env, capture_output=True, timeout=120)
        result = run / "result.txt"
        text = result.read_text() if result.exists() else "no result"
    print(text.strip())
    return 0 if text.strip() == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
