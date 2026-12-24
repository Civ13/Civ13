/**
 * Civ13 inside Discord: the web page of the Discord Activity, with the live view, play and the
 * planners behind it.
 *
 *   node tools/discord_activity/server.mjs --config D:/private/discord-activity.json
 *
 * See README.md. It binds 127.0.0.1 and is reached through Discord's proxy and an HTTPS
 * tunnel. Discord signs who is asking; a request without that signature gets nothing but the
 * page itself. Standard library only, plus byond-devtools' icon reader and renderer.
 */
import { createPublicKey, randomBytes, verify } from 'node:crypto';
import { readFile, readdir, realpath } from 'node:fs/promises';
import http from 'node:http';
import https from 'node:https';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { gzipSync } from 'node:zlib';
import { Game, GameError } from './topic.mjs';
import { Hotel } from './hotel.mjs';
import { Planners, pageForFrame, planRequest } from './planners.mjs';
import { IconFiles, pngOf, spriteOf } from './sprites.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const FRAME_MS = 50;      // twenty frames a second for one viewer
const QUIET_MS = 200;     // between looks while nothing has moved for LIVELY_MS and nobody plays
const LIVELY_MS = 3000;
const UNREAD = 40;        // frames kept for a page that has not confirmed them
const HOLD_MS = 15000;    // how long a request waits for something to change
const IDLE_MS = 60000;
const MAX_VIEWERS = 20;
const SLOTS = [1, 2, 3, 4]; // character_slots_max in the game
const REJOIN_MS = 10000;  // how often a view of a saved character looks for one being played
const MAX_BODY = 1024, MAX_DESIGN = 32768, MAX_PLAY = 32768;
const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8' };
const PROFILE_ORIGIN = 'https://civ13.com';
const PROFILE_PATHS = /^\/(?:profile|card)(?:\/|$)/;
const PROFILE_ASK = ['accept', 'accept-encoding', 'accept-language', 'user-agent', 'if-none-match', 'if-modified-since'];
const PROFILE_GIVE = ['content-type', 'content-length', 'content-encoding', 'content-security-policy', 'cache-control', 'etag', 'last-modified', 'vary', 'location', 'accept-ranges', 'x-content-type-options', 'referrer-policy']; // headers passed through
const MESSAGES = {
  absent: "None of your characters is in the open in a land that is awake now.",
  absent_slot: "That character isn't in the open in a land that is awake now. They may be inside something, away or dead.",
  absent_new: 'No land that is awake takes new characters now. Try again later.',
  not_found: 'Discord did not say who you are. Close this and open it again.',
  asleep: 'Your next character starts in a land that is asleep now. Try again later.',
  offline: "The game isn't answering right now.",
  no_reply: "The game isn't answering right now.",
  unconfigured: "The game isn't set up for Discord yet.",
  unauthorized: "The game isn't letting this app in right now. It will try again in a few minutes.",
  locked_out: "The game isn't letting this app in right now. It will try again in a few minutes.",
  bad_design: "That design code couldn't be read.",
  too_large: 'There is too much in view to show here.',
  not_playing: 'You are not playing this character now.',
  watch_gone: 'The view was started again. Try once more.',
  forbidden: "This land can't be played from here yet.",
  unknown_action: "This land can't be played from here yet.",
};
const SAID = new Set(['refused', 'banned', 'review', 'closed', 'wait', 'died']); // the world says why in words a player can read
const VERIFY_MS = 30000;  // how long the bot may take to look at a BYOND profile
const DEVICE_DAYS = 400;  // the longest a browser keeps a cookie
const isId = v => typeof v === 'string' && /^[1-9]\d{16,19}$/.test(v);

