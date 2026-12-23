"""Read frozen copies of BYOND's two-slot vehicle-key service stores.

Only the host's offline migration command calls this module. No game or
transfer input may provide checkpoint paths or enroll lock authority.
"""
import hashlib
import json
from pathlib import Path
import re

MAX_SNAPSHOT = 2_097_153
LOCK_ID = re.compile(r'[a-z0-9]{32}')
REGION_ID = re.compile(r'[a-z0-9][a-z0-9_.:@-]{0,99}')


def _json(path, limit=MAX_SNAPSHOT):
    if path.is_symlink() or not path.is_file():
        raise ValueError(f'expected a regular checkpoint file: {path}')
    with path.open('rb') as stream:
        data = stream.read(limit + 1)
    if len(data) > limit:
        raise ValueError(f'oversize checkpoint file: {path}')
    def object_pairs(pairs):
        result = dict(pairs)
        if len(result) != len(pairs):
            raise ValueError(f'duplicate JSON fields: {path}')
        return result
    content = json.loads(data, object_pairs_hook=object_pairs)
    if type(content) is not dict:
        raise ValueError(f'expected a checkpoint object: {path}')
    return data, content


def _revision(number):
    return type(number) is int and 1 <= number <= 1_000_000


def _equal_int(number, expected):
    return type(number) is int and number == expected


def _read_slot(directory, vehicle, slot):
    files = [directory / f'{slot}.{phase}' for phase in ('intent', 'snapshot', 'commit')]
    if not any(path.exists() or path.is_symlink() for path in files):
        return None
    _, intent = _json(files[0], 4096)
    raw, profile = _json(files[1])
    _, commit = _json(files[2], 4096)
    revision = intent.get('generation')
    # BYOND hashes the text; on Windows it then saves each line end as CRLF.
    digest = hashlib.md5(raw.replace(b'\r\n', b'\n')).hexdigest()
    if (not _revision(revision) or not _equal_int(intent.get('schema'), 1)
            or intent.get('owner') != vehicle or intent.get('digest') != digest
            or not _equal_int(commit.get('generation'), revision) or commit.get('digest') != digest
            or not _equal_int(profile.get('schema'), 1) or profile.get('owner') != vehicle
            or not _equal_int(profile.get('revision'), revision)
            or not _revision(profile.get('key_generation'))
            or profile.get('vehicle_key_state') not in ('committed', 'pending')):
        raise ValueError(f'invalid vehicle lock checkpoint: {directory.name} slot {slot}')
    return revision, profile


def read_lock_roster(checkpoint_root, regions):
    root = Path(checkpoint_root)
    if root.is_symlink() or not root.is_dir():
        raise ValueError('vehicle lock checkpoints must be a directory')
    regions = set(regions)
    if not regions or any(type(name) is not str or not REGION_ID.fullmatch(name) for name in regions):
        raise ValueError('invalid checkpoint region roster')
    if {path.name for path in root.iterdir()} != regions:
        raise ValueError('checkpoint directories must match the complete enrolled roster')
    roster = {}
    for name in sorted(regions):
        directory = root / name
        if directory.is_symlink() or not directory.is_dir():
            raise ValueError(f'expected a frozen checkpoint directory for {name}')
        roster[name] = []
        for entry in sorted(directory.iterdir()):
            vehicle = entry.name
            if entry.is_symlink() or not entry.is_dir() or not LOCK_ID.fullmatch(vehicle):
                raise ValueError(f'unexpected vehicle lock checkpoint entry in {name}: {vehicle}')
            if any(path.name not in {f'{i}.{phase}' for i in (0, 1)
                                     for phase in ('intent', 'snapshot', 'commit')}
                   for path in entry.iterdir()):
                raise ValueError(f'extra or interrupted checkpoint files for {vehicle}')
            a, b = (_read_slot(entry, vehicle, slot) for slot in (0, 1))
            if not a and not b or a and b and abs(a[0] - b[0]) != 1:
                raise ValueError(f'inconsistent lock checkpoint revisions for {vehicle}')
            _, latest = max((slot for slot in (a, b) if slot), key=lambda slot: slot[0])
            if latest['vehicle_key_state'] != 'committed' or not LOCK_ID.fullmatch(
                    latest.get('issued_key_id') if type(latest.get('issued_key_id')) is str else ''):
                raise ValueError(f'latest lock generation is not committed for {vehicle}')
            roster[name].append((vehicle, latest['key_generation']))
    return roster
