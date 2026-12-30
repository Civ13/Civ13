"""SQLite transfer state for one region (one DreamDaemon world).

Implements the design in tools/server-management/TRANSFER-STORAGE-SQLITE.md:
world effects are recorded as tentative before the world applies them, and are
confirmed only by a committed world save that lists them. Envelopes for a step
are written to the outbox only after the effects behind that step are
confirmed. Standard library only.

Character effects may instead be journaled: confirmed at once, with their
payloads kept in the journal until a world save lists them. A load whose save
lacks a journaled effect gets it back to replay, so a trip takes seconds rather
than two world saves.
"""
import hashlib
import os
import re
import secrets
import json
import sqlite3
import time
from pathlib import Path
from tools.transfer_storage.train import validate as validate_train
from tools.transfer_storage.train_lease import TrainLeaseQueue
from tools.transfer_storage.vehicle_lock_protocol import VehicleLockQueue, wire_lock_identity
from tools.transfer_storage import records as player_records
from tools.transfer_storage.ship_arrival import footprint as ship_arrival_footprint
from tools.transfer_storage.managed_returns import death_id, death_record as valid_death_record, managed_join_effect

SCHEMA_VERSION = 1

# Directions are from this region's point of view.
OUT, IN = 'out', 'in'

# Source phases (direction OUT).
REQUESTED = 'Requested'            # escrow removal tentative, nothing sent yet
ESCROWED = 'Escrowed'              # removal confirmed, ESCROW in outbox
COMMIT_DECIDED = 'CommitDecided'   # irreversible; COMMIT in outbox
ABORT_DECIDED = 'AbortDecided'     # before commit only; ABORT in outbox
RETURNING = 'Returning'            # tombstone received; return applied or due
# Destination phases (direction IN).
TRAIN_ADMISSION = 'TrainAdmission' # destination must reserve the entire footprint
PREPARED = 'Prepared'              # PREPARE in outbox
COMMIT_RECEIVED = 'CommitReceived' # import may run
IMPORTED = 'Imported'              # credit confirmed, IMPORTED in outbox
DESTINATION_ABORTED = 'DestinationAborted'  # TOMBSTONE in outbox

REMOVE, CREDIT, RETURN = 'remove', 'credit', 'return'
TENTATIVE, CONFIRMED, JOURNALED = 'tentative', 'confirmed', 'journaled'


# How long a withdrawn request id is remembered (settle_request). A request
# still on its way to the agent arrives within minutes or not at all.
WITHDRAWN_KEEP_SECONDS = 86400
ACCOUNT_OPS = ('claim', 'arrive', 'depart', 'release', 'colony', 'colony_used', 'start')
HOME_STATUS_MAX_AGE = 30  # seconds since this process applied a coordinator snapshot
_DISCORD_ACCOUNT = re.compile(r'(?:@[234])?d:[1-9][0-9]{16,19}')
_MANAGED_DEATH_OWNER = re.compile(r'(?:@[234])?managed@[a-z0-9]{1,24}')
_MANAGED_DEATH_ID = re.compile(r'[0-9a-f]{32}')
_MANAGED_DEATH_GENERATION = re.compile(r'round-v[12]:[0-9a-f]{32}')
_WORLD_CALENDAR_ORIGIN = 946684800  # 2000-01-01 UTC

# A land's settlement stage (docs/land-stages.md). The mainland is always
# MAINLAND; the coordinator keeps every other land's stage.
LAND_STAGES = ('CLOSED', 'FRONTIER', 'COLONY', 'OPEN')


def land_id_valid(region):
    """A region id as shard_region.json allows: a-z, 0-9, - and _, 1 to 32 characters."""
    return isinstance(region, str) and 0 < len(region) <= 32 and all(
        c.isdigit() or ('a' <= c <= 'z') or c in '-_' for c in region)


def land_stage_valid(entry):
    """One land's stage record as the coordinator sends it."""
    return (type(entry) is dict and entry.get('stage') in LAND_STAGES + ('MAINLAND',)
            and entry.get('paused') in (True, False) and (entry.get('by') is None or account_key_valid(entry.get('by')))
            and isinstance(entry.get('at'), int))



MAX_COLONIES = 50
MAX_NATIONS = 200
MAX_NATION_REQUESTS = 200
NATION_RESULT_SECONDS = 7 * 24 * 3600
ISLAND_PASS_RESULT_SECONDS = 24 * 3600
# Small mines (docs/multi-depth-mining.md): a world's asks of the coordinator
# for a mine, and the outcomes it has not told yet.
MAX_MINE_REQUESTS = 100
MAX_MINES = 500  # mines one land's snapshot lists
MINE_RESULT_SECONDS = 24 * 3600
MINE_FLAVORS = ('pit', 'deep', 'drift')
_MINE_ID = re.compile(r'^mine-[1-9][0-9]{0,6}$')
_MAP_ID = re.compile(r'^[A-Z][A-Z0-9_]{0,63}$')
FACTION_NAME_MAX = 64


def faction_id_valid(value):
    """A faction named with the land it was founded in: civ:<land>:<name>
    (party_train.dm party_train_faction_party)."""
    if type(value) is not str or len(value) > 100 or not value.startswith('civ:'):
        return False
    land, sep, name = value[4:].partition(':')
    return bool(sep) and land_id_valid(land) and 0 < len(name) <= FACTION_NAME_MAX


def colony_valid(c):
    return (type(c) is dict and faction_id_valid(c.get('parent')) and type(c.get('name')) is str
            and 0 < len(c['name']) <= FACTION_NAME_MAX and type(c.get('age_hours')) is int
            and 0 <= c['age_hours'] <= 1_000_000 and type(c.get('members')) is int and 0 <= c['members'] <= 1000)

def account_key_valid(ckey):
    """A BYOND ckey: lowercase letters, digits and @, 1 to 32 characters. A character
    slot key is "@<slot><ckey>" (docs/character-slots.md), so it may run two longer.
    Someone without a ckey is "d:<Discord ID>" (docs/accounts/discord-accounts.md)."""
    if isinstance(ckey, str) and _DISCORD_ACCOUNT.fullmatch(ckey):
        return True
    limit = 34 if isinstance(ckey, str) and ckey.startswith('@') else 32
    return isinstance(ckey, str) and 0 < len(ckey) <= limit and all(c.isdigit() or ('a' <= c <= 'z') or c == '@' for c in ckey)



def mine_id_valid(value):
    return isinstance(value, str) and bool(_MINE_ID.match(value))


def mine_request_valid(request):
    """A world's ask for a mine: 'dig' a new one (its flavor, where its head
    stands as x, y and depth, the depth of its first floor, the land's map id,
    and for a drift the mine it is dug from), 'open' a mine already dug, or
    'emptied': players took everything out of its entrance store, which held
    that generation's spill. actor is the account asking."""
    if type(request) is not dict or not account_key_valid(request.get('actor')):
        return False
    op = request.get('op')
    if op == 'dig':
        head = request.get('head')
        if set(request) - {'op', 'actor', 'flavor', 'head', 'top_depth', 'origin_map', 'parent'} \
                or request.get('flavor') not in MINE_FLAVORS or type(head) is not dict \
                or set(head) not in ({'depth', 'x', 'y'}, {'depth', 'x', 'y', 'storey'}) \
                or not all(type(head[k]) is int and 0 <= head[k] <= 4096 for k in ('depth', 'x', 'y')):
            return False
        if 'storey' in head and (type(head['storey']) is not int or not -33 <= head['storey'] <= -25
                                or request['flavor'] != 'deep' or head['depth'] != 4):
            return False
        if type(request.get('top_depth')) is not int or not 1 <= request['top_depth'] <= 8:
            return False
        if request['flavor'] == 'drift':
            return mine_id_valid(request.get('parent')) and request.get('origin_map') is None
        return request.get('parent') is None and isinstance(request.get('origin_map'), str) and bool(_MAP_ID.match(request['origin_map']))
    if op == 'open':
        return set(request) == {'op', 'actor', 'mine'} and mine_id_valid(request['mine'])
    if op == 'emptied':
        return set(request) == {'op', 'actor', 'mine', 'generation'} and mine_id_valid(request['mine']) \
            and type(request['generation']) is int and 1 <= request['generation'] <= 16777215
    return False


def _chart_request_row(row):
    """A queued chart request as the coordinator reads it (data decoded)."""
    request = dict(zip(('id', 'op', 'x', 'y', 'owner', 'admin', 'voyage'), row[:7]))
    if row[7]:
        try:
            request['data'] = json.loads(row[7])
        except ValueError:
            pass
    return request


ISLAND_ACCESS_MODES = ('OPEN', 'GUESTS', 'MEMBERS')


def island_access_change_valid(data):
    """An access edit changes exactly one field or one named guest."""
    if type(data) is not dict or len(data) != 1:
        return False
    field, value = next(iter(data.items()))
    if field == 'mode':
        return value in ISLAND_ACCESS_MODES
    return field in ('add_guest', 'remove_guest') and account_key_valid(value)


def _island_access_data(op, data):
    """The checked fields of an island 'access' or 'pass' request (island_access.dm)."""
    if type(data) is not dict:
        raise TransferError('bad island access')
    incarnation = data.get('incarnation')
    if not isinstance(incarnation, str) or not re.fullmatch(r'[0-9a-f]{32}', incarnation):
        raise TransferError('missing or invalid island claim incarnation')
    if op == 'access':
        change = {k: v for k, v in data.items() if k != 'incarnation'}
        if not island_access_change_valid(change):
            raise TransferError('bad island access')
        return dict(change, incarnation=incarnation)
    account, hours = data.get('account'), data.get('hours')
    if not account_key_valid(account) or type(hours) is not int or not 0 <= hours <= 168:
        raise TransferError('bad visitor pass')
    return {'account': account, 'hours': hours, 'incarnation': incarnation}

class TransferError(Exception):
    """A request that the current state refuses. Nothing was changed."""


class RegionHeld(TransferError):
    """The region is on hold (for example after an older backup was loaded)."""


def transfer_id(group, source, destination, epoch, seq):
    """Identifier of a directional transfer; an ID, not an authentication proof."""
    text = json.dumps(['civ13-transfer/1', group, source, destination, epoch, seq], separators=(',', ':'))
    return hashlib.sha256(text.encode('ascii')).hexdigest()


def payload_kinds(manifest, *, ship_placement=False):
    """The sorted payload kinds ("kind" of each JSON object item) of a manifest."""
    kinds = set()
    items = json.loads(manifest).get('items', [])
    for item in (items if isinstance(items, list) else []):
        try:
            value = json.loads(item) if isinstance(item, str) else None
        except ValueError:
            value = None
        kind = value.get('kind') if isinstance(value, dict) else None
        kinds.add(kind if isinstance(kind, str) and len(kind) <= 32 else '')
        # Presence, not geometry validity, selects the safe gameplay path.
        # A malformed ship must never fall through to ordinary fast credit.
        if ship_placement and kind == 'character' and value.get('ship') is not None:
            kinds.add('ship_placement')
    return sorted(kinds)


# Payload kinds the world can find and remove again after a reload: a character
# by its owner, an uncrewed freighter's flight or train by its saved id.
FAST_KINDS = ('character', 'freight', 'train')


def character_owners(manifest):
    """The account keys of the character payloads a manifest carries."""
    owners = set()
    items = json.loads(manifest).get('items', [])
    for item in (items if isinstance(items, list) else []):
        try:
            value = json.loads(item) if isinstance(item, str) else None
        except ValueError:
            value = None
        if isinstance(value, dict) and value.get('kind') == 'character' and account_key_valid(value.get('owner')):
            owners.add(value['owner'])
    return owners


def _scholar_return_records(records, manifest):
    """Check source-world metadata separately from the peer's original payloads."""
    if records is None:
        return None
    if not isinstance(records, dict) or not records or not records.keys() <= character_owners(manifest):
        raise TransferError('scholar return record has no matching traveller')
    for record in records.values():
        if not isinstance(record, dict) or not record or record.keys() - {'life', 'master_life', 'master_label'}:
            raise TransferError('invalid scholar return record')
        for field in ('life', 'master_life'):
            if field in record and not (isinstance(record[field], str) and re.fullmatch('[0-9a-f]{32}', record[field])):
                raise TransferError('invalid scholar life identifier')
        if ('master_life' in record) != ('master_label' in record) or (
                'master_label' in record and not (isinstance(record['master_label'], str) and
                                                  0 < len(record['master_label']) <= 200)):
            raise TransferError('invalid scholar master label')
    return json.dumps(records)


def _require_characters(payloads):
    """Only character, freight or validated train payloads can be journaled, one kind per
    transfer: the world can find and remove those again, but not an arbitrary
    stack of goods."""
    kinds = payload_kinds(json.dumps({'items': payloads})) if payloads else []
    if len(kinds) != 1 or kinds[0] not in FAST_KINDS:
        raise TransferError('only character, freight or train payloads can travel fast')
    _train_payload(payloads)


def _train_payload(payloads):
    kinds = payload_kinds(json.dumps({'items': payloads}))
    if 'train' not in kinds:
        return None
    if kinds != ['train'] or len(payloads) != 1:
        raise TransferError('a train must be one indivisible manifest')
    try:
        return validate_train(payloads[0])
    except ValueError as exc:
        raise TransferError(str(exc)) from exc


def _safehouse_forward(payloads):
    """A depot forward contains one saved shipment, not an orbital cargo hold.
    A homing pigeon's flight is sent the same way: the world takes the bird out
    of its saved list, then asks for the dispatch."""
    if len(payloads) != 1:
        return False
    try:
        payload = json.loads(payloads[0])
    except ValueError:
        return False
    return isinstance(payload, dict) and payload.get('kind') == 'freight' and payload.get('route') in ('safehouse', 'pigeon')


# Stuck report (DESIGN 3.3/4.3): which finding each phase maps to.
STUCK_FINDINGS = {(OUT, REQUESTED): 'T2', (OUT, ESCROWED): 'T1', (OUT, COMMIT_DECIDED): 'T4',
                  (IN, COMMIT_RECEIVED): 'T5'}
ABORT_STALE_MIN_AGE = 15 * 60


def stuck(store, now, older_than):
    """Active transfers that have sat in one phase for at least older_than seconds.

    Read only. Rows: transfer_id, channel ("out:peer"), phase, age_s, peer,
    peer_pending_outbox (envelopes here waiting for that peer), hold_reason,
    finding (T1/T2/T4/T5/T6, or null). A rollback hold reports every active
    transfer as T6, since nothing may move until an operator reviews it.
    """
    hold = store._meta('hold_reason')
    rows = []
    for direction, peer, tid, phase, since in store.db.execute(
            'SELECT a.direction, a.peer, a.transfer_id, a.phase, c.since FROM active a '
            'LEFT JOIN phase_clock c ON c.transfer_id = a.transfer_id ORDER BY a.direction, a.peer'):
        age = max(0, int(now - since)) if since is not None else 0
        if age < older_than:
            continue
        pending = store.db.execute('SELECT COUNT(*) FROM outbox WHERE peer = ?', (peer,)).fetchone()[0]
        finding = 'T6' if hold.startswith('rollback') else STUCK_FINDINGS.get((direction, phase))
        rows.append({'transfer_id': tid, 'channel': '%s:%s' % (direction, peer), 'phase': phase, 'age_s': age,
                     'peer': peer, 'peer_pending_outbox': pending, 'hold_reason': hold, 'finding': finding})
    return rows


