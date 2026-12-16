"""516.1688 installed Windows binaries observed 2026-10-26, not vendor checksums.

PE product/file version is 5.0.516.1688. Central tools/byond/version.json pins
the installer separately. Compiler banner and runtime build are checked too.
The accompanying windows.py and owned_job.py are byte-identical copies of the
frozen floor_decal_tracking adapters. No containment or socket policy changes.
"""
import hashlib
from pathlib import Path

BINARIES = {
    'dm.exe': '1dfdae313a4f7bc95cc9e2dc77463418acd55fbcc757db8117076bda7e79ec3b',
    'dd.exe': '3e589b6e7f0813a3351c1d3b752a5bec7a9f9321dc6c5e504fd9b21cdbe77d5d',
}
LIMITS = {'process_private_bytes': 1024 * 1024**2, 'watcher_private_bytes': 128 * 1024**2}


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()
