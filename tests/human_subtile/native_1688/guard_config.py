"""516.1688 installed Windows binaries observed 2026-10-26, not vendor checksums.

PE product/file version is 5.0.516.1688. Central tools/byond/version.json pins
the installer separately. Compiler banner and runtime build are checked too.
The accompanying windows.py and owned_job.py are byte-identical copies of the
frozen floor_decal_tracking adapters. No containment or socket policy changes.
"""
import hashlib
from pathlib import Path

BINARIES = {
    'dm.exe': 'f219ec4f4c86e281b714219bb07df9cfd76d8171d699ecd0bb8a774e6fecbd49',
    'dd.exe': '62dacbb79782cbf8403a300c20657a0b62e76aafc1bee54e4aa9272301c41182',
}
LIMITS = {'process_private_bytes': 1024 * 1024**2, 'watcher_private_bytes': 128 * 1024**2}


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()
