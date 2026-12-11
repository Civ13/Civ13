"""Mine records: every small mine of a region group, one file each (docs/multi-depth-mining.md).

A mine is its own small world held by an expedition slot while somebody is in
it (expedition_slots.py, state MINE). When nobody is left inside it collapses:
its world and save are deleted, and its next opening forms it afresh, a new
generation from a new seed, so mines are a renewable source of ore that leaves
no saves behind. This module keeps the records: which mine stands where on its
origin land, its flavor, how many times it has formed, and its entrance store.
It touches no world.

Nothing loose is lost to a collapse. Before a mine world reports that nobody is
inside, it gathers every item not carried by a person (on the floors, in crates
and carts) into its spill (expedition_slots.MINE_SPILL_FILE). The collapse moves
the spill into the mine's entrance store on its origin land: players may only
take items out of it, it opens only once the mine has collapsed, and the mine
cannot form again until it is empty.

    <root>/expeditions/mines/mine-<n>.json         one record per mine
    <root>/expeditions/mines/counter.json          the next number; never goes back
    <root>/expeditions/mines/stores/mine-<n>.json  what its entrance store holds, while it holds anything

Rules carried over from the packed registry it replaces: an id is never reused,
a generation never goes back,
every number is a bounded integer, an unknown or missing field is refused, and
a record that cannot be read for an issued id is damage to fix by hand, never a
reason to issue a fresh mine.
"""
import json
import os
from pathlib import Path
import re
import secrets
import time

from gaia_host import Refused, replace_file

SCHEMA = 'civ13-mine/1'
GENERATOR = 1  # the mine world's rock formation version; a saved mine is never regenerated
FOLDER = 'mines'  # under the expedition slots' folder
COUNTER = 'counter.json'
STORES = 'stores'  # under FOLDER
SPILL_SCHEMA = 'civ13-mine-spill/1'
STORE_SCHEMA = 'civ13-mine-store/1'
MAX_STORE_ITEMS = 20000  # entries in one spill; the game's item records are opaque here
MAX_SPILL_BYTES = 64 * 1024 * 1024
ID = re.compile(r'^mine-([1-9][0-9]{0,6})$')
# The origin land's map id (code/__defines/maps.dm): the mine mines at its continent's rates.
MAP_ID = re.compile(r'^[A-Z][A-Z0-9_]{0,63}$')
MAX_NUMBER = 9999999
MAX_GENERATION = 16777215  # a BYOND number holds it exactly
MAX_DEPTH = 8  # the deepest true depth below the surface any mine floor counts as
MAX_COORD = 4096
NAME_MAX = 64

# Each flavor fixes how many floors a mine has and how big they are. Where its
# entrance may be dug and its first floor's depth are checked in issue().
FLAVORS = {
    'pit': {'floors': 2, 'side': 64},     # open surface ground of any land: depths 1 and 2
    'deep': {'floors': 4, 'side': 96},    # the land's lowest level only: the next four depths
    'drift': {'floors': 1, 'side': 128},  # through a mine floor's bedrock rim: that floor's depth
    # Buried Ruins (docs/treasure-maps/README.md): one floor of rooms under a stair
    # dug at a treasure map's X, one size per expedition tier. A ruin forms once
    # from the seed it was issued with; once explored it is spent for good.
    'ruin_survey': {'floors': 1, 'side': 40},
    'ruin_expedition': {'floors': 1, 'side': 52},
    'ruin_deep': {'floors': 1, 'side': 66},
}
RUINS = ('ruin_survey', 'ruin_expedition', 'ruin_deep')
MAX_EPOCH = 9  # the origin land's epoch ordinal when the map was found (persistence/functions.dm)
FIELDS = ('schema', 'id', 'flavor', 'origin', 'origin_map', 'parent', 'head', 'top_depth', 'floors', 'side', 'seed', 'generator',
          'generation', 'created', 'last_visit', 'store')
# A ruin's record also keeps the epoch its loot comes from and whether it was explored.
RUIN_FIELDS = ('epoch', 'spent')
HEAD_FIELDS = ('x', 'y', 'depth')
# store: None while the entrance store is empty, else what the last collapse left in it.
STORE_FIELDS = ('generation', 'items', 'since')