/** Checks a config object and fills its defaults. */
export function checkConfig(raw) {
  const c = { port: 47302, everyone: false, servers: [], players: [], hotel: null, ...raw };
  if (!Number.isInteger(c.port) || c.port < 0 || c.port > 65535) throw new Error('port must be a port number');
  if (!isId(c.application_id)) throw new Error('application_id must be the Discord application ID');
  if (!/^[0-9a-f]{64}$/i.test(c.public_key ?? '')) throw new Error("public_key must be the application's public key (64 hex characters)");
  for (const key of ['group_root', 'devtools']) if (typeof c[key] !== 'string' || !c[key]) throw new Error(`${key} must be a folder`);
  if (typeof c.everyone !== 'boolean') throw new Error('everyone must be true or false');
  for (const key of ['servers', 'players']) if (!Array.isArray(c[key]) || !c[key].every(isId)) throw new Error(`${key} must be a list of Discord IDs`);
  if (c.hotel !== null && !(typeof c.hotel === 'string' && /^[a-z0-9_-]{1,24}$/.test(c.hotel))) throw new Error('hotel must be the id of the land the hotel is in');
  return c;
}

/** Who Discord's proxy vouches for in these headers, {user, server} (server null outside one), or null. */
export function signedUser(headers, applicationId, key, now = Date.now() / 1000) {
  const signature = headers['x-signature-ed25519'], stamp = headers['x-signature-timestamp'], sealed = headers['x-discord-proxy-payload'];
  if (![signature, stamp, sealed].every(v => typeof v === 'string' && v.length < 4096)) return null;
  try {
    const bytes = Buffer.from(sealed, 'base64');
    if (!verify(null, bytes, key, Buffer.from(signature, 'base64'))) return null;
    const who = JSON.parse(bytes.toString('utf8'));
    if (String(who.created_at) !== stamp || !(who.expires_at > now) || who.application_id !== applicationId || !isId(who.user_id)) return null;
    return { user: who.user_id, server: isId(who.guild_id) ? who.guild_id : null };
  } catch { return null; }
}

/** The device id a page's cookie holds, or null. A ban follows it, as it follows a computer in the game. */
export const deviceOf = headers => /(?:^|;\s*)civ13_device=([0-9a-f]{32})(?:;|$)/.exec(headers.cookie ?? '')?.[1] ?? null;

/** An ed25519 public key object from its 32 bytes in hex. */
export const publicKey = hex => createPublicKey({ key: Buffer.concat([Buffer.from('302a300506032b6570032100', 'hex'), Buffer.from(hex, 'hex')]), format: 'der', type: 'spki' });

const INPUTS = {
  walk: ['dir'], say: ['text'], emote: ['text'], press: ['key'], answer: ['ask', 'value'], close: ['window'], link: ['window', 'href'],
  click: ['id', 'x', 'y', 'button', 'shift', 'ctrl', 'alt', 'ix', 'iy', 'sx', 'sy'], double: ['id', 'x', 'y', 'button', 'ix', 'iy', 'sx', 'sy'],
  drag: ['id', 'x', 'y', 'to', 'tx', 'ty'], verb: ['verb', 'id', 'x', 'y', 'own'],
};
/** What a body is cut along when its limbs move (public/limbs.js). */
const MASKS = 'icons/effects/dance_masks.dmi';
const WALLS = 'icons/effects/tilt_walls.dmi'; // what raised walls are built of, for the tilted view
const MASK_STATES = ['torso', 'lower', 'lower_wide', 'head', 'r_upper', 'r_fore', 'l_upper', 'l_fore', 'r_thigh', 'r_shin', 'l_thigh', 'l_shin', 'fill', 'shadow'];
const plain = v => v === null || (typeof v === 'number' && Number.isFinite(v)) || (typeof v === 'string' && v.length <= 20000);
/** Only the fields the world knows, or null when `from` holds anything else than text and numbers. */
function pick(from, keys) {
  const out = {};
  for (const key of keys) if (from[key] !== undefined) { if (!plain(from[key])) return null; out[key] = from[key]; }
  return out;
}

