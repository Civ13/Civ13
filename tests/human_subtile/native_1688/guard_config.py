"""516.1688 installed Windows binaries observed 2026-10-26, not vendor checksums.

PE product/file version is 5.0.516.1688. Central tools/byond/version.json pins
the installer separately. Compiler banner and runtime build are checked too.
The accompanying windows.py and owned_job.py are byte-identical copies of the
frozen floor_decal_tracking adapters. No containment or socket policy changes.
"""
import hashlib
from pathlib import Path

BINARIES = {
    'dm.exe': '118468e76075e51794677096eb2907226d07e9bf1c9259876d3dc2f557c56a51',
    'dd.exe': 'acfb1645a8ba23e5babc25d25e569aed82ed062509c89b58c2b1fd4f8ab41838',
}
LIMITS = {'process_private_bytes': 1024 * 1024**2, 'watcher_private_bytes': 128 * 1024**2}


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()