def mines_dir(slots_folder):
    return Path(slots_folder) / FOLDER


def record_file(slots_folder, mine_id):
    if not isinstance(mine_id, str) or not ID.match(mine_id):
        raise Refused('a mine is named mine-<number>, not %r' % (mine_id,))
    return mines_dir(slots_folder) / (mine_id + '.json')


def _integer(value, low, high, what):
    if type(value) is not int or not low <= value <= high:
        raise Refused('%s must be a whole number from %d to %d' % (what, low, high))
    return value


def _stamp(now=None):
    return time.strftime('%Y%m%dT%H%M%SZ', time.gmtime(now if now is not None else time.time()))


def check(record, mine_id=None):
    """Refuse a record that is not exactly a valid mine record (of mine_id)."""
    if not isinstance(record, dict):
        raise Refused('a mine record is a JSON object')
    fields = FIELDS + RUIN_FIELDS if record.get('flavor') in RUINS else FIELDS
    unknown = sorted(set(record) - set(fields))
    missing = [name for name in fields if name not in record]
    if unknown or missing:
        raise Refused('mine record fields: unknown %s, missing %s' % (unknown or 'none', missing or 'none'))
    if record['schema'] != SCHEMA:
        raise Refused('mine record schema %r is not %s' % (record['schema'], SCHEMA))
    if not isinstance(record['id'], str) or not ID.match(record['id']) or (mine_id and record['id'] != mine_id):
        raise Refused('mine record id %r does not match %s' % (record['id'], mine_id or 'mine-<number>'))
    flavor = FLAVORS.get(record['flavor'])
    if flavor is None:
        raise Refused('mine flavor %r is not one of %s' % (record['flavor'], ', '.join(FLAVORS)))
    for name in ('origin', 'seed', 'created', 'last_visit'):
        if not isinstance(record[name], str) or not 0 < len(record[name]) <= NAME_MAX:
            raise Refused('mine record %s must be a short text' % name)
    if not isinstance(record['origin_map'], str) or not MAP_ID.match(record['origin_map']):
        raise Refused('mine record origin_map must be a map id such as NOMADS_GAIA')
    head = record['head']
    if not isinstance(head, dict) or set(head) not in (set(HEAD_FIELDS), set(HEAD_FIELDS) | {'storey'}):
        raise Refused('a mine head has x, y and depth, and optionally a rock storey')
    _integer(head['x'], 1, MAX_COORD, 'head x')
    _integer(head['y'], 1, MAX_COORD, 'head y')
    _integer(head['depth'], 0, MAX_DEPTH, 'head depth')
    if 'storey' in head:
        _integer(head['storey'], -33, -25, 'head rock storey')
        if record['flavor'] != 'deep' or head['depth'] != 4:
            raise Refused('only a depth-four deep shaft may name a rock storey')
    top = _integer(record['top_depth'], 1, MAX_DEPTH, 'top depth')
    if record['floors'] != flavor['floors'] or record['side'] != flavor['side']:
        raise Refused('a %s mine has %d floors of %d tiles' % (record['flavor'], flavor['floors'], flavor['side']))
    if top + record['floors'] - 1 > MAX_DEPTH:
        raise Refused('a mine never goes below depth %d' % MAX_DEPTH)
    _integer(record['generator'], 1, GENERATOR, 'generator')
    _integer(record['generation'], 0, MAX_GENERATION, 'generation')
    parent = record['parent']
    if record['flavor'] == 'drift':
        if not isinstance(parent, str) or not ID.match(parent) or parent == record['id']:
            raise Refused('a drift mine names the mine it was dug from')
    elif parent is not None:
        raise Refused('only a drift mine has a parent mine')
    if record['flavor'] == 'pit' and (top != 1 or head['depth'] != 0):
        raise Refused('a pit mine is dug on the surface and its floors are depths 1 and 2')
    if record['flavor'] == 'deep' and top != head['depth'] + 1:
        raise Refused('a deep shaft\'s first floor is the depth below the level it was dug on')
    if record['flavor'] == 'drift' and top != head['depth']:
        raise Refused('a drift mine\'s floor is at the depth of the floor it was dug from')
    if record['flavor'] in RUINS:
        if top != 1 or head['depth'] != 0:
            raise Refused('a buried ruin lies under a stair dug on the surface')
        _integer(record['epoch'], 0, MAX_EPOCH, 'ruin epoch')
        if type(record['spent']) is not bool:
            raise Refused('a ruin is spent (true) or not (false)')
    store = record['store']
    if store is not None:
        if not isinstance(store, dict) or sorted(store) != sorted(STORE_FIELDS):
            raise Refused('a mine\'s entrance store is empty (null) or exactly generation, items and since')
        _integer(store['generation'], 1, record['generation'], 'store generation')
        _integer(store['items'], 1, MAX_STORE_ITEMS, 'store items')
        if not isinstance(store['since'], str) or not 0 < len(store['since']) <= NAME_MAX:
            raise Refused('mine store since must be a short text')
    return record


