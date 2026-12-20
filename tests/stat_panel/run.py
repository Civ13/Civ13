"""Compile tests/stat_panel/probe.dm with the real stat_coeff_text and run it.

Usage: python3 tests/stat_panel/run.py   (BYOND bin on PATH, see
scripts/cloud_byond_setup.sh). Prints STAT_COEFF PASS or fails.
"""
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def main():
    human = (ROOT / 'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')
    proc = re.search(r'^/proc/stat_coeff_text\(.*?\n(?:\t.*\n|\n)+', human, re.M)
    if not proc:
        sys.exit('stat_coeff_text not found in human.dm')
    for tool in ('DreamMaker', 'DreamDaemon'):
        if not shutil.which(tool):
            sys.exit(tool + ' is not on PATH; run scripts/cloud_byond_setup.sh first')
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        (tmp / 'stat_coeff_text.generated.dm').write_text(proc.group(0), encoding='utf-8')
        shutil.copy(Path(__file__).with_name('probe.dm'), tmp / 'probe.dm')
        (tmp / 'probe.dme').write_text('#include "probe.dm"\n', encoding='utf-8')
        build = subprocess.run(['DreamMaker', '-max_errors', '0', 'probe.dme'], cwd=tmp, capture_output=True, text=True)
        if build.returncode or '0 errors, 0 warnings' not in build.stdout:
            sys.exit(build.stdout + build.stderr)
        run = subprocess.run(['DreamDaemon', 'probe.dmb', '-trusted', '-close'], cwd=tmp, capture_output=True, text=True, timeout=60)
        out = run.stdout + run.stderr
        print(out.strip())
        if 'STAT_COEFF PASS' not in out:
            sys.exit(1)


if __name__ == '__main__':
    main()
