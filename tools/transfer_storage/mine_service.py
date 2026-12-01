"""The coordinator's mine service (docs/multi-depth-mining.md, phase 3).

A land's world asks, through its transfer agent (/mine/request), to dig a new
small mine at a mine head or to open one already dug; the coordinator decides
each ask on its next pass. A mine is its own small world held by an
expedition slot while somebody is in it, so it shares the slots with the
world chart's lands (WorldChart.take_slot). The host does the rest: it forms
the mine in the slot it was given (expedition_slots.give_mine), starts it, and
collapses it once its world reports nobody inside.

The mine records (scripts/shard-group/mine_records.py) are the host's, in the
expedition slots' folder; the coordinator issues new ones and marks an
entrance store emptied, and only reads them otherwise.

A trip is the coordinator's word on one mine's world, for the worlds to read:

    ASSIGNED  a slot is forming it; going down waits a few minutes
    READY     its world is up: trips go to its slot
    CLOSING   nobody is inside and the host is collapsing it
    REFUSED   it could not form (reason); asking again tries afresh

A mine with no trip has no world: opening it forms its next generation.
"""
import json
from pathlib import Path
import sys
import time

from tools.transfer_storage.region import account_key_valid
from tools.transfer_storage.world_chart import SLOT_FAILED, SLOT_RECORDS, SLOT_WANTED, _read_json, _write_json

# One account digs one new mine in this long (Val's decisions in docs/multi-depth-mining.md).
DIG_COOLDOWN_SECONDS = 3 * 3600
# Mine heads of one land (or drifts of one mine) stand at least this far apart on one level.
HEAD_SPACING = {'pit': 15, 'deep': 30, 'drift': 30}
TRIP_STATES = ('ASSIGNED', 'READY', 'CLOSING', 'REFUSED')
# Buried Ruins (docs/treasure-maps/README.md) ride the same slots as mines. A
# ruin's stair stands where its treasure map's X was, so neither the wait
# between new mines nor head spacing applies: the map was the scarce thing.
# At most this many ruins of one land are open at once.
RUINS_OPEN_PER_LAND = 1
REFUSED_KEEP_SECONDS = 6 * 3600
# An entrance store goes to its land's agent in parts that fit one request (agent.MAX_BODY).
STORE_PART_ITEMS = 1000
STORE_PART_BYTES = 600 * 1024
WAIT = {
    'clearing': 'every mine crew is busy, but one is clearing a place for another. Try again in about ten minutes.',
    'growing': 'a new mine crew is being found. Try again in a few minutes.',
    'none': 'no mine can be opened right now. Try again later.',
}


def mine_records():
    """The host's mine records module, from beside the host scripts."""
    root = Path(__file__).resolve().parents[2]
    for folder in ('gaia-host', 'shard-group'):
        path = str(root / 'scripts' / folder)
        if path not in sys.path:
            sys.path.insert(0, path)
    import mine_records as records
    return records


