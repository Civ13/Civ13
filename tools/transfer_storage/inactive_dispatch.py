"""Short-lived private Characters commands. A game must poll to receive work."""
import time

from tools.transfer_storage.lobby import LOOKUP_ID, MAX_PENDING, OWNER_KEY
from tools.transfer_storage.region import TransferError


COMMAND_SECONDS = 15
POLL_SECONDS = 5
WORKSHOP_STARTS = ('wood_orders', 'resume_workshop')
JOBS = ('gather_flint', 'study_toolmaking', 'complete_work_orders', *WORKSHOP_STARTS)
QUANTITIES = {'wood_orders': 40, 'queue_planks': 40, 'queue_work': 40}
WORK_BATCHES = {'planks': 1, 'stone_bricks': 2}
ORDER_COMMANDS = ('queue_planks', 'queue_work')
COMMANDS = JOBS + ORDER_COMMANDS + ('reclaim', 'status')
RESULTS = ('ASSIGNED', 'RECLAIMED', 'WAITING_WORKER', 'WORKING', 'NO_JOB',
           'INELIGIBLE', 'ACTIVE_SLOT', 'UNLINKED', 'VERIFIER_UNAVAILABLE', 'DISABLED', 'BUSY', 'UNAVAILABLE',
           'WORKSHOP', 'PLANKS_QUEUED', 'ORDER_QUEUED', 'ORDER_REFUSED')
ROUTE_RESULTS = RESULTS + ('OFFLINE', 'NO_HOME', 'PENDING', 'TRAVELLING')
DETAILED_RESULTS = ('WORKSHOP', 'ORDER_REFUSED')


def account_for(owner):
    return owner[2:] if owner.startswith('@') else owner


def valid_command(command):
    owner, active = command.get('owner'), command.get('active')
    action = command.get('action')
    quantity = command.get('quantity')
    recipe = command.get('recipe')
    batch = WORK_BATCHES.get(recipe) if isinstance(recipe, str) else None
    return (all(isinstance(key, str) and OWNER_KEY.fullmatch(key) for key in (owner, active))
            and owner != active and account_for(owner) == account_for(active)
            and action in COMMANDS
            and (type(quantity) is int and 1 <= quantity <= QUANTITIES[action]
                 if action in QUANTITIES else 'quantity' not in command)
            and (batch is not None and quantity % batch == 0 if action == 'queue_work' else 'recipe' not in command)
            and valid_id(command.get('id')) and valid_id(command.get('selection')))


def command_fields(command):
    keys = ('id', 'owner', 'active', 'action', 'selection')
    if command['action'] in QUANTITIES:
        keys += ('quantity',)
    if command['action'] == 'queue_work':
        keys += ('recipe',)
    return {key: command[key] for key in keys}


def command_result(body, states):
    state, detail = body.get('state'), body.get('detail')
    if state not in states:
        return None
    if state in DETAILED_RESULTS:
        return {'state': state, 'detail': detail} if isinstance(detail, str) and 0 < len(detail) <= 512 else None
    return {'state': state} if 'detail' not in body else None


def result_for(entry):
    return entry.get('result', {'state': 'WAITING'})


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
        command = command_fields(body)
        entry = self.outbox.get(account)
        if entry is None or ('result' in entry and entry['id'] != command['id']) or self.reclaim_supersedes(entry, command):
            if len(self.outbox) >= MAX_PENDING and entry is None:
                return {'state': 'BUSY'}
            self.outbox[account] = dict(command, expires=self.clock() + COMMAND_SECONDS)
            if entry and command['action'] == 'reclaim' and entry['action'] in WORKSHOP_STARTS and 'home' in entry:
                # The routed start may already be acquiring its grant at home.
                self.outbox[account].update(cancel_home=entry['home'], cancel_grant=entry['grant'])
            return {'state': 'QUEUED'}
        if command_fields(entry) != command:
            return {'state': 'BUSY'}
        return result_for(entry)

    @staticmethod
    def reclaim_supersedes(entry, command):
        """The owner's reclaim takes priority over another command for that exact slot."""
        return (command['action'] == 'reclaim' and 'result' not in entry and entry['id'] != command['id']
                and entry['action'] != 'reclaim' and entry['owner'] == command['owner'])

    def status(self, body):
        self.prune()
        if not valid_command(body):
            raise TransferError('invalid inactive lookup')
        entry = self.outbox.get(account_for(body['owner']))
        if entry and command_fields(entry) == command_fields(body):
            return result_for(entry)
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
        if entry is None or command_fields(entry) != command_fields(body):
            return {'accepted': False}
        result = command_result(body, ROUTE_RESULTS)
        if result is not None:
            entry.setdefault('result', result)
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
            if (command_fields(entry) != command_fields(body)
                    or any(entry[key] != body[key] for key in ('grant', 'expires'))):
                return {'state': 'UNAVAILABLE'}
            return result_for(entry)
        if now - self.last_poll > POLL_SECONDS:
            return {'state': 'OFFLINE'}
        if len(self.inbox) >= MAX_PENDING:
            return {'state': 'BUSY'}
        self.inbox[body['id']] = dict(command_fields(body), grant=body['grant'], expires=body['expires'])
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
        result = command_result(body, RESULTS)
        if not entry or not entry.get('taken') or entry['grant'] != body.get('grant') or result is None:
            return {'accepted': False}
        return {'accepted': entry.setdefault('result', result) == result}
