"""Read-only preflight check for private variable observability activation.

Checks the files and folder that variable_observability_enabled() and
variable_observability_publish() need, without creating or writing anything or
printing the token. Write access is judged for the account running this check,
so run it as the game's account. It does not judge whether permissions are private.
"""
import argparse
import json
import os
from pathlib import Path
import re
import sys

MAX_FLAG_BYTES = 16
MAX_CREDENTIAL_BYTES = 128
HEX32 = re.compile(r"^[0-9a-fA-F]{32}$")
HEX40 = re.compile(r"^[0-9a-fA-F]{40}$")


def _read_bounded(path: Path, max_bytes: int):
    if not path.is_file():
        return None, "missing"
    try:
        if path.stat().st_size > max_bytes:
            return None, "too_large"
        return path.read_text(encoding="utf-8").strip(), None
    except (OSError, UnicodeDecodeError):
        # Not the exception text: it can quote the file's own bytes.
        return None, "unreadable"


def check_root(root: Path) -> dict:
    root = Path(root)
    checks = {}
    problems = []

    flag_val, flag_err = _read_bounded(root / "config" / "variable-observability.txt", MAX_FLAG_BYTES)
    if flag_err:
        checks["opt_in_flag"] = flag_err
        problems.append(f"config/variable-observability.txt: {flag_err}")
    elif flag_val != "enabled":
        checks["opt_in_flag"] = "disabled"
        problems.append("config/variable-observability.txt does not contain 'enabled'")
    else:
        checks["opt_in_flag"] = "ok"

    tok_val, tok_err = _read_bounded(root / "config" / "lifecycle-token.txt", MAX_CREDENTIAL_BYTES)
    if tok_err:
        checks["lifecycle_token"] = tok_err
        problems.append(f"config/lifecycle-token.txt: {tok_err}")
    elif not HEX32.match(tok_val):
        checks["lifecycle_token"] = "invalid_format"
        problems.append("config/lifecycle-token.txt must be 32 hex characters")
    else:
        checks["lifecycle_token"] = "ok"

    rev_val, rev_err = _read_bounded(root / "config" / "lifecycle-revision.txt", MAX_CREDENTIAL_BYTES)
    if rev_err:
        checks["lifecycle_revision"] = rev_err
        problems.append(f"config/lifecycle-revision.txt: {rev_err}")
    elif not HEX40.match(rev_val):
        checks["lifecycle_revision"] = "invalid_format"
        problems.append("config/lifecycle-revision.txt must be 40 hex characters")
    else:
        checks["lifecycle_revision"] = "ok"

    out_dir = root / "data" / "desktop-supervisor" / "variable-observability"
    if not out_dir.is_dir():
        checks["output_directory"] = "missing"
        problems.append("data/desktop-supervisor/variable-observability/ does not exist")
    elif not os.access(out_dir, os.W_OK | os.X_OK):
        checks["output_directory"] = "not_writable"
        problems.append("data/desktop-supervisor/variable-observability/ is not writable by this account")
    elif (out_dir / "last-failure.json").is_dir():
        checks["output_directory"] = "blocked"
        problems.append("last-failure.json is a folder, so the game cannot replace it")
    else:
        checks["output_directory"] = "ok"

    return {
        "schema": 1,
        "ready": not problems,
        "checks": checks,
        "problems": problems,
    }


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Check variable observability activation prerequisites.")
    parser.add_argument("--root", required=True, help="Civ13 runtime root directory to inspect.")
    args = parser.parse_args(argv)
    report = check_root(Path(args.root))
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0 if report["ready"] else 1


if __name__ == "__main__":
    sys.exit(main())