def read(slots_folder, mine_id):
    """The record of mine_id. An issued id whose record is missing or damaged is refused, never re-issued."""
    path = record_file(slots_folder, mine_id)
    try:
        record = json.loads(path.read_text(encoding='utf-8'))
    except FileNotFoundError:
        raise Refused('no mine %s' % mine_id)
    except (OSError, ValueError) as error:
        raise Refused('mine record %s is damaged (%s); fix or move it by hand' % (path, str(error)[:120]))
    return check(record, mine_id)


def _write(path, record):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name('%s.%d.%s.tmp' % (path.name, os.getpid(), secrets.token_hex(4)))  # one per writer
    temporary.write_text(json.dumps(record, indent=1, sort_keys=True) + '\n', encoding='utf-8')
    replace_file(temporary, path)


def next_number(slots_folder):
    """The number the next mine gets: past the counter and every record there is."""
    folder = mines_dir(slots_folder)
    number = 1
    try:
        counted = json.loads((folder / COUNTER).read_text(encoding='utf-8')).get('next')
        if type(counted) is int and 1 <= counted <= MAX_NUMBER + 1:
            number = counted
    except (OSError, ValueError, AttributeError):
        pass
    for path in folder.glob('mine-*.json') if folder.is_dir() else ():
        found = ID.match(path.stem)
        if found:
            number = max(number, int(found.group(1)) + 1)
    if number > MAX_NUMBER:
        raise Refused('every mine number is used')
    return number


def issue(group, slots_folder, origin, flavor, head, top_depth, parent=None, now=None, origin_map=None, epoch=None):
    """Issue a new mine and write its record. origin: the land region its head
    stands in (a drift's is its parent's). origin_map: that land's map id, which
    sets the continent rates the mine mines at (a drift's is its parent's).
    head: {"x", "y", "depth"} on that land, or in the parent mine for a drift.
    A deep shaft in a rock gallery also records its exact "storey".
    epoch: for a buried ruin only, the land's epoch ordinal when its map was found.
    Returns the record."""
    regions = {r['id']: r for r in group['regions']}
    if parent is not None:
        above = read(slots_folder, parent)
        if origin not in (None, above['origin']):
            raise Refused('a drift mine hangs from its parent mine\'s land, %s' % above['origin'])
        origin = above['origin']
        if origin_map not in (None, above['origin_map']):
            raise Refused('a drift mine mines at its parent mine\'s rates, %s' % above['origin_map'])
        origin_map = above['origin_map']
        if not above['top_depth'] <= top_depth <= above['top_depth'] + above['floors'] - 1:
            raise Refused('mine %s has no floor at depth %d' % (parent, top_depth))
    elif flavor == 'drift':
        raise Refused('a drift mine is dug from inside another mine')
    region = regions.get(origin)
    if region is None or region['kind'] == 'EXPEDITION':
        raise Refused('a mine hangs from a land of the group, not %r' % (origin,))
    flavor_info = FLAVORS.get(flavor)
    if flavor_info is None:
        raise Refused('mine flavor %r is not one of %s' % (flavor, ', '.join(FLAVORS)))
    if (flavor in RUINS) != (epoch is not None):
        raise Refused('a buried ruin, and only a ruin, keeps the epoch of its map')
    if flavor in RUINS and parent is not None:
        raise Refused('a buried ruin is dug on a land')
    folder = mines_dir(slots_folder)
    folder.mkdir(parents=True, exist_ok=True)
    number = next_number(slots_folder)
    record = {'schema': SCHEMA, 'id': 'mine-%d' % number, 'flavor': flavor, 'origin': origin, 'origin_map': origin_map, 'parent': parent,
              'head': dict(head) if isinstance(head, dict) else head, 'top_depth': top_depth,
              'floors': flavor_info['floors'], 'side': flavor_info['side'], 'seed': secrets.token_hex(8),
              'generator': GENERATOR, 'generation': 0, 'created': _stamp(now), 'last_visit': _stamp(now), 'store': None}
    if flavor in RUINS:
        record.update(epoch=epoch, spent=False)
    check(record)
    path = record_file(slots_folder, record['id'])
    # The counter moves first: a crash between the two writes skips a number, never reuses one.
    _write(folder / COUNTER, {'next': number + 1})
    try:
        with open(path, 'x', encoding='utf-8') as handle:
            handle.write(json.dumps(record, indent=1, sort_keys=True) + '\n')
    except FileExistsError:
        raise Refused('mine %s already exists; issue again' % record['id'])
    return record


