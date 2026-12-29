"""Ephemeral cross-region radio relay for one region's agent.

A world with an operational relay station posts each radio message it hears to
its agent (``send``); the coordinator collects them (``outbox``) and hands them
to every other region's agent (``deliver``); that world polls them (``inbox``)
and rebroadcasts them through its own relays. Nothing here touches the SQLite
ledger: a chat line needs no custody, no save confirmation and no replay, so a
crash or a restart simply loses what was in flight.

Relay heartbeats travel the same way, so a world can tell whether a peer has a
matching, working relay before anyone talks into the void.

OOC chat rides the same agents in its own ring (``ooc_send``, ``ooc_inbox``):
it needs no relay station, because it is out of character and every region of
the group shares one OOC channel. The sending world has already applied its
mutes, bans and filters and posted the line to Discord, so a receiving world
only shows it.

Admin chat (ASAY) rides its own ring (``asay_send``, ``asay_inbox``), never
the OOC ring, so an agent or world that does not know it drops the line
instead of showing it to players as OOC.

Admin announcements (Announce (All Regions)) ride their own ring too
(``announce_send``, ``announce_inbox``), so every region's players see one
admin announcement; a world that is down or asleep simply misses it, like a
chat line.

Orbital strikes ride a third ring (``strike_send``, ``strike_inbox``): a
station's battery names the region it fires on, and only that region's agent
queues the strike. The target world checks the aim (a spotter's mark or the
striking party's spy satellite) itself; a strike in flight is lost with a
restart, like a chat line.
"""
import json
import re
import time
import uuid
from collections import deque

RING = 200                 # envelopes kept per direction
TTL = 30.0                 # seconds an envelope stays deliverable
HEARTBEAT_TTL = 150.0      # seconds a peer relay counts as linked after its last heartbeat
MAX_MESSAGE = 256
MAX_NAME = 64
MAX_TEXT = 32              # language, verb, relay name, frequency as text
MAX_OOC = 6144             # the game's 1024-character limit after html_encode
OOC_STYLES = ('everyone', 'elevated', 'mentor', 'moderator', 'developer', 'admin', 'highstaff')
INBOX_LIMITS = {'radio': 50, 'ooc': 50, 'asay': 50, 'announce': 20}
INBOX_CHANNEL_BYTES = 128 * 1024  # encoded objects and delimiters per channel
MAX_BATCH = 50             # envelopes per send_batch call (the world queues at most 50)
MAX_FREQUENCY = 3000000    # kHz ceiling matching radio_bands.dm (VLF through 3 GHz UHF)
STRIKE_MODES = ('spotter', 'imagery')
MAX_COORD = 1000           # x, y and z of a strike's aim
MAX_SHELLS = 6
KEY = re.compile(r'^[a-z0-9_-]{1,16}$')
ID = re.compile(r'^[a-z0-9_-]{1,32}$')


class RadioError(ValueError):
    pass


def _text(value, limit, name):
    if not isinstance(value, str) or not value or len(value) > limit:
        raise RadioError('%s must be 1 to %d characters' % (name, limit))
    return value


def _frequency(value):
    if isinstance(value, bool):
        raise RadioError('frequency must be a number or a channel name')
    if isinstance(value, (int, float)):
        if not 1 <= value <= MAX_FREQUENCY or value != int(value):
            raise RadioError('frequency must be a whole number from 1 to %d' % MAX_FREQUENCY)
        return int(value)
    return _text(value, MAX_TEXT, 'frequency')


def _condition(value):
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not 0 <= value <= 100:
        raise RadioError('condition must be 0 to 100')
    return int(value)