def store_transfer_state(db, expected_peer, source, tid, seq):
    """Inspect an open SQLite store handle for an outgoing transfer's state at the destination."""
    try:
        region = db.execute("SELECT value FROM meta WHERE key = 'region'").fetchone()
        if region is None or region[0] != expected_peer:
            return 'unknown'
        fence = db.execute('SELECT settled_seq FROM fence WHERE direction = ? AND peer = ?', (IN, source)).fetchone()
        if fence is None:
            return 'unknown'
        if fence[0] >= seq:
            return 'settled'
        row = db.execute('SELECT phase FROM active WHERE transfer_id = ?', (tid,)).fetchone()
        if row is not None:
            return row[0]
        other = db.execute('SELECT 1 FROM active WHERE direction = ? AND peer = ?', (IN, source)).fetchone()
        return 'unknown' if other else 'absent'
    except sqlite3.Error:
        return 'unknown'


def peer_transfer_state(peer_store, source, peer, tid, seq):
    """What the destination's own store says about an outgoing transfer, read only.

    Returns 'absent' only when the peer's store is the expected region, is
    enrolled for transfers from source, has not settled this sequence and holds
    no active row for tid: the peer has not applied the ESCROW, so it cannot
    have sent PREPARE. Otherwise the peer's phase, 'settled', or 'unknown'
    (no store, wrong region, unreadable): missing evidence is never 'absent'.
    """
    if not peer_store or not os.path.isfile(peer_store):
        return 'unknown'
    try:
        db = sqlite3.connect(Path(peer_store).resolve().as_uri() + '?mode=ro', uri=True)
    except sqlite3.Error:
        return 'unknown'
    try:
        return store_transfer_state(db, peer, source, tid, seq)
    finally:
        db.close()


_VALID_PEER_STATES = frozenset(('absent', 'settled', 'Requested', 'Escrowed', 'Prepared', 'CommitDecided', 'Imported'))


def peer_transfer_state_http(peer_url, token, source, peer, tid, seq, timeout=5):
    """Ask the destination agent over strict loopback HTTP (or rigmesh tunnel) for transfer state.

    Fails closed to 'unknown' on any non-loopback URL, proxy, auth error, region mismatch, or error.
    """
    import urllib.error
    import urllib.parse
    import urllib.request
    if not isinstance(peer_url, str) or not isinstance(token, str) or len(token) < 32:
        return 'unknown'
    try:
        parsed = urllib.parse.urlsplit(peer_url.rstrip('/'))
    except ValueError:
        return 'unknown'
    if (parsed.scheme != 'http' or parsed.hostname != '127.0.0.1'
            or parsed.username or parsed.password or parsed.path not in ('', '/')
            or parsed.query or parsed.fragment):
        return 'unknown'
    try:
        port = parsed.port
    except ValueError:
        return 'unknown'
    if port is None or not 1024 <= port <= 65535:
        return 'unknown'
    body = json.dumps({'source': source, 'transfer_id': tid, 'seq': seq}).encode('utf-8')
    req = urllib.request.Request(
        'http://127.0.0.1:%d/transfer-state' % port,
        data=body,
        headers={'Content-Type': 'application/json', 'X-Transfer-Token': token},
        method='POST',
    )
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(req, timeout=timeout) as resp:
            payload = json.loads(resp.read(65536))
    except (OSError, ValueError, urllib.error.URLError):
        return 'unknown'
    if not isinstance(payload, dict) or payload.get('ok') is not True:
        return 'unknown'
    result = payload.get('result')
    if not isinstance(result, dict) or result.get('region') != peer:
        return 'unknown'
    state = result.get('state')
    return state if isinstance(state, str) and state in _VALID_PEER_STATES else 'unknown'


def abort_stale(store, tid, min_age, now, peer_store=None, peer_url=None, peer_token=None):
    """Guarded abort for T1. Returns {"ok", "aborted", "refused"?}.

    Aborts only an outgoing transfer that is Escrowed (so the peer's PREPARE
    has not been applied here), has been Escrowed for at least min_age
    seconds, whose outbox to the peer still holds only our ESCROW, and whose
    peer store (peer_store, read only) or authenticated loopback peer agent
    (peer_url + peer_token) shows the peer has not taken the ESCROW,
    so it has not sent PREPARE (DESIGN 3.3). Every other case, including missing
    or unreadable peer evidence, is refused; RegionStore.abort re-checks the
    phase in its own transaction, and a PREPARE that crosses the ABORT still
    leaves one copy.
    """
    def refuse(reason):
        return {'ok': True, 'aborted': False, 'refused': reason, 'transfer_id': tid}
    row = store.db.execute('SELECT a.direction, a.peer, a.phase, c.since, a.seq FROM active a '
                           'LEFT JOIN phase_clock c ON c.transfer_id = a.transfer_id WHERE a.transfer_id = ?',
                           (tid,)).fetchone()
    if row is None:
        return refuse('no such active transfer')
    direction, peer, phase, since, seq = row
    if direction != OUT or phase != ESCROWED:
        return refuse('phase %s %s is not an aborted-safe Escrowed outgoing transfer' % (direction, phase))
    if min_age < ABORT_STALE_MIN_AGE:
        return refuse('min-age below %d s' % ABORT_STALE_MIN_AGE)
    if since is None or now - since < min_age:
        return refuse('escrowed for less than %d s' % min_age)
    sent = store.db.execute('SELECT body FROM outbox WHERE direction = ? AND peer = ?', (OUT, peer)).fetchone()
    if sent is None or json.loads(sent[0]).get('step') != 'ESCROW' or json.loads(sent[0]).get('transfer_id') != tid:
        return refuse('outbox does not hold this escrow')
    if peer_store and os.path.isfile(peer_store):
        seen = peer_transfer_state(peer_store, store.region, peer, tid, seq)
    elif peer_url and peer_token:
        seen = peer_transfer_state_http(peer_url, peer_token, store.region, peer, tid, seq)
    else:
        seen = 'unknown'
    if seen != 'absent':
        if seen == 'unknown':
            return refuse('cannot read %s\'s transfer store to confirm it has not prepared' % peer)
        return refuse('%s already holds this transfer (%s): let the relay deliver it' % (peer, seen))
    try:
        store.abort(tid)
    except TransferError as e:
        return refuse(str(e) or type(e).__name__)
    return {'ok': True, 'aborted': True, 'transfer_id': tid}