def next_generation(slots_folder, mine_id, now=None):
    """The mine forms afresh: its next generation, from a new seed. Returns the record.
    A buried ruin keeps the seed it was issued with (the map promised that ruin),
    and once it has been explored it never forms again."""
    record = read(slots_folder, mine_id)
    if record['flavor'] in RUINS and record['spent']:
        raise Refused('ruin %s has been explored and lies buried for good' % mine_id)
    if record['store'] is not None:
        raise Refused('the entrance store of %s still holds %d items from its last collapse; it must be emptied before '
                      'the mine forms again' % (mine_id, record['store']['items']))
    if record['generation'] >= MAX_GENERATION:
        raise Refused('mine %s has formed as often as it can' % mine_id)
    seed = record['seed'] if record['flavor'] in RUINS else secrets.token_hex(8)
    record.update(generation=record['generation'] + 1, seed=seed, generator=GENERATOR, last_visit=_stamp(now))
    _write(record_file(slots_folder, mine_id), check(record, mine_id))
    return record


def spend_ruin(slots_folder, mine_id, now=None):
    """A ruin's world ran and gathered what was left in it: it is spent and never
    forms again. Anything else is left as it is. Returns the record."""
    record = read(slots_folder, mine_id)
    if record['flavor'] not in RUINS or record['spent']:
        return record
    record.update(spent=True, last_visit=_stamp(now))
    _write(record_file(slots_folder, mine_id), check(record, mine_id))
    return record


def visited(slots_folder, mine_id, now=None):
    """Somebody was in the mine: its last visit (for parking the mine empty longest)."""
    record = read(slots_folder, mine_id)
    record['last_visit'] = _stamp(now)
    _write(record_file(slots_folder, mine_id), record)
    return record


def store_file(slots_folder, mine_id):
    return mines_dir(slots_folder) / STORES / (record_file(slots_folder, mine_id).name)


def read_spill(path, record, generation):
    """The items a mine world gathered before it reported nobody inside, refused
    unless they are exactly that mine's and generation's. Each item is the game's
    own record, kept as it is."""
    path = Path(path)
    try:
        if path.stat().st_size > MAX_SPILL_BYTES:
            raise Refused('the spill of %s is too big to move (%s)' % (record['id'], path))
        spill = json.loads(path.read_text(encoding='utf-8'))
    except (OSError, ValueError) as error:
        raise Refused('the spill of %s is damaged (%s); its save is kept: fix or move it by hand' % (record['id'], str(error)[:120]))
    if not isinstance(spill, dict) or sorted(spill) != ['generation', 'items', 'mine', 'schema'] or spill['schema'] != SPILL_SCHEMA:
        raise Refused('the spill of %s is not a %s file; its save is kept' % (record['id'], SPILL_SCHEMA))
    if spill['mine'] != record['id'] or spill['generation'] != generation:
        raise Refused('the spill is of %r generation %r, not %s generation %s; its save is kept'
                      % (spill['mine'], spill['generation'], record['id'], generation))
    if not isinstance(spill['items'], list) or len(spill['items']) > MAX_STORE_ITEMS or \
            not all(isinstance(item, dict) and item for item in spill['items']):
        raise Refused('the spill of %s lists at most %d items, each an object; its save is kept' % (record['id'], MAX_STORE_ITEMS))
    return spill