class RadioRelay:
    def __init__(self, region, group, clock=time.monotonic):
        if not ID.match(region or '') or not ID.match(group or ''):
            raise RadioError('region and group ids are 1 to 32 of a-z, 0-9, - and _')
        self.region = region
        self.group = group
        self.clock = clock
        self._outbox = deque(maxlen=RING)
        self._inbox = deque(maxlen=RING)
        self._seen = deque(maxlen=RING * 4)
        self._ooc_out = deque(maxlen=RING)
        self._ooc_in = deque(maxlen=RING)
        self._strike_out = deque(maxlen=RING)
        self._strike_in = deque(maxlen=RING)
        self._asay_out = deque(maxlen=RING)
        self._asay_in = deque(maxlen=RING)
        self._announce_out = deque(maxlen=RING)
        self._announce_in = deque(maxlen=RING)
        self.local = {}            # key -> {'condition': n, 'at': clock}
        self.peers = {}            # region -> {key -> {'condition': n, 'at': clock}}
        self.dropped = 0

    # -- what the world reports ---------------------------------------------

    def send(self, envelope):
        """Record a message heard by an operational relay here. Returns its id."""
        if type(envelope) is not dict:
            raise RadioError('envelope must be an object')
        message = _text(envelope.get('message'), MAX_MESSAGE, 'message')
        key = _text(envelope.get('key'), 16, 'key')
        if not KEY.match(key):
            raise RadioError('key must be 1 to 16 of a-z, 0-9, - and _')
        clean = {
            'id': uuid.uuid4().hex,
            'group': self.group,
            'source': self.region,
            'key': key,
            'frequency': _frequency(envelope.get('frequency')),
            'name': _text(envelope.get('name'), MAX_NAME, 'name'),
            'message': message,
            'language': _text(envelope.get('language') or '-', MAX_TEXT, 'language'),
            'verb': _text(envelope.get('verb') or 'says', MAX_TEXT, 'verb'),
            'relay': _text(envelope.get('relay') or 'relay', MAX_TEXT, 'relay'),
            'condition': _condition(envelope.get('condition', 100)),
            # For the far world's log only; never shown to players.
            'ckey': _text(envelope.get('ckey') or '-', MAX_NAME, 'ckey'),
            'at': self.clock(),
        }
        self._outbox.append(clean)
        return clean['id']

    @staticmethod
    def _batch_send(envelopes, sender):
        if not isinstance(envelopes, list) or len(envelopes) > MAX_BATCH:
            raise RadioError('envelopes must be a list of at most %d entries' % MAX_BATCH)
        ids, errors = [], []
        for index, envelope in enumerate(envelopes):
            try:
                ids.append(sender(envelope))
            except RadioError as error:
                ids.append(None)
                errors.append({'index': index, 'error': str(error)})
        return {'ids': ids, 'errors': errors}

    def send_batch(self, envelopes):
        """Record several messages in one call. Each envelope is checked on its own,
        so one bad envelope does not drop the rest. Returns the ids in order, with
        None where an envelope was refused, and the refusals by index."""
        return self._batch_send(envelopes, self.send)

    def ooc_send_batch(self, envelopes):
        """Record several OOC lines in one call."""
        return self._batch_send(envelopes, self.ooc_send)

    def asay_send_batch(self, envelopes):
        """Record several admin chat lines in one call."""
        return self._batch_send(envelopes, self.asay_send)

    def announce_send_batch(self, envelopes):
        """Record several admin announcements in one call."""
        return self._batch_send(envelopes, self.announce_send)

    def heartbeat(self, relays):
        """The world's operational relays: a list of {key, condition}."""
        if not isinstance(relays, list) or len(relays) > 128:
            raise RadioError('relays must be a list of at most 128 entries')
        now = self.clock()
        fresh = {}
        for entry in relays:
            if type(entry) is not dict:
                raise RadioError('each relay is an object')
            key = _text(entry.get('key'), 16, 'key')
            if not KEY.match(key):
                raise RadioError('key must be 1 to 16 of a-z, 0-9, - and _')
            condition = _condition(entry.get('condition', 100))
            if key not in fresh or fresh[key]['condition'] < condition:
                fresh[key] = {'condition': condition, 'at': now}
        self.local = fresh
        return len(fresh)

    def ooc_send(self, envelope):
        """Record one OOC line said here, for every other region. Returns its id."""
        if type(envelope) is not dict:
            raise RadioError('envelope must be an object')
        clean = self._ooc_fields(envelope)
        clean.update(id=uuid.uuid4().hex, group=self.group, source=self.region, at=self.clock())
        self._ooc_out.append(clean)
        return clean['id']

    def asay_send(self, envelope):
        """Record one admin chat line said here, for every other region. Returns its id."""
        if type(envelope) is not dict:
            raise RadioError('envelope must be an object')
        clean = self._asay_fields(envelope)
        clean.update(id=uuid.uuid4().hex, group=self.group, source=self.region, at=self.clock())
        self._asay_out.append(clean)
        return clean['id']

    def asay_inbox(self):
        return self.message_inbox(['asay'])['asay']

    def deliver_asay(self, envelopes):
        """Accept admin chat lines from other regions. Returns how many were queued."""
        if not isinstance(envelopes, list):
            raise RadioError('asay must be a list')
        return self._deliver_lines(envelopes, self._asay_fields, self._asay_in)

    def announce_send(self, envelope):
        """Record one admin announcement made here, for every other region. Returns its id."""
        if type(envelope) is not dict:
            raise RadioError('envelope must be an object')
        clean = self._announce_fields(envelope)
        clean.update(id=uuid.uuid4().hex, group=self.group, source=self.region, at=self.clock())
        self._announce_out.append(clean)
        return clean['id']

    def announce_inbox(self):
        return self.message_inbox(['announce'])['announce']

    def deliver_announce(self, envelopes):
        """Accept admin announcements from other regions. Returns how many were queued."""
        if not isinstance(envelopes, list):
            raise RadioError('announce must be a list')
        return self._deliver_lines(envelopes, self._announce_fields, self._announce_in)

    def strike_send(self, envelope):
        """Record one orbital strike fired from here at another region. Returns its id."""
        if type(envelope) is not dict:
            raise RadioError('envelope must be an object')
        clean = self._strike_fields(envelope)
        if clean['target'] == self.region:
            raise RadioError('a strike must target another region')
        clean.update(id=uuid.uuid4().hex, group=self.group, source=self.region, at=self.clock())
        self._strike_out.append(clean)
        return clean['id']

    def strike_inbox(self):
        """Strikes fired at this region, oldest first, each handed out once."""
        self._expire()
        due = list(self._strike_in)
        self._strike_in.clear()
        return [self._public(e) for e in due]

    def deliver_strikes(self, envelopes):
        """Accept strikes from other regions; only those aimed here are queued."""
        if not isinstance(envelopes, list):
            raise RadioError('strikes must be a list')
        now = self.clock()
        queued = 0
        for envelope in envelopes:
            if type(envelope) is not dict or envelope.get('group') != self.group or envelope.get('target') != self.region:
                continue
            source, ident = envelope.get('source'), envelope.get('id')
            if (not isinstance(ident, str) or not ID.match(ident) or ident in self._seen
                    or not ID.match(source or '') or source == self.region):
                self.dropped += 1
                continue
            try:
                clean = self._strike_fields(envelope)
                clean.update(id=ident, group=self.group, source=source,
                             at=now - max(0.0, float(envelope.get('age', 0))))
            except (RadioError, TypeError, ValueError):
                self.dropped += 1
                continue
            if now - clean['at'] > TTL:
                self.dropped += 1
                continue
            self._seen.append(ident)
            self._strike_in.append(clean)
            queued += 1
        return queued

    def ooc_inbox(self):
        return self.message_inbox(['ooc'])['ooc']

    def inbox(self):
        return self.message_inbox(['radio'])['radio']

    def sync(self, envelopes=None, channels=None, relays=None, include_status=False,
             ooc_envelopes=None, asay_envelopes=None, announce_envelopes=None):
        """Consolidated loopback sync: send_batch + heartbeat + message_inbox + status in one call."""
        result = {}
        if envelopes is not None:
            result['sent'] = self.send_batch(envelopes)
        if ooc_envelopes is not None:
            result['ooc_sent'] = self.ooc_send_batch(ooc_envelopes)
        if asay_envelopes is not None:
            result['asay_sent'] = self.asay_send_batch(asay_envelopes)
        if announce_envelopes is not None:
            result['announce_sent'] = self.announce_send_batch(announce_envelopes)
        if relays is not None:
            result['relays'] = self.heartbeat(relays)
        if channels is not None:
            result['inboxes'] = self.message_inbox(channels)
        if include_status:
            result['status'] = self.status()
        return result

    def message_inbox(self, channels):
        """Drain bounded, separate FIFO prefixes for the requested ephemeral channels."""
        if (type(channels) is not list or not 1 <= len(channels) <= len(INBOX_LIMITS)
                or any(type(channel) is not str or channel not in INBOX_LIMITS for channel in channels)
                or len(set(channels)) != len(channels)):
            raise RadioError('channels must contain distinct radio, ooc, asay, or announce names')
        self._expire()
        rings = {'radio': self._inbox, 'ooc': self._ooc_in,
                 'asay': self._asay_in, 'announce': self._announce_in}
        result = {}
        now = self.clock()
        for channel in channels:
            ring = rings[channel]
            batch = result[channel] = []
            size = 2  # JSON array brackets
            while ring and len(batch) < INBOX_LIMITS[channel]:
                # Sources can deliver in different orders; a fresh front does
                # not imply that every queued row behind it is still fresh.
                if now - ring[0]['at'] > TTL:
                    ring.popleft()
                    self.dropped += 1
                    continue
                item = self._public(ring[0])
                # Match the HTTP encoder (ASCII escaping included). Keep room for
                # commas/spaces. Even the largest valid single line always fits.
                wire_size = len(json.dumps(item)) + 2
                if size + wire_size > INBOX_CHANNEL_BYTES:
                    break
                size += wire_size
                ring.popleft()
                batch.append(item)
        return result

    def status(self):
        """What the world shows on a relay: every peer's matching relays and their age."""
        now = self.clock()
        peers = {}
        for region, relays in self.peers.items():
            view = {}
            for key, info in relays.items():
                age = now - info['at']
                if age <= HEARTBEAT_TTL:
                    view[key] = {'condition': info['condition'], 'age': int(age)}
            peers[region] = view
        return {'region': self.region, 'local': sorted(self.local), 'peers': peers,
                'queued_out': len(self._outbox), 'queued_in': len(self._inbox),
                'ooc_out': len(self._ooc_out), 'ooc_in': len(self._ooc_in),
                'strikes_out': len(self._strike_out), 'strikes_in': len(self._strike_in),
                'asay_out': len(self._asay_out), 'asay_in': len(self._asay_in),
                'announce_out': len(self._announce_out), 'announce_in': len(self._announce_in), 'dropped': self.dropped}

    # -- what the coordinator moves -----------------------------------------

    def outbox(self):
        """Envelopes to fan out and this region's live heartbeats; the envelopes leave the ring."""
        self._expire()
        due = list(self._outbox)
        self._outbox.clear()
        ooc = list(self._ooc_out)
        self._ooc_out.clear()
        strikes = list(self._strike_out)
        self._strike_out.clear()
        asay = list(self._asay_out)
        self._asay_out.clear()
        announce = list(self._announce_out)
        self._announce_out.clear()
        now = self.clock()
        heartbeats = {key: {'condition': info['condition'], 'age': int(now - info['at'])}
                      for key, info in self.local.items() if now - info['at'] <= HEARTBEAT_TTL}
        return {'envelopes': [dict(e, age=round(now - e['at'], 2)) for e in due], 'heartbeats': heartbeats,
                'ooc': [dict(e, age=round(now - e['at'], 2)) for e in ooc],
                'strikes': [dict(e, age=round(now - e['at'], 2)) for e in strikes],
                'asay': [dict(e, age=round(now - e['at'], 2)) for e in asay],
                'announce': [dict(e, age=round(now - e['at'], 2)) for e in announce]}

    def deliver_ooc(self, envelopes):
        """Accept OOC lines from other regions. Returns how many were queued."""
        if not isinstance(envelopes, list):
            raise RadioError('ooc must be a list')
        return self._deliver_lines(envelopes, self._ooc_fields, self._ooc_in)

    def _deliver_lines(self, envelopes, fields, ring):
        """Queue chat lines from other regions into ring after fields() checks each."""
        now = self.clock()
        queued = 0
        for envelope in envelopes:
            if type(envelope) is not dict or envelope.get('group') != self.group:
                self.dropped += 1
                continue
            source, ident = envelope.get('source'), envelope.get('id')
            if (not isinstance(ident, str) or not ID.match(ident) or ident in self._seen
                    or not ID.match(source or '') or source == self.region):
                self.dropped += 1
                continue
            try:
                clean = fields(envelope)
                clean.update(id=ident, group=self.group, source=source,
                             at=now - max(0.0, float(envelope.get('age', 0))))
            except (RadioError, TypeError, ValueError):
                self.dropped += 1
                continue
            if now - clean['at'] > TTL:
                self.dropped += 1
                continue
            self._seen.append(ident)
            ring.append(clean)
            queued += 1
        return queued

    def deliver(self, envelopes, heartbeats=None):
        """Accept envelopes from other regions and their heartbeat tables. Returns how many were queued."""
        now = self.clock()
        if heartbeats is not None:
            if type(heartbeats) is not dict:
                raise RadioError('heartbeats must be an object keyed by region')
            for region, relays in heartbeats.items():
                if not ID.match(region) or region == self.region or type(relays) is not dict:
                    continue
                table = {}
                for key, info in relays.items():
                    if KEY.match(key) and type(info) is dict:
                        try:
                            age = float(info.get('age', 0))
                            table[key] = {'condition': _condition(info.get('condition', 100)), 'at': now - max(0.0, age)}
                        except (RadioError, TypeError, ValueError):
                            continue
                self.peers[region] = table
        if not isinstance(envelopes, list):
            raise RadioError('envelopes must be a list')
        queued = 0
        for envelope in envelopes:
            if type(envelope) is not dict or envelope.get('group') != self.group:
                self.dropped += 1
                continue
            source = envelope.get('source')
            ident = envelope.get('id')
            if not isinstance(ident, str) or not ID.match(ident) or ident in self._seen:
                self.dropped += 1
                continue
            if not ID.match(source or '') or source == self.region:
                self.dropped += 1
                continue
            try:
                age = float(envelope.get('age', 0))
                clean = {
                    'id': ident, 'group': self.group, 'source': source,
                    'key': _text(envelope.get('key'), 16, 'key'),
                    'frequency': _frequency(envelope.get('frequency')),
                    'name': _text(envelope.get('name'), MAX_NAME, 'name'),
                    'message': _text(envelope.get('message'), MAX_MESSAGE, 'message'),
                    'language': _text(envelope.get('language') or '-', MAX_TEXT, 'language'),
                    'verb': _text(envelope.get('verb') or 'says', MAX_TEXT, 'verb'),
                    'relay': _text(envelope.get('relay') or 'relay', MAX_TEXT, 'relay'),
                    'condition': _condition(envelope.get('condition', 100)),
                    'ckey': _text(envelope.get('ckey') or '-', MAX_NAME, 'ckey'),
                    'at': now - max(0.0, age),
                }
            except (RadioError, TypeError, ValueError):
                self.dropped += 1
                continue
            if not KEY.match(clean['key']) or now - clean['at'] > TTL:
                self.dropped += 1
                continue
            self._seen.append(ident)
            self._inbox.append(clean)
            queued += 1
        return queued

    # -- internals -----------------------------------------------------------

    def _expire(self):
        now = self.clock()
        for ring in (self._outbox, self._inbox, self._ooc_out, self._ooc_in, self._strike_out, self._strike_in,
                     self._asay_out, self._asay_in, self._announce_out, self._announce_in):
            while ring and now - ring[0]['at'] > TTL:
                ring.popleft()
                self.dropped += 1

    @staticmethod
    def _asay_fields(envelope):
        clean = {
            'name': _text(envelope.get('name'), MAX_NAME, 'name'),
            'ckey': _text(envelope.get('ckey'), MAX_NAME, 'ckey'),
            'message': _text(envelope.get('message'), MAX_OOC, 'message'),
        }
        value = envelope.get('rank')
        clean['rank'] = _text(value, MAX_NAME, 'rank') if value else ''
        # Posted to Discord by the region it was said in; the mainland posts the rest.
        clean['posted'] = envelope.get('posted') in (True, 1)
        # A Discord admin-channel message the mainland hands on; never posted back.
        clean['discord'] = envelope.get('discord') in (True, 1)
        if clean['discord']:
            clean['posted'] = True
        return clean

    @staticmethod
    def _announce_fields(envelope):
        return {
            'name': _text(envelope.get('name'), MAX_NAME, 'name'),
            'ckey': _text(envelope.get('ckey'), MAX_NAME, 'ckey'),
            'message': _text(envelope.get('message'), MAX_OOC, 'message'),
        }

    @staticmethod
    def _strike_fields(envelope):
        target = envelope.get('target')
        if not isinstance(target, str) or not ID.match(target):
            raise RadioError('target must be a region id')
        mode = envelope.get('mode')
        if mode not in STRIKE_MODES:
            raise RadioError('mode must be one of %s' % ', '.join(STRIKE_MODES))
        clean = {'target': target, 'mode': mode,
                 'party': _text(envelope.get('party'), MAX_NAME, 'party'),
                 'station': _text(envelope.get('station') or 'station', MAX_TEXT, 'station'),
                 'ckey': _text(envelope.get('ckey') or '-', MAX_NAME, 'ckey')}
        for field, low in (('x', 1), ('y', 1), ('z', 0), ('shells', 1)):
            value = envelope.get(field)
            high = MAX_SHELLS if field == 'shells' else MAX_COORD
            if isinstance(value, bool) or not isinstance(value, (int, float)) or not low <= value <= high or value != int(value):
                raise RadioError('%s must be a whole number from %d to %d' % (field, low, high))
            clean[field] = int(value)
        return clean

    @staticmethod
    def _ooc_fields(envelope):
        style = envelope.get('style') or 'everyone'
        if style not in OOC_STYLES:
            raise RadioError('style must be one of %s' % ', '.join(OOC_STYLES))
        clean = {
            'name': _text(envelope.get('name'), MAX_NAME, 'name'),
            'ckey': _text(envelope.get('ckey'), MAX_NAME, 'ckey'),
            'message': _text(envelope.get('message'), MAX_OOC, 'message'),
            'style': style,
        }
        # Optional: a staff rank title and an admin's stealth key.
        for field, limit in (('rank', MAX_TEXT), ('fakekey', MAX_NAME)):
            value = envelope.get(field)
            clean[field] = _text(value, limit, field) if value else ''
        # TRUE when the region it was said in posted it to Discord itself; the
        # mainland posts the rest (region_ooc.dm), so each line reaches Discord once.
        clean['posted'] = envelope.get('posted') in (True, 1)
        # A Discord message the mainland hands on; never posted back to Discord.
        clean['discord'] = envelope.get('discord') in (True, 1)
        if clean['discord']:
            clean['posted'] = True
        return clean

    @staticmethod
    def _public(envelope):
        public = dict(envelope)
        del public['at']
        return public
