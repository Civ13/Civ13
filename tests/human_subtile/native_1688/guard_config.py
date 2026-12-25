"""516.1688 installed Windows binaries observed 2026-10-26, not vendor checksums.

PE product/file version is 5.0.516.1688. Central tools/byond/version.json pins
the installer separately. Compiler banner and runtime build are checked too.
The accompanying windows.py and owned_job.py are byte-identical copies of the
frozen floor_decal_tracking adapters. No containment or socket policy changes.
"""
import hashlib
from pathlib import Path

BINARIES = {
    'dm.exe': '73663b493e2e3db1a00e12ca3969fd06a8e2e48764c3a6087cb8b2588ed7c874',
    'dd.exe': '76c6771cb36dd62fe5733f43584653e54b65b5aa81add5bc005bfcfb4ec7f02a',
}
LIMITS = {'process_private_bytes': 1024 * 1024**2, 'watcher_private_bytes': 128 * 1024**2}


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()