def fill_store(slots_folder, mine_id, spill, now=None):
    """A collapse puts the mine's spill (read_spill) into its entrance store.
    Moving the same generation's spill twice (a collapse retried) changes nothing.
    Returns the record."""
    record = read(slots_folder, mine_id)
    store = record['store']
    if store is not None:
        if store['generation'] == spill['generation'] and store_file(slots_folder, mine_id).is_file():
            return record
        raise Refused('the entrance store of %s already holds generation %d' % (mine_id, store['generation']))
    if not spill['items']:
        return record  # nothing was left lying about
    _write(store_file(slots_folder, mine_id), {
        'schema': STORE_SCHEMA, 'mine': mine_id, 'origin': record['origin'], 'head': record['head'],
        'generation': spill['generation'], 'since': _stamp(now), 'items': spill['items']})
    record['store'] = {'generation': spill['generation'], 'items': len(spill['items']), 'since': _stamp(now)}
    _write(record_file(slots_folder, mine_id), check(record, mine_id))
    return record


def store_contents(slots_folder, mine_id):
    """What the entrance store of mine_id holds, for its origin land to show, or None when it is empty."""
    record = read(slots_folder, mine_id)
    if record['store'] is None:
        return None
    path = store_file(slots_folder, mine_id)
    try:
        held = json.loads(path.read_text(encoding='utf-8'))
    except (OSError, ValueError) as error:
        raise Refused('the entrance store of %s is damaged (%s); fix it by hand' % (mine_id, str(error)[:120]))
    if not isinstance(held, dict) or held.get('mine') != mine_id or held.get('generation') != record['store']['generation']:
        raise Refused('the entrance store file of %s does not match its record; fix it by hand' % mine_id)
    return held


def store_emptied(slots_folder, mine_id, generation, now=None):
    """The origin land says players took everything out of the entrance store
    holding generation's spill: the mine may form again. Returns the record."""
    record = read(slots_folder, mine_id)
    store = record['store']
    if store is None:
        return record
    if store['generation'] != generation:
        raise Refused('the entrance store of %s holds generation %d, not %r' % (mine_id, store['generation'], generation))
    store_file(slots_folder, mine_id).unlink(missing_ok=True)
    record['store'] = None
    record['last_visit'] = _stamp(now)
    _write(record_file(slots_folder, mine_id), check(record, mine_id))
    return record


def every(slots_folder):
    """Every mine record by id; one that cannot be read is listed with its error."""
    folder = mines_dir(slots_folder)
    answer = {}
    for path in sorted(folder.glob('mine-*.json'), key=lambda p: (len(p.stem), p.stem)) if folder.is_dir() else ():
        if not ID.match(path.stem):
            continue
        try:
            answer[path.stem] = read(slots_folder, path.stem)
        except Refused as error:
            answer[path.stem] = {'error': str(error)[:200]}
    return answer


def world_summary(record, region_id, now=None):
    """What the mine world reads about itself (expedition_slots.MINE_WORLD_FILE)."""
    summary = {'schema': SCHEMA, 'mine': record['id'], 'flavor': record['flavor'], 'origin': record['origin'],
               'origin_map': record['origin_map'], 'parent': record['parent'], 'head': record['head'], 'top_depth': record['top_depth'],
               'floors': record['floors'], 'side': record['side'], 'seed': record['seed'], 'generator': record['generator'],
               'generation': record['generation'],
               # The slot's transfer agent tells one tenant's saves from the next by it (region.py reconcile_load).
               'placed': '%s@%s' % (region_id, _stamp(now))}
    if record['flavor'] in RUINS:
        summary['epoch'] = record['epoch']
    return summary
