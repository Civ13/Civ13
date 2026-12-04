"""Authority for a managed bedless return on the existing home ledger."""
import hashlib
import json
import re
import secrets
import time


DEATH_ID = re.compile(r'[0-9a-f]{32}')
MANAGED_OWNER = re.compile(r'(?:@[234])?managed@[a-z0-9]{1,24}')


def death_id(value):
    return isinstance(value, str) and DEATH_ID.fullmatch(value) is not None


def managed_join_effect(owner, life, claim):
    fields = f'{owner}|{life}|{claim}'.encode()
    return f'managed-join:{claim}:{hashlib.md5(fields).hexdigest()}'


def death_record(record, group, source):
    if type(record) is not dict or set(record) != {'v', 'owner', 'life', 'death', 'group', 'region', 'deadline'}:
        return False
    owner, deadline = record['owner'], record['deadline']
    return (type(record['v']) is int and record['v'] == 1
            and record['group'] == group and record['region'] == source
            and isinstance(owner, str) and MANAGED_OWNER.fullmatch(owner)
            and death_id(record['life']) and death_id(record['death'])
            and type(deadline) is list and len(deadline) == 2
            and all(type(value) is int for value in deadline)
            and 0 < deadline[0] <= 2**31 - 1 and 0 <= deadline[1] < 864000)


