"""Sync safe room records between two hosts.

Safe room records (docs/safe-room-records.md) are one JSON file per account.
The world that has a room loaded holds a lease on its record; every write
bumps the record's revision. This tool brings two record folders into
agreement so a player's room follows them between servers (for example the
TDM Barracks on one host and a Persistence region on another):

    python3 tools/safe_rooms/sync.py --local data/safe_rooms --remote /mnt/other/safe_rooms
    python3 tools/safe_rooms/sync.py --local data/safe_rooms --remote civ13@host:/srv/world/data/safe_rooms
    python3 tools/safe_rooms/sync.py ... --dry-run     # report, change nothing
    python3 tools/safe_rooms/sync.py ... --json        # machine-readable report

A remote written as user@host:path is reached with ssh and scp in batch mode
(key authentication, no prompts); anything else is a folder path, such as a
mounted share. Run it on a schedule (every minute or two) from one host.

Rules, per account:

- A record only one side has is copied to the other.
- Otherwise the record with the higher revision wins (then the later
  "updated" time). Equal revisions with different contents are a conflict:
  both sides are left alone and it is reported.
- A record leased by the side that would be overwritten (its room is loaded
  there right now) is never overwritten; it is reported and tried again on
  the next run. A lease held by the winning side is copied along with the
  record, so the other world refuses to open the room while it is loaded.
- A file that is not a valid record (bad JSON, wrong kind, wrong owner) is
  never read as a winner and never overwritten; it is reported.

Files are written through <name>.new and then moved into place, the way the
game writes them. The tool never deletes records.
"""
import argparse
import json
import os
import re
import shlex
import subprocess
import sys
import tempfile
import time
from pathlib import Path

KIND = 'civ13_safe_room'
SCHEMA = 1
CKEY = re.compile(r'^[a-z0-9]{1,64}$')
REMOTE = re.compile(r'^(?P<host>[^/\\:@\s]+@[^/\\:\s]+):(?P<path>.+)$')


def parse_record(owner, data):
    """Returns the record dict for owner from raw bytes, or None when it is not a valid record."""
    try:
        record = json.loads(data.decode('utf-8'))
    except (ValueError, UnicodeDecodeError):
        return None
    if not isinstance(record, dict) or record.get('schema') != SCHEMA or record.get('kind') != KIND:
        return None
    if record.get('ckey') != owner or not isinstance(record.get('revision'), (int, float)):
        return None
    if not isinstance(record.get('items'), list) or not isinstance(record.get('party'), list):
        return None
    lease = record.get('lease')
    if lease is not None and (not isinstance(lease, dict) or not isinstance(lease.get('origin'), str) or not isinstance(lease.get('until'), str)):
        return None
    return record


def unix_value(text):
    """Returns a digit-string time as an int (0 when missing or malformed)."""
    if isinstance(text, str) and text.isdigit():
        return int(text)
    if isinstance(text, (int, float)):
        return int(text)
    return 0


def lease_live(record, now):
    """Returns the origin holding a live lease on record, or None."""
    lease = record.get('lease')
    if not isinstance(lease, dict):
        return None
    return lease.get('origin') if unix_value(lease.get('until')) > now else None


def order_key(record):
    return (record['revision'], unix_value(record.get('updated')))


def plan(local, remote, now=None):
    """Works out what to copy. local and remote map ckey -> raw bytes.

    Returns a dict with lists 'to_local', 'to_remote' (ckeys), and
    'conflicts', 'held', 'invalid' (lists of dicts with ckey and reason).
    """
    now = int(time.time()) if now is None else now
    result = {'to_local': [], 'to_remote': [], 'conflicts': [], 'held': [], 'invalid': [], 'same': 0}
    for owner in sorted(set(local) | set(remote)):
        a = parse_record(owner, local[owner]) if owner in local else None
        b = parse_record(owner, remote[owner]) if owner in remote else None
        bad = [side for side, raw, rec in (('local', local.get(owner), a), ('remote', remote.get(owner), b)) if raw is not None and rec is None]
        if bad:
            result['invalid'].append({'ckey': owner, 'reason': 'not a valid record on ' + ' and '.join(bad)})
            continue
        if a is None:
            result['to_local'].append(owner)
            continue
        if b is None:
            result['to_remote'].append(owner)
            continue
        if local[owner] == remote[owner] or a == b:
            result['same'] += 1
            continue
        if order_key(a) == order_key(b):
            result['conflicts'].append({'ckey': owner, 'reason': 'both sides have revision %s with different contents' % a['revision']})
            continue
        winner, loser_record, target = (a, b, 'to_remote') if order_key(a) > order_key(b) else (b, a, 'to_local')
        loser_side = 'remote' if target == 'to_remote' else 'local'
        holder = lease_live(loser_record, now)
        if holder:
            result['held'].append({'ckey': owner, 'reason': 'loaded on %s (%s), which has the older revision %s' % (loser_side, holder, loser_record['revision'])})
            continue
        result[target].append(owner)
    return result