/** The world's arguments for what a player sent, or null when it isn't a play request. */
export function playRequest(body) {
  const { op, inputs } = body ?? {};
  if (['start', 'stop', 'join', 'setup', 'commands'].includes(op)) return { op };
  if (op === 'menu') { const at = pick(body, ['id', 'x', 'y']); return at && { op, ...at }; }
  if (op !== 'input' || !Array.isArray(inputs) || !inputs.length || inputs.length > 12) return null;
  const rows = inputs.map(row => {
    const keys = typeof row?.do === 'string' && Object.hasOwn(INPUTS, row.do) ? INPUTS[row.do] : null, fields = keys && pick(row, keys);
    return fields && { do: row.do, ...fields };
  });
  return rows.every(Boolean) ? { op, inputs: rows } : null;
}

/** Milliseconds between two looks for each of `busy` viewers of a land that takes `rate` requests a second: the rest is for what they do. */
export const spacing = (busy, rate = 200) => Math.max(FRAME_MS, busy * 1000 / (0.6 * rate));

/**
 * One person's live view. The page keeps several requests open, and each is answered with one
 * frame, so frames keep coming however long an answer travels. A frame is only read from the
 * world while a request waits for it: a slow connection gets fewer, never late ones.
 */
class Viewer {
  constructor(app, user, slot, before, { device = null, fresh = false, ask = false, tilt = false } = {}) {
    // The world keeps one watch for each person, so their last view has to finish first.
    Object.assign(this, { app, before: before?.ran, ran: null, user, slot, device, fresh, tilt, asks: ask, at: slot, tried: 0, id: randomBytes(16).toString('hex'), number: 0, unread: new Map(), waiting: [], running: false,
      playing: false, moved: Date.now(), land: null, watch: null, icons: [], sent: new Set(), polled: 0, used: Date.now(), closed: false });
  }

