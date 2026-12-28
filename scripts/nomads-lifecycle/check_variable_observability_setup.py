"""Read-only preflight check for private variable observability activation.

Verifies that a deployment root satisfies every condition required by
variable_observability_enabled() and variable_observability_publish() without
creating directories, writing config files, or printing secret token contents.
"""
import argparse
import json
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
    size = path.stat().st_size
    if size > max_bytes:
        return None, "too_large"
    return path.read_text(encoding="utf-8", errors="strict").strip(), None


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