# -- folders ------------------------------------------------------------------------

def read_folder(path):
    """Returns ckey -> bytes for every record file in a folder (missing folder: empty)."""
    records = {}
    folder = Path(path)
    if not folder.is_dir():
        return records
    for entry in folder.iterdir():
        if entry.suffix == '.json' and entry.is_file() and CKEY.match(entry.stem):
            records[entry.stem] = entry.read_bytes()
    return records


def write_folder(path, owner, data):
    """Writes one record into a folder through <name>.new."""
    folder = Path(path)
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / (owner + '.json')
    temporary = folder / (owner + '.json.new')
    temporary.write_bytes(data)
    os.replace(temporary, target)


class FolderSide:
    def __init__(self, path):
        self.path = path

    def read(self):
        return read_folder(self.path)

    def write(self, owner, data):
        write_folder(self.path, owner, data)

    def describe(self):
        return str(self.path)


class SshSide:
    """A remote folder reached with ssh/scp in batch mode."""

    def __init__(self, host, path, ssh='ssh', scp='scp'):
        self.host = host
        self.path = path.rstrip('/')
        self.ssh = ssh
        self.scp = scp

    def run(self, *args, data=None):
        return subprocess.run(args, input=data, capture_output=True, check=True, timeout=120)

    def read(self):
        with tempfile.TemporaryDirectory(prefix='safe-rooms-') as staging:
            listing = self.run(self.ssh, '-o', 'BatchMode=yes', self.host, 'ls -1 %s 2>/dev/null || true' % shlex.quote(self.path)).stdout.decode('utf-8', 'replace')
            names = [n for n in listing.split() if n.endswith('.json') and CKEY.match(n[:-5])]
            if not names:
                return {}
            sources = ['%s:%s/%s' % (self.host, self.path, n) for n in names]
            self.run(self.scp, '-B', '-q', *sources, staging)
            return read_folder(staging)

    def write(self, owner, data):
        name = owner + '.json'
        with tempfile.TemporaryDirectory(prefix='safe-rooms-') as staging:
            local = Path(staging) / (name + '.new')
            local.write_bytes(data)
            self.run(self.ssh, '-o', 'BatchMode=yes', self.host, 'mkdir -p %s' % shlex.quote(self.path))
            self.run(self.scp, '-B', '-q', str(local), '%s:%s/%s.new' % (self.host, self.path, name))
            self.run(self.ssh, '-o', 'BatchMode=yes', self.host, 'mv -f %s %s' % (shlex.quote('%s/%s.new' % (self.path, name)), shlex.quote('%s/%s' % (self.path, name))))

    def describe(self):
        return '%s:%s' % (self.host, self.path)


def side_for(text):
    match = REMOTE.match(text)
    if match and not re.match(r'^[A-Za-z]:[\\/]', text):
        return SshSide(match.group('host'), match.group('path'))
    return FolderSide(text)


def sync(local_side, remote_side, dry_run=False, now=None):
    """Brings both sides into agreement. Returns the plan with what was written."""
    local = local_side.read()
    remote = remote_side.read()
    result = plan(local, remote, now)
    if not dry_run:
        for owner in result['to_remote']:
            remote_side.write(owner, local[owner])
        for owner in result['to_local']:
            local_side.write(owner, remote[owner])
    result['dry_run'] = dry_run
    return result


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--local', required=True, help='this host\'s safe room folder')
    parser.add_argument('--remote', required=True, help='the other folder, or user@host:path over ssh')
    parser.add_argument('--dry-run', action='store_true', help='report what would change and change nothing')
    parser.add_argument('--json', action='store_true', help='print the report as JSON')
    args = parser.parse_args(argv)
    local_side = side_for(args.local)
    remote_side = side_for(args.remote)
    try:
        result = sync(local_side, remote_side, args.dry_run)
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired, OSError) as error:
        detail = getattr(error, 'stderr', b'') or b''
        print('safe room sync failed: %s %s' % (error, detail.decode('utf-8', 'replace').strip()), file=sys.stderr)
        return 2
    if args.json:
        print(json.dumps(result, indent=1, sort_keys=True))
    else:
        verb = 'would copy' if args.dry_run else 'copied'
        print('%s -> %s: %s %d; %s <- %s: %s %d; %d already the same' % (
            local_side.describe(), remote_side.describe(), verb, len(result['to_remote']),
            local_side.describe(), remote_side.describe(), verb, len(result['to_local']), result['same']))
        for kind in ('held', 'conflicts', 'invalid'):
            for entry in result[kind]:
                print('%s %s: %s' % (kind, entry['ckey'], entry['reason']))
    return 1 if result['conflicts'] or result['invalid'] else 0


if __name__ == '__main__':
    sys.exit(main())
