#!/usr/bin/env python3
"""Copy live objects out of a running world into a file, and read or compare such files.

  extract.py take "ckey:somebody" --out before.json --depth 3
  extract.py take "turf:40,51,2" --out tile.json --frozen
  extract.py show before.json                   # one line per object
  extract.py show before.json --object "[0x2000001]"
  extract.py lost before.json                   # what a world save would not keep
  extract.py diff before.json after.json        # what changed between two copies

take talks to the world with the same credentials as civ13_agent.py (docs/agent-control.md)
and only reads. The file holds private game state: keep it on the machine it was made on.
Within one run of a world, diff pairs objects by their reference. References change when a
world restarts, so then use --by-path: the way each object was reached from the target.
See docs/memory-extraction.md.
"""
import argparse
import json
import os
import sys
import time
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from civ13_agent import AgentClient, AgentError  # noqa: E402

FORMAT = 'civ13.memory-extract.v1'


def caller(client):
    """client.request as a function that returns the result, or raises with the world's reason."""
    def call(action, args):
        reply = client.request(action, args)
        while reply.get('error') == 'rate_limited':  # 30 requests a second; refused before it did anything
            time.sleep(0.3)
            reply = client.request(action, args)
        if not reply.get('ok'):
            raise AgentError(f"{action}: {reply.get('error')} {reply.get('detail') or ''}".rstrip())
        return reply['result']
    return call


def fetch(call, args, wait=0.5, deadline=300):
    """Start an extract through call(action, args) and return the finished document."""
    head = call('extract', args)
    number = head['extract']
    until = time.monotonic() + deadline
    while not head['done']:
        if time.monotonic() > until:
            raise AgentError(f'extract {number} was not finished after {deadline} seconds')
        time.sleep(wait)
        head = call('extract_read', {'extract': number})
    rows = []
    for part in range(1, head['parts'] + 1):
        rows += call('extract_read', {'extract': number, 'part': part, 'end': part == head['parts']})['rows']
    return {'format': FORMAT, 'head': head, 'objects': join(rows)}


def join(rows):
    """Rows as objects: a large object arrives as one row and further ones marked "more"."""
    objects = []
    for row in rows:
        if row.get('more'):
            objects[-1]['vars'].update(row['vars'])
            objects[-1]['dropped'] += row.get('dropped', [])
        else:
            objects.append({**row, 'vars': dict(row['vars'] or {}), 'dropped': list(row.get('dropped') or [])})
    return objects


def load(path):
    document = json.loads(Path(path).read_text(encoding='utf-8'))
    if not isinstance(document, dict) or document.get('format') != FORMAT:
        raise AgentError(f'{path} is not a memory extract')
    return document


def paths(document):
    """How each object was reached: "target/contents[2]/reagents"."""
    found, used = {}, {}
    for thing in document['objects']:
        if not thing.get('from'):
            found[thing['ref']] = 'target'
            continue
        owner, field = thing['from']
        base = f"{found[owner]}/{field}"
        used[base] = used.get(base, 0) + 1
        found[thing['ref']] = f"{base}[{used[base]}]"
    return found


def plain(value, names):
    """value with each reference replaced by the path of the object it names, where known."""
    if isinstance(value, dict):
        if 'ref' in value:
            return {'type': value.get('type'), 'object': names.get(value['ref'], 'outside the copy')}
        return {key: plain(item, names) for key, item in value.items()}
    if isinstance(value, list):
        return [plain(item, names) for item in value]
    return names.get(value, 'outside the copy') if isinstance(value, str) and value.startswith('[0x') else value


def diff(before, after, by_path=False):
    """What went, came and changed: lists of names, and rows of (object, variable, old, new)."""
    sides = []
    for document in (before, after):
        names = paths(document) if by_path else {}
        side = {}
        for thing in document['objects']:
            values = {**thing['vars'], 'contents': thing.get('contents'), 'type': thing['type'], 'at': thing.get('at')}
            side[names.get(thing['ref'], thing['ref'])] = plain(values, names) if by_path else values
        sides.append(side)
    old, new = sides
    changed = [(name, key, old[name].get(key), new[name].get(key))
               for name in old if name in new for key in sorted(old[name].keys() | new[name].keys())
               if old[name].get(key) != new[name].get(key)]
    return {'gone': [name for name in old if name not in new], 'came': [name for name in new if name not in old],
            'changed': changed}


def lost(document):
    """Objects a world save leaves out, and the shown variables it drops from the others."""
    return {'objects': [thing for thing in document['objects'] if thing.get('saved') is False or thing.get('saved') == 0],
            'variables': [(thing, name) for thing in document['objects'] for name in thing['dropped']]}


def label(thing):
    at = ','.join(str(n) for n in thing['at']) if thing.get('at') else '-'
    return f"{thing['ref']} {thing['type']} \"{thing.get('name', '')}\" at {at}"


def short(value):
    text = json.dumps(value, ensure_ascii=False)
    return text if len(text) <= 160 else text[:157] + '...'


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest='command', required=True)
    take = commands.add_parser('take')
    take.add_argument('target')
    take.add_argument('--out', type=Path, required=True, help='a new file')
    take.add_argument('--depth', type=int)
    take.add_argument('--limit', type=int)
    take.add_argument('--all', action='store_true', help='also variables that still have their default')
    take.add_argument('--contents-only', action='store_true')
    take.add_argument('--frozen', action='store_true', help='read everything in one moment (at most 200 objects)')
    show = commands.add_parser('show')
    show.add_argument('file')
    show.add_argument('--object')
    commands.add_parser('lost').add_argument('file')
    compare = commands.add_parser('diff')
    compare.add_argument('before')
    compare.add_argument('after')
    compare.add_argument('--by-path', action='store_true')
    args = parser.parse_args(argv)
    if args.command == 'take':
        if args.out.exists():
            raise AgentError(f'{args.out} already exists')
        request = {'target': args.target}
        for name in ('depth', 'limit'):
            if getattr(args, name) is not None:
                request[name] = getattr(args, name)
        for name in ('all', 'contents_only', 'frozen'):
            if getattr(args, name):
                request[name] = True
        document = fetch(caller(AgentClient.from_env()), request)
        with open(os.open(args.out, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), 'w', encoding='utf-8') as out:
            json.dump(document, out, ensure_ascii=False, indent=1)
        head = document['head']
        print(f"{len(document['objects'])} objects written to {args.out}"
              + ('' if head['one_moment'] else f", read over {head['last_tick'] - head['first_tick']} tenths of a second")
              + (f"; stopped early: {head['stopped']} {head.get('error', '')}".rstrip() if head.get('stopped') else ''))
    elif args.command == 'show':
        things = load(args.file)['objects']
        if args.object:
            print(json.dumps([thing for thing in things if thing['ref'] == args.object], ensure_ascii=False, indent=1))
        else:
            for thing in things:
                print('  ' * thing['depth'] + label(thing))
    elif args.command == 'lost':
        found = lost(load(args.file))
        for thing in found['objects']:
            print('whole object:', label(thing))
        for thing, name in found['variables']:
            print(f"{thing['ref']} {thing['type']}.{name} = {short(thing['vars'].get(name))}")
    else:
        found = diff(load(args.before), load(args.after), args.by_path)
        for name in found['gone']:
            print('gone:', name)
        for name in found['came']:
            print('came:', name)
        for name, key, old, new in found['changed']:
            print(f'{name}.{key}: {short(old)} -> {short(new)}')
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (AgentError, OSError, ValueError) as error:
        sys.exit(f'extract.py: {error}')
