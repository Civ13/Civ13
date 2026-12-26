"""Run the production shared player records (DM side) and player notes in an offline native fixture."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]
PRODUCTION = ROOT / "code/modules/admin/shared_player_records.dm"
EXPECTED_CHECKS = 64
LIBRARY_CHECKS = 3  # background reads against a disk that does not answer


def procs(path, *names):
    """The named global procs and the owner key tables of a production file, unchanged."""
    source = (ROOT / path).read_text(encoding="utf-8").replace("\r\n", "\n")
    found = re.findall(r"(?m)^var/global/(?:list/owner_keys_|const/character_slots_max).*\n", source)
    for name in names:
        found += re.findall(r"(?m)^/proc/%s\(.*\n(?:\t.*\n|\n(?=\t))*" % name, source)
    if len(found) < len(names):
        raise SystemExit(f"FAIL {path} lost one of {names}")
    return "\n".join(found)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--byond-bin", type=Path, required=True)
    parser.add_argument("--library", type=Path, help="libsavestream.so, to read the snapshots in the background")
    args = parser.parse_args()
    # The fixture writes ../shared-records/, so it runs one folder down.
    output = args.output.resolve() / "region"
    output.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(PRODUCTION, output / "production.dm")
    shutil.copyfile(ROOT / "core/core/modules/host/async_files.dm", output / "async_files.dm")
    if args.library:
        shutil.copyfile(args.library, output / "libsavestream.so")
    shutil.copyfile(ROOT / "code/modules/admin/player_notes.dm", output / "notes.dm")
    shutil.copyfile(ROOT / "code/modules/admin/player_watchlist.dm", output / "watchlist.dm")
    shutil.copyfile(ROOT / "code/modules/admin/shared_memos.dm", output / "memos.dm")
    shutil.copyfile(ROOT / "tests/shared_records/probe.dm", output / "probe.dm")
    (output / "owner_keys.dm").write_text(
        procs("code/modules/persistence/player_reclaim.dm", "is_discord_id", "is_account_key", "owner_key_slot", "owner_key_account", "owner_key_for")
        + procs("code/modules/accounts/discord_adoption.dm", "owner_keys_refresh", "discord_character_record")
        + procs("code/modules/accolades/character_slots.dm", "character_slot_record_id"))
    (output / "probe.dme").write_text('#define TRUE 1\n#define FALSE 0\n#include "probe.dm"\n#include "production.dm"\n#include "async_files.dm"\n#include "owner_keys.dm"\n'
                                      '#include "notes.dm"\n#include "watchlist.dm"\n#include "memos.dm"\n')
    flags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
    compiler = args.byond_bin / ("dm.exe" if os.name == "nt" else "DreamMaker")
    daemon = args.byond_bin / ("dd.exe" if os.name == "nt" else "DreamDaemon")
    built = subprocess.run([str(compiler), "-max_errors", "0", "probe.dme"], cwd=output,
                           capture_output=True, text=True, timeout=60, creationflags=flags)
    log = built.stdout + built.stderr
    if built.returncode or "0 errors, 0 warnings" not in log:
        raise SystemExit(log)
    ran = subprocess.run([str(daemon), "probe.dmb", "-invisible", "-close", "-trusted", "-ip", "127.0.0.1", "-log", "runtime.log"],
                         cwd=output, capture_output=True, text=True, timeout=30, creationflags=flags)
    runtime = output / "runtime.log"
    combined = (runtime.read_text() if runtime.exists() else "") + ran.stdout + ran.stderr
    if re.search(r"runtime error|Bad ref|BUG:", combined, re.I):
        raise SystemExit(combined)
    result = json.loads((output / "result.json").read_text())
    if result["checks"] != EXPECTED_CHECKS + (LIBRARY_CHECKS if args.library else 0) or result["failed_labels"]:
        raise SystemExit(f"FAIL {result}")
    print(json.dumps(result))
    print("PASS shared player records fixture")


if __name__ == "__main__":
    main()
