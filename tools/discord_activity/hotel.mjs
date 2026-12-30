/**
 * Hotel Delphine's side of the service (docs/hotel.md): it reads each room of the hotel once, however many pages are in
 * it, and gives every page the events that are new to it. What a guest looks like and how a movement goes is asked of
 * the game once and kept.
 */
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { GameError } from './topic.mjs';
import { knowGuest } from './guest_names.mjs';
import { spriteOf } from './sprites.mjs';

const LOOK_MS = 100;       // between two looks at a room somebody is in
const HOLD_MS = 15000;     // how long a page's request waits for something to happen
const GONE_MS = 25000;     // a page not heard of for so long has left
const HERE_MS = 5000;      // how often the game is told who is still there
const KEPT = 300;          // events kept for pages that are behind
const MAX_BODY = 4096;
const HALL_FOOT = 40;      // how far up a hall's furniture stands in its pictures (FOOT in tests/sprites/create_hotel_hall_models.py)
const ROOM = /^[a-z0-9_-]{1,48}$/, NAME = /^[a-z0-9 :'-]{1,40}$/, LOOK = /^\d{1,9}$/, HEX_COLOUR = /^#[0-9a-f]{6}$/i;
const INVALID = Symbol('invalid');
const LOOK_FIELDS = {
  woman: 'bool',
  skin: 'text_or_number',
  hair: 'text',
  hair_colour: 'text',
  hair_design: 'hair_design',
  facial_hair: 'text',
  facial_colour: 'hex_or_empty',
  eye_colour: 'hex_or_empty',
  outfit: 'text_or_number',
  custom_under: 'text',
  under_fabric: 'text',
  suit: 'text',
  shoes: 'text',
  head: 'text',
  glasses: 'text',
  neck: 'text',
  neck_colour: 'hex_or_empty',
  gloves: 'text',
  belt: 'text',
  badge: 'text',
};
const PREVIEW_FIELDS = { ...LOOK_FIELDS, drink: 'text' };
/** What a page may ask for, and the fields that go with it. */
const DOES = {
  // Core
  enter: { name: 'text', room: 'text' },
  leave: {},
  room: { id: 'text' },
  walk: { x: 'number', y: 'number', z: 'number' },
  use: { thing: 'text', drink: 'text' },
  say: { text: 'text' },
  dance: { name: 'text' },
  gesture: { name: 'text' },
  place: { thing: 'text', x: 'number', y: 'number', dir: 'number' },
  // Phase 1: identity & moderation
  set_look: LOOK_FIELDS,
  save_look: { slot_name: 'text', ...LOOK_FIELDS },
  delete_look: { slot_id: 'text' },
  mod_mute: { target: 'text', minutes: 'minutes', reason: 'text' },
  mod_unmute: { target: 'text' },
  mod_kick: { target: 'text', reason: 'text' },
  mod_ban: { target: 'text', reason: 'text' },
  mod_unban: { target: 'text' },
  report: { target: 'text', reason: 'text' },
  // Phase 2: personal rooms & decorating
  create_room: { name: 'text', size: 'text', wall: 'text', floor: 'text' },
  delete_room: { id: 'text' },
  room_settings: { id: 'text', name: 'text', wall: 'text', floor: 'text', access: 'text', arrange: 'bool', max_guests: 'number', rugs: 'rugs' },
  doorbell_reply: { room: 'text', target: 'text', allow: 'bool' },
  room_kick: { target: 'text' },
  add_thing: { kind: 'text', x: 'number', y: 'number', dir: 'number' },
  remove_thing: { thing: 'text' },
  // Phase 3: atmosphere, audio & social QoL
  whisper: { target: 'text', text: 'text' },
  typing: { active: 'bool' },
  friend_add: { target: 'text' },
  friend_remove: { target: 'text' },
  radio_station: { station: 'text' },
  piano_note: { note: 'text_or_number' },
  // Phase 4: minigames & crossover
  roll_dice: { sides: 'number' },
  ttt_join: { thing: 'text' },
  ttt_move: { cell: 'number' },
  ttt_reset: {},
  cards_sit: { thing: 'text', game: 'text' },
  jukebox_add: { track: 'text' },
  jukebox_skip: {},
  dance_prompt: { dance: 'text' },
};
const MOD_ACTIONS = new Set(['mod_mute', 'mod_unmute', 'mod_kick', 'mod_ban', 'mod_unban']);
const MOD_AWARE_ACTIONS = new Set(['room', 'place', 'delete_room', 'room_settings', 'doorbell_reply', 'room_kick', 'add_thing', 'remove_thing']);

function cleanField(kind, value) {
  if (kind === 'text') return typeof value === 'string' && value.length <= 200 ? value : INVALID;
  if (kind === 'number') return Number.isInteger(value) && Math.abs(value) <= 1000 ? value : INVALID;
  if (kind === 'minutes') return Number.isInteger(value) && value >= 1 && value <= 525600 ? value : INVALID;
  if (kind === 'bool') return typeof value === 'boolean' ? value : (value === 0 || value === 1 ? Boolean(value) : INVALID);
  if (kind === 'text_or_number') {
    if (typeof value === 'string' && value.length <= 200) return value;
    if (Number.isInteger(value) && Math.abs(value) <= 1000) return value;
    return INVALID;
  }
  if (kind === 'hex_or_empty') {
    if (value === '') return '';
    return typeof value === 'string' && HEX_COLOUR.test(value) ? value.toLowerCase() : INVALID;
  }
  if (kind === 'hair_design') {
    if (value === '' || (Array.isArray(value) && value.length === 0)) return [];
    if (!Array.isArray(value) || value.length !== 3) return INVALID;
    const out = [];
    for (const part of value) {
      if (typeof part !== 'string' || !part.length || part.length > 64) return INVALID;
      out.push(part);
    }
    return out;
  }
  if (kind === 'rugs') {
    if (!Array.isArray(value) || value.length > 16) return INVALID;
    const out = [];
    for (const rug of value) {
      if (!Array.isArray(rug) || rug.length !== 6) return INVALID;
      const [x, y, w, d, c1, c2] = rug;
      if (![x, y, w, d].every(n => Number.isInteger(n) && n >= 1 && n <= 100)) return INVALID;
      if (typeof c1 !== 'string' || !HEX_COLOUR.test(c1) || typeof c2 !== 'string' || !HEX_COLOUR.test(c2)) return INVALID;
      out.push([x, y, w, d, c1, c2]);
    }
    return out;
  }
  return INVALID;
}

/** Whether a room event may be delivered to `player` (defense-in-depth against private event leaks). */
function visibleTo(event, player) {
  const kind = Array.isArray(event) ? event[1] : null;
  if (kind === 'whisper') return event[3] === player || event[5] === player;
  if (kind === 'doorbell' || kind === 'doorbell_result') return false;
  return true;
}

/** Validates a look preview payload without changing room state. */
export function cleanPreviewLook(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) return null;
  const out = {};
  for (const [key, kind] of Object.entries(PREVIEW_FIELDS)) {
    const value = body[key];
    if (value === undefined || value === null) continue;
    const clean = cleanField(kind, value);
    if (clean === INVALID) return null;
    out[key] = clean;
  }
  return out;
}