  /** The character in one slot, or with none the one being played, in whichever land holds them. */
  async #look(slot) {
    const args = { discord: this.user, ...(this.device && { device: this.device }), ...(slot ? { slot } : {}), ...(this.tilt && { tilt: 1 }) };
    let last = new GameError('absent');
    for (const land of await this.app.game.lands()) {
      if (this.closed) break;
      try {
        const got = await this.app.game.frame(land.port, args);
        this.land = land; this.watch = got.watch; this.at = slot;
        return got.frame;
      } catch (error) {
        if (['not_found', 'unconfigured', 'banned'].includes(error.code)) throw error;
        // One land that doesn't answer must not hide a character who is in another.
        if (error.code !== 'absent' && last.code === 'absent') last = error;
      }
    }
    throw last;
  }

  /** Character setup for a new character, in the land the world directory names for it. */
  async #enter() {
    const args = { discord: this.user, new: 1, ...(this.device && { device: this.device }), ...(this.asks && { ask: 1 }) };
    const lands = await this.app.game.lands(), tried = new Set();
    let last = new GameError('offline'), next = lands[0];
    while (next && !this.closed) {
      tried.add(next.id);
      const land = next;
      next = lands.find(l => !tried.has(l.id));
      try {
        const got = await this.app.game.frame(land.port, args);
        this.land = land; this.watch = got.watch;
        return got.frame;
      } catch (error) {
        if (error.code === 'elsewhere') {
          next = lands.find(l => l.id === error.message && !tried.has(l.id));
          last = new GameError('asleep');
        } else if (SAID.has(error.code) || error.code === 'unconfigured') throw error;
        else if (error.code !== 'absent' || last.code === 'offline') last = error;
      }
    }
    throw last;
  }

  /** The slot that was picked. With none, the character being played, or else the first saved one. */
  async #find() {
    this.tried = Date.now();
    if (this.slot) return this.#look(this.slot);
    let last = new GameError('absent');
    for (const slot of [null, ...SLOTS]) {
      try { return await this.#look(slot); } catch (error) {
        if (['not_found', 'unconfigured', 'banned'].includes(error.code)) throw error;
        if (last.code === 'absent') last = error;
      }
    }
    throw last;
  }

  /** Milliseconds between two looks. Everyone watching one land shares what it can spare. */
  #pace() {
    if (!this.playing && Date.now() - this.moved > LIVELY_MS) return QUIET_MS;
    let busy = 0;
    for (const v of this.app.viewers.values()) if (v.running && v.land?.id === this.land?.id) busy++;
    return spacing(busy, this.app.game.rate?.(this.land?.port));
  }

  async #read() {
    const wait = this.polled + this.#pace() - Date.now();
    if (wait > 0) await new Promise(r => setTimeout(r, wait));
    this.polled = Date.now();
    if (!this.land) return this.fresh ? this.#enter() : this.#find();
    if (!this.slot && this.at && Date.now() - this.tried > REJOIN_MS) {
      this.tried = Date.now();
      try { return await this.#look(null); } catch { /* still playing none: keep watching this one */ }
    }
    try {
      return (await this.app.game.frame(this.land.port, { discord: this.user, watch: this.watch, ...(this.at ? { slot: this.at } : {}), ...(this.tilt && { tilt: 1 }) })).frame;
    } catch (error) {
      // Travelled, logged off, or the land restarted: look for them again.
      this.land = this.watch = null;
      if (this.fresh) throw error;
      // Another of their characters takes the view. With none left, the page says who died.
      return this.#find().catch(e => { throw error.code === 'died' && e.code === 'absent' ? error : e; });
    }
  }

  async #answer(frame) {
    if (frame.reset) { this.icons = []; this.sent.clear(); }
    const root = path.join(this.app.config.group_root, this.land.id), sprites = [];
    for (const row of frame.icons) this.icons.push(await this.app.files.load(root, row));
    for (const a of frame.appearances) {
      const icon = a?.icon && this.icons[a.icon - 1], key = `${a?.icon}\n${a?.icon_state}`;
      if (!icon || this.sent.has(key)) continue;
      this.sent.add(key);
      const sprite = spriteOf(icon, a.icon, a.icon_state);
      if (sprite) sprites.push(sprite);
    }
    if (frame.reset) this.masked = this.built = false;
    let masks;
    if (frame.limbs && !this.masked) {
      const icon = await this.app.files.load(root, { source: MASKS });
      this.masked = true;
      if (icon) masks = MASK_STATES.map(state => icon.findState(state) && spriteOf(icon, 0, state)).filter(Boolean);
    }
    let bricks;
    if (frame.walls && !this.built) {
      const icon = await this.app.files.load(root, { source: WALLS });
      this.built = true;
      if (icon) bricks = icon.states.map(({ name }) => spriteOf(icon, 0, name)).filter(Boolean);
    }
    const { icons, ...scene } = frame, { play } = scene, land = this.land.id;
    this.playing = Boolean(frame.playing);
    if (!frame.lobby) this.fresh = false; // the character is made: from now on it is watched like any other
    for (const [name, [source, state]] of Object.entries(play?.pictures ?? {})) this.app.pictures.set(name, { root, source, state });
    delete play?.pictures;
    for (const page of Object.values(play?.pages ?? {})) page.html = pageForFrame(page.html, `/window/${land}/`, '/game-page.js');
    return { number: ++this.number, land, ...scene, sprites, ...(masks && { masks }), ...(bricks && { bricks }) };
  }

  /** Reads frames for as long as a request waits for one. */
  async #run() {
    this.running = true;
    try {
      await this.before;
      this.before = null;
      while (this.waiting.length && !this.closed) {
        const frame = await this.#read();
        if (!frame) continue;
        this.moved = Date.now();
        const answer = await this.#answer(frame);
        this.unread.set(answer.number, answer);
        this.unread.delete(answer.number - UNREAD);
        this.waiting.shift()?.(answer);
      }
    } catch (error) {
      for (const give of this.waiting.splice(0)) give(error);
    } finally { this.running = false; }
  }

  /** The answer to a page that has every frame up to `got`: the one it says it lost, or the next one that is new. */
  async next(got, lost, res) {
    this.used = Date.now();
    for (const number of this.unread.keys()) if (number <= got) this.unread.delete(number);
    if (lost && this.unread.has(lost)) return this.unread.get(lost);
    if (lost && lost <= this.number) return { restart: true }; // too old: the page starts again
    const answer = await new Promise(resolve => {
      const leave = () => { this.waiting = this.waiting.filter(w => w !== give); resolve({ same: true }); };
      const timer = setTimeout(leave, HOLD_MS), give = value => { clearTimeout(timer); res.off('close', leave); resolve(value); };
      res.on('close', leave);
      this.waiting.push(give);
      if (!this.running) this.ran = this.#run();
    });
    this.used = Date.now();
    if (answer instanceof Error) throw answer;
    return answer;
  }

  /** Ends the view, and every request still waiting on it. */
  close() {
    this.closed = true;
    for (const give of this.waiting.splice(0)) give({ same: true });
  }

  /** Passes what a player did to the land their character is in. */
  async play(ask) {
    this.used = Date.now();
    if (!this.land) throw new GameError('absent');
    return this.app.game.play(this.land.port, { discord: this.user, watch: this.watch, ...ask });
  }
}

