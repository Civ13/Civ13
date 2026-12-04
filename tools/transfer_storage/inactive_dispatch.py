"""Short-lived private Characters commands. A game must poll to receive work."""
import time

from tools.transfer_storage.lobby import LOOKUP_ID, MAX_PENDING, OWNER_KEY
from tools.transfer_storage.region import TransferError


COMMAND_SECONDS = 15
POLL_SECONDS = 5
JOBS = ('gather_flint', 'study_toolmaking', 'complete_work_orders')
COMMANDS = JOBS + ('reclaim', 'status')
RESULTS = ('ASSIGNED', 'RECLAIMED', 'WAITING_WORKER', 'WORKING', 'NO_JOB',
           'INELIGIBLE', 'ACTIVE_SLOT', 'UNLINKED', 'VERIFIER_UNAVAILABLE', 'DISABLED', 'BUSY', 'UNAVAILABLE')
ROUTE_RESULTS = RESULTS + ('OFFLINE', 'NO_HOME', 'PENDING', 'TRAVELLING')


def account_for(owner):
    return owner[2:] if owner.startswith('@') else owner


def valid_command(command):
    owner, active = command.get('owner'), command.get('active')
    return (all(isinstance(key, str) and OWNER_KEY.fullmatch(key) for key in (owner, active))
            and owner != active and account_for(owner) == account_for(active)
            and command.get('action') in COMMANDS
            and valid_id(command.get('id')) and valid_id(command.get('selection')))


def valid_id(value):
    return isinstance(value, str) and bool(LOOKUP_ID.fullmatch(value))


class DispatchMailbox:
    """One command per account at the source, a one-shot inbox at the home."""

    def __init__(self, clock=time.time):
        self.clock = clock
        self.outbox = {}
        self.inbox = {}
        self.last_poll = 0

    def prune(self):
        now = self.clock()
        for box in (self.outbox, self.inbox):
            for key, entry in list(box.items()):
                if entry['expires'] <= now:
                    del box[key]

    def submit(self, body):
        self.prune()
        if not valid_command(body):
            raise TransferError('invalid inactive command')
        account = account_for(body['owner'])
        command = {key: body[key] for key in ('id', 'owner', 'active', 'action', 'selection')}
        entry = self.outbox.get(account)
        if entry is None or ('result' in entry and entry['id'] != command['id']) or self.reclaim_supersedes(entry, command):
            if len(self.outbox) >= MAX_PENDING and entry is None:
                return {'state': 'BUSY'}
            self.outbox[account] = dict(command, expires=self.clock() + COMMAND_SECONDS)
            return {'state': 'QUEUED'}
        if any(entry[key] != value for key, value in command.items()):
            return {'state': 'BUSY'}
        return {'state': entry.get('result', 'WAITING')}

    @staticmethod
    def reclaim_supersedes(entry, command):
        """The owner's reclaim replaces that slot's unresolved job start instead of waiting
        behind it. An undelivered start never runs; one already at the home is reclaimed."""
        return (command['action'] == 'reclaim' and 'result' not in entry and entry['id'] != command['id']
                and entry['action'] in JOBS and entry['owner'] == command['owner'])

    def status(self, body):
        self.prune()
        if not valid_command(body):
            raise TransferError('invalid inactive lookup')
        entry = self.outbox.get(account_for(body['owner']))
        if entry and all(entry[key] == body[key] for key in ('id', 'owner', 'active', 'action', 'selection')):
            return {'state': entry.get('result', 'WAITING')}
        return {'state': 'UNAVAILABLE'}

    def pending(self):
        self.prune()
        for key, entry in list(self.outbox.items()):
            if 'result' not in entry:
                self.outbox[key] = self.outbox.pop(key)  # round robin even when a home is slow
                return {'command': dict(entry)}
        return {}

    def publish(self, body):
        self.prune()
        if not valid_command(body):
            return {'accepted': False}
        entry = self.outbox.get(account_for(body['owner']))
        if entry is None or any(entry[k] != body[k] for k in ('id', 'owner', 'active', 'action', 'selection')):
            return {'accepted': False}
        if body.get('state') in ROUTE_RESULTS:
            entry.setdefault('result', body['state'])
        elif isinstance(body.get('home'), str) and valid_id(body.get('grant')):
            if 'home' in entry and (entry['home'], entry['grant']) != (body['home'], body['grant']):
                return {'accepted': False}
            entry.update(home=body['home'], grant=body['grant'])
        else:
            return {'accepted': False}
        return {'accepted': True}

    def offer(self, body):
        self.prune()
        now = self.clock()
        if not valid_command(body) or not valid_id(body.get('grant')):
            raise TransferError('invalid inactive delivery')
        if type(body.get('expires')) not in (int, float) or not now < body['expires'] <= now + COMMAND_SECONDS:
            return {'state': 'UNAVAILABLE'}
        entry = self.inbox.get(body['id'])
        if entry:
            if any(entry[key] != body[key] for key in ('id', 'owner', 'active', 'action', 'selection', 'grant', 'expires')):
                return {'state': 'UNAVAILABLE'}
            return {'state': entry.get('result', 'WAITING')}
        if now - self.last_poll > POLL_SECONDS:
            return {'state': 'OFFLINE'}
        if len(self.inbox) >= MAX_PENDING:
            return {'state': 'BUSY'}
        self.inbox[body['id']] = {key: body[key] for key in ('id', 'owner', 'active', 'action', 'selection', 'grant', 'expires')}
        return {'state': 'WAITING'}

    def take(self):
        self.prune()
        self.last_poll = self.clock()
        for entry in self.inbox.values():
            if 'taken' in entry:
                continue
            entry['taken'] = True
            return {'command': {**entry, 'remaining_ds': int((entry['expires'] - self.last_poll) * 10)}}
        return {}

    def finish(self, body):
        self.prune()
        command = body.get('id')
        entry = self.inbox.get(command) if valid_id(command) else None
        if (not entry or not entry.get('taken') or entry['grant'] != body.get('grant')
                or body.get('state') not in RESULTS):
            return {'accepted': False}
        entry.setdefault('result', body['state'])
        return {'accepted': entry['result'] == body['state']}