class MineService:
    """Mines in a coordinator database (an open sqlite3 connection in
    autocommit mode, inside the coordinator's pass transaction while it
    decides). chart is the coordinator's WorldChart: its slots and its
    expeditions folder are the mines' too."""

    def __init__(self, db, chart):
        self.db = db
        self.chart = chart
        db.execute('''CREATE TABLE IF NOT EXISTS mine_trip(
            mine TEXT PRIMARY KEY, slot TEXT, state TEXT NOT NULL, reason TEXT, at INTEGER NOT NULL)''')
        # Who dug which mine, and when: the wait between new mines.
        db.execute('CREATE TABLE IF NOT EXISTS mine_dug(mine TEXT PRIMARY KEY, actor TEXT NOT NULL, at INTEGER NOT NULL)')
        # A buried ruin is no new mine: it never counts toward the wait between new mines.
        if 'ruin' not in [row[1] for row in db.execute('PRAGMA table_info(mine_dug)')]:
            db.execute('ALTER TABLE mine_dug ADD COLUMN ruin INTEGER NOT NULL DEFAULT 0')
        db.execute("INSERT OR IGNORE INTO chart_meta VALUES ('mines_rev', '0')")

    @property
    def folder(self):
        return self.chart.expeditions

    def _bump(self):
        rev = int(self.db.execute("SELECT value FROM chart_meta WHERE key = 'mines_rev'").fetchone()[0])
        self.db.execute("UPDATE chart_meta SET value = ? WHERE key = 'mines_rev'", (str(rev + 1),))

    def _slot_record(self, slot):
        return _read_json(self.folder / SLOT_RECORDS / (slot + '.json')) if self.folder else None

    def held(self, mine_id):
        """(slot, slot record) holding mine_id now, or wanting it, or (None, None)."""
        for slot in self.chart.slots:
            record = self._slot_record(slot)
            if record and record.get('state') == 'MINE' and record.get('mine') == mine_id:
                return slot, record
            wish = _read_json(self.folder / SLOT_WANTED / (slot + '.json'))
            if wish and wish.get('mine') == mine_id:
                return slot, None
        return None, None

    def trip(self, mine_id):
        row = self.db.execute('SELECT slot, state, reason, at FROM mine_trip WHERE mine = ?', (mine_id,)).fetchone()
        return dict(zip(('region', 'state', 'reason', 'at'), row)) if row else None

    def _set_trip(self, mine_id, slot, state, reason, now):
        self.db.execute('INSERT OR REPLACE INTO mine_trip VALUES (?, ?, ?, ?, ?)', (mine_id, slot, state, reason, now))
        self._bump()

    # -- asks --------------------------------------------------------------

    def decide(self, region, request, lands, now=None):
        """One ask from the world of region (region.py mine_request_valid).
        lands: the group's regions that are lands, not slots. Returns
        (mine id or None, why it was refused or None)."""
        now = int(time.time() if now is None else now)
        if not self.folder or not self.chart.slots:
            return None, 'there are no mines in this world.'
        if type(request) is not dict or not account_key_valid(request.get('actor')):
            return None, 'that ask was not understood.'
        records = mine_records()
        op = request.get('op')
        try:
            if op == 'dig':
                return self._dig(records, region, request, lands, now)
            mine_id = request.get('mine')
            record = records.read(self.folder, mine_id)
            # A store is emptied at the root land's head, a drift's too.
            if not (self._reaches(region, record) or op == 'emptied' and record['origin'] == region):
                return mine_id, 'that mine is not reached from here.'
            if op == 'open':
                return mine_id, self._open(records, record, now)
            if op == 'emptied':
                records.store_emptied(self.folder, mine_id, request.get('generation'), now=now)
                self._bump()
                return mine_id, None
        except records.Refused as refusal:
            return request.get('mine'), str(refusal)[:300]
        return None, 'that ask was not understood.'

    def _reaches(self, region, record):
        """True when the world of region holds record's head: its origin land,
        or for a drift the slot its parent mine is in."""
        if record['parent'] is None:
            return record['origin'] == region
        slot, held = self.held(record['parent'])
        return slot == region and held is not None

    def _dig(self, records, region, request, lands, now):
        actor, flavor, head, parent = request['actor'], request.get('flavor'), request.get('head'), request.get('parent')
        ruin = flavor in records.RUINS
        if parent is not None:
            slot, held = self.held(parent)
            if slot != region or held is None:
                return None, 'a drift is dug from inside the mine it leaves.'
            origin = None
        elif region not in lands:
            return None, 'a mine is dug on a land.'
        else:
            origin = region
        last = None if ruin else self.db.execute(
            'SELECT MAX(at) FROM mine_dug WHERE actor = ? AND ruin = 0', (actor,)).fetchone()[0]
        if last is not None and 0 <= now - last < DIG_COOLDOWN_SECONDS:
            return None, ('you dug a new mine not long ago. Another can be dug in about %d minutes; '
                          'mines already dug can be opened now' % max(1, (last + DIG_COOLDOWN_SECONDS - now + 59) // 60))
        if isinstance(head, dict) and not ruin:
            for other in records.every(self.folder).values():
                if 'error' in other or other['parent'] != parent or (parent is None and other['origin'] != origin) \
                        or other['flavor'] in records.RUINS:
                    continue
                spacing = max(HEAD_SPACING.get(flavor, 30), HEAD_SPACING[other['flavor']])
                if other['head']['depth'] == head.get('depth') and max(
                        abs(other['head']['x'] - head.get('x', 0)), abs(other['head']['y'] - head.get('y', 0))) < spacing:
                    return None, 'another mine head stands too close; dig at least %d paces from it.' % spacing
        group = {'regions': [{'id': r, 'kind': 'LAND'} for r in sorted(lands)]
                 + [{'id': s, 'kind': 'EXPEDITION'} for s in self.chart.slots]}
        record = records.issue(group, self.folder, origin, flavor, head, request.get('top_depth'), parent=parent, now=now,
                               origin_map=request.get('origin_map'), epoch=request.get('epoch'))
        self.db.execute('INSERT OR REPLACE INTO mine_dug VALUES (?, ?, ?, ?)', (record['id'], actor, now, int(ruin)))
        self._bump()
        return record['id'], self._open(records, record, now)

    def _open(self, records, record, now):
        """Gives the mine of record a world, unless it has one. Returns why not, or None."""
        mine_id = record['id']
        slot, held = self.held(mine_id)
        if slot:
            trip = self.trip(mine_id)
            if not trip or trip['region'] != slot or trip['state'] == 'REFUSED':
                self._set_trip(mine_id, slot, 'ASSIGNED', None, now)
            return None
        if record['flavor'] in records.RUINS and record['spent']:
            return 'the ruin has been explored, and the way down has fallen in for good.'
        if record['store'] is not None:
            return ('its entrance store still holds %d things from its last collapse. Take them all out, and the '
                    'mine can be opened again.' % record['store']['items'])
        if record['flavor'] in records.RUINS:
            open_here = 0
            for other_id, other in records.every(self.folder).items():
                if other_id == mine_id or 'error' in other or other['flavor'] not in records.RUINS \
                        or other['origin'] != record['origin']:
                    continue
                trip = self.trip(other_id)
                if self.held(other_id)[0] or (trip and trip['state'] != 'REFUSED'):
                    open_here += 1
            if open_here >= RUINS_OPEN_PER_LAND:
                return 'another ruin of this land is being explored. Try again once its party is out.'
        slot, wait = self.chart.take_slot(now)
        if not slot:
            return WAIT.get(wait, WAIT['none'])
        _write_json(self.folder / SLOT_WANTED / (slot + '.json'), {'region': slot, 'mine': mine_id, 'at': now})
        self._set_trip(mine_id, slot, 'ASSIGNED', None, now)
        return None

    # -- each pass ---------------------------------------------------------

    def refresh(self, now=None):
        """Each coordinator pass: a mine whose world the host has started is
        READY, one being collapsed CLOSING, one that could not form REFUSED;
        a collapsed mine has no trip. True when anything changed."""
        now = int(time.time() if now is None else now)
        if not self.folder:
            return False
        changed = False
        for slot in self.chart.slots:
            failed = self.folder / SLOT_FAILED / (slot + '.json')
            record = _read_json(failed)
            if not record or not mine_records().ID.match(str(record.get('key') or '')):
                continue
            mine_id = record['key']
            trip = self.trip(mine_id)
            if trip and trip['region'] == slot:
                self._set_trip(mine_id, slot, 'REFUSED',
                               'the mine could not be opened: %s' % str(record.get('reason') or 'unknown')[:200], now)
            failed.unlink(missing_ok=True)
            changed = True
        for mine_id, slot, state, at in self.db.execute('SELECT mine, slot, state, at FROM mine_trip').fetchall():
            if state == 'REFUSED':
                if now - at > REFUSED_KEEP_SECONDS:
                    self.db.execute('DELETE FROM mine_trip WHERE mine = ?', (mine_id,))
                    changed = True
                continue
            held_slot, held = self.held(mine_id)
            if held_slot != slot:
                # Collapsed (or never formed and its wish withdrawn): the mine has no world.
                self.db.execute('DELETE FROM mine_trip WHERE mine = ?', (mine_id,))
                changed = True
                continue
            if held is None:
                continue  # still wanted: the host has not formed it yet
            if held.get('releasing') or held.get('mine_empty'):
                new = 'CLOSING'
            elif held.get('phase') == 'started':
                new = 'READY'
            else:
                new = 'ASSIGNED'
            if new != state:
                self.db.execute('UPDATE mine_trip SET state = ?, reason = NULL WHERE mine = ?', (new, mine_id))
                changed = True
        if changed:
            self._bump()
        return changed

    def key(self):
        return self.db.execute("SELECT value FROM chart_meta WHERE key = 'mines_rev'").fetchone()[0]

    def stores(self, region):
        """The entrance stores a land's heads hold out to its players: every
        mine of that land (drifts dug from its mines too) whose store holds
        anything, as mine id = 'generation/items'. A land's agent is sent a
        store (store_parts) only when it does not hold that one whole."""
        if not self.folder or region in self.chart.slots:
            return {}
        return {mine_id: '%d/%d' % (mine['store']['generation'], mine['store']['items'])
                for mine_id, mine in mine_records().every(self.folder).items()
                if 'error' not in mine and mine['origin'] == region and mine['store'] is not None}

    def store_parts(self, mine_id):
        """(generation, parts) of mine_id's entrance store, each part a list of
        the game's item records small enough for one request, or None when it
        cannot be read (damage to fix by hand: the mine stays shut)."""
        records = mine_records()
        try:
            held = records.store_contents(self.folder, mine_id)
        except records.Refused:
            return None
        if not held:
            return None
        parts, part, size = [], [], 0
        for item in held['items']:
            cost = len(json.dumps(item))
            if part and (len(part) >= STORE_PART_ITEMS or size + cost > STORE_PART_BYTES):
                parts.append(part)
                part, size = [], 0
            part.append(item)
            size += cost
        parts.append(part)
        return held['generation'], parts

    @staticmethod
    def _snapshot(mine, trip):
        entry = {'flavor': mine['flavor'], 'origin': mine['origin'], 'parent': mine['parent'], 'head': mine['head'],
                 'top_depth': mine['top_depth'], 'floors': mine['floors'], 'generation': mine['generation'],
                 'store': mine['store'] and {'generation': mine['store']['generation'], 'items': mine['store']['items']},
                 'trip': trip}
        if 'spent' in mine:
            entry['spent'] = mine['spent']  # a buried ruin, once explored, never opens again
        return entry

    def snapshots(self, regions):
        """For each of regions, the mines its world shows: those whose heads
        stand in it (its own, or drifts dug from the mine it holds), the mine it
        holds and that mine's parent (a drift's way up leads there). Each with its flavor, head, floors, generation, entrance store
        (the generation and how many things it holds, or None) and its trip, if
        it has one. The records are read once for every region."""
        if not self.folder or not self.chart.slots:
            return {region: {} for region in regions}
        mines = {k: v for k, v in mine_records().every(self.folder).items() if 'error' not in v}
        trips = {m: {'region': s, 'state': st, 'reason': r} for m, s, st, r in self.db.execute(
            'SELECT mine, slot, state, reason FROM mine_trip')}
        answer = {}
        for region in regions:
            record = self._slot_record(region) if region in self.chart.slots else None
            held = record.get('mine') if record and record.get('state') == 'MINE' else None
            above = mines[held]['parent'] if held in mines else None
            # A land's heads hold the stores of drifts dug below them, so it
            # sees each such drift and the chain of mines up to its head.
            stored = set()
            if region not in self.chart.slots:
                for mine_id, mine in mines.items():
                    if mine['origin'] != region or mine['store'] is None:
                        continue
                    step = mine_id
                    while step in mines and step not in stored:
                        stored.add(step)
                        step = mines[step]['parent']
            answer[region] = {
                mine_id: self._snapshot(mine, trips.get(mine_id))
                for mine_id, mine in mines.items()
                if mine_id in (held, above) or mine_id in stored or (mine['parent'] is None and mine['origin'] == region)
                or (held and mine['parent'] == held)}
        return answer