class ManagedReturns:
    def init_managed_returns(self):
        self.db.execute('''CREATE TABLE IF NOT EXISTS managed_return(
            owner TEXT PRIMARY KEY, source TEXT NOT NULL, source_store TEXT NOT NULL,
            destination TEXT NOT NULL, epoch TEXT NOT NULL, home_rev INTEGER NOT NULL,
            record TEXT NOT NULL, claim_id TEXT, witness TEXT, destination_store TEXT,
            new_life TEXT, consumed INTEGER NOT NULL DEFAULT 0)''')

    def managed_release(self, source, store, request, source_rev):
        owner, record = request['ckey'], request.get('death_record')
        if (not store or not death_record(record, self.group, source) or record['owner'] != owner
                or request.get('homes_epoch') != self._ledger('epoch') or type(request.get('home_rev')) is not int
                or request['home_rev'] < source_rev):
            return
        self.db.execute(
            'INSERT OR REPLACE INTO managed_return(owner,source,source_store,destination,epoch,home_rev,record) '
            'VALUES (?,?,?,?,?,?,?)', (owner, source, store, self.start_region, self._ledger('epoch'),
                                      int(self._ledger('rev')), json.dumps(record, sort_keys=True)))

    def managed_return_locked(self, owner):
        return self.db.execute(
            'SELECT 1 FROM managed_return WHERE owner=? AND claim_id IS NOT NULL AND consumed=0',
            (owner,)).fetchone() is not None

    def managed_return_current(self, row):
        owner, destination, epoch, rev = row
        home = self.db.execute('SELECT region,rev FROM home WHERE ckey=?', (owner,)).fetchone()
        return (epoch == self._ledger('epoch') and destination == self.start_region
                and home == (destination, rev) and owner not in self.train_locks()
                and not self.db.execute('SELECT 1 FROM travelling WHERE ckey=?', (owner,)).fetchone())

    def managed_return_intent(self, destination, store, request, reports):
        owner, asked = request['ckey'], request.get('death_record')
        row = self.db.execute(
            'SELECT source,source_store,destination,epoch,home_rev,record,claim_id '
            'FROM managed_return WHERE owner=?', (owner,)).fetchone()
        if not row or not store or not death_id(asked):
            return
        source, source_store, target, epoch, rev, packed, previous = row
        record = json.loads(packed)
        now = divmod(time.time_ns() // 100_000_000 - 946684800 * 10, 864000)
        if (previous or target != destination or record['death'] != asked
                or now < tuple(record['deadline'])
                or request.get('homes_epoch') != epoch
                or not self.managed_return_current((owner, target, epoch, rev))):
            return
        report = reports.get(source, {})
        snapshot = report.get('managed_source_deaths')
        if (report.get('store') != source_store or type(snapshot) is not dict
                or set(snapshot) != {'epoch', 'rev', 'generation', 'seq', 'records'}
                or snapshot['epoch'] != epoch or snapshot['rev'] != int(self._ledger('rev'))
                or type(snapshot['records']) is not list or record not in snapshot['records']):
            return
        witness = {k: snapshot[k] for k in ('epoch', 'rev', 'generation', 'seq')}
        self.db.execute(
            'UPDATE managed_return SET claim_id=?, witness=?, destination_store=? WHERE owner=?',
            (secrets.token_hex(16), json.dumps(witness, sort_keys=True), store, owner))

    def reserve_managed_returns(self, regions, reports, call):
        pending = self.db.execute(
            'SELECT owner,destination,epoch,home_rev,source,source_store,record,claim_id,witness,destination_store '
            'FROM managed_return WHERE claim_id IS NOT NULL AND new_life IS NULL AND consumed=0').fetchall()
        for row in pending:
            owner, destination, epoch, rev, source, store, packed, claim_id, witness, dest_store = row
            if (not self.managed_return_current(row[:4]) or reports.get(source, {}).get('store') != store
                    or reports.get(destination, {}).get('store') != dest_store):
                continue
            try:
                checked = call(*regions[destination], '/lobby/account-status', {'ckey': owner})
                status = checked.get('result') if checked.get('ok') else None
                if (type(status) is not dict or status.get('group') != self.group or status.get('region') != destination
                        or status.get('home') != destination or status.get('state') != 'CLEAR'
                        or status.get('epoch') != epoch or status.get('rev') != int(self._ledger('rev'))
                        or not status.get('home_ttl')):
                    continue
                reply = call(*regions[source], '/account', {'ckey': owner, 'op': 'managed_reserve',
                    'record': {'record': json.loads(packed), 'witness': json.loads(witness), 'claim_id': claim_id}})
            except (OSError, ValueError):
                continue  # restart or retry sends the same persisted intent
            result = reply.get('result') if reply.get('ok') else None
            if type(result) is not dict:
                continue
            if result == {'revived': True}:
                self.db.execute('DELETE FROM managed_return WHERE owner=? AND claim_id=?', (owner, claim_id))
            elif result == {'expired': True}:
                self.db.execute('UPDATE managed_return SET claim_id=NULL,witness=NULL,destination_store=NULL '
                                'WHERE owner=? AND claim_id=?', (owner, claim_id))
            elif (result.get('claim_id') == claim_id and result.get('destination') == destination
                  and death_id(result.get('new_life'))):
                self.db.execute('UPDATE managed_return SET new_life=? WHERE owner=? AND claim_id=?',
                                (result['new_life'], owner, claim_id))

    def managed_return_offers(self, destination, store, reports):
        if not store:
            return []
        offers = []
        rows = self.db.execute(
            'SELECT owner,destination,epoch,home_rev,source,source_store,record,claim_id,new_life,destination_store '
            'FROM managed_return WHERE destination=? AND consumed=0 ORDER BY owner', (destination,)).fetchall()
        for row in rows:
            owner, dest, epoch, rev, source, source_store, packed, claim, life, dest_store = row
            if not self.managed_return_current(row[:4]):
                continue
            record = json.loads(packed)
            if claim:
                if not life or dest_store != store:
                    continue
            else:
                report = reports.get(source, {})
                observed = report.get('managed_source_deaths')
                if (report.get('store') != source_store or type(observed) is not dict
                        or type(observed.get('records')) is not list or record not in observed['records']):
                    continue
            offers.append({'owner': owner, 'death': record['death'], 'old_life': record['life'],
                           'source': source, 'destination': dest, 'group': self.group, 'epoch': epoch,
                           'home_rev': rev, 'store': store, 'claim_id': claim, 'new_life': life})
        return offers

    def consume_managed_returns(self, reports):
        for region, report in reports.items():
            saved = report.get('managed_returns_saved')
            if type(saved) is not list:
                continue
            for receipt in saved:
                if (type(receipt) is not dict or not death_id(receipt.get('claim_id')) or not death_id(receipt.get('new_life'))
                        or not isinstance(receipt.get('owner'), str) or not MANAGED_OWNER.fullmatch(receipt['owner'])):
                    continue
                self.db.execute(
                    'UPDATE managed_return SET consumed=1 WHERE destination=? AND destination_store=? '
                    'AND owner=? AND claim_id=? AND new_life=? AND epoch=?',
                    (region, report.get('store'), receipt.get('owner'), receipt['claim_id'],
                     receipt.get('new_life'), self._ledger('epoch')))
