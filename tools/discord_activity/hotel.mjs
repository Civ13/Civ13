/**
 * Hotel Delphine's side of the service (docs/hotel.md): it reads each room of the hotel once, however many pages are in
 * it, and gives every page the events that are new to it. What a guest looks like and how a movement goes is asked of
 * the game once and kept.
 */
import { GameError } from './topic.mjs';
import { spriteOf } from './sprites.mjs';

const LOOK_MS = 100;       // between two looks at a room somebody is in
const HOLD_MS = 15000;     // how long a page's request waits for something to happen
const GONE_MS = 25000;     // a page not heard of for so long has left
const HERE_MS = 5000;      // how often the game is told who is still there
const KEPT = 300;          // events kept for pages that are behind
const MAX_BODY = 1024;
const ROOM = /^[a-z0-9_-]{1,24}$/, NAME = /^[a-z0-9 :'-]{1,40}$/, LOOK = /^\d{1,9}$/;
/** What a page may ask for, and the fields that go with it. */
const DOES = { enter: { name: 'text' }, leave: {}, room: { id: 'text' }, walk: { x: 'number', y: 'number' }, use: { thing: 'text' }, say: { text: 'text' },
  dance: { name: 'text' }, gesture: { name: 'text' }, place: { thing: 'text', x: 'number', y: 'number', dir: 'number' } };

/** The game's arguments for what a guest does, or null when it isn't one of those. */
export function hotelRequest(body, player) {
  const fields = typeof body?.do === 'string' && Object.hasOwn(DOES, body.do) ? DOES[body.do] : null;
  if (!fields) return null;
  const out = { player, do: body.do };
  for (const [key, kind] of Object.entries(fields)) {
    const value = body[key];
    if (value === undefined || value === null) continue;
    if (kind === 'number' ? !Number.isInteger(value) || Math.abs(value) > 1000 : typeof value !== 'string' || value.length > 200) return null;
    out[key] = value;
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
      const events = this.number ? this.events.slice(got - oldest) : [];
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
  #rooms = new Map(); #kept = new Map();
  /** land: the world the hotel is in; root: its folder, for the game's icons. */
  constructor(game, files, land, root) { Object.assign(this, { game, files, land, root }); }

  async #port() {
    const land = (await this.game.lands()).find(l => l.id === this.land);
    if (!land) throw new GameError('offline');
    return land.port;
  }

  async read(args) { return this.game.ask(await this.#port(), 'hotel_read', args); }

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
      if (method === 'GET' && what === 'start') return [200, await this.start()];
      if (method === 'GET' && what === 'rooms') return [200, { rooms: (await this.read({ what: 'lists' })).rooms }];
      if (method === 'GET' && what === 'look' && LOOK.test(ask('id'))) return [200, await this.look(ask('id'))];
      if (method === 'GET' && what === 'move' && NAME.test(ask('name'))) return [200, await this.#once(`move ${ask('name')}`, () => this.read({ what: 'move', name: ask('name') }))];
      if (method === 'GET' && what === 'room' && ROOM.test(ask('id'))) {
        const id = ask('id');
        if (!(await this.start()).rooms.some(r => r.id === id)) return [404, { error: 'not_found' }];
        if (!this.#rooms.has(id)) this.#rooms.set(id, new Room(this, id));
        for (const room of this.#rooms.values()) if (room.id !== id) room.pages.delete(user);
        return [200, await this.#rooms.get(id).next(user, Number(ask('got')) || 0, res)];
      }
      if (method === 'POST' && what === 'do') {
        const args = hotelRequest(await readBody(MAX_BODY), user);
        return args ? [200, await this.game.ask(await this.#port(), 'hotel_do', args)] : [400, { error: 'bad_request' }];
      }
    } catch (error) {
      if (error instanceof GameError) return [200, { error: error.code, message: error.code === 'absent' ? 'You left the hotel. Come in again.' : "The hotel isn't answering right now." }];
      if (error instanceof SyntaxError || error instanceof RangeError) return [400, { error: 'bad_request' }];
      throw error;
    }
    return [404, { error: 'not_found' }];
  }
}