class RegionStore(TrainLeaseQueue, VehicleLockQueue):
    def __init__(self, path, region_id, group_id):
        self.region = region_id
        self.group = group_id
        self._homes_received_at = None
        # One agent thread owns the store; the HTTP agent serves requests one
        # at a time, so the connection is never used concurrently.
        self.db = sqlite3.connect(path, timeout=15, isolation_level=None, check_same_thread=False)
        try:
            self.db.execute('PRAGMA busy_timeout=15000')
            self.db.execute('PRAGMA journal_mode=WAL')
            self.db.execute('PRAGMA synchronous=FULL')
            self.db.execute('PRAGMA foreign_keys=ON')
            with self._tx():
                self._migrate()
        except Exception:
            # Do not leave the file open (Windows cannot delete open files).
            self.db.close()
            raise

    def close(self):
        self.db.close()

    # -- plumbing -------------------------------------------------------

    def _tx(self):
        store = self

        class Tx:
            def __enter__(self):
                store.db.execute('BEGIN IMMEDIATE')

            def __exit__(self, kind, value, tb):
                store.db.execute('COMMIT' if kind is None else 'ROLLBACK')
                return False
        return Tx()

    def _migrate(self):
        db = self.db
        db.execute('CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)')
        found = dict(db.execute('SELECT key, value FROM meta'))
        if not found:
            for key, value in [('schema', str(SCHEMA_VERSION)), ('region', self.region), ('group', self.group),
                               ('ledger_seq', '0'), ('confirmed_generation', ''), ('hold_reason', '')]:
                db.execute('INSERT INTO meta VALUES (?, ?)', (key, value))
        elif found['schema'] != str(SCHEMA_VERSION) or found['region'] != self.region or found['group'] != self.group:
            raise TransferError('transfer store belongs to another region, group or schema')
        if 'ship_load_epoch' not in found:
            db.execute('INSERT OR IGNORE INTO meta VALUES (?, ?)', ('ship_load_epoch', secrets.token_hex(16)))
        db.execute('''CREATE TABLE IF NOT EXISTS fence(
            direction TEXT NOT NULL, peer TEXT NOT NULL, epoch INTEGER NOT NULL, settled_seq INTEGER NOT NULL,
            PRIMARY KEY(direction, peer))''')
        db.execute('''CREATE TABLE IF NOT EXISTS active(
            direction TEXT NOT NULL, peer TEXT NOT NULL, seq INTEGER NOT NULL, transfer_id TEXT NOT NULL UNIQUE,
            manifest TEXT NOT NULL, phase TEXT NOT NULL, PRIMARY KEY(direction, peer))''')
        db.execute('''CREATE TABLE IF NOT EXISTS escrow(
            transfer_id TEXT NOT NULL, idx INTEGER NOT NULL, payload TEXT NOT NULL,
            PRIMARY KEY(transfer_id, idx))''')
        db.execute('''CREATE TABLE IF NOT EXISTS effect(
            effect_id TEXT PRIMARY KEY, transfer_id TEXT NOT NULL, kind TEXT NOT NULL, state TEXT NOT NULL)''')
        db.execute('CREATE INDEX IF NOT EXISTS transfer_effect_kind ON effect(transfer_id, kind)')
        # One high-water mark per inbound hull, retained through release and
        # reload so a delayed request cannot resurrect an abandoned attempt.
        db.execute('''CREATE TABLE IF NOT EXISTS ship_import_attempt(
            transfer_id TEXT PRIMARY KEY REFERENCES active(transfer_id) ON DELETE CASCADE,
            generation INTEGER NOT NULL, nonce TEXT NOT NULL, manifest_hash TEXT NOT NULL)''')
        # Journaled effects not yet listed by a world save, in the order applied.
        db.execute('''CREATE TABLE IF NOT EXISTS journal(
            seq INTEGER PRIMARY KEY AUTOINCREMENT, effect_id TEXT NOT NULL UNIQUE, kind TEXT NOT NULL,
            payloads TEXT NOT NULL)''')
        db.execute('''CREATE TABLE IF NOT EXISTS scholar_escrow(
            transfer_id TEXT PRIMARY KEY REFERENCES active(transfer_id) ON DELETE CASCADE,
            records TEXT NOT NULL)''')
        if 'return_scholars' not in {row[1] for row in db.execute('PRAGMA table_info(journal)')}:
            db.execute('ALTER TABLE journal ADD COLUMN return_scholars TEXT')
        # The world's id for the request that journaled an effect, and the ids it
        # withdrew because no answer reached it (settle_request).
        if 'request' not in {row[1] for row in db.execute('PRAGMA table_info(journal)')}:
            db.execute('ALTER TABLE journal ADD COLUMN request TEXT')
        db.execute('CREATE TABLE IF NOT EXISTS withdrawn_request(request TEXT PRIMARY KEY, at INTEGER NOT NULL)')
        db.execute('''CREATE TABLE IF NOT EXISTS outbox(
            direction TEXT NOT NULL, peer TEXT NOT NULL, step TEXT NOT NULL, body TEXT NOT NULL,
            PRIMARY KEY(direction, peer))''')
        # Home worlds: this region's copy of the coordinator's account ledger,
        # and the account requests waiting for the coordinator's next pass.
        db.execute('''CREATE TABLE IF NOT EXISTS home(
            ckey TEXT PRIMARY KEY, region TEXT NOT NULL)''')
        db.execute('''CREATE TABLE IF NOT EXISTS account_request(
            id INTEGER PRIMARY KEY AUTOINCREMENT, ckey TEXT NOT NULL, op TEXT NOT NULL, region TEXT NOT NULL)''')
        # The world this store last reconciled (reconcile_load): an expedition slot holds one land after another.
        db.execute("INSERT OR IGNORE INTO meta VALUES ('world', '')")
        db.execute("INSERT OR IGNORE INTO meta VALUES ('homes_epoch', '')")
        # Names this store's request ids, so a replaced store's ids are never
        # mistaken for ones the coordinator already decided.
        db.execute("INSERT OR IGNORE INTO meta VALUES ('store_id', ?)", (secrets.token_hex(8),))
        db.execute("INSERT OR IGNORE INTO meta VALUES ('homes_rev', '0')")
        db.execute("INSERT OR IGNORE INTO meta VALUES ('managed_death_snapshot', '{}')")
        db.execute("INSERT OR IGNORE INTO meta VALUES ('managed_death_save_ack', '')")
        db.execute('''CREATE TABLE IF NOT EXISTS managed_death_decision(
            death TEXT PRIMARY KEY, record TEXT NOT NULL, claim_id TEXT UNIQUE,
            witness TEXT, destination TEXT, new_life TEXT)''')
        db.execute("INSERT OR IGNORE INTO meta VALUES ('managed_returns', '{}')")
        db.execute('''CREATE TABLE IF NOT EXISTS managed_join(
            claim_id TEXT PRIMARY KEY, owner TEXT NOT NULL, new_life TEXT NOT NULL,
            epoch TEXT NOT NULL, generation TEXT NOT NULL, state TEXT NOT NULL)''')
        db.execute("INSERT OR IGNORE INTO meta VALUES ('mainland', '')")
        db.execute("INSERT OR IGNORE INTO meta VALUES ('start_region', '')")
        db.execute("INSERT OR IGNORE INTO meta VALUES ('travelling', '{}')")
        # Land stages: this region's copy of the coordinator's stage list, and
        # admin changes waiting for the coordinator's next pass.
        db.execute("INSERT OR IGNORE INTO meta VALUES ('lands', '{}')")
        # The world's latest population sample, read by the coordinator (land readiness).
        db.execute("INSERT OR IGNORE INTO meta VALUES ('land_sample', '')")
        db.execute('''CREATE TABLE IF NOT EXISTS land_request(
            id INTEGER PRIMARY KEY AUTOINCREMENT, region TEXT NOT NULL, stage TEXT NOT NULL,
            paused INTEGER NOT NULL, admin TEXT NOT NULL)''')
        # The world chart (docs/world-chart.md): this region's copy, and admin
        # chart requests waiting for the coordinator's next pass.
        db.execute("INSERT OR IGNORE INTO meta VALUES ('chart', '{}')")
        db.execute('''CREATE TABLE IF NOT EXISTS chart_request(
            id INTEGER PRIMARY KEY AUTOINCREMENT, op TEXT NOT NULL, x INTEGER NOT NULL, y INTEGER NOT NULL,
            owner TEXT, admin TEXT NOT NULL)''')
        db.execute('''CREATE TABLE IF NOT EXISTS chart_pass_result(
            id INTEGER PRIMARY KEY, actor TEXT NOT NULL, applied INTEGER NOT NULL, at INTEGER NOT NULL)''')
        # A ship's course names its voyage (added for boat expeditions' voyages).
        if 'voyage' not in [row[1] for row in db.execute('PRAGMA table_info(chart_request)')]:
            db.execute('ALTER TABLE chart_request ADD COLUMN voyage TEXT')
        # Island access settings and visitor passes carry their fields as JSON (island_access.dm).
        if 'data' not in [row[1] for row in db.execute('PRAGMA table_info(chart_request)')]:
            db.execute('ALTER TABLE chart_request ADD COLUMN data TEXT')
        db.execute("INSERT OR IGNORE INTO meta VALUES ('train_history', '0')")
        self.init_train_leases()
        self.init_vehicle_locks()
        db.execute('CREATE TABLE IF NOT EXISTS train_home_lock(ckey TEXT PRIMARY KEY)')
        # Colony starts granted to accounts whose home the coordinator moved
        # here for one (colony_charter.dm): ckey -> the colony's parent faction.
        db.execute('CREATE TABLE IF NOT EXISTS colony_grant(ckey TEXT PRIMARY KEY, faction TEXT NOT NULL)')
        # Nations (docs/land-stages.md, "Nations"): the registry as the
        # coordinator last sent it, leaders' requests waiting for its next
        # pass, and outcomes waiting for the world to tell the leader.
        db.execute("INSERT OR IGNORE INTO meta VALUES ('nations', '{}')")
        db.execute('CREATE TABLE IF NOT EXISTS nation_request(id INTEGER PRIMARY KEY AUTOINCREMENT, body TEXT NOT NULL)')
        db.execute('''CREATE TABLE IF NOT EXISTS nation_result(
            id INTEGER PRIMARY KEY, actor TEXT NOT NULL, faction TEXT NOT NULL, text TEXT NOT NULL, at INTEGER NOT NULL)''')
        # Small mines: the coordinator's list of this land's mines, asks waiting
        # for its next pass, and outcomes waiting for the world to tell the asker.
        db.execute("INSERT OR IGNORE INTO meta VALUES ('mines', '{}')")
        # Entrance stores of this land's collapsed mines, as the coordinator sent them, in parts.
        db.execute('''CREATE TABLE IF NOT EXISTS mine_store(
            mine TEXT NOT NULL, generation INTEGER NOT NULL, part INTEGER NOT NULL, parts INTEGER NOT NULL,
            items TEXT NOT NULL, count INTEGER NOT NULL, PRIMARY KEY(mine, part))''')
        db.execute('CREATE TABLE IF NOT EXISTS mine_request(id INTEGER PRIMARY KEY AUTOINCREMENT, body TEXT NOT NULL)')
        db.execute('''CREATE TABLE IF NOT EXISTS mine_result(
            id INTEGER PRIMARY KEY, actor TEXT NOT NULL, op TEXT NOT NULL, mine TEXT, text TEXT, at INTEGER NOT NULL)''')
        db.execute('CREATE TABLE IF NOT EXISTS train_home_wait(ckey TEXT PRIMARY KEY, target TEXT NOT NULL, epoch TEXT NOT NULL)')
        db.execute('CREATE TABLE IF NOT EXISTS train_custody_witness(transfer_id TEXT PRIMARY KEY, epoch TEXT NOT NULL)')
        columns = {r[1] for r in db.execute('PRAGMA table_info(account_request)')}
        if 'death_record' not in columns:
            db.execute('ALTER TABLE account_request ADD COLUMN death_record TEXT')
        for column, sql in (('homes_epoch', "TEXT NOT NULL DEFAULT ''"), ('home_rev', 'INTEGER NOT NULL DEFAULT 0'),
                            ('faction', "TEXT NOT NULL DEFAULT ''")):
            if column not in columns:
                db.execute('ALTER TABLE account_request ADD COLUMN ' + column + ' ' + sql)

        if any(_train_payload(json.loads(m).get('items', [])) for (m,) in db.execute('SELECT manifest FROM active')) or any(
                _train_payload(json.loads(p)) for (p,) in db.execute('SELECT payloads FROM journal')) or db.execute(
                'SELECT 1 FROM train_home_wait LIMIT 1').fetchone():
            self._set_meta('train_history', '1')
        # A durable admission witness; reservations must survive world reloads.
        db.execute('''CREATE TABLE IF NOT EXISTS train_admission(
            transfer_id TEXT PRIMARY KEY, manifest_hash TEXT NOT NULL,
            reservation TEXT NOT NULL)''')
        # Shared player records waiting for the coordinator (records.py).
        player_records.init_region(db)
        # When each active transfer entered its phase, for the stuck report
        # (stuck()). Kept by triggers so no phase change can forget it; rows
        # that predate the table start their clock at the upgrade.
        db.execute('''CREATE TABLE IF NOT EXISTS phase_clock(
            transfer_id TEXT PRIMARY KEY, phase TEXT NOT NULL, since INTEGER NOT NULL)''')
        db.execute('''CREATE TRIGGER IF NOT EXISTS phase_clock_insert AFTER INSERT ON active BEGIN
            INSERT OR REPLACE INTO phase_clock VALUES (new.transfer_id, new.phase, CAST(strftime('%s','now') AS INTEGER));
            END''')
        db.execute('''CREATE TRIGGER IF NOT EXISTS phase_clock_update AFTER UPDATE OF phase ON active
            WHEN new.phase IS NOT old.phase BEGIN
            INSERT OR REPLACE INTO phase_clock VALUES (new.transfer_id, new.phase, CAST(strftime('%s','now') AS INTEGER));
            END''')
        db.execute('''CREATE TRIGGER IF NOT EXISTS phase_clock_delete AFTER DELETE ON active BEGIN
            DELETE FROM phase_clock WHERE transfer_id = old.transfer_id;
            END''')
        db.execute('''INSERT OR IGNORE INTO phase_clock SELECT transfer_id, phase, CAST(strftime('%s','now') AS INTEGER)
            FROM active''')

    def _meta(self, key):
        return self.db.execute('SELECT value FROM meta WHERE key = ?', (key,)).fetchone()[0]

    def _set_meta(self, key, value):
        self.db.execute('UPDATE meta SET value = ? WHERE key = ?', (str(value), key))

    def _require_open(self):
        reason = self._meta('hold_reason')
        if reason:
            raise RegionHeld(reason)

    def _fence(self, direction, peer):
        row = self.db.execute('SELECT epoch, settled_seq FROM fence WHERE direction = ? AND peer = ?',
                              (direction, peer)).fetchone()
        if row is None:
            raise TransferError('peer %r is not enrolled for %s transfers' % (peer, direction))
        return row

    def _active(self, direction, peer):
        return self.db.execute('SELECT seq, transfer_id, manifest, phase FROM active WHERE direction = ? AND peer = ?',
                               (direction, peer)).fetchone()

    def _active_by_id(self, tid):
        return self.db.execute('SELECT direction, peer, seq, manifest, phase FROM active WHERE transfer_id = ?',
                               (tid,)).fetchone()

    def _set_phase(self, tid, phase):
        self.db.execute('UPDATE active SET phase = ? WHERE transfer_id = ?', (phase, tid))

    def _send(self, direction, peer, step, body):
        row = self._active_by_id(body.get('transfer_id'))
        if row:
            payloads = json.loads(row[3]).get('items', [])
            if _train_payload(payloads):
                train = _train_payload(payloads)
                lease = self.db.execute('SELECT token FROM train_lease WHERE journey=?', (train['journey'],)).fetchone()
                body = dict(body, train_manifest=payloads[0])
                if lease:
                    body['train_lease'] = lease[0]
        if direction == OUT and step in ('ESCROW', 'ABORT'):
            lock = self.outbound_vehicle_lock(body.get('transfer_id'))
            if lock:
                body['vehicle_lock'] = lock
        body = dict(body, step=step, group=self.group, sender=self.region, recipient=peer)
        self.db.execute('INSERT OR REPLACE INTO outbox VALUES (?, ?, ?, ?)',
                        (direction, peer, step, json.dumps(body, sort_keys=True)))

    def _settle(self, direction, peer, seq, tid):
        row = self._active_by_id(tid)
        train = _train_payload(json.loads(row[3]).get('items', [])) if row else None
        witness = self.db.execute('SELECT epoch FROM train_custody_witness WHERE transfer_id = ?', (tid,)).fetchone()
        if train and direction == OUT:
            self.db.execute("UPDATE train_lease SET state='settled' WHERE journey=?", (train['journey'],))
        if train and witness and (direction == OUT or row[4] == IMPORTED):
            target = peer if direction == OUT and row[4] == COMMIT_DECIDED else self.region
            for owner in train['accounts']:
                self.db.execute('INSERT OR REPLACE INTO train_home_wait VALUES (?,?,?)', (owner, target, witness[0]))
        if direction == OUT:
            self.db.execute("UPDATE vehicle_lock_outbound SET state='settled' WHERE tid=? AND state='used'", (tid,))
        else:
            self.db.execute('DELETE FROM vehicle_lock_inbound WHERE tid=?', (tid,))
        self.db.execute('UPDATE fence SET settled_seq = ? WHERE direction = ? AND peer = ?', (seq, direction, peer))
        self.db.execute('DELETE FROM outbox WHERE direction = ? AND peer = ?', (direction, peer))
        for table in ('active', 'escrow', 'effect', 'train_admission', 'train_custody_witness'):
            self.db.execute('DELETE FROM %s WHERE transfer_id = ?' % table, (tid,))

    # -- enrollment -----------------------------------------------------

    def enroll(self, peer, direction, epoch=1):
        """Operator step: permit transfers with peer in one direction."""
        if direction not in (OUT, IN):
            raise TransferError('direction must be out or in')
        with self._tx():
            self.db.execute('INSERT OR IGNORE INTO fence VALUES (?, ?, ?, 0)', (direction, peer, epoch))

    def transfer_state(self, source, tid, seq):
        """Read-only view of an incoming transfer from source (for remote abort-stale checks)."""
        return store_transfer_state(self.db, self.region, source, tid, seq)

    # -- world effects (called by DM before it changes the world) --------

    def begin_escrow(self, peer, payloads, fast=False, train_lease=None, return_scholars=None, vehicle_lock_trip=None,
                     request=None):
        """Source: record the tentative removal of items, before DM removes them.

        Returns (transfer_id, effect_id). DM removes the items only after this
        returns, and lists effect_id in the next world save. With fast, the
        removal is journaled and the escrow is sent at once (characters, freight and validated trains only).
        """
        if not payloads or any(type(p) is not str for p in payloads):
            raise TransferError('escrow needs a non-empty list of serialized items')
        train = _train_payload(payloads)
        if train and (train['source'] != self.region or train['destination'] != peer):
            raise TransferError('train route does not match escrow channel')
        safehouse = _safehouse_forward(payloads)
        keyed = wire_lock_identity(payloads)
        if keyed and not vehicle_lock_trip:
            raise TransferError('a keyed vehicle needs a confirmed ignition-lock handoff')
        if vehicle_lock_trip:
            if not keyed:
                raise TransferError('a lock reservation cannot be used by unkeyed cargo')
        if safehouse:
            # The shipment is still recallable at the source if the reply is
            # lost. Wait for the depot to confirm removal, even if an older
            # world still requests the one-step fast path.
            fast = False
        if fast:
            _require_characters(payloads)
        with self._tx():
            self._require_open()
            self._check_request(request)
            epoch, settled = self._fence(OUT, peer)
            if train:
                try:
                    self.require_train_lease(train, train_lease)
                except ValueError as exc:
                    raise TransferError(str(exc)) from exc
                self._set_meta('train_history', '1')
                for (stored,) in self.db.execute('SELECT manifest FROM active'):
                    other = _train_payload(json.loads(stored).get('items', []))
                    if other and (other['id'] == train['id'] or set(other['accounts']) & set(train['accounts'])):
                        raise TransferError('train or passenger already has an active transfer')
                for owner in train['accounts']:
                    home = self.home_of(owner)
                    if home is not None and home != self.region:
                        raise TransferError('passenger belongs to another region')
            active = self._active(OUT, peer)
            if active:
                _, tid, stored, phase = active
                if (safehouse and return_scholars is None and phase == REQUESTED
                        and json.loads(stored)['items'] == payloads):
                    effect_id = tid + ':' + REMOVE
                    effect = self.db.execute('SELECT state FROM effect WHERE effect_id = ?', (effect_id,)).fetchone()
                    if effect == (TENTATIVE,):
                        return tid, effect_id
                raise TransferError('a transfer to %s is already in flight' % peer)
            if self.db.execute('SELECT 1 FROM outbox WHERE direction = ? AND peer = ?', (OUT, peer)).fetchone():
                raise TransferError('the previous transfer to %s is not acknowledged yet' % peer)
            seq = settled + 1
            tid = transfer_id(self.group, self.region, peer, epoch, seq)
            if vehicle_lock_trip:
                self.use_vehicle_lock(vehicle_lock_trip, tid, payloads)
            elif self.db.execute("""SELECT 1 FROM vehicle_lock_outbound WHERE peer=?
                    AND state IN ('pending','ready','cancelled','refused')""", (peer,)).fetchone():
                raise TransferError('a previous vehicle lock reservation has not retired yet')
            manifest = json.dumps({'epoch': epoch, 'seq': seq, 'items': payloads}, sort_keys=True)
            for owner in character_owners(manifest):
                if re.fullmatch(r'(?:@[234])?managed@[a-z0-9]+', owner):
                    custody = self.lobby_account_status(owner)
                    if custody['state'] != 'CLEAR' or custody['home'] != self.region or custody['home_ttl'] <= 0:
                        raise TransferError('managed character custody is not clear in this region')
            if train:
                self.db.execute("UPDATE train_lease SET state='sealed',transfer_id=? WHERE journey=?", (tid, train['journey']))
            self.db.execute('INSERT INTO active VALUES (?, ?, ?, ?, ?, ?)', (OUT, peer, seq, tid, manifest, REQUESTED))
            scholars = _scholar_return_records(return_scholars, manifest)
            if scholars:
                self.db.execute('INSERT INTO scholar_escrow VALUES (?, ?)', (tid, scholars))
            for idx, payload in enumerate(payloads):
                self.db.execute('INSERT INTO escrow VALUES (?, ?, ?)', (tid, idx, payload))
            effect_id = tid + ':' + REMOVE
            self.db.execute('INSERT INTO effect VALUES (?, ?, ?, ?)', (effect_id, tid, REMOVE, TENTATIVE))
            if fast:
                self._journal(effect_id, tid, REMOVE, payloads, request)
            return tid, effect_id

    def dispatch_safehouse_forward(self, effect_id):
        """Journal a pending forward after the sending depot removes the cargo.

        A world save may already have dispatched it. Repeating a notice has
        no effect, and an abandoned notice leaves confirmation to the save.
        """
        with self._tx():
            self._require_open()
            effect = self.db.execute('SELECT transfer_id, kind, state FROM effect WHERE effect_id = ?',
                                     (effect_id,)).fetchone()
            if not effect or effect[1:] != (REMOVE, TENTATIVE):
                return False
            transfer = self._active_by_id(effect[0])
            if not transfer or transfer[0] != OUT or transfer[4] != REQUESTED:
                return False
            payloads = json.loads(transfer[3])['items']
            if not _safehouse_forward(payloads):
                return False
            self._journal(effect_id, effect[0], REMOVE, payloads)
            return True

    def pending_ship_footprint(self, tid):
        """Read one committed inbound ship without issuing credit or reserving a berth."""
        if not isinstance(tid, str) or not re.fullmatch(r'[0-9a-f]{64}', tid):
            raise TransferError('ship preview needs a valid transfer id')
        self._require_open()
        row = self._active_by_id(tid)
        if row is None or row[0] != IN or row[4] != COMMIT_RECEIVED:
            return None
        if self._has_import_effect(tid):
            return None
        geometry = ship_arrival_footprint(json.loads(row[3])['items'], row[1])
        if geometry is not None:
            geometry['manifest_hash'] = hashlib.sha256(row[3].encode('utf-8')).hexdigest()
        return geometry

    def pending_ship_import_attempt(self, tid):
        """Read the next placement generation, but never give away its witness."""
        footprint = self.pending_ship_footprint(tid)
        if footprint is None:
            return None
        last = self.db.execute('SELECT generation FROM ship_import_attempt WHERE transfer_id = ?',
                               (tid,)).fetchone()
        next_attempt = (last[0] + 1) if last else 1
        if next_attempt > 2 ** 31 - 1:
            raise TransferError('ship import attempts exhausted')
        return {'manifest_hash': footprint['manifest_hash'], 'next_attempt': next_attempt,
                'load_epoch': self._meta('ship_load_epoch')}

    def _has_import_effect(self, tid):
        # Ordinary imports and ship claims must share this guard even though
        # ship claims use a fresh save-effect id for every placement attempt.
        return self.db.execute('SELECT 1 FROM effect WHERE transfer_id = ? AND kind = ?',
                               (tid, CREDIT)).fetchone() is not None

    @staticmethod
    def _check_ship_import_witness(tid, manifest_hash, attempt, nonce):
        if (not isinstance(tid, str) or not re.fullmatch(r'[0-9a-f]{64}', tid)
                or not isinstance(manifest_hash, str) or not re.fullmatch(r'[0-9a-f]{64}', manifest_hash)
                or type(attempt) is not int or not 1 <= attempt <= 2 ** 31 - 1
                or not isinstance(nonce, str) or not re.fullmatch(r'[0-9a-f]{32}', nonce)):
            raise TransferError('invalid ship import witness')

    @staticmethod
    def _ship_import_effect_id(tid, manifest_hash, attempt, nonce):
        # World save captures reject effect IDs over 96 characters.
        witness = f'{tid}:{manifest_hash}:{attempt}:{nonce}'
        return 'ship-credit:' + hashlib.sha256(witness.encode('ascii')).hexdigest()

    def claim_ship_import(self, tid, manifest_hash, attempt, nonce, load_epoch):
        """Reserve one exact ship manifest without granting credit or issuing a receipt.

        The trusted world must serialize placement within an attempt. Repeating
        the same witness only retries a lost reply; it is not a second grant.
        The world may list the claim's effect only after placing the whole group.
        """
        self._check_ship_import_witness(tid, manifest_hash, attempt, nonce)
        with self._tx():
            self._require_open()
            if not isinstance(load_epoch, str) or load_epoch != self._meta('ship_load_epoch'):
                raise TransferError('ship import attempt predates current world load')
            row = self._active_by_id(tid)
            if row is None or row[0] != IN or row[4] != COMMIT_RECEIVED:
                raise TransferError('ship transfer is not ready to import')
            if hashlib.sha256(row[3].encode('utf-8')).hexdigest() != manifest_hash:
                raise TransferError('ship manifest changed')
            payloads = json.loads(row[3])['items']
            try:
                if ship_arrival_footprint(payloads, row[1]) is None:
                    raise TransferError('transfer is not a ship')
            except ValueError as exc:
                raise TransferError('invalid ship footprint') from exc
            effect_id = self._ship_import_effect_id(tid, manifest_hash, attempt, nonce)
            last = self.db.execute('SELECT generation, nonce, manifest_hash FROM ship_import_attempt '
                                   'WHERE transfer_id = ?', (tid,)).fetchone()
            if last == (attempt, nonce, manifest_hash):
                recorded = self.db.execute('SELECT state FROM effect WHERE effect_id = ?', (effect_id,)).fetchone()
                if recorded == (TENTATIVE,):
                    return effect_id, payloads
                raise TransferError('ship import attempt is no longer active')
            if attempt != (last[0] + 1 if last else 1) or self._has_import_effect(tid):
                raise TransferError('ship import attempt is stale or another import is active')
            self.db.execute('INSERT OR REPLACE INTO ship_import_attempt VALUES (?, ?, ?, ?)',
                            (tid, attempt, nonce, manifest_hash))
            self.db.execute('INSERT INTO effect VALUES (?, ?, ?, ?)', (effect_id, tid, CREDIT, TENTATIVE))
            return effect_id, payloads

    def release_ship_import(self, tid, manifest_hash, attempt, nonce):
        """Let the exact trusted attempt give up before applying anything in-world.

        This is not rollback. Once any object is applied, the world must commit
        the group or restore an earlier saved world and use load reconciliation.
        """
        self._check_ship_import_witness(tid, manifest_hash, attempt, nonce)
        with self._tx():
            self._require_open()
            row = self._active_by_id(tid)
            if row is None or row[0] != IN or row[4] != COMMIT_RECEIVED:
                return False
            last = self.db.execute('SELECT generation, nonce, manifest_hash FROM ship_import_attempt '
                                   'WHERE transfer_id = ?', (tid,)).fetchone()
            if last != (attempt, nonce, manifest_hash):
                return False
            effect_id = self._ship_import_effect_id(tid, manifest_hash, attempt, nonce)
            return self.db.execute('DELETE FROM effect WHERE effect_id=? AND state=?',
                                   (effect_id, TENTATIVE)).rowcount == 1

    def begin_import(self, tid, fast=False, request=None):
        """Destination: record the tentative credit, before DM creates the items.

        Returns (effect_id, payloads). With fast, the credit is journaled and the
        receipt is sent at once (characters, freight and validated trains only).
        """
        with self._tx():
            self._require_open()
            self._check_request(request)
            row = self._active_by_id(tid)
            if row is None or row[0] != IN or row[4] not in (COMMIT_RECEIVED, IMPORTED):
                raise TransferError('transfer is not ready to import')
            effect_id = tid + ':' + CREDIT
            if self.db.execute('SELECT 1 FROM ship_import_attempt WHERE transfer_id = ?', (tid,)).fetchone():
                raise TransferError('ship import must retry using its placement claim')
            payloads = json.loads(row[3])['items']
            keyed = wire_lock_identity(payloads)
            if keyed and not self.committed_vehicle_lock(tid):
                raise TransferError('the committed vehicle ignition lock is not available')
            existing = self.db.execute('SELECT state FROM effect WHERE effect_id = ?', (effect_id,)).fetchone()
            if existing:
                # A lost reply may only recover the identical uncredited keyed
                # import. DM checks its applied-effect list before rebuilding it.
                if keyed and ((row[4] == COMMIT_RECEIVED and existing == (TENTATIVE,))
                              or (row[4] == IMPORTED and existing == (JOURNALED,))):
                    return effect_id, payloads
                raise TransferError('import is already applied and waiting for a world save')
            if row[4] != COMMIT_RECEIVED:
                raise TransferError('transfer is not ready to import')
            if fast:
                _require_characters(payloads)
            self.db.execute('INSERT INTO effect VALUES (?, ?, ?, ?)', (effect_id, tid, CREDIT, TENTATIVE))
            if fast:
                self._journal(effect_id, tid, CREDIT, payloads, request)
            return effect_id, payloads

    def begin_return(self, tid, fast=False):
        result = self.return_effect(tid, fast)
        return result['effect_id'], result['payloads']

    def return_effect(self, tid, fast=False, request=None):
        """Return the original payloads and any home-region-only state in one transaction."""
        with self._tx():
            self._require_open()
            self._check_request(request)
            row = self._active_by_id(tid)
            if row is None or row[0] != OUT or row[4] != RETURNING:
                raise TransferError('transfer is not ready to return')
            effect_id = tid + ':' + RETURN
            if self.db.execute('SELECT 1 FROM effect WHERE effect_id = ?', (effect_id,)).fetchone():
                raise TransferError('return is already applied and waiting for a world save')
            payloads = [p for (p,) in self.db.execute('SELECT payload FROM escrow WHERE transfer_id = ? ORDER BY idx',
                                                      (tid,))]
            if fast:
                _require_characters(payloads)
            self.db.execute('INSERT INTO effect VALUES (?, ?, ?, ?)', (effect_id, tid, RETURN, TENTATIVE))
            result = {'effect_id': effect_id, 'payloads': payloads}
            row = self.db.execute('SELECT records FROM scholar_escrow WHERE transfer_id = ?', (tid,)).fetchone()
            if row:
                result['return_scholars'] = json.loads(row[0])
            if fast:
                self._journal(effect_id, tid, RETURN, payloads, request)
                if row:
                    self.db.execute('UPDATE journal SET return_scholars=? WHERE effect_id=?', (row[0], effect_id))
            return result

    def abort(self, tid):
        """Source: give up before the commit decision."""
        with self._tx():
            self._require_open()
            row = self._active_by_id(tid)
            if row is None or row[0] != OUT or row[4] not in (REQUESTED, ESCROWED):
                raise TransferError('only an uncommitted outgoing transfer can be aborted')
            if row[4] == REQUESTED:
                raise TransferError('wait for the world save that confirms the escrow before aborting')
            self._set_phase(tid, ABORT_DECIDED)
            self._send(OUT, row[1], 'ABORT', {'transfer_id': tid, 'seq': row[2]})

    # -- world save and load ----------------------------------------------

    def ledger_seq(self):
        return int(self._meta('ledger_seq'))

    def report_save(self, generation, effect_ids, ledger_seq):
        """After save_complete.txt: confirm the effects that save contains.

        Returns the new ledger sequence for DM to cache.
        """
        with self._tx():
            current = self.ledger_seq()
            if self._meta('hold_reason'):
                raise RegionHeld(self._meta('hold_reason'))
            if generation == self._meta('confirmed_generation'):
                return current
            if ledger_seq > current:
                raise TransferError('save report is ahead of the store (save ledger %s, store ledger %s)'
                                    % (ledger_seq, current))
            # A running world may report with an older base when an earlier
            # report's reply was lost; its effect list then repeats confirmed
            # effects, which _confirm skips.
            self._confirm(effect_ids)
            self._settle_managed_joins(generation, effect_ids)
            self._set_meta('ledger_seq', current + 1)
            self._set_meta('confirmed_generation', generation)
            # Older effect captures still reconcile, but cannot establish a
            # new source observation after a more recent acknowledgment.
            self._set_meta('managed_death_save_ack', str(current + 1) if ledger_seq == current else '')
            return current + 1

    def publish_saved_managed_deaths(self, generation, ledger_seq, witness):
        """Publish once against the exact ordinary save acknowledgment."""
        with self._tx():
            self._require_open()
            if (type(ledger_seq) is not int or ledger_seq != self.ledger_seq()
                    or generation != self._meta('confirmed_generation')
                    or str(ledger_seq) != self._meta('managed_death_save_ack')):
                return False
            self._record_managed_death_snapshot(generation, ledger_seq, witness)
            return self._current_managed_death_snapshot() is not None

    def reconcile_load(self, generation, effect_ids, ledger_seq, fresh=False, world=None, managed_source_deaths=None):
        """At world load: confirm what the loaded save lists, void the rest.

        Returns the ledger sequence DM must cache. Puts the region on hold when
        the loaded save is older than what the store already confirmed.
        Journaled effects the save does not list are kept; replay() returns them.

        With fresh, the world never saves and starts from a new map every time
        (a resetting raid world): it lists nothing and adopts the store's ledger
        instead of being held for a rollback. Journaled arrivals still replay.

        world names the world that loaded (an expedition slot's land and when it
        was placed there, expedition_slots.py). A slot holds one land after
        another, each with its own save history, so a world other than the last
        one reconciled is adopted at the store's ledger: its save is neither
        ahead of nor behind a store that only knew the land before it. The same
        world loading an older save is still held.
        """
        with self._tx():
            current = self.ledger_seq()
            if self._meta('hold_reason'):
                raise RegionHeld(self._meta('hold_reason'))
            self._set_meta('managed_death_save_ack', '')
            if isinstance(world, str) and world and world != self._meta('world'):
                self._set_meta('world', world)
                ledger_seq = current
            if fresh:
                effect_ids, ledger_seq = [], current
            if generation == self._meta('confirmed_generation'):
                pass
            elif ledger_seq == current:
                self._confirm(effect_ids)
                self._settle_managed_joins(generation, effect_ids)
                current += 1
                self._set_meta('ledger_seq', current)
                self._set_meta('confirmed_generation', generation)
            else:
                self._set_meta('hold_reason', 'rollback: loaded save ledger %s, store ledger %s' % (ledger_seq, current))
                return None
            self.cancel_abandoned_vehicle_locks()
            # Reject queued placement requests prepared against the world
            # we just replaced, even when reloading the same save generation.
            self._set_meta('ship_load_epoch', secrets.token_hex(16))
            listed = set(effect_ids)
            for effect_id in listed:
                self.db.execute('DELETE FROM journal WHERE effect_id = ?', (effect_id,))
            for effect_id, tid, kind in list(self.db.execute(
                    'SELECT effect_id, transfer_id, kind FROM effect WHERE state = ?', (TENTATIVE,))):
                if effect_id in listed:
                    continue
                self._void(effect_id, tid, kind)
            # An older load may still be accepted for existing transfer
            # reconciliation. It cannot publish a new observation.
            if fresh or world is not None:
                self._set_meta('managed_death_snapshot', json.dumps({'generation': generation}))
            elif type(ledger_seq) is int and ledger_seq in (current, current - 1):
                self._record_managed_death_snapshot(generation, current, managed_source_deaths)
            return current

    def _record_managed_death_snapshot(self, generation, seq, witness):
        snapshot = json.loads(self._meta('managed_death_snapshot'))
        if snapshot.get('generation') == generation:
            return  # repeat loads cannot replace or revive a superseded observation
        snapshot = {'generation': generation}
        records = witness.get('records') if type(witness) is dict else None
        epoch, rev = self._meta('homes_epoch'), int(self._meta('homes_rev'))
        if (isinstance(generation, str) and _MANAGED_DEATH_GENERATION.fullmatch(generation)
                and type(witness) is dict and set(witness) == {'epoch', 'rev', 'records'}
                and epoch and witness['epoch'] == epoch and type(witness['rev']) is int and witness['rev'] == rev
                and isinstance(records, list) and 0 < len(records) <= 64
                and all(self._valid_managed_death(r) for r in records)
                and len({r['owner'] for r in records}) == len(records)
                and not self.db.execute('SELECT 1 FROM journal LIMIT 1').fetchone()):
            observed = [r for r in records if not self._managed_death_decision(r['death'])
                        and self._managed_death_custody_clear(r['owner'])]
            if observed:
                snapshot.update(seq=seq, epoch=epoch, rev=rev, records=observed)
        self._set_meta('managed_death_snapshot', json.dumps(snapshot))

    def _valid_managed_death(self, record):
        return valid_death_record(record, self.group, self.region)

    def _managed_death_custody_clear(self, owner):
        status = self.lobby_account_status(owner)
        home = status['home']
        return home and home == self.start_region() and home != self.region and status['state'] == 'CLEAR' and status['home_ttl'] > 0

    def _current_managed_death_snapshot(self):
        snapshot = json.loads(self._meta('managed_death_snapshot'))
        if (not snapshot.get('records') or self._meta('hold_reason')
                or snapshot['generation'] != self._meta('confirmed_generation') or snapshot['seq'] != self.ledger_seq()
                or snapshot['epoch'] != self._meta('homes_epoch') or snapshot['rev'] != int(self._meta('homes_rev'))):
            return None
        snapshot['records'] = [r for r in snapshot['records'] if not self._managed_death_decision(r['death'])
                               and self._managed_death_custody_clear(r['owner'])]
        return snapshot if snapshot['records'] else None

    def _managed_death_decision(self, death):
        return self.db.execute(
            'SELECT record, claim_id, witness, destination, new_life FROM managed_death_decision WHERE death = ?',
            (death,)).fetchone()

    def allow_managed_revival(self, record):
        """Record the world's revival decision before it changes the corpse."""
        if not self._valid_managed_death(record):
            raise TransferError('invalid managed death record')
        with self._tx():
            self._require_open()
            existing = self._managed_death_decision(record['death'])
            packed = json.dumps(record, sort_keys=True)
            if existing:
                return {'allowed': existing[0] == packed and existing[1] is None}
            # Record even a revival before the next /load. A crash can restore
            # the saved corpse and offer the same death observation later.
            self.db.execute('INSERT INTO managed_death_decision(death, record) VALUES (?, ?)',
                            (record['death'], packed))
            return {'allowed': True}

    def reserve_managed_death(self, record, witness, claim_id):
        """Reserve one source death and pin its successor identity for a retry.

        The receipt only fences the source. Destination admission still needs
        a coordinator decision and a save-backed receipt of its own.
        """
        if (not self._valid_managed_death(record) or not isinstance(claim_id, str)
                or not _MANAGED_DEATH_ID.fullmatch(claim_id) or type(witness) is not dict
                or set(witness) != {'generation', 'seq', 'epoch', 'rev'}
                or not isinstance(witness['generation'], str) or not _MANAGED_DEATH_GENERATION.fullmatch(witness['generation'])
                or not isinstance(witness['epoch'], str) or not witness['epoch']
                or not all(type(witness[key]) is int and witness[key] >= 0 for key in ('seq', 'rev'))):
            raise TransferError('invalid managed death claim')
        packed = json.dumps(record, sort_keys=True)
        view = json.dumps(witness, sort_keys=True)
        with self._tx():
            self._require_open()
            existing = self._managed_death_decision(record['death'])
            if existing:
                if existing[:3] != (packed, claim_id, view):
                    return None
                destination, new_life = existing[3:]
            else:
                snapshot = self._current_managed_death_snapshot()
                now = divmod(time.time_ns() // 100_000_000 - _WORLD_CALENDAR_ORIGIN * 10, 864000)
                if (not snapshot or any(snapshot[key] != value for key, value in witness.items())
                        or record not in snapshot['records'] or now < tuple(record['deadline'])
                        or self.db.execute('SELECT 1 FROM managed_death_decision WHERE claim_id = ?',
                                           (claim_id,)).fetchone()):
                    return None
                destination, new_life = self.start_region(), secrets.token_hex(16)
                self.db.execute(
                    'INSERT INTO managed_death_decision VALUES (?, ?, ?, ?, ?, ?)',
                    (record['death'], packed, claim_id, view, destination, new_life))
            return {'claim_id': claim_id, 'destination': destination, 'new_life': new_life}

    def managed_reservation(self, owner, request):
        if type(request) is not dict or type(request.get('record')) is not dict or request['record'].get('owner') != owner:
            raise TransferError('managed reservation does not match its owner')
        record, witness = request['record'], request.get('witness')
        receipt = self.reserve_managed_death(record, witness, request.get('claim_id'))
        if receipt:
            return receipt
        decision = self._managed_death_decision(record['death'])
        if decision:
            if decision[1] is None and json.loads(decision[0]) == record:
                return {'revived': True}
            return {}
        if (witness['generation'] != self._meta('confirmed_generation') or witness['seq'] != self.ledger_seq()
                or witness['epoch'] != self._meta('homes_epoch') or witness['rev'] < int(self._meta('homes_rev'))):
            return {'expired': True}
        return {}

    def _apply_managed_returns(self, offers, epoch, rev):
        if type(offers) is not list or len(offers) > 1024:
            raise TransferError('invalid managed return offers')
        current = {}
        for offer in offers:
            if (type(offer) is not dict or set(offer) != {'owner', 'source', 'destination', 'group', 'epoch',
                    'home_rev', 'store', 'death', 'old_life', 'claim_id', 'new_life'}
                    or not isinstance(offer['owner'], str) or not _MANAGED_DEATH_OWNER.fullmatch(offer['owner'])
                    or offer['owner'] in current or offer['group'] != self.group or offer['epoch'] != epoch
                    or offer['store'] != self._meta('store_id') or offer['destination'] != self.region
                    or self.region != self.start_region() or self.home_of(offer['owner']) != self.region
                    or not land_id_valid(offer['source']) or offer['source'] == self.region
                    or type(offer['home_rev']) is not int or not 0 < offer['home_rev'] <= rev
                    or not death_id(offer['old_life']) or not death_id(offer['death'])
                    or (offer['claim_id'] is not None or offer['new_life'] is not None)
                    and (not death_id(offer['claim_id']) or not death_id(offer['new_life'])
                         or offer['new_life'] == offer['old_life'])):
                raise TransferError('invalid managed return offer')
            current[offer['owner']] = offer
        self._set_meta('managed_returns', json.dumps(current, sort_keys=True))

    def _begin_managed_join(self, owner, claim):
        with self._tx():
            status = self.lobby_account_status(owner)
            offer = status.get('managed_return')
            if not death_id(claim) or not offer or offer['claim_id'] != claim:
                return {}
            generation = self._meta('confirmed_generation')
            if not generation:
                return {}
            row = self.db.execute(
                'SELECT owner,new_life,epoch,generation,state FROM managed_join WHERE claim_id=?', (claim,)).fetchone()
            expected = (owner, offer['new_life'], status['epoch'], generation, 'started')
            if row and row != expected:
                return {}
            if not row:
                self.db.execute('INSERT INTO managed_join VALUES (?,?,?,?,?,?)', (claim, *expected))
            return {'claim_id': claim, 'new_life': offer['new_life']}

    def _settle_managed_joins(self, generation, effect_ids):
        if not _MANAGED_DEATH_GENERATION.fullmatch(generation):
            return
        effects = set(effect_ids)
        for claim, owner, life in self.db.execute(
                "SELECT claim_id,owner,new_life FROM managed_join WHERE state<>'saved' AND generation<>?",
                (generation,)).fetchall():
            state = 'saved' if managed_join_effect(owner, life, claim) in effects else 'blocked'
            self.db.execute('UPDATE managed_join SET state=? WHERE claim_id=?', (state, claim))

    def replay(self):
        """Journaled effects no world save has listed yet, oldest first.

        After a load, the world applies these again (they happened after the
        save it loaded) and lists them in its next save.
        """
        return [self._journal_entry(row) for row in self.db.execute(
            'SELECT effect_id, kind, payloads, return_scholars FROM journal ORDER BY seq')]

    @staticmethod
    def _journal_entry(row):
        effect, kind, payloads, scholars = row
        entry = {'effect_id': effect, 'kind': kind, 'payloads': json.loads(payloads)}
        if scholars:
            entry['return_scholars'] = json.loads(scholars)
        return entry

    def _check_request(self, request):
        """Refuse a malformed request id, or one the world gave up on."""
        if request is None:
            return
        if not isinstance(request, str) or not re.fullmatch(r'[0-9a-f]{32}', request):
            raise TransferError('invalid request id')
        if self.db.execute('SELECT 1 FROM withdrawn_request WHERE request = ?', (request,)).fetchone():
            raise TransferError('the world withdrew this request')

    def settle_request(self, request):
        """Say for good what became of a request whose answer the world never got.

        Returns the effect it journaled, for the world to apply, or None when it
        journaled nothing. The id is then withdrawn, so the same request is
        refused if it is still on its way and arrives after this answer.
        """
        if not isinstance(request, str) or not re.fullmatch(r'[0-9a-f]{32}', request):
            raise TransferError('invalid request id')
        with self._tx():
            row = self.db.execute('SELECT effect_id, kind, payloads, return_scholars FROM journal WHERE request = ?',
                                  (request,)).fetchone()
            if row:
                return self._journal_entry(row)
            now = int(time.time())
            self.db.execute('DELETE FROM withdrawn_request WHERE at < ?', (now - WITHDRAWN_KEEP_SECONDS,))
            self.db.execute('INSERT OR IGNORE INTO withdrawn_request VALUES (?, ?)', (request, now))
            return None

    def pending_freight_credit(self, applied):
        """Read one freight credit whose reply the running world may have missed."""
        known = set(applied)
        for effect, payloads in self.db.execute(
                'SELECT effect_id, payloads FROM journal WHERE kind = ? ORDER BY seq', (CREDIT,)):
            if effect in known:
                continue
            items = json.loads(payloads)
            if payload_kinds(json.dumps({'items': items})) == ['freight']:
                return {'effect_id': effect, 'kind': CREDIT, 'payloads': items}
        return None

    def _journal(self, effect_id, tid, kind, payloads, request=None):
        self.db.execute('INSERT INTO journal(effect_id, kind, payloads, request) VALUES (?, ?, ?, ?)',
                        (effect_id, kind, json.dumps(payloads), request))
        self._step_for(tid, kind)
        self.db.execute('UPDATE effect SET state = ? WHERE effect_id = ?', (JOURNALED, effect_id))

    def _confirm(self, effect_ids):
        for effect_id in effect_ids:
            # A save that lists a journaled effect makes the journal entry redundant.
            self.db.execute('DELETE FROM journal WHERE effect_id = ?', (effect_id,))
            row = self.db.execute('SELECT transfer_id, kind, state FROM effect WHERE effect_id = ?',
                                  (effect_id,)).fetchone()
            if row is None or row[2] == CONFIRMED:
                # Already settled, or confirmed by an earlier report of the same save.
                continue
            self.db.execute('UPDATE effect SET state = ? WHERE effect_id = ?', (CONFIRMED, effect_id))
            if row[2] == JOURNALED:
                continue  # its protocol step was taken when it was journaled
            if row[1] == CREDIT and effect_id.startswith('ship-credit:'):
                manifest = self._active_by_id(row[0])[3]
                # Queue the directory update in the same save transaction.
                # A crash after saving the ship cannot strand its crew in transit.
                for owner in sorted(character_owners(manifest)):
                    self._enqueue_account_request(owner, 'arrive', self.region)
            self._step_for(row[0], row[1])

    def _step_for(self, tid, kind):
        """The protocol step that follows a confirmed effect."""
        direction, peer, seq, manifest, phase = self._active_by_id(tid)
        if kind == REMOVE:
            self._set_phase(tid, ESCROWED)
            self._send(OUT, peer, 'ESCROW', {'transfer_id': tid, 'seq': seq, 'manifest': json.loads(manifest)})
        elif kind == CREDIT:
            self._set_phase(tid, IMPORTED)
            self._send(IN, peer, 'IMPORTED', {'transfer_id': tid, 'seq': seq})
        elif kind == RETURN:
            self._settle(OUT, peer, seq, tid)
            self._send(OUT, peer, 'FINALIZE', {'transfer_id': tid, 'seq': seq, 'outcome': 'returned'})

    def _void(self, effect_id, tid, kind):
        self.db.execute('DELETE FROM effect WHERE effect_id = ?', (effect_id,))
        if kind == REMOVE:
            # Notify the coordinator before reusing the channel sequence.
            self.db.execute("UPDATE vehicle_lock_outbound SET state='cancelled' WHERE tid=? AND state='used'", (tid,))
            # The reloaded world still holds the items and no envelope left the
            # region, so the transfer never happened; its sequence is reused.
            self.db.execute('DELETE FROM escrow WHERE transfer_id = ?', (tid,))
            self.db.execute('DELETE FROM active WHERE transfer_id = ?', (tid,))
        # A voided credit or return leaves the phase as it was, so DM redoes it.

    # -- messages ---------------------------------------------------------

    def outbox(self):
        """Envelopes waiting for delivery (resent until superseded or acknowledged)."""
        return [json.loads(body) for (body,) in self.db.execute('SELECT body FROM outbox ORDER BY direction, peer')]

    def receive(self, envelope):
        """Apply one envelope from a peer. Duplicates and stale steps are harmless.

        Returns a direct ACK envelope or None. ACKs are never stored: a lost ACK
        is regenerated when the peer resends.
        """
        step, peer, tid, seq = envelope['step'], envelope['sender'], envelope['transfer_id'], envelope['seq']
        if envelope.get('group') != self.group or envelope.get('recipient') != self.region:
            raise TransferError('envelope is for another group or region')
        with self._tx():
            self._require_open()
            row = self._active_by_id(tid)
            if 'train_manifest' in envelope:
                actual = envelope.get('manifest', {}).get('items', []) if step == 'ESCROW' else (
                    json.loads(row[3]).get('items', []) if row else None)
                if actual is not None and actual != [envelope['train_manifest']]:
                    raise TransferError('train envelope marker changed')
            items = [envelope['train_manifest']] if 'train_manifest' in envelope else envelope.get('manifest', {}).get('items', []) if step == 'ESCROW' else (
                json.loads(row[3]).get('items', []) if row else [])
            if _train_payload(items):
                epoch = envelope.get('train_custody_epoch')
                if not isinstance(epoch, str) or not epoch:
                    raise TransferError('train needs coordinator custody witness')
                prior = self.db.execute('SELECT epoch FROM train_custody_witness WHERE transfer_id = ?', (tid,)).fetchone()
                if prior and prior[0] != epoch:
                    raise TransferError('train coordinator epoch changed; recovery required')
                self.db.execute('INSERT OR IGNORE INTO train_custody_witness VALUES (?,?)', (tid, epoch))
            if step in ('ESCROW', 'COMMIT', 'ABORT'):
                staged_lock = envelope.get('vehicle_lock')
                epoch, settled = self._fence(IN, peer)
                if seq > settled and (staged_lock or wire_lock_identity(items)):
                    # Store the witness and phase transition in the same transaction.
                    self.receive_vehicle_lock(staged_lock, tid, peer, step, items if items else None)
            if step in ('ESCROW', 'COMMIT', 'ABORT', 'FINALIZE'):
                return self._receive_as_destination(step, peer, tid, seq, envelope)
            elif step in ('PREPARE', 'IMPORTED', 'TOMBSTONE', 'ACK'):
                return self._receive_as_source(step, peer, tid, seq)
            else:
                raise TransferError('unknown step %r' % step)

    def _receive_as_destination(self, step, peer, tid, seq, envelope):
        epoch, settled = self._fence(IN, peer)
        if seq <= settled:
            # Settled already: answer without looking anything up.
            return self._ack(peer, tid, seq)
        active = self._active(IN, peer)
        if active is None:
            if step not in ('ESCROW', 'ABORT') or seq != settled + 1:
                raise TransferError('unexpected %s for sequence %s' % (step, seq))
            if tid != transfer_id(self.group, peer, self.region, epoch, seq):
                raise TransferError('transfer id does not match the channel')
            if step == 'ABORT':
                # The escrow never arrived: refuse it for good before the source
                # may return its items.
                self.db.execute('INSERT INTO active VALUES (?, ?, ?, ?, ?, ?)',
                                (IN, peer, seq, tid, '{}', DESTINATION_ABORTED))
                self._send(IN, peer, 'TOMBSTONE', {'transfer_id': tid, 'seq': seq})
                return None
            manifest = envelope['manifest']
            if not isinstance(manifest, dict) or manifest.get('epoch') != epoch or manifest.get('seq') != seq:
                raise TransferError('manifest does not match the channel')
            items = manifest.get('items')
            # Same rule as begin_escrow: a peer may not store a manifest that
            # status() or the world cannot read.
            if not isinstance(items, list) or not items or any(type(p) is not str for p in items):
                raise TransferError('manifest needs a non-empty list of serialized items')
            train = _train_payload(items)
            if train and (train['source'] != peer or train['destination'] != self.region):
                raise TransferError('train route does not match incoming channel')
            if train:
                self._set_meta('train_history', '1')
                for (stored,) in self.db.execute('SELECT manifest FROM active'):
                    other = _train_payload(json.loads(stored).get('items', []))
                    if other and (other['id'] == train['id'] or set(other['accounts']) & set(train['accounts'])):
                        raise TransferError('train or passenger already has an active transfer')
            self.db.execute('INSERT INTO active VALUES (?, ?, ?, ?, ?, ?)',
                            (IN, peer, seq, tid, json.dumps(manifest, sort_keys=True),
                             TRAIN_ADMISSION if payload_kinds(json.dumps(manifest)) == ['train'] else PREPARED))
            if payload_kinds(json.dumps(manifest)) != ['train']:
                self._send(IN, peer, 'PREPARE', {'transfer_id': tid, 'seq': seq})
            return
        a_seq, a_tid, _, phase = active
        if a_tid != tid:
            raise TransferError('another transfer is active on this channel')
        if step == 'COMMIT' and phase == PREPARED:
            self._set_phase(tid, COMMIT_RECEIVED)
            self.db.execute('DELETE FROM outbox WHERE direction = ? AND peer = ?', (IN, peer))
        elif step == 'ABORT' and phase in (PREPARED, TRAIN_ADMISSION):
            self._set_phase(tid, DESTINATION_ABORTED)
            self._send(IN, peer, 'TOMBSTONE', {'transfer_id': tid, 'seq': seq})
        elif step == 'FINALIZE' and phase in (IMPORTED, DESTINATION_ABORTED):
            expected = 'imported' if phase == IMPORTED else 'returned'
            if envelope.get('outcome') != expected:
                raise TransferError('finalize outcome does not match the destination phase')
            self._settle(IN, peer, seq, tid)
            return self._ack(peer, tid, seq)
        elif step == 'ABORT' and phase in (COMMIT_RECEIVED, IMPORTED):
            raise TransferError('abort after commit is refused')
        # Anything else is a retransmission of a step already applied.

    def _ack(self, peer, tid, seq):
        return {'step': 'ACK', 'group': self.group, 'sender': self.region, 'recipient': peer,
                'transfer_id': tid, 'seq': seq}

    def _receive_as_source(self, step, peer, tid, seq):
        epoch, settled = self._fence(OUT, peer)
        if step == 'ACK':
            row = self.db.execute('SELECT body FROM outbox WHERE direction = ? AND peer = ?', (OUT, peer)).fetchone()
            if row and json.loads(row[0])['step'] == 'FINALIZE' and json.loads(row[0])['seq'] == seq and seq <= settled:
                self.db.execute('DELETE FROM outbox WHERE direction = ? AND peer = ?', (OUT, peer))
            return
        if seq <= settled:
            return
        active = self._active(OUT, peer)
        if active is None or active[1] != tid:
            raise TransferError('no matching outgoing transfer')
        phase = active[3]
        if step == 'PREPARE' and phase == ESCROWED:
            self._set_phase(tid, COMMIT_DECIDED)
            self._send(OUT, peer, 'COMMIT', {'transfer_id': tid, 'seq': seq})
        elif step == 'IMPORTED' and phase == COMMIT_DECIDED:
            # Retire the escrow for good and settle the channel.
            self._settle(OUT, peer, seq, tid)
            self._send(OUT, peer, 'FINALIZE', {'transfer_id': tid, 'seq': seq, 'outcome': 'imported'})
        elif step == 'TOMBSTONE' and phase == ABORT_DECIDED:
            self._set_phase(tid, RETURNING)
            self.db.execute('DELETE FROM outbox WHERE direction = ? AND peer = ?', (OUT, peer))
        elif step == 'PREPARE' and phase == ABORT_DECIDED:
            pass  # crossed with our ABORT; the ABORT in the outbox answers it
        elif step == 'IMPORTED' and phase != COMMIT_DECIDED:
            raise TransferError('import evidence without a commit decision')

    def lookup_train(self, train_id):
        """Find active custody and retained replay evidence after an unknown reply.

        No match does not authorize reuse after old journals have been retired;
        the caller must reconcile against its durable world effect list.
        """
        matches = []
        for tid, direction, phase, manifest in self.db.execute(
                'SELECT transfer_id, direction, phase, manifest FROM active'):
            train = _train_payload(json.loads(manifest).get('items', []))
            if train and train['id'] == train_id:
                matches.append({'transfer_id': tid, 'direction': direction, 'phase': phase,
                                'journey': train['journey'],
                                'manifest_hash': hashlib.sha256(manifest.encode('utf-8')).hexdigest()})
        replay = []
        for effect, kind, payloads in self.db.execute('SELECT effect_id, kind, payloads FROM journal ORDER BY seq'):
            train = _train_payload(json.loads(payloads))
            if train and train['id'] == train_id:
                replay.append({'effect_id': effect, 'kind': kind, 'journey': train['journey']})
        leases = [self.train_lease_status(journey) for journey, request in self.db.execute('SELECT journey,request FROM train_lease')
                  if json.loads(request)['id'] == train_id]
        return {'active': matches, 'replay': replay, 'leases': leases}

    def pending_train_admissions(self):
        """Uncommitted manifests awaiting the world's durable track reservation.

        The world must recheck station permission, route generation, complete
        geometry and body/cargo codec before admitting. A timeout is not an
        admission and does not expire a reservation after commit.
        """
        return [{'transfer_id': tid, 'peer': peer, 'payloads': json.loads(manifest)['items'],
                 'manifest_hash': hashlib.sha256(manifest.encode('utf-8')).hexdigest()}
                for tid, peer, manifest in self.db.execute(
                    'SELECT transfer_id, peer, manifest FROM active WHERE direction = ? AND phase = ?',
                    (IN, TRAIN_ADMISSION))]

    def prepare_train(self, tid, manifest_hash, reservation):
        """Acknowledge an exact manifest only after DM durably reserved its track.

        Repeated acknowledgements must match the original witness. This is a
        permissioned loopback operation, not a player-supplied reservation.
        """
        if not isinstance(reservation, str) or not 1 <= len(reservation) <= 200:
            raise TransferError('train admission needs a bounded reservation id')
        with self._tx():
            self._require_open()
            row = self._active_by_id(tid)
            if row is None or row[0] != IN or row[4] not in (TRAIN_ADMISSION, PREPARED, COMMIT_RECEIVED, IMPORTED):
                raise TransferError('train is not awaiting destination admission')
            if payload_kinds(row[3]) != ['train']:
                raise TransferError('admission requires a train manifest')
            expected = hashlib.sha256(row[3].encode('utf-8')).hexdigest()
            if manifest_hash != expected:
                raise TransferError('train manifest changed')
            prior = self.db.execute('SELECT manifest_hash, reservation FROM train_admission WHERE transfer_id = ?',
                                    (tid,)).fetchone()
            if prior:
                if prior != (manifest_hash, reservation):
                    raise TransferError('train already has another reservation')
                return {'prepared': True}
            if row[4] != TRAIN_ADMISSION:
                raise TransferError('train admission witness is missing')
            self.db.execute('INSERT INTO train_admission VALUES (?, ?, ?)', (tid, manifest_hash, reservation))
            self._set_phase(tid, PREPARED)
            self._send(IN, row[1], 'PREPARE', {'transfer_id': tid, 'seq': row[2]})
            return {'prepared': True}

    # -- home worlds --------------------------------------------------------

    def account(self, ckey, op, region=None, body=False, faction=None, death_record=None):
        """One account question or request from DM.

        claim: may this account play here? HOME, ELSEWHERE (with its home),
        TRAVELLING during a handoff, or PENDING while the coordinator decides.
        arrive: a character arrived here
        through a recorded trip. depart: it left for region. release: its only
        character here died (its home goes back to the start region). Requests wait
        for the coordinator's next pass. A claim with body (a living character of
        the account is here) asks for custody when the account has no home, so a
        lost coordinator ledger cannot strand a character off the mainland.
        colony: start the account's next character at its faction's colony in
        region (faction names the parent; the coordinator checks the colony
        stands there and grants the start). colony_used: that start was taken.
        A HOME claim says which colony start, if any, is granted here. start:
        start the account's next character in the wilds of region, an OPEN land.
        """
        if not account_key_valid(ckey):
            raise TransferError('bad account key')
        if op == 'managed_revival':
            if type(death_record) is not dict or death_record.get('owner') != ckey:
                raise TransferError('managed revival account does not match its death record')
            return self.allow_managed_revival(death_record)
        if op == 'managed_reserve':
            return self.managed_reservation(ckey, death_record)
        if op == 'managed_begin':
            return self._begin_managed_join(ckey, death_record)
        if op not in ACCOUNT_OPS and op != 'managed_return':
            raise TransferError('unknown account operation')
        if op == 'release' and death_record is not None and (
                not self._valid_managed_death(death_record) or death_record['owner'] != ckey):
            raise TransferError('managed death release does not match its owner')
        target = region if op in ('depart', 'colony', 'start') else self.region
        if op in ('depart', 'colony', 'start') and (not isinstance(region, str) or not region or region == self.region):
            raise TransferError(op + ' needs another region')
        if op in ('colony', 'colony_used') and not faction_id_valid(faction):
            raise TransferError('bad faction id')
        with self._tx():
            if self._account_train_locked(ckey):
                if op == 'claim':
                    return {'verdict': 'PENDING', 'home': self.home_of(ckey)}
                raise TransferError('account is leased to a physical train')
            queued = [o for (o,) in self.db.execute('SELECT op FROM account_request WHERE ckey = ?', (ckey,))]
            home = self.home_of(ckey)
            if op == 'managed_return':
                if op in queued:
                    return {'verdict': 'PENDING'}
                status = self.lobby_account_status(ckey)
                offer = status.get('managed_return')
                if not offer or offer['death'] != death_record or offer['claim_id']:
                    return {}
            if op == 'claim':
                # A character of this account is still on its way here (in a
                # source land's escrow, or received and not yet built by the
                # world): starting a new one now would replace it. A living
                # character already here (body) is played as usual.
                source = self.travelling_here(ckey) if body is not True else None
                if source:
                    return {'verdict': 'TRAVELLING', 'home': home, 'from': source}
                if not queued and home is not None and home != self.region:
                    return {'verdict': 'ELSEWHERE', 'home': home}
                # The source may still be marked home when the departure notice
                # has not arrived or the trip is being returned to this world.
                if body is not True and any(ckey in character_owners(manifest) for (manifest,) in
                                            self.db.execute('SELECT manifest FROM active WHERE direction = ?', (OUT,))):
                    return {'verdict': 'TRAVELLING', 'home': home, 'source_escrow': True}
                if not queued and home == self.region:
                    grant = self.db.execute('SELECT faction FROM colony_grant WHERE ckey = ?', (ckey,)).fetchone()
                    return {'verdict': 'HOME', 'home': home, 'colony_grant': grant[0] if grant else None}
                start = self.start_region()
                if body is True and home is None:
                    op = 'custody'
                elif not queued and home is None and start and start != self.region:
                    # New characters start in the start region and travel from there.
                    return {'verdict': 'ELSEWHERE', 'home': start}
                if op in queued or 'claim' in queued:
                    return {'verdict': 'PENDING', 'home': home}
            if op == 'colony_used':
                self.db.execute('DELETE FROM colony_grant WHERE ckey = ?', (ckey,))
            skip_dup = False
            if op in ('arrive', 'depart') and death_record is None:
                last = self.db.execute(
                    'SELECT op, region FROM account_request WHERE ckey = ? ORDER BY id DESC LIMIT 1',
                    (ckey,),
                ).fetchone()
                if last == (op, target):
                    skip_dup = True
            if not skip_dup:
                self._enqueue_account_request(ckey, op, target, faction, death_record)
            if op == 'arrive' and _MANAGED_DEATH_OWNER.fullmatch(ckey):
                # Ordinary resuscitation sends arrive. Stop reporting this
                # observation as soon as the source records the notification.
                snapshot = json.loads(self._meta('managed_death_snapshot'))
                if any(r['owner'] == ckey for r in snapshot.get('records', [])):
                    snapshot['records'] = [r for r in snapshot['records'] if r['owner'] != ckey]
                    self._set_meta('managed_death_snapshot', json.dumps(snapshot))
        return {'verdict': 'PENDING', 'home': home}

    def _enqueue_account_request(self, ckey, op, target, faction=None, death_record=None):
        self.db.execute('INSERT INTO account_request(ckey,op,region,homes_epoch,home_rev,faction,death_record) '
                        'VALUES (?,?,?,?,?,?,?)', (ckey, op, target, self._meta('homes_epoch'),
                        int(self._meta('homes_rev')), faction or '',
                        json.dumps(death_record) if op in ('release', 'managed_return') and death_record is not None else None))

    def _account_train_locked(self, ckey):
        if (self.db.execute('SELECT 1 FROM train_home_lock WHERE ckey = ?', (ckey,)).fetchone()
                or self.db.execute('SELECT 1 FROM train_home_wait WHERE ckey = ?', (ckey,)).fetchone()):
            return True
        for (request,) in self.db.execute(
                "SELECT request FROM train_lease WHERE state IN ('pending','granted','cancel_pending','sealed')"):
            if ckey in json.loads(request)['accounts']:
                return True
        for (manifest,) in self.db.execute('SELECT manifest FROM active'):
            train = _train_payload(json.loads(manifest).get('items', []))
            if train and ckey in train['accounts']:
                return True
        return False

    def lobby_account_status(self, ckey):
        """Read-only barriers from this store, not authority to admit or route."""
        if not account_key_valid(ckey):
            raise TransferError('bad account key')
        self._require_open()
        if self._account_train_locked(ckey):
            state = 'PENDING'
        elif self.travelling_here(ckey) or any(ckey in character_owners(manifest) for (manifest,) in
                                              self.db.execute('SELECT manifest FROM active')):
            # Even returning/finalizing custody blocks a lobby handoff.
            state = 'TRAVELLING'
        elif self.db.execute('SELECT 1 FROM account_request WHERE ckey = ?', (ckey,)).fetchone():
            state = 'PENDING'
        else:
            state = 'CLEAR'
        age = None if self._homes_received_at is None else time.monotonic() - self._homes_received_at
        ttl = int((HOME_STATUS_MAX_AGE - age) * 10) if age is not None and 0 <= age < HOME_STATUS_MAX_AGE else 0
        status = {'group': self.group, 'region': self.region, 'epoch': self._meta('homes_epoch'),
                  'rev': int(self._meta('homes_rev')), 'state': state, 'home': self.home_of(ckey), 'home_ttl': ttl}
        if _MANAGED_DEATH_OWNER.fullmatch(ckey) and state == 'CLEAR' and ttl > 0 and status['home'] == self.region:
            offer = json.loads(self._meta('managed_returns')).get(ckey)
            if offer and offer['epoch'] == status['epoch'] and not self.db.execute(
                    "SELECT 1 FROM managed_join WHERE claim_id=? AND state<>'started'", (offer['claim_id'],)).fetchone():
                status['managed_return'] = offer
            saved = self.db.execute("SELECT claim_id,new_life FROM managed_join WHERE owner=? AND epoch=? "
                                    "AND state='saved' ORDER BY rowid DESC LIMIT 1", (ckey, status['epoch'])).fetchone()
            if saved:
                status['managed_return_saved'] = dict(zip(('claim_id', 'new_life'), saved))
        return status

    def travelling_here(self, ckey):
        """The land a character of ckey is travelling here from, or None. Known
        from our own incoming transfers and from what the coordinator last
        said other lands hold in escrow for us."""
        for peer, manifest in self.db.execute(
                'SELECT peer, manifest FROM active WHERE direction = ? AND phase IN (?, ?, ?)',
                (IN, TRAIN_ADMISSION, PREPARED, COMMIT_RECEIVED)):
            if ckey in character_owners(manifest):
                return peer
        try:
            listed = json.loads(self._meta('travelling') or '{}')
        except ValueError:
            listed = {}
        source = listed.get(ckey) if isinstance(listed, dict) else None
        return source if isinstance(source, str) and source else None

    def travelling_out(self):
        """Characters this land holds in escrow for another: [{ckey, region}].
        A trip being returned or aborted comes back here and is left out."""
        found = []
        for peer, manifest in self.db.execute(
                'SELECT peer, manifest FROM active WHERE direction = ? AND phase IN (?, ?, ?) ORDER BY peer',
                (OUT, REQUESTED, ESCROWED, COMMIT_DECIDED)):
            found.extend({'ckey': owner, 'region': peer} for owner in sorted(character_owners(manifest)))
        return found

    def start_region(self):
        """Where new characters start, as the coordinator last said: its start
        region, or the mainland from a coordinator that sends none."""
        return self._meta('start_region') or self._meta('mainland') or None

    def home_of(self, ckey):
        row = self.db.execute('SELECT region FROM home WHERE ckey = ?', (ckey,)).fetchone()
        return row[0] if row else None

    def account_requests(self):
        """For the coordinator: queued requests and how current our ledger copy is."""
        result = {'requests': [dict(zip(('id', 'ckey', 'op', 'region', 'homes_epoch', 'home_rev', 'faction', 'death_record'), r))
                               for r in self.db.execute('SELECT id,ckey,op,region,homes_epoch,home_rev,faction,death_record '
                                                        'FROM account_request ORDER BY id')],
                'epoch': self._meta('homes_epoch'), 'rev': int(self._meta('homes_rev')),
                'travelling': self.travelling_out(),
                'store': self._meta('store_id'), 'train_history': self._meta('train_history') == '1', 'train_requests': self.train_lease_requests(),
                'land_sample': json.loads(self._meta('land_sample') or 'null'),
                'land_requests': [dict(zip(('id', 'region', 'stage', 'paused', 'admin'), (i, r, st, bool(p), a)))
                                  for i, r, st, p, a in self.db.execute(
                                      'SELECT id, region, stage, paused, admin FROM land_request ORDER BY id')],
                'chart_rev': json.loads(self._meta('chart')).get('key'),
                'chart_requests': [_chart_request_row(row) for row in self.db.execute(
                    'SELECT id, op, x, y, owner, admin, voyage, data FROM chart_request ORDER BY id')],
                'nation_requests': [dict(json.loads(b), id=i) for i, b in self.db.execute(
                    'SELECT id, body FROM nation_request ORDER BY id')],
                'mine_requests': [dict(json.loads(b), id=i) for i, b in self.db.execute(
                    'SELECT id, body FROM mine_request ORDER BY id')],
                'mine_stores': self._mine_stores_held()}
        for request in result['requests']:
            record = request.pop('death_record')
            if record is not None:
                request['death_record'] = json.loads(record)
        # The coordinator must consume a saved return before it can publish a
        # later one for the same slot. Older receipts stay available locally.
        saved = [dict(zip(('owner', 'claim_id', 'new_life'), row)) for row in self.db.execute(
            "SELECT owner,claim_id,new_life FROM managed_join WHERE rowid IN "
            "(SELECT max(rowid) FROM managed_join WHERE state='saved' AND epoch=? GROUP BY owner)", (result['epoch'],))]
        if saved:
            result['managed_returns_saved'] = saved
        snapshot = self._current_managed_death_snapshot()
        if snapshot:
            # Passive observation on the peer feed. No participant treats it
            # as a request, a commitment from the coordinator or a Join grant.
            result['managed_source_deaths'] = snapshot
        return result

    def _homes_unchanged(self, epoch, rev, rows, done, reset, mainland, train_locks, train_decisions,
                         lands, land_done, chart, chart_done, colony_grants, nations, nation_results,
                         start_region, travelling, chart_pass_results, mines, mine_results,
                         mine_stores_keep, managed_returns):
        """Read-only check for an idle /homes heartbeat that matches stored state."""
        if (reset or rows or done or train_decisions or land_done or chart is not None
                or chart_pass_results or chart_done or nation_results or mine_results):
            return False
        if epoch != self._meta('homes_epoch') or rev != int(self._meta('homes_rev')):
            return False
        if managed_returns or self._meta('managed_returns') != '{}':
            return False
        if self.db.execute('SELECT 1 FROM train_home_wait LIMIT 1').fetchone():
            return False
        if (mainland if isinstance(mainland, str) else '') != self._meta('mainland'):
            return False
        if (start_region if isinstance(start_region, str) else '') != self._meta('start_region'):
            return False
        if travelling is not None and not (type(travelling) is dict and all(
                account_key_valid(k) and isinstance(v, str) and 0 < len(v) <= 64 for k, v in travelling.items())):
            return False
        if json.dumps(travelling or {}, sort_keys=True) != self._meta('travelling'):
            return False
        if train_locks is not None:
            if not isinstance(train_locks, list) or not all(account_key_valid(k) for k in train_locks):
                return False
            if set(train_locks) != {k for (k,) in self.db.execute('SELECT ckey FROM train_home_lock')}:
                return False
        if lands is not None:
            if type(lands) is not dict or not all(land_id_valid(k) and land_stage_valid(v) for k, v in lands.items()):
                return False
            if json.dumps(lands, sort_keys=True) != self._meta('lands'):
                return False
        if colony_grants is not None:
            if type(colony_grants) is not list or not all(
                    type(g) is dict and account_key_valid(g.get('ckey')) and faction_id_valid(g.get('faction'))
                    for g in colony_grants):
                return False
            if {(g['ckey'], g['faction']) for g in colony_grants} != set(
                    self.db.execute('SELECT ckey, faction FROM colony_grant')):
                return False
        if nations is not None:
            if type(nations) is not dict or len(nations) > MAX_NATIONS:
                return False
            if json.dumps(nations, sort_keys=True) != self._meta('nations'):
                return False
        if mines is not None:
            if type(mines) is not dict or len(mines) > MAX_MINES or not all(
                    mine_id_valid(k) and type(v) is dict for k, v in mines.items()):
                return False
            if json.dumps(mines, sort_keys=True) != self._meta('mines'):
                return False
        if mine_stores_keep is not None:
            if type(mine_stores_keep) is not list or not all(mine_id_valid(m) for m in mine_stores_keep):
                return False
            keep = set(mine_stores_keep)
            if any(m not in keep for (m,) in self.db.execute('SELECT DISTINCT mine FROM mine_store')):
                return False
        return True

    def apply_homes(self, epoch, rev, rows, done, reset=False, mainland=None, train_locks=None, train_decisions=None,
                    lands=None, land_done=None, chart=None, chart_done=None, colony_grants=None,
                    nations=None, nation_results=None, start_region=None, travelling=None, chart_pass_results=None,
                    mines=None, mine_results=None, mine_stores_keep=None, managed_returns=None):
        """The coordinator's answer: ledger rows newer than our copy (region
        None removes a home) and the request ids it has decided."""
        if not isinstance(epoch, str) or not epoch or not isinstance(rev, int) or rev < 0:
            raise TransferError('bad home ledger version')
        if self._homes_unchanged(
                epoch, rev, rows, done, reset, mainland, train_locks, train_decisions,
                lands, land_done, chart, chart_done, colony_grants, nations, nation_results,
                start_region, travelling, chart_pass_results, mines, mine_results,
                mine_stores_keep, managed_returns):
            self._homes_received_at = time.monotonic()
            return {'rev': rev}
        with self._tx():
            if epoch == self._meta('homes_epoch') and rev < int(self._meta('homes_rev')):
                raise TransferError('stale home ledger snapshot')
            if reset or epoch != self._meta('homes_epoch'):
                self.db.execute('DELETE FROM home')
            for row in rows:
                ckey, region = row['ckey'], row['region']
                if not account_key_valid(ckey):
                    raise TransferError('bad account key')
                if region is None:
                    self.db.execute('DELETE FROM home WHERE ckey = ?', (ckey,))
                else:
                    self.db.execute('INSERT OR REPLACE INTO home VALUES (?, ?)', (ckey, str(region)))
            for request_id in done:
                self.db.execute('DELETE FROM account_request WHERE id = ?', (int(request_id),))
            if train_decisions is not None:
                self.apply_train_lease_decisions(epoch, train_decisions)
            if train_locks is not None:
                if not isinstance(train_locks, list) or not all(account_key_valid(k) for k in train_locks):
                    raise TransferError('invalid train lock snapshot')
                self.db.execute('DELETE FROM train_home_lock')
                self.db.executemany('INSERT OR IGNORE INTO train_home_lock VALUES (?)', [(k,) for k in train_locks])
            for owner, target, expected_epoch in list(self.db.execute('SELECT ckey,target,epoch FROM train_home_wait')):
                if expected_epoch == epoch and self.home_of(owner) == target and train_locks is not None and owner not in train_locks:
                    self.db.execute('DELETE FROM train_home_wait WHERE ckey = ?', (owner,))
            self._set_meta('homes_epoch', epoch)
            self._set_meta('homes_rev', rev)
            # Characters other lands hold in escrow for us (ckey: source land).
            # An older coordinator sends none: keep nobody waiting on a stale list.
            if travelling is not None and not (type(travelling) is dict and all(
                    account_key_valid(k) and isinstance(v, str) and 0 < len(v) <= 64 for k, v in travelling.items())):
                raise TransferError('invalid travelling list')
            self._set_meta('travelling', json.dumps(travelling or {}, sort_keys=True))
            self._set_meta('mainland', mainland if isinstance(mainland, str) else '')
            self._set_meta('start_region', start_region if isinstance(start_region, str) else '')
            self._apply_managed_returns(managed_returns if managed_returns is not None else [], epoch, rev)
            # An older coordinator sends no land list: keep the copy we have.
            if lands is not None:
                if type(lands) is not dict or not all(land_id_valid(k) and land_stage_valid(v) for k, v in lands.items()):
                    raise TransferError('invalid land stage snapshot')
                self._set_meta('lands', json.dumps(lands, sort_keys=True))
            for request_id in land_done or []:
                self.db.execute('DELETE FROM land_request WHERE id = ?', (int(request_id),))
            # The coordinator's grants for this land replace ours; an older
            # coordinator sends none, and we keep what we have.
            if colony_grants is not None:
                if type(colony_grants) is not list or not all(
                        type(g) is dict and account_key_valid(g.get('ckey')) and faction_id_valid(g.get('faction'))
                        for g in colony_grants):
                    raise TransferError('invalid colony grants')
                self.db.execute('DELETE FROM colony_grant')
                for g in colony_grants:
                    self.db.execute('INSERT OR REPLACE INTO colony_grant VALUES (?, ?)', (g['ckey'], g['faction']))
            # The chart comes only when ours is older; keep ours otherwise.
            if chart is not None:
                if type(chart) is not dict or not isinstance(chart.get('key'), str) or type(chart.get('rows')) is not list \
                        or not all(isinstance(r, str) for r in chart['rows']) or type(chart.get('tiles')) is not dict:
                    raise TransferError('invalid world chart snapshot')
                self._set_meta('chart', json.dumps(chart, sort_keys=True))
            if chart_pass_results is not None:
                acknowledged = set(chart_done or [])
                if type(chart_pass_results) is not list or not all(
                        type(r) is dict and type(r.get('id')) is int and r['id'] in acknowledged
                        and type(r.get('applied')) is bool for r in chart_pass_results):
                    raise TransferError('invalid chart pass results')
                now = int(time.time())
                for r in chart_pass_results:
                    row = self.db.execute("SELECT admin FROM chart_request WHERE id = ? AND op = 'pass'", (r['id'],)).fetchone()
                    if row:
                        self.db.execute('INSERT OR IGNORE INTO chart_pass_result VALUES (?, ?, ?, ?)',
                                        (r['id'], row[0], r['applied'], now))
                self.db.execute('DELETE FROM chart_pass_result WHERE at < ?', (now - ISLAND_PASS_RESULT_SECONDS,))
            for request_id in chart_done or []:
                self.db.execute('DELETE FROM chart_request WHERE id = ?', (int(request_id),))
            if nations is not None:
                if type(nations) is not dict or len(nations) > MAX_NATIONS:
                    raise TransferError('invalid nation registry')
                self._set_meta('nations', json.dumps(nations, sort_keys=True))
            if nation_results is not None:
                if type(nation_results) is not list or not all(
                        type(r) is dict and type(r.get('id')) is int and (r.get('text') is None or isinstance(r['text'], str))
                        for r in nation_results):
                    raise TransferError('invalid nation results')
                now = int(time.time())
                for r in nation_results:
                    row = self.db.execute('SELECT body FROM nation_request WHERE id = ?', (r['id'],)).fetchone()
                    if not row:
                        continue
                    asked = json.loads(row[0])
                    if r['text']:
                        self.db.execute('INSERT OR REPLACE INTO nation_result VALUES (?, ?, ?, ?, ?)',
                                        (r['id'], asked['actor'], asked['faction'], r['text'][:300], now))
                    self.db.execute('DELETE FROM nation_request WHERE id = ?', (r['id'],))
                # A leader who never comes back does not keep outcomes forever.
                self.db.execute('DELETE FROM nation_result WHERE at < ?', (now - NATION_RESULT_SECONDS,))
            # An older coordinator sends no mines: keep what we have.
            if mines is not None:
                if type(mines) is not dict or len(mines) > MAX_MINES or not all(
                        mine_id_valid(k) and type(v) is dict for k, v in mines.items()):
                    raise TransferError('invalid mine list')
                self._set_meta('mines', json.dumps(mines, sort_keys=True))
            if mine_results is not None:
                if type(mine_results) is not list or not all(
                        type(r) is dict and type(r.get('id')) is int and (r.get('mine') is None or mine_id_valid(r['mine']))
                        and (r.get('text') is None or isinstance(r['text'], str)) for r in mine_results):
                    raise TransferError('invalid mine results')
                now = int(time.time())
                for r in mine_results:
                    row = self.db.execute('SELECT body FROM mine_request WHERE id = ?', (r['id'],)).fetchone()
                    if not row:
                        continue
                    asked = json.loads(row[0])
                    self.db.execute('INSERT OR REPLACE INTO mine_result VALUES (?, ?, ?, ?, ?, ?)',
                                    (r['id'], asked['actor'], asked['op'], r.get('mine'), (r.get('text') or None) and r['text'][:300], now))
                    self.db.execute('DELETE FROM mine_request WHERE id = ?', (r['id'],))
                self.db.execute('DELETE FROM mine_result WHERE at < ?', (now - MINE_RESULT_SECONDS,))
            # Stores the coordinator no longer holds were emptied: forget them.
            if mine_stores_keep is not None:
                if type(mine_stores_keep) is not list or not all(mine_id_valid(m) for m in mine_stores_keep):
                    raise TransferError('invalid mine store list')
                for (mine,) in self.db.execute('SELECT DISTINCT mine FROM mine_store').fetchall():
                    if mine not in mine_stores_keep:
                        self.db.execute('DELETE FROM mine_store WHERE mine = ?', (mine,))
        self._homes_received_at = time.monotonic()
        return {'rev': rev}

    # -- land stages ---------------------------------------------------------

    def request_land(self, region, stage, paused, admin):
        """An admin's change to a land's stage or pause, decided on the
        coordinator's next pass (the newest change for a land wins)."""
        if not land_id_valid(region):
            raise TransferError('bad land id')
        if stage not in LAND_STAGES:
            raise TransferError('unknown land stage')
        if paused not in (True, False):
            raise TransferError('paused must be true or false')
        if not account_key_valid(admin):
            raise TransferError('bad admin key')
        with self._tx():
            if region == self._meta('mainland'):
                raise TransferError('the mainland has no stage to set')
            cursor = self.db.execute('INSERT INTO land_request(region, stage, paused, admin) VALUES (?, ?, ?, ?)',
                                     (region, stage, 1 if paused else 0, admin))
        return {'id': cursor.lastrowid}

    def land_sample(self, players, living, colonies=None):
        """The world's population now: players connected and living characters
        that belong to an account, and the colonies planted here (each with the
        faction it was planted for, its local name, its age in hours, and its living
        members). The coordinator reads the latest one each pass."""
        if type(players) is not int or type(living) is not int or not 0 <= players <= 1000 or not 0 <= living <= 10000:
            raise TransferError('bad population sample')
        colonies = [] if colonies is None else colonies
        if type(colonies) is not list or len(colonies) > MAX_COLONIES or not all(colony_valid(c) for c in colonies):
            raise TransferError('bad colony list')
        sample = {'players': players, 'living': living, 'at': int(time.time()),
                  'colonies': [{k: c[k] for k in ('parent', 'name', 'age_hours', 'members')} for c in colonies]}
        with self._tx():
            self._set_meta('land_sample', json.dumps(sample, sort_keys=True))
        return {}

    def lands(self):
        """Every land's stage as last sent by the coordinator, and the admin
        changes still waiting for it."""
        return {'mainland': self._meta('mainland') or None, 'start_region': self.start_region(), 'lands': json.loads(self._meta('lands')),
                'pending': [dict(zip(('region', 'stage', 'paused', 'admin'), (r, st, bool(p), a)))
                            for r, st, p, a in self.db.execute(
                                'SELECT region, stage, paused, admin FROM land_request ORDER BY id')]}

    # -- nations -------------------------------------------------------------

    def request_nation(self, body):
        """A faction leader's nation request from this world, decided on the
        coordinator's next pass (tools/transfer_storage/nations.py)."""
        from tools.transfer_storage.nations import nation_request_valid
        if type(body) is not dict:
            raise TransferError('bad nation request')
        request = {k: body[k] for k in ('op', 'actor', 'faction', 'name', 'with', 'nation', 'applicant', 'yes',
                                        'candidate', 'to', 'tier', 'issuer', 'type', 'person', 'pname', 'pfaction',
                                        'religion', 'age', 'role', 'motion', 'choice', 'citizens',
                                        'wealth', 'sname', 'act', 'reason', 'office', 'other', 'treaty') if k in body}
        if not nation_request_valid(request):
            raise TransferError('bad nation request')
        if request['op'] != 'staff' and not request['faction'].startswith('civ:%s:' % self.region):
            raise TransferError('a world asks only for its own factions')
        with self._tx():
            if self.db.execute('SELECT COUNT(*) FROM nation_request').fetchone()[0] >= MAX_NATION_REQUESTS:
                raise TransferError('too many nation requests waiting')
            cursor = self.db.execute('INSERT INTO nation_request(body) VALUES (?)', (json.dumps(request, sort_keys=True),))
        return {'id': cursor.lastrowid}

    def nations(self):
        """The nation registry as last sent by the coordinator, requests still
        waiting for it, and outcomes the world has not yet told."""
        return {'nations': json.loads(self._meta('nations')),
                'pending': [json.loads(b) for (b,) in self.db.execute('SELECT body FROM nation_request ORDER BY id')],
                'results': [dict(zip(('id', 'actor', 'faction', 'text'), row)) for row in self.db.execute(
                    'SELECT id, actor, faction, text FROM nation_result ORDER BY id')]}

    def nation_seen(self, ids):
        """Outcomes the world has told their leader."""
        if type(ids) is not list or not all(type(i) is int for i in ids):
            raise TransferError('bad nation result ids')
        with self._tx():
            for i in ids:
                self.db.execute('DELETE FROM nation_result WHERE id = ?', (i,))
        return {}

    # -- small mines (docs/multi-depth-mining.md) ----------------------------

    def request_mine(self, body):
        """A world's ask for a mine (mine_request_valid), decided on the
        coordinator's next pass."""
        if type(body) is not dict:
            raise TransferError('bad mine request')
        request = {k: body[k] for k in ('op', 'actor', 'flavor', 'head', 'top_depth', 'origin_map', 'parent', 'mine', 'generation',
                                        'epoch')
                   if k in body and body[k] is not None}
        if request.get('op') == 'dig':
            request.setdefault('parent', None)
            request.setdefault('origin_map', None)
        if not mine_request_valid(request):
            raise TransferError('bad mine request')
        with self._tx():
            if self.db.execute('SELECT COUNT(*) FROM mine_request').fetchone()[0] >= MAX_MINE_REQUESTS:
                raise TransferError('too many mine requests waiting')
            cursor = self.db.execute('INSERT INTO mine_request(body) VALUES (?)', (json.dumps(request, sort_keys=True),))
        return {'id': cursor.lastrowid}

    def mines(self):
        """This land's mines as the coordinator last sent them, asks still
        waiting for it, and outcomes the world has not told yet: each names the
        mine it was about (a new mine's id once it is dug) and, when refused, why."""
        return {'mines': json.loads(self._meta('mines')),
                'pending': [dict(json.loads(b), id=i) for i, b in self.db.execute('SELECT id, body FROM mine_request ORDER BY id')],
                'results': [dict(zip(('id', 'actor', 'op', 'mine', 'text'), row)) for row in self.db.execute(
                    'SELECT id, actor, op, mine, text FROM mine_result ORDER BY id')]}

    def _mine_stores_held(self):
        """Each store held whole, as 'generation/parts', for the coordinator."""
        held = {}
        for mine, generation, parts, count, items in self.db.execute(
                'SELECT mine, generation, parts, COUNT(*), SUM(count) FROM mine_store GROUP BY mine, generation, parts'):
            if count == parts:
                held[mine] = '%d/%d' % (generation, items)
        return held

    def put_mine_store(self, mine, generation, part, parts, items):
        """One part of a collapsed mine's entrance store, from the coordinator.
        A store of another generation or shape is replaced."""
        if not mine_id_valid(mine) or type(generation) is not int or not 1 <= generation <= 16777215:
            raise TransferError('bad mine store')
        if type(parts) is not int or type(part) is not int or not 1 <= part <= parts <= 100:
            raise TransferError('bad mine store part')
        if type(items) is not list or not all(type(i) is dict and i for i in items):
            raise TransferError('bad mine store items')
        with self._tx():
            self.db.execute('DELETE FROM mine_store WHERE mine = ? AND (generation != ? OR parts != ?)', (mine, generation, parts))
            self.db.execute('INSERT OR REPLACE INTO mine_store VALUES (?, ?, ?, ?, ?, ?)',
                            (mine, generation, part, parts, json.dumps(items, sort_keys=True), len(items)))
        return {}

    def mine_store(self, mine):
        """What the entrance store of mine holds, for its head: the generation
        and the game's item records, or None until all of it has come."""
        if not mine_id_valid(mine):
            raise TransferError('bad mine')
        rows = self.db.execute('SELECT generation, part, parts, items FROM mine_store WHERE mine = ? ORDER BY part',
                               (mine,)).fetchall()
        if not rows or len(rows) != rows[0][2]:
            return {'store': None}
        items = []
        for row in rows:
            items.extend(json.loads(row[3]))
        return {'store': {'generation': rows[0][0], 'items': items}}

    def mine_seen(self, ids):
        """Outcomes the world has told."""
        if type(ids) is not list or not all(type(i) is int for i in ids):
            raise TransferError('bad mine result ids')
        with self._tx():
            for i in ids:
                self.db.execute('DELETE FROM mine_result WHERE id = ?', (i,))
        return {}

    # -- world chart ---------------------------------------------------------

    def request_chart(self, op, x, y, admin, owner=None, voyage=None, data=None):
        """A chart change from this world, decided on the coordinator's next
        pass: an admin's 'reroll' of a charted tile or 'reveal' of the tiles
        round one for an owner, or a ship's 'scout' (what her crew saw round a
        tile) or 'course' (she set course for a land; voyage names her
        voyage), or a land's own crew deciding on it: 'settle', 'claim' (owner
        is the colony's parent faction), 'unclaim' (that faction gives its claim
        up) or 'abandon', or 'summon': the account's character is on a parked
        land (its home is 'land:x,y') and asks for it to be restored. 'access'
        and 'pass' come from a faction's leader or officers, in any land, for
        the island it claims at x, y (owner is the faction): data holds the
        new mode, one guest edit, or a visitor pass's account and hours. admin is
        the account asking."""
        if op not in ('reroll', 'reveal', 'scout', 'course', 'settle', 'claim', 'unclaim', 'abandon', 'summon', 'access', 'pass'):
            raise TransferError('unknown chart request')
        if type(x) is not int or type(y) is not int or not 0 <= x < 1000 or not 0 <= y < 1000:
            raise TransferError('bad chart tile')
        if not account_key_valid(admin):
            raise TransferError('bad admin key')
        if op in ('claim', 'unclaim'):
            # The claim's owner is the colony's parent faction (colony_charter.dm).
            # ...or the asking player themself, crew:<ckey> (land_choices.dm).
            if not (isinstance(owner, str) and (re.match(r'^civ:[a-z0-9_\-]{1,40}:[^\x00-\x1f]{1,60}$', owner)
                                                or owner == 'crew:' + admin)):
                raise TransferError('bad claiming faction')
        elif op in ('access', 'pass'):
            if not (isinstance(owner, str) and re.match(r'^civ:[a-z0-9_\-]{1,40}:[^\x00-\x1f]{1,60}$', owner)):
                raise TransferError('bad island faction')
            data = _island_access_data(op, data)
        elif op in ('settle', 'abandon', 'summon'):
            owner = None
        elif op != 'reroll' and not (isinstance(owner, str) and re.match(r'^(admin|faction:[a-z0-9_\-]{1,40}|crew:[a-z0-9_\-]{1,40})$', owner)):
            raise TransferError('bad chart owner')
        if op == 'course' and data is not None:
            if type(data) is not dict or set(data) != {'route_seed'} or not isinstance(data['route_seed'], str) or not re.fullmatch(r'[0-9a-f]{16}:[0-9]{1,3}:[0-9]{1,3}:r[0-9]{1,8}', data['route_seed']):
                raise TransferError('bad sea route proof')
        if op == 'course' and not (isinstance(voyage, str) and re.match(r'^[a-z0-9_\-]{1,80}$', voyage)):
            raise TransferError('bad voyage')
        with self._tx():
            cursor = self.db.execute('INSERT INTO chart_request(op, x, y, owner, admin, voyage, data) VALUES (?, ?, ?, ?, ?, ?, ?)',
                                     (op, x, y, owner if op not in ('reroll', 'settle', 'abandon', 'summon') else None, admin,
                                      voyage if op == 'course' else None,
                                      json.dumps(data, sort_keys=True) if op in ('access', 'pass', 'course') and data is not None else None))
        return {'id': cursor.lastrowid}

    def chart(self):
        """The world chart as last sent by the coordinator, and the admin
        changes still waiting for it."""
        return {'chart': json.loads(self._meta('chart')),
                'pending': [dict(zip(('op', 'x', 'y', 'owner', 'admin'), row)) for row in self.db.execute(
                    'SELECT op, x, y, owner, admin FROM chart_request ORDER BY id')]}

    def chart_pass_result(self, request_id, actor):
        """Only an explicit coordinator outcome can confirm a visitor pass write."""
        if type(request_id) is not int or request_id < 1 or not account_key_valid(actor):
            raise TransferError('bad visitor pass result lookup')
        result = self.db.execute('SELECT applied FROM chart_pass_result WHERE id = ? AND actor = ? AND at >= ?',
                                 (request_id, actor, int(time.time()) - ISLAND_PASS_RESULT_SECONDS)).fetchone()
        if result:
            return {'status': 'applied' if result[0] else 'refused'}
        pending = self.db.execute("SELECT 1 FROM chart_request WHERE id = ? AND op = 'pass' AND admin = ?",
                                  (request_id, actor)).fetchone()
        return {'status': 'pending' if pending else 'unknown'}

    # -- inspection ---------------------------------------------------------

    # -- shared player records (records.py) ------------------------------------

    def add_records(self, records):
        with self._tx():
            return {'ids': player_records.region_add(self.db, self.region, records)}

    def record_outbox(self):
        return player_records.region_outbox(self.db)

    def ack_records(self, ids):
        with self._tx():
            return {'acked': player_records.region_ack(self.db, ids)}

    def status(self):
        pending_rows = self.db.execute(
            "SELECT direction, transfer_id, manifest FROM active WHERE (direction = 'in' AND phase = ?) OR (direction = 'out' AND phase = ?)",
            (COMMIT_RECEIVED, RETURNING),
        ).fetchall()
        pending_transfers = [tid for _, tid, _ in pending_rows]
        # What each pending transfer carries, so DM can pick where it lands
        # before it records the effect.
        pending_kinds = {tid: payload_kinds(manifest, ship_placement=True) for _, tid, manifest in pending_rows}
        pending_ship_attempts = {}
        for direction, tid, _ in pending_rows:
            if direction == IN and 'ship_placement' in pending_kinds[tid]:
                try:
                    attempt = self.pending_ship_import_attempt(tid)
                except (TransferError, ValueError):
                    attempt = None
                if attempt is not None:
                    pending_ship_attempts[tid] = attempt
        return {
            'region': self.region,
            'ledger_seq': self.ledger_seq(),
            'confirmed_generation': self._meta('confirmed_generation'),
            'hold_reason': self._meta('hold_reason'),
            'active': [dict(zip(('direction', 'peer', 'seq', 'transfer_id', 'phase'), r)) for r in
                       self.db.execute('SELECT direction, peer, seq, transfer_id, phase FROM active ORDER BY direction, peer')],
            'fences': [dict(zip(('direction', 'peer', 'epoch', 'settled_seq'), r)) for r in
                       self.db.execute('SELECT direction, peer, epoch, settled_seq FROM fence ORDER BY direction, peer')],
            'journal': self.db.execute('SELECT COUNT(*) FROM journal').fetchone()[0],
            'pending_transfers': pending_transfers,
            'pending_kinds': pending_kinds,
            'pending_ship_attempts': pending_ship_attempts,
        }

    def clear_hold(self, reason):
        """Operator step after a reviewed recovery. Never touches fences."""
        with self._tx():
            if self._meta('hold_reason') != reason:
                raise TransferError('hold reason changed; re-read status first')
            self._set_meta('hold_reason', '')

    # Rows that mean something is still moving, or a save has not settled yet.
    _IN_FLIGHT = (('active', 'SELECT COUNT(*) FROM active'),
                  ('escrow', 'SELECT COUNT(*) FROM escrow'),
                  ('journal', 'SELECT COUNT(*) FROM journal'),
                  ('outbox', 'SELECT COUNT(*) FROM outbox'),
                  ('unconfirmed effects', "SELECT COUNT(*) FROM effect WHERE state != 'confirmed'"),
                  ('scholar escrow', 'SELECT COUNT(*) FROM scholar_escrow'),
                  ('train leases', 'SELECT COUNT(*) FROM train_lease'),
                  ('train admissions', 'SELECT COUNT(*) FROM train_admission'),
                  ('train custody', 'SELECT COUNT(*) FROM train_custody_witness'),
                  ('train home waits', 'SELECT COUNT(*) FROM train_home_wait'))

    def rollback_hold(self):
        """What clear_rollback_hold would do, without doing it.

        Returns {'reason', 'loaded_ledger', 'store_ledger', 'in_flight': {what: count}}, or
        None when the store holds no rollback it can clear."""
        reason = self._meta('hold_reason')
        found = re.fullmatch(r'rollback: loaded save ledger (\d+), store ledger (\d+)', reason or '')
        if not found:
            return None
        in_flight = {}
        for name, sql in self._IN_FLIGHT:
            count = self.db.execute(sql).fetchone()[0]
            if count:
                in_flight[name] = count
        return {'reason': reason, 'loaded_ledger': int(found.group(1)), 'store_ledger': int(found.group(2)),
                'in_flight': in_flight}

    def clear_rollback_hold(self, reason):
        """Lift a rollback hold when nothing is in flight, and let the world's save reconcile.

        The world that loaded the older save keeps repeating that save's transfer
        state until it reconciles, so clearing hold_reason alone would only hold
        again at its next load. The store's ledger is set back to the one that
        save lists and confirmed_generation is emptied, so the next load is
        confirmed instead. Refused while any transfer, escrow, journal entry,
        unconfirmed effect or train hold remains: those need the reviewed
        recovery of TRANSFER-STORAGE-SQLITE.md. Never touches fences.

        The running world keeps its own hold until it restarts."""
        with self._tx():
            plan = self.rollback_hold()
            if plan is None:
                raise TransferError('the store is not on a rollback hold')
            if plan['reason'] != reason:
                raise TransferError('hold reason changed; re-read status first')
            if plan['in_flight']:
                raise TransferError('travel is still in flight (%s); follow the recovery steps instead'
                                    % ', '.join('%s %d' % item for item in sorted(plan['in_flight'].items())))
            self._set_meta('ledger_seq', plan['loaded_ledger'])
            self._set_meta('confirmed_generation', '')
            self._set_meta('hold_reason', '')
            return {'cleared': reason, 'ledger_seq': plan['loaded_ledger']}