export async function createApp(raw, { game, profileOrigin = PROFILE_ORIGIN } = {}) {
  const config = checkConfig(raw), key = publicKey(config.public_key);
  const profile = new URL(profileOrigin);
  if (!['http:', 'https:'].includes(profile.protocol) || profile.username || profile.password) throw new Error('profileOrigin must be an http(s) origin');
  const profileBase = profile.origin;
  const devtools = path.resolve(config.devtools);
  const { decodeDmi } = await import(pathToFileURL(path.join(devtools, 'src', 'dmi.js')));
  const app = { config, game: game ?? new Game(config.group_root), files: new IconFiles(decodeDmi),
    viewers: new Map(), // Discord user ID -> their one view
    pictures: new Map() }; // file name a game window uses -> {root, source, state}
  const { viewers } = app;
  const planners = new Planners(app.game, config.group_root), planning = new Set(), verifying = new Set();
  const page = async (file, type) => ({ body: await readFile(file), type });
  const statics = { '/ingame-render.js': await page(path.join(devtools, 'src', 'ingame-render.js'), '.js') };
  for (const [folder, at] of [['public', '/'], ...config.hotel ? [['hotel', '/hotel/']] : []]) {
    const pages = path.join(HERE, folder);
    for (const name of await readdir(pages)) statics[at + (name === 'index.html' ? '' : name)] = await page(path.join(pages, name), path.extname(name));
    statics[at].body = Buffer.from(statics[at].body.toString('utf8').replace('APPLICATION_ID', config.application_id)
      .replace('<!-- hotel -->', config.hotel ? '<a href="hotel/">Hotel</a>' : ''));
  }
  const hotel = config.hotel && new Hotel(app.game, app.files, config.hotel, path.join(config.group_root, config.hotel));

  const send = (req, res, status, body, type = 'application/json; charset=utf-8', keep = 'no-store') => {
    let bytes = Buffer.isBuffer(body) ? body : Buffer.from(JSON.stringify(body));
    const headers = { 'Content-Type': type, 'Cache-Control': keep, 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer' };
    if (bytes.length > 1024 && /\bgzip\b/.test(req.headers['accept-encoding'] ?? '')) { bytes = gzipSync(bytes, { level: 4 }); headers['Content-Encoding'] = 'gzip'; }
    res.writeHead(status, { ...headers, 'Content-Length': bytes.length });
    res.end(bytes);
  };

  const nominated = headers => new Set(
    (Array.isArray(headers.connection) ? headers.connection : [headers.connection ?? ''])
      .flatMap(value => String(value).split(','))
      .map(name => name.trim().toLowerCase())
      .filter(Boolean));

  const profilePath = pathname => {
    const parts = [];
    for (const part of pathname.split('/')) {
      let decoded;
      try { decoded = decodeURIComponent(part); } catch { return null; }
      if (decoded === '.' || decoded === '..') return null;
      parts.push(encodeURIComponent(decoded));
    }
    const safe = parts.join('/');
    return PROFILE_PATHS.test(new URL(safe, profileBase).pathname) ? safe : null;
  };

  /** Public player-record pages and their assets, passed through from Civ13.com under the same paths. */
  function profileProxy(req, res, url) {
    if (req.method !== 'GET' && req.method !== 'HEAD') return send(req, res, 405, { error: 'method_not_allowed' });
    const safePath = profilePath(url.pathname);
    if (safePath === null) return send(req, res, 404, { error: 'not_found' });
    const query = [...url.searchParams].map(([key, value]) =>
      `${encodeURIComponent(key)}=${encodeURIComponent(value)}`).join('&');
    const target = new URL(`${safePath}${query ? `?${query}` : ''}`, profileBase);
    const headers = { host: target.host };
    const skipAsk = nominated(req.headers);
    for (const name of PROFILE_ASK) if (!skipAsk.has(name) && typeof req.headers[name] === 'string') headers[name] = req.headers[name];
    const client = target.protocol === 'https:' ? https : http;
    const upstream = client.request(target, { method: req.method, headers, timeout: 15000 }, answer => {
      const out = {};
      const skipGive = nominated(answer.headers);
      for (const name of PROFILE_GIVE) if (!skipGive.has(name) && answer.headers[name] !== undefined) out[name] = answer.headers[name];
      if (typeof out.location === 'string' && out.location.startsWith(profileBase + '/')) out.location = out.location.slice(profileBase.length);
      answer.on('error', () => res.destroy());
      res.writeHead(answer.statusCode ?? 502, out);
      if (req.method === 'HEAD') { answer.resume(); res.end(); } else answer.pipe(res);
    });
    upstream.on('timeout', () => upstream.destroy(new Error('timed out')));
    upstream.on('error', () => {
      if (!res.headersSent) send(req, res, 502, { error: 'upstream', message: "The player records site isn't answering right now." });
      else res.destroy();
    });
    res.on('close', () => { if (!res.writableEnded) upstream.destroy(); });
    upstream.end();
  }

  /** A file a game window asks for: a picture it was given, or its own land's scripts and styles. */
  async function windowFile(url) {
    const [, land, name] = /^\/window\/([a-z0-9_-]{1,24})\/([\w.-]{1,80})$/.exec(url) ?? [];
    const picture = app.pictures.get(name);
    if (picture) {
      const icon = await app.files.load(picture.root, { source: picture.source });
      return icon && { body: pngOf(icon, picture.state), type: 'image/png' };
    }
    const [, base, ext] = /^(civ13-tgui(?:-bootstrap)?)(?:\.[0-9a-f]{1,32})?\.(js|css)$/.exec(name ?? '') ?? [];
    if (!base) return null;
    for (const root of [path.join(config.group_root, land), path.join(HERE, '..', '..')]) {
      try { return { body: await readFile(path.join(root, 'UI', 'tgui', `${base}.${ext}`)), type: TYPES[`.${ext}`] }; } catch { /* not kept there */ }
    }
    return null;
  }

  /** One of the game's sound files, as a land has it: /sound/<land>/<path under sound/>. */
  async function soundFile(url) {
    let name;
    try { name = decodeURIComponent(url); } catch { return null; }
    const [, land, file] = /^\/sound\/([a-z0-9_-]{1,24})\/([^\\\0]{1,160}\.(?:ogg|mp3|wav))$/i.exec(name) ?? [];
    if (!file) return null;
    for (const root of [path.join(config.group_root, land), path.join(HERE, '..', '..')]) {
      try {
        const base = await realpath(path.join(root, 'sound')), at = await realpath(path.join(base, file));
        if (at.startsWith(base + path.sep)) return await readFile(at);
      } catch { /* not kept there */ }
    }
    return null;
  }

  /** Asks the first land that answers about a player's BYOND account, and waits there for the bot's word. */
  async function verified(who, ask) {
    let last = new GameError('offline');
    for (const { port } of await app.game.lands()) {
      let got;
      try { got = await app.game.play(port, { ...who, ...ask }); } catch (error) {
        if (error.code === 'refused' || error.code === 'banned') throw error;
        last = error;
        continue;
      }
      for (const until = Date.now() + VERIFY_MS; got.busy && Date.now() < until;) {
        await new Promise(r => setTimeout(r, 500));
        got = await app.game.play(port, who);
      }
      return got;
    }
    throw last;
  }

  async function readBody(req, max = MAX_BODY) {
    let text = '';
    for await (const chunk of req) { text += chunk; if (text.length > max) throw new RangeError('body'); }
    return JSON.parse(text || '{}');
  }

  async function api(req, res, url) {
    const who = signedUser(req.headers, config.application_id, key);
    if (!who) return send(req, res, 401, { error: 'signed_out', message: 'Open this from Discord. If you already did, close it and open it again.' });
    const { user, server } = who;
    if (!config.everyone && !config.servers.includes(server) && !config.players.includes(user)) return send(req, res, 403, { error: 'not_invited', message: "This app isn't open here yet." });
    if (hotel && url.pathname.startsWith('/api/hotel/')) {
      return send(req, res, ...await hotel.answer(user, req.method, url, max => readBody(req, max), res));
    }
    if (req.method === 'POST' && url.pathname === '/api/watch') {
      let slot, fresh, ask, tilt;
      try { ({ slot = null, fresh = false, ask = false, tilt = false } = await readBody(req)); } catch { return send(req, res, 400, { error: 'bad_request' }); }
      if (slot !== null && !(Number.isInteger(slot) && slot >= 1 && slot <= 16)) return send(req, res, 400, { error: 'bad_request' });
      for (const [id, v] of viewers) if (Date.now() - v.used > IDLE_MS) { v.close(); viewers.delete(id); }
      if (!viewers.has(user) && viewers.size >= MAX_VIEWERS) return send(req, res, 503, { error: 'full', message: 'Too many people are watching. Try again later.' });
      const before = viewers.get(user), viewer = new Viewer(app, user, slot, before, { device: deviceOf(req.headers), fresh: fresh === true, ask: ask === true, tilt: tilt === true });
      before?.close(); // opened again somewhere else
      viewers.set(user, viewer);
      return send(req, res, 200, { view: viewer.id });
    }
    if (req.method === 'GET' && url.pathname === '/api/frame') {
      const viewer = viewers.get(user);
      if (!viewer || viewer.id !== url.searchParams.get('view')) return send(req, res, 410, { error: 'ended', message: 'This view was opened somewhere else or timed out.' });
      try {
        return send(req, res, 200, await viewer.next(Number(url.searchParams.get('got')) || 0, Number(url.searchParams.get('lost')) || 0, res));
      } catch (error) {
        if (!(error instanceof GameError)) throw error;
        return send(req, res, 200, { waiting: error.code, message: (SAID.has(error.code) && error.message) || (MESSAGES[error.code !== 'absent' ? error.code : viewer.fresh ? 'absent_new' : viewer.slot ? 'absent_slot' : 'absent'] ?? MESSAGES.offline) });
      }
    }
    if (req.method === 'POST' && url.pathname === '/api/tilt') {
      let body;
      try { body = await readBody(req); } catch { return send(req, res, 400, { error: 'bad_request' }); }
      const viewer = viewers.get(user);
      if (!viewer || viewer.id !== body?.view) return send(req, res, 410, { error: 'ended', message: 'This view was opened somewhere else or timed out.' });
      viewer.tilt = body.tilt === true;
      return send(req, res, 200, { tilt: viewer.tilt });
    }
    if (req.method === 'POST' && url.pathname === '/api/play') {
      let body, ask = null;
      try { body = await readBody(req, MAX_PLAY); ask = playRequest(body); } catch { /* refused below */ }
      if (!ask) return send(req, res, 400, { error: 'bad_request' });
      const viewer = viewers.get(user);
      if (!viewer || viewer.id !== body.view) return send(req, res, 410, { error: 'ended', message: 'This view was opened somewhere else or timed out.' });
      try {
        return send(req, res, 200, await viewer.play(ask));
      } catch (error) {
        if (!(error instanceof GameError)) throw error;
        return send(req, res, 200, { error: error.code, message: SAID.has(error.code) && error.message || MESSAGES[error.code] || MESSAGES.offline });
      }
    }
    if (req.method === 'POST' && url.pathname === '/api/verify') {
      let name, check;
      try { ({ name = null, check = false } = await readBody(req)); } catch { return send(req, res, 400, { error: 'bad_request' }); }
      if (name !== null && !(typeof name === 'string' && name.length <= 64)) return send(req, res, 400, { error: 'bad_request' });
      if (verifying.has(user)) return send(req, res, 409, { error: 'busy', message: 'Your last request is still running.' });
      if (name !== null) verifying.add(user);
      try {
        return send(req, res, 200, await verified({ discord: user, op: 'verify' }, name === null ? {} : { name, check: check ? 1 : 0, ...(deviceOf(req.headers) && { device: deviceOf(req.headers) }) }));
      } catch (error) {
        if (!(error instanceof GameError)) throw error;
        return send(req, res, 200, { error: error.code, message: SAID.has(error.code) && error.message || MESSAGES.offline });
      } finally { if (name !== null) verifying.delete(user); }
    }
    if (req.method === 'POST' && url.pathname === '/api/plan') {
      let ask = null;
      try { ask = planRequest(await readBody(req, MAX_DESIGN)); } catch { /* refused below */ }
      if (!ask) return send(req, res, 400, { error: 'bad_request', message: 'That design is too big for one sheet.' });
      if (planning.has(user)) return send(req, res, 409, { error: 'busy' });
      planning.add(user);
      try {
        return send(req, res, 200, await planners.answer(ask));
      } catch (error) {
        if (!(error instanceof GameError)) throw error;
        return send(req, res, 200, { error: error.code, message: error.code !== 'absent' && MESSAGES[error.code] || MESSAGES.offline });
      } finally { planning.delete(user); }
    }
    return send(req, res, 404, { error: 'not_found' });
  }

  const server = http.createServer((req, res) => {
    const url = new URL(req.url, 'http://localhost');
    const file = req.method === 'GET' && Object.hasOwn(statics, url.pathname) ? statics[url.pathname] : null;
    if (file && url.pathname === '/' && !deviceOf(req.headers)) {
      res.setHeader('Set-Cookie', `civ13_device=${randomBytes(16).toString('hex')}; Path=/; Max-Age=${DEVICE_DAYS * 86400}; HttpOnly; Secure; SameSite=None; Partitioned`);
    }
    if (file) return send(req, res, 200, file.body, TYPES[file.type]);
    if (PROFILE_PATHS.test(url.pathname)) return profileProxy(req, res, url);
    if (req.method === 'GET' && url.pathname.startsWith('/plan/')) {
      return planners.picture(url.pathname).then(png => png ? send(req, res, 200, png, 'image/png') : send(req, res, 404, { error: 'not_found' }));
    }
    if (req.method === 'GET' && url.pathname.startsWith('/window/')) {
      return windowFile(url.pathname).then(file => file ? send(req, res, 200, file.body, file.type) : send(req, res, 404, { error: 'not_found' }));
    }
    if (req.method === 'GET' && url.pathname.startsWith('/sound/')) {
      return soundFile(url.pathname).then(file => file ? send(req, res, 200, file, 'audio/ogg', 'public, max-age=86400') : send(req, res, 404, { error: 'not_found' }));
    }
    if (!url.pathname.startsWith('/api/')) return send(req, res, 404, { error: 'not_found' });
    api(req, res, url).catch(error => {
      console.error('Request failed:', error?.stack ?? error); // never holds a token or who asked
      if (!res.headersSent) send(req, res, 500, { error: 'failed', message: 'Something went wrong here.' });
    });
  });
  return { server, config, viewers };
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  const given = name => process.argv.includes(name) ? process.argv[process.argv.indexOf(name) + 1] : null;
  if (!given('--config')) { console.error('Usage: node server.mjs --config <file> [--hotel <land id>]'); process.exit(2); }
  const { server, config } = await createApp({ ...JSON.parse((await readFile(given('--config'), 'utf8')).replace(/^\ufeff/, '')), ...given('--hotel') && { hotel: given('--hotel') } });
  server.listen(config.port, '127.0.0.1', () => console.log(`Civ13 in Discord: listening on 127.0.0.1:${server.address().port}`));
}