/** The game's arguments for what a guest does, or null when it isn't one of those. */
export function hotelRequest(body, player, { isMod = false, accolades = null } = {}) {
  const fields = typeof body?.do === 'string' && Object.hasOwn(DOES, body.do) ? DOES[body.do] : null;
  if (!fields) return null;
  const out = { player, do: body.do };
  for (const [key, kind] of Object.entries(fields)) {
    const value = body[key];
    if (value === undefined || value === null) continue;
    const clean = cleanField(kind, value);
    if (clean === INVALID) return null;
    out[key] = clean;
  }
  if (body.do === 'enter') {
    out.is_mod = Boolean(isMod);
    if (Array.isArray(accolades)) {
      const clean = accolades.filter(a => typeof a === 'string' && a.length > 0 && a.length <= 64).slice(0, 32);
      if (clean.length) out.accolades = clean;
    }
  } else if (MOD_ACTIONS.has(body.do)) {
    out.is_mod = Boolean(isMod);
  } else if (MOD_AWARE_ACTIONS.has(body.do) && isMod) {
    out.is_mod = true;
  }
  return out;
}

/** One room as the game last told of it. */
class Room {
  constructor(hotel, id) { Object.assign(this, { hotel, id, number: 0, events: [], now: 0, at: 0, pages: new Map(), waiting: new Set(), running: false, told: 0 }); }

