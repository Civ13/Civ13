"""Bounded, ephemeral mailboxes for read-only home queries."""
import re
import secrets
import time

from tools.transfer_storage.inactive_assignments import OPERATIONS
from tools.transfer_storage.region import TransferError

OWNER_KEY = re.compile(r'(?:@[234])?(?:[a-z0-9]{1,32}|d:[1-9][0-9]{16,19})')
PARKED_HOME = re.compile(r'land:(0|[1-9][0-9]{0,2}),(0|[1-9][0-9]{0,2})')
REQUEST_LIFETIME = 15
RESULT_LIFETIME = 5
MAX_PENDING = 32
LOOKUP_ID = re.compile(r'[0-9a-f]{32}')


class CustodyMailbox:
    """Single-use proofs for local inactive work, separate from gateway routes."""

    def __init__(self, store, clock=time.monotonic):
        self.store = store
        self.clock = clock
        self.entries = {}

    def prune(self):
        now = self.clock()
        for key, entry in list(self.entries.items()):
            if now >= entry['expires']:
                del self.entries[key]

    def ask(self, owner, lookup, operation=None, grant=None):
        if (not isinstance(owner, str) or not OWNER_KEY.fullmatch(owner) or
                not isinstance(lookup, str) or not LOOKUP_ID.fullmatch(lookup) or
                not valid_assignment_request(operation, grant)):
            raise TransferError('bad custody lookup')
        if operation != 'release':
            self.store._require_open()
        self.prune()
        key = (owner, operation, grant)
        entry = self.entries.get(key)
        if entry is None:
            if len(self.entries) >= MAX_PENDING:
                return {'state': 'UNAVAILABLE'}
            self.entries[key] = {'id': lookup, 'expires': self.clock() + REQUEST_LIFETIME}
        elif entry['id'] != lookup:
            return {'state': 'UNAVAILABLE'}  # one in-flight proof for this grant and operation
        elif 'answer' in entry:
            del self.entries[key]
            return self._current(owner, entry['answer'], operation, grant)
        return {'state': 'WAITING'}

    def pending(self):
        self.prune()
        return {'requests': [{'owner': owner, 'id': entry['id'], 'operation': operation, 'grant': grant}
                             for (owner, operation, grant), entry in self.entries.items() if 'answer' not in entry][:1]}

    def publish(self, owner, lookup, answer, operation=None, grant=None):
        if not isinstance(owner, str) or not valid_assignment_request(operation, grant):
            return {'accepted': False}
        self.prune()
        entry = self.entries.get((owner, operation, grant))
        if entry is None or entry['id'] != lookup or 'answer' in entry:
            return {'accepted': False}
        entry.update(answer=self._current(owner, answer, operation, grant),
                     expires=min(entry['expires'], self.clock() + 1))
        return {'accepted': True}

    def _current(self, owner, answer, operation, grant):
        if type(answer) is not dict:
            return {'state': 'UNAVAILABLE'}
        state = answer.get('state')
        if state in ('ELSEWHERE', 'NO_HOME', 'PENDING', 'TRAVELLING', 'UNAVAILABLE', 'BUSY', 'STALE', 'RELEASED'):
            return {'state': state}
        if state != 'LOCAL' or answer.get('region') != self.store.region:
            return {'state': 'UNAVAILABLE'}
        if operation is not None and (answer.get('operation') != operation or answer.get('grant') != grant):
            return {'state': 'UNAVAILABLE'}
        local = self.store.lobby_account_status(owner)
        if (not local['epoch'] or answer.get('epoch') != local['epoch'] or
                type(answer.get('rev')) is not int or answer['rev'] != local['rev'] or
                self.store.home_of(owner) != self.store.region):
            return {'state': 'UNAVAILABLE'}
        if local['state'] != 'CLEAR':
            return {'state': local['state']}
        result = {'state': 'LOCAL', 'region': self.store.region, 'group': self.store.group,
                  'epoch': local['epoch'], 'rev': local['rev']}
        if operation is not None:
            result.update(operation=operation, grant=grant)
        return result


def valid_assignment_request(operation, grant):
    if operation is None:
        return grant is None
    return operation in OPERATIONS and isinstance(grant, str) and bool(LOOKUP_ID.fullmatch(grant))


class LobbyMailbox:
    def __init__(self, store, clock=time.monotonic):
        self.store = store
        self.clock = clock
        self.entries = {}

    def prune(self):
        now = self.clock()
        for key, entry in list(self.entries.items()):
            if now >= entry['expires']:
                del self.entries[key]

    def ask(self, key):
        if not isinstance(key, str) or not OWNER_KEY.fullmatch(key):
            raise TransferError('bad owner key')
        self.store._require_open()
        self.prune()
        entry = self.entries.get(key)
        if entry is not None and 'answer' in entry:
            del self.entries[key]  # no cached replay across a later handoff
            return self._current(key, entry['answer'])
        if entry is None:
            if len(self.entries) >= MAX_PENDING:
                return {'state': 'UNAVAILABLE'}
            self.entries[key] = {'id': secrets.token_hex(16), 'expires': self.clock() + REQUEST_LIFETIME}
        return {'state': 'PENDING'}

    def pending(self):
        self.prune()
        return {'requests': [{'owner': key, 'id': row['id']} for key, row in self.entries.items()
                             if 'answer' not in row][:1]}

    def publish(self, key, request_id, answer):
        self.prune()
        entry = self.entries.get(key)
        if entry is None or entry['id'] != request_id or 'answer' in entry:
            return {'accepted': False}
        entry.update(answer=self._current(key, answer), expires=min(entry['expires'], self.clock() + RESULT_LIFETIME))
        return {'accepted': True}

    def _current(self, key, answer):
        if type(answer) is not dict:
            return {'state': 'UNAVAILABLE'}
        state = answer.get('state')
        if state in ('PENDING', 'TRAVELLING', 'UNAVAILABLE'):
            return {'state': state}  # refuse without leaking a destination
        epoch, rev = answer.get('epoch'), answer.get('rev')
        region = answer.get('region')
        home = answer.get('home')
        if state == 'PARKED':
            if not isinstance(home, str) or not PARKED_HOME.fullmatch(home) or region is not None:
                return {'state': 'UNAVAILABLE'}
        elif state not in ('HOME', 'NO_HOME') or not isinstance(region, str) or not region or region == self.store.region:
            return {'state': 'UNAVAILABLE'}
        local = self.store.lobby_account_status(key)
        if not epoch or epoch != local['epoch'] or type(rev) is not int or rev != local['rev']:
            return {'state': 'UNAVAILABLE'}
        if local['state'] != 'CLEAR':
            return {'state': local['state']}
        route = {'home': home} if state == 'PARKED' else {'region': region}
        return dict(route, state=state, epoch=epoch, rev=rev)