  /** The world's clock now, in tenths of a second. */
  get clock() { return this.now + (Date.now() - this.at) / 100; }

  async #ask(after) {
    const args = { what: 'room', id: this.id, after };
    if (Date.now() - this.told > HERE_MS) { this.told = Date.now(); args.here = [...this.pages.keys()]; }
    const news = await this.hotel.read(args);
    Object.assign(this, { now: news.now, at: Date.now() });
    return news;
  }

  /** Follows the room for as long as somebody is in it. */
  async #run() {
    if (this.running) return;
    this.running = true;
    try {
      for (;;) {
        for (const [player, seen] of this.pages) if (Date.now() - seen > GONE_MS) this.pages.delete(player);
        if (!this.pages.size) break;
        const began = Date.now(), news = await this.#ask(this.number);
        if (news.whole) this.events = []; // the first look, or the game was started again
        else this.events.push(...news.events ?? []); // the game leaves an empty list out
        this.events.splice(0, this.events.length - KEPT);
        if (news.whole || news.events?.length) { this.number = news.number; this.#wake(); }
        await new Promise(r => setTimeout(r, Math.max(10, LOOK_MS - (Date.now() - began))));
      }
    } catch (error) { this.number = 0; this.events = []; this.#wake(error); }
    this.running = false;
  }

  #wake(error = null) { for (const give of [...this.waiting]) give(error); }

  /** What is new to a page that has every event up to `got`; the whole room when it has none. */
  async next(player, got, res) {
    this.pages.set(player, Date.now());
    this.#run();
    if (!got) { const { whole, number, now } = await this.#ask(0); return { number, now, whole }; }
    for (let turn = 0; ; turn++) {
      const oldest = this.number - this.events.length;
      if (this.number && (got > this.number || got < oldest)) { const { whole, number, now } = await this.#ask(0); return { number, now, whole }; }
      const rawEvents = this.number ? this.events.slice(got - oldest) : [];
      const events = rawEvents.filter(e => visibleTo(e, player));
      if (events.length || turn) return { number: Math.max(got, this.number), now: this.clock, events };
      await new Promise((resolve, reject) => {
        const done = error => { clearTimeout(timer); this.waiting.delete(done); res.off('close', done); if (error instanceof Error) reject(error); else resolve(); };
        const timer = setTimeout(done, HOLD_MS);
        res.on('close', done);
        this.waiting.add(done);
      });
      this.pages.set(player, Date.now());
    }
  }
}

export class Hotel {
  #rooms = new Map(); #kept = new Map(); #knownRooms = new Set(); #refreshingRooms = null; #moderators = new Set(); #accolades = null;
  /** land: the world the hotel is in; root: its folder, for the game's icons. */
  constructor(game, files, land, root, options = {}) {
    const envMods = (process.env.HOTEL_MODERATORS ?? '').split(',').map(s => s.trim()).filter(Boolean);
    const mods = options.moderators !== undefined ? options.moderators : envMods;
    Object.assign(this, { game, files, land, root });
    this.#moderators = new Set(Array.isArray(mods) ? mods.map(String) : []);
    this.#accolades = typeof options.accolades === 'function' ? options.accolades : null;
  }

  /** Whether `user` is configured as a Hotel Delphine moderator on this host. */
  isMod(user) { return this.#moderators.has(String(user)); }

  async #port() {
    const land = (await this.game.lands()).find(l => l.id === this.land);
    if (!land) throw new GameError('offline');
    return land.port;
  }

  async read(args) { return this.game.ask(await this.#port(), 'hotel_read', args); }

  /** Refreshes the live room list from the game, coalescing concurrent lookups. */
  async #refreshRooms() {
    if (!this.#refreshingRooms) {
      this.#refreshingRooms = this.read({ what: 'lists' })
        .then(lists => {
          const rooms = Array.isArray(lists?.rooms) ? lists.rooms : [];
          this.#knownRooms = new Set(rooms.map(r => r?.id).filter(id => typeof id === 'string'));
          return rooms;
        })
        .finally(() => { this.#refreshingRooms = null; });
    }
    return this.#refreshingRooms;
  }

  async #hasRoom(id) {
    if (this.#knownRooms.has(id)) return true;
    await this.#refreshRooms();
    return this.#knownRooms.has(id);
  }

  /** An answer that never changes is asked for once. */
  #once(key, make) {
    if (!this.#kept.has(key)) {
      const made = make();
      this.#kept.set(key, made);
      made.catch(() => this.#kept.delete(key));
      if (this.#kept.size > 2000) this.#kept.delete(this.#kept.keys().next().value);
    }
    return this.#kept.get(key);
  }

  /** The pictures of every state of an icon file: {state: sprite}. */
  async #states(source) {
    const icon = await this.files.load(this.root, { source });
    return icon ? Object.fromEntries(icon.states.map(s => [s.name, spriteOf(icon, 0, s.name)])) : {};
  }

  /** Everything a page needs before it can draw: rooms, dances, gestures, furniture and walls. */
  start() {
    return this.#once('start', async () => {
      const lists = await this.read({ what: 'lists' });
      return { ...lists, things: await this.#states('icons/effects/hotel_models.dmi'), walls: await this.#states('icons/effects/hotel_walls.dmi') };
    });
  }

  /** The furniture that only halls have, as one picture: rows of cells with every state's four ways (south, north, east, west). */
  hall() {
    return this.#once('hall', async () => {
      const source = path.join(this.root, 'icons', 'effects', 'hotel_hall.dmi'), icon = await this.files.load(this.root, { source: 'icons/effects/hotel_hall.dmi' });
      if (!icon) throw new GameError('no_reply');
      return { width: icon.width, height: icon.height, foot: HALL_FOOT, states: icon.states.map(s => s.name), png: (await readFile(source)).toString('base64') };
    });
  }

  /** A guest's limbs: {pieces: {limb: sprite}, hem, wide, held}. */
  look(id) {
    return this.#once(`look ${id}`, async () => {
      let answer = null;
      // New clothes take the game a moment to cut into limbs.
      for (let tries = 0; !answer; tries++) {
        try { answer = await this.read({ what: 'look', id }); }
        catch (error) { if (error.code !== 'absent' || tries >= 20) throw error; await new Promise(r => setTimeout(r, 250)); }
      }
      const { icon: base64, held, ...rest } = answer;
      const icon = await this.files.load(this.root, { base64 });
      if (!icon) throw new GameError('no_reply');
      const pieces = Object.fromEntries(icon.states.map(s => [s.name, spriteOf(icon, 0, s.name)]));
      const inHand = held && await this.files.load(this.root, held.icon ? { base64: held.icon } : { source: held.source });
      return { ...rest, pieces, held: inHand ? { x: held.x, y: held.y, holds: held.holds, sprite: spriteOf(inHand, 0, held.state) } : null };
    });
  }

  /** Answers a page's request, already known to be from `user`. Returns [status, body]. */
  async answer(user, method, url, readBody, res) {
    const what = url.pathname.slice('/api/hotel/'.length), ask = name => url.searchParams.get(name) ?? '';
    try {
      if (method === 'GET' && what === 'start') {
        const base = await this.start();
        if (Array.isArray(base.rooms)) for (const r of base.rooms) if (typeof r?.id === 'string') this.#knownRooms.add(r.id);
        return [200, { ...base, is_mod: this.isMod(user) }];
      }
      if (method === 'GET' && what === 'hall') return [200, await this.hall()];
      if (method === 'GET' && what === 'rooms') return [200, { rooms: await this.#refreshRooms() }];
      if (method === 'GET' && what === 'look' && LOOK.test(ask('id'))) return [200, await this.look(ask('id'))];
      if (method === 'GET' && what === 'move' && NAME.test(ask('name'))) return [200, await this.#once(`move ${ask('name')}`, () => this.read({ what: 'move', name: ask('name') }))];
      if (method === 'GET' && what === 'profile') {
        const profile = await this.read({ what: 'profile', player: user });
        return [200, { ...profile, is_mod: this.isMod(user) }];
      }
      if (method === 'POST' && what === 'preview') {
        const body = await readBody(MAX_BODY);
        const look = cleanPreviewLook(body);
        if (!look) return [400, { error: 'bad_request' }];
        const reply = await this.read({ what: 'preview', player: user, look });
        return [200, reply];
      }
      if (method === 'GET' && what === 'friends') return [200, await this.read({ what: 'friends', player: user })];
      if (method === 'GET' && what === 'whispers') {
        const after = Math.max(0, Number(ask('after') || ask('got')) || 0);
        return [200, await this.read({ what: 'whispers', player: user, after })];
      }
      if (method === 'GET' && what === 'doorbells') {
        const room = ask('room');
        if (!ROOM.test(room)) return [400, { error: 'bad_request' }];
        return [200, await this.read({ what: 'doorbells', player: user, room, is_mod: this.isMod(user) ? 1 : 0 })];
      }
      if (method === 'GET' && what === 'modlog') {
        if (!this.isMod(user)) return [403, { error: 'forbidden', message: 'Moderators only.' }];
        return [200, await this.read({ what: 'modlog', player: user, is_mod: 1 })];
      }
      if (method === 'GET' && what === 'room' && ROOM.test(ask('id'))) {
        const id = ask('id');
        if (!(await this.#hasRoom(id))) return [404, { error: 'not_found' }];
        if (!this.#rooms.has(id)) this.#rooms.set(id, new Room(this, id));
        for (const room of this.#rooms.values()) if (room.id !== id) room.pages.delete(user);
        try {
          return [200, await this.#rooms.get(id).next(user, Number(ask('got')) || 0, res)];
        } catch (error) {
          if (error instanceof GameError && (error.code === 'not_found' || error.code === 'bad_request')) {
            this.#knownRooms.delete(id);
            this.#rooms.delete(id);
            return [404, { error: 'not_found' }];
          }
          throw error;
        }
      }
      if (method === 'POST' && what === 'do') {
        const body = await readBody(MAX_BODY);
        const isMod = this.isMod(user);
        if (typeof body?.do === 'string' && MOD_ACTIONS.has(body.do) && !isMod) {
          return [403, { error: 'forbidden', message: 'Moderators only.' }];
        }
        const accolades = body?.do === 'enter' && this.#accolades ? await this.#accolades(user).catch(() => null) : null;
        const args = hotelRequest(body, user, { isMod, accolades });
        if (!args) return [400, { error: 'bad_request' }];
        const reply = await this.game.ask(await this.#port(), 'hotel_do', args);
        if (args.do === 'enter' && typeof reply?.profile?.name === 'string') knowGuest(user, reply.profile.name);
        if (args.do === 'create_room' && typeof reply?.room === 'string' && ROOM.test(reply.room)) {
          this.#knownRooms.add(reply.room);
        } else if (args.do === 'delete_room' && !reply?.error && !reply?.said && typeof args.id === 'string') {
          this.#knownRooms.delete(args.id);
          this.#rooms.delete(args.id);
        }
        return [200, reply];
      }
    } catch (error) {
      if (error instanceof GameError) {
        if (error.code === 'forbidden') return [403, { error: 'forbidden', message: error.message && error.message !== 'forbidden' ? error.message : 'Not allowed.' }];
        return [200, { error: error.code, message: error.code === 'absent' ? 'You left the hotel. Come in again.' : (error.message && error.message !== error.code ? error.message : "The hotel isn't answering right now.") }];
      }
      if (error instanceof SyntaxError || error instanceof RangeError) return [400, { error: 'bad_request' }];
      throw error;
    }
    return [404, { error: 'not_found' }];
  }
}
