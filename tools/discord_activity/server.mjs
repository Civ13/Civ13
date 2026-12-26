/**
 * Civ13 inside Discord: the web page of the Discord Activity, with the live view, play and the
 * planners behind it.
 *
 *   node tools/discord_activity/server.mjs --config D:/private/discord-activity.json
 *
 * See README.md. It binds 127.0.0.1 and is reached through Discord's proxy and an HTTPS
 * tunnel. Inside Discord the proxy signs who is asking; in a browser the visitor signs in
 * with Discord over OAuth2 (PKCE, no client secret) and gets a signed session cookie.
 * Standard library only, plus byond-devtools' icon reader and renderer.
 */
import { createHash, createHmac, createPublicKey, randomBytes, timingSafeEqual, verify } from 'node:crypto';
import { readFile, readdir, realpath, stat } from 'node:fs/promises';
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
const GAME_ID = /^[a-z0-9_-]{1,24}$/;
const DEFAULT_GAME_ID = 'civ13';
const DEFAULT_TGUI_DIR = 'UI/tgui';
const DEFAULT_TGUI_REGEX = '^(civ13-tgui(?:-bootstrap)?)(?:\\.[0-9a-f]{1,32})?\\.(js|css)$';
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
const DISCORD_API = 'https://discord.com/api/v10';
const DISCORD_AUTHORIZE = 'https://discord.com/oauth2/authorize';
const OAUTH_TIMEOUT_MS = 15000;
const OAUTH_STATE_MS = 10 * 60 * 1000;
const SESSION_DAYS = 7;
const SESSION_COOKIE = 'civ13_session';
const STATE_COOKIE = 'civ13_oauth_state';
const isId = v => typeof v === 'string' && /^[1-9]\d{16,19}$/.test(v);
const safeNext = value => typeof value === 'string' && value.startsWith('/') && !value.startsWith('//') &&
  !/[\u0000-\u001f\\]/.test(value) && value.length <= 512 ? value : '/';

function checkTguiDir(dir) {
  if (typeof dir !== 'string' || !dir || dir.includes('\0') || path.isAbsolute(dir) || /^[A-Za-z]:/.test(dir)) {
    throw new Error('tgui_dir must be a relative folder inside the game root');
  }
  const parts = dir.replace(/[\\/]+$/, '').split(/[\\/]+/);
  if (parts.some(part => !part || part === '.' || part === '..')) {
    throw new Error('tgui_dir must be a relative folder without .. segments');
  }
  return parts.join('/');
}

function checkTguiRegex(pattern) {
  if (typeof pattern !== 'string' || !pattern || pattern.length > 200) {
    throw new Error('tgui_regex must be a pattern up to 200 characters');
  }
  if (!pattern.startsWith('^') || !pattern.endsWith('$')) {
    throw new Error('tgui_regex must be anchored with ^ and $');
  }
  if (/\(\?[=!<>]/.test(pattern) || /\\[1-9]/.test(pattern) || /\([^)]*[+*][^)]*\)\s*[+*{]/.test(pattern) || /[+*]\s*[+*?{]/.test(pattern)) {
    throw new Error('tgui_regex contains an unsafe pattern');
  }
  try { new RegExp(pattern); } catch { throw new Error('tgui_regex must be a valid regular expression'); }
  return pattern;
}

function checkGameEntry(id, entry) {
  if (!GAME_ID.test(id)) throw new Error(`game id "${id}" must match ${GAME_ID}`);
  if (!entry || typeof entry !== 'object' || Array.isArray(entry)) throw new Error(`games.${id} must be an object`);
  const name = entry.name === undefined ? id : entry.name;
  if (typeof name !== 'string' || !name.trim() || name.length > 64) throw new Error(`games.${id}.name must be a short string`);
  if (typeof entry.group_root !== 'string' || !entry.group_root) throw new Error(`games.${id}.group_root must be a folder`);
  const tokenFile = entry.token_file ?? null;
  if (tokenFile !== null && (typeof tokenFile !== 'string' || !tokenFile || tokenFile.includes('\0'))) {
    throw new Error(`games.${id}.token_file must be a file path`);
  }
  const tguiDir = checkTguiDir(entry.tgui_dir ?? DEFAULT_TGUI_DIR);
  const tguiRegex = checkTguiRegex(entry.tgui_regex ?? DEFAULT_TGUI_REGEX);
  const slots = entry.slots === undefined ? [...SLOTS] : entry.slots;
  if (!Array.isArray(slots) || !slots.every(s => Number.isInteger(s) && s >= 1 && s <= 16)) {
    throw new Error(`games.${id}.slots must be a list of slot numbers (1-16)`);
  }
  const planners = entry.planners === undefined ? true : entry.planners;
  if (typeof planners !== 'boolean') throw new Error(`games.${id}.planners must be true or false`);
  let singleWorld = null;
  if (entry.single_world !== undefined && entry.single_world !== null) {
    const sw = entry.single_world;
    if (typeof sw !== 'object' || Array.isArray(sw)) throw new Error(`games.${id}.single_world must be { id, port }`);
    if (typeof sw.id !== 'string' || !GAME_ID.test(sw.id)) throw new Error(`games.${id}.single_world.id must match ${GAME_ID}`);
    if (!Number.isInteger(sw.port) || sw.port < 1 || sw.port > 65535) throw new Error(`games.${id}.single_world.port must be a port number (1-65535)`);
    singleWorld = { id: sw.id, port: sw.port };
  }
  return { name, group_root: entry.group_root, token_file: tokenFile, tgui_dir: tguiDir, tgui_regex: tguiRegex, slots: [...slots], planners, single_world: singleWorld };
}

/** Checks a config object and fills its defaults. */
export function checkConfig(raw) {
  const c = { port: 47302, everyone: false, servers: [], players: [], hotel: null, hotel_root: null, public_url: null, ...raw };
  if (!Number.isInteger(c.port) || c.port < 0 || c.port > 65535) throw new Error('port must be a port number');
  if (!isId(c.application_id)) throw new Error('application_id must be the Discord application ID');
  if (!/^[0-9a-f]{64}$/i.test(c.public_key ?? '')) throw new Error("public_key must be the application's public key (64 hex characters)");
  if (typeof c.devtools !== 'string' || !c.devtools) throw new Error('devtools must be a folder');
  if (c.games === undefined) {
    if (typeof c.group_root !== 'string' || !c.group_root) throw new Error('group_root must be a folder');
    c.games = { [DEFAULT_GAME_ID]: checkGameEntry(DEFAULT_GAME_ID, { name: 'Civ13', group_root: c.group_root, tgui_dir: DEFAULT_TGUI_DIR, tgui_regex: DEFAULT_TGUI_REGEX, slots: [...SLOTS], planners: true }) };
  } else {
    if (!c.games || typeof c.games !== 'object' || Array.isArray(c.games)) throw new Error('games must be an object mapping game ids to settings');
    const entries = Object.entries(c.games);
    if (!entries.length) throw new Error('games must contain at least one game');
    const normalized = {};
    for (const [id, entry] of entries) normalized[id] = checkGameEntry(id, entry);
    c.games = normalized;
    if (c.group_root === undefined) c.group_root = normalized[entries[0][0]].group_root;
    else if (typeof c.group_root !== 'string' || !c.group_root) throw new Error('group_root must be a folder');
  }
  if (typeof c.everyone !== 'boolean') throw new Error('everyone must be true or false');
  for (const key of ['servers', 'players']) if (!Array.isArray(c[key]) || !c[key].every(isId)) throw new Error(`${key} must be a list of Discord IDs`);
  if (c.hotel !== null && !(typeof c.hotel === 'string' && GAME_ID.test(c.hotel))) throw new Error('hotel must be the id of the land the hotel is in');
  if (c.hotel_root !== null && (typeof c.hotel_root !== 'string' || !c.hotel_root)) throw new Error('hotel_root must be a folder');
  if (c.public_url !== null) {
    if (typeof c.public_url !== 'string') throw new Error('public_url must be an http(s) address');
    let url;
    try { url = new URL(c.public_url); } catch { throw new Error('public_url must be an http(s) address'); }
    if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password || url.search || url.hash || (url.pathname !== '/' && url.pathname !== '')) {
      throw new Error('public_url must be an http(s) address like https://discord-app.example.com');
    }
    c.public_url = url.origin;
  }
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

/** One cookie's value from a request's Cookie header, or null. */
export function cookieOf(headers, name) {
  for (const part of String(headers.cookie ?? '').split(';')) {
    const at = part.indexOf('=');
    if (at > 0 && part.slice(0, at).trim() === name) return part.slice(at + 1).trim();
  }
  return null;
}

/** The Discord OAuth2 calls browser sign-in makes: PKCE code exchange, then the user and their servers. */
export class DiscordOAuth {
  constructor(applicationId, { apiBase = DISCORD_API, authorizeBase = DISCORD_AUTHORIZE, fetch: fetchImpl = globalThis.fetch } = {}) {
    this.applicationId = applicationId;
    this.apiBase = apiBase.replace(/\/+$/, '');
    this.authorizeBase = authorizeBase;
    this.fetch = fetchImpl;
  }

  /** The URL the browser is sent to so Discord can sign the visitor in. */
  authorizeUrl({ redirectUri, state, challenge, guilds = false }) {
    const url = new URL(this.authorizeBase);
    const query = {
      response_type: 'code', client_id: this.applicationId, scope: guilds ? 'identify guilds' : 'identify',
      redirect_uri: redirectUri, state, code_challenge: challenge, code_challenge_method: 'S256',
    };
    for (const [key, value] of Object.entries(query)) url.searchParams.set(key, value);
    return url.href.replace(/\+/g, '%20');
  }

  async #json(url, options = {}, maxChars = 65536) {
    const response = await this.fetch(url, { ...options, signal: AbortSignal.timeout(OAUTH_TIMEOUT_MS) });
    const text = await response.text();
    if (text.length > maxChars) throw new Error('Discord answer too large');
    let body = null;
    try { body = JSON.parse(text); } catch { /* not JSON */ }
    return { ok: response.ok, status: response.status, body };
  }

  /** Trades the one-time code for an access token, or null when Discord refuses it. */
  async exchange({ code, redirectUri, verifier }) {
    const form = new URLSearchParams({ client_id: this.applicationId, grant_type: 'authorization_code', code, redirect_uri: redirectUri, code_verifier: verifier });
    const answer = await this.#json(`${this.apiBase}/oauth2/token`, {
      method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded', Accept: 'application/json', 'User-Agent': 'Civ13DiscordActivity (civ13, 1)' }, body: form.toString(),
    });
    return answer.ok && typeof answer.body?.access_token === 'string' && answer.body.access_token.length > 0 && answer.body.access_token.length <= 512 ? answer.body.access_token : null;
  }

  /** The Discord user behind an access token, or null. */
  async user(accessToken) {
    const answer = await this.#json(`${this.apiBase}/users/@me`, { headers: { Authorization: `Bearer ${accessToken}`, Accept: 'application/json', 'User-Agent': 'Civ13DiscordActivity (civ13, 1)' } });
    return answer.ok && isId(answer.body?.id) ? answer.body.id : null;
  }

  /** The IDs of the Discord servers the user is in, or null when Discord does not answer. */
  async guilds(accessToken) {
    const answer = await this.#json(`${this.apiBase}/users/@me/guilds`, { headers: { Authorization: `Bearer ${accessToken}`, Accept: 'application/json', 'User-Agent': 'Civ13DiscordActivity (civ13, 1)' } }, 1024 * 1024);
    return answer.ok && Array.isArray(answer.body) ? answer.body.map(row => row?.id).filter(isId) : null;
  }
}

/** An ed25519 public key object from its 32 bytes in hex. */
export const publicKey = hex => createPublicKey({ key: Buffer.concat([Buffer.from('302a300506032b6570032100', 'hex'), Buffer.from(hex, 'hex')]), format: 'der', type: 'spki' });

const INPUTS = {
  walk: ['dir'], say: ['text'], emote: ['text'], press: ['key'], answer: ['ask', 'value'], close: ['window'], link: ['window', 'href'],
  click: ['id', 'x', 'y', 'button', 'shift', 'ctrl', 'alt', 'ix', 'iy', 'sx', 'sy'], double: ['id', 'x', 'y', 'button', 'ix', 'iy', 'sx', 'sy'],
  drag: ['id', 'x', 'y', 'to', 'tx', 'ty'], verb: ['verb', 'id', 'x', 'y', 'own', 'onto'],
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
  constructor(app, gameEntry, user, slot, before, { device = null, fresh = false, ask = false, tilt = false } = {}) {
    // The world keeps one watch for each person, so their last view has to finish first.
    Object.assign(this, { app, gameId: gameEntry.id, gameConfig: gameEntry.config, game: gameEntry.game,
      before: before?.ran, ran: null, user, slot, device, fresh, tilt, asks: ask, at: slot, tried: 0, id: randomBytes(16).toString('hex'), number: 0, unread: new Map(), waiting: [], running: false,
      playing: false, moved: Date.now(), land: null, watch: null, icons: [], sent: new Set(), polled: 0, used: Date.now(), closed: false });
  }

  /** The character in one slot, or with none the one being played, in whichever land holds them. */
  async #look(slot) {
    const args = { discord: this.user, ...(this.device && { device: this.device }), ...(slot ? { slot } : {}), ...(this.tilt && { tilt: 1 }) };
    let last = new GameError('absent');
    for (const land of await this.game.lands()) {
      if (this.closed) break;
      try {
        const got = await this.game.frame(land.port, args);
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
    const lands = await this.game.lands(), tried = new Set();
    let last = new GameError('offline'), next = lands[0];
    while (next && !this.closed) {
      tried.add(next.id);
      const land = next;
      next = lands.find(l => !tried.has(l.id));
      try {
        const got = await this.game.frame(land.port, args);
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
    const slots = this.gameConfig.slots.length ? [null, ...this.gameConfig.slots] : [null];
    for (const slot of slots) {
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
    for (const v of this.app.viewers.values()) if (v.running && v.gameId === this.gameId && v.land?.id === this.land?.id) busy++;
    return spacing(busy, this.game.rate?.(this.land?.port));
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
      return (await this.game.frame(this.land.port, { discord: this.user, watch: this.watch, ...(this.at ? { slot: this.at } : {}), ...(this.tilt && { tilt: 1 }) })).frame;
    } catch (error) {
      // Travelled, logged off, or the land restarted: look for them again.
      this.land = this.watch = null;
      if (this.fresh) throw error;
      // Another of their characters takes the view. With none left, the page says who died.
      return this.#find().catch(e => { throw error.code === 'died' && e.code === 'absent' ? error : e; });
    }
  }

  async #landRoot() {
    const nested = path.join(this.gameConfig.group_root, this.land.id);
    if (!this.gameConfig.single_world) return nested;
    try { if ((await stat(nested)).isDirectory()) return nested; } catch { /* single checkout directly at group_root */ }
    return this.gameConfig.group_root;
  }

  async #answer(frame) {
    if (frame.reset) { this.icons = []; this.sent.clear(); }
    const root = await this.#landRoot(), sprites = [];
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
    for (const [name, [source, state]] of Object.entries(play?.pictures ?? {})) this.app.pictures.set(`${this.gameId}/${land}/${name}`, { root, source, state });
    delete play?.pictures;
    const windowBase = this.gameId === this.app.defaultGameId ? `/window/${land}/` : `/window/${this.gameId}/${land}/`;
    for (const page of Object.values(play?.pages ?? {})) page.html = pageForFrame(page.html, windowBase, '/game-page.js');
    return { number: ++this.number, game: this.gameId, land, ...scene, sprites, ...(masks && { masks }), ...(bricks && { bricks }) };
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
    return this.game.play(this.land.port, { discord: this.user, watch: this.watch, ...ask });
  }
}

export async function createApp(raw, { game, profileOrigin = PROFILE_ORIGIN, discord = null } = {}) {
  const config = checkConfig(raw), key = publicKey(config.public_key), oauth = discord ?? new DiscordOAuth(config.application_id);
  const profile = new URL(profileOrigin);
  if (!['http:', 'https:'].includes(profile.protocol) || profile.username || profile.password) throw new Error('profileOrigin must be an http(s) origin');
  const profileBase = profile.origin;
  const devtools = path.resolve(config.devtools);
  const { decodeDmi } = await import(pathToFileURL(path.join(devtools, 'src', 'dmi.js')));
  const games = new Map();
  for (const [id, gameConfig] of Object.entries(config.games)) {
    const instance = game ?? new Game(gameConfig.group_root, { singleWorld: gameConfig.single_world, tokenFile: gameConfig.token_file });
    const planners = gameConfig.planners ? new Planners(instance, gameConfig.group_root) : null;
    games.set(id, { id, config: gameConfig, game: instance, planners, tguiRegex: new RegExp(gameConfig.tgui_regex) });
  }
  const defaultGameId = Object.keys(config.games)[0];
  const defaultEntry = games.get(defaultGameId);
  const app = { config, games, defaultGameId, game: defaultEntry.game, files: new IconFiles(decodeDmi),
    viewers: new Map(), // `${user}:${gameId}` -> their one view for that game
    pictures: new Map() }; // `${gameId}/${land}/${name}` -> {root, source, state}
  const { viewers } = app;
  const viewerKey = (user, gameId) => `${user}:${gameId}`;
  const viewerFor = (user, viewId) => {
    if (!viewId) return null;
    for (const v of viewers.values()) if (v.user === user && v.id === viewId) return v;
    return null;
  };
  const planning = new Set(), verifying = new Set();
  const page = async (file, type) => ({ body: await readFile(file), type });
  const signInHtml = next => `<div id="signin" class="notice" hidden><h2>Sign in with Discord</h2><p id="signin-said">Sign in with your Discord account to use this page in a browser.</p><p><a id="signin-link" href="/auth/login?next=${encodeURIComponent(next)}">Sign in with Discord</a></p></div>`;
  const statics = { '/ingame-render.js': await page(path.join(devtools, 'src', 'ingame-render.js'), '.js') };
  for (const [folder, at] of [['public', '/'], ...config.hotel ? [['hotel', '/hotel/']] : []]) {
    const pages = path.join(HERE, folder);
    for (const name of await readdir(pages)) statics[at + (name === 'index.html' ? '' : name)] = await page(path.join(pages, name), path.extname(name));
    statics[at].body = Buffer.from(statics[at].body.toString('utf8').replace('APPLICATION_ID', config.application_id)
      .replace('<!-- hotel -->', config.hotel ? '<a href="hotel/">Hotel</a>' : '')
      .replace('<!-- signin -->', signInHtml(at === '/hotel/' ? '/hotel/' : '/')));
  }
  const hotelRoot = config.hotel_root ?? config.group_root;
  const hotelGame = config.hotel ? (game ?? (hotelRoot === config.group_root ? app.game : new Game(hotelRoot))) : null;
  const hotel = config.hotel && new Hotel(hotelGame, app.files, config.hotel, path.join(hotelRoot, config.hotel));

  const send = (req, res, status, body, type = 'application/json; charset=utf-8', keep = 'no-store', extraHeaders = null) => {
    let bytes = Buffer.isBuffer(body) ? body : Buffer.from(JSON.stringify(body));
    const headers = { 'Content-Type': type, 'Cache-Control': keep, 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer', ...extraHeaders };
    if (bytes.length > 1024 && !type.startsWith('audio/') && /\bgzip\b/.test(req.headers['accept-encoding'] ?? '')) { bytes = gzipSync(bytes, { level: 4 }); headers['Content-Encoding'] = 'gzip'; }
    res.writeHead(status, { ...headers, 'Content-Length': bytes.length });
    res.end(bytes);
  };

  const redirect = (res, location, setCookie = null) => {
    const headers = { Location: location, 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer', 'Content-Length': 0 };
    if (setCookie) headers['Set-Cookie'] = setCookie;
    res.writeHead(302, headers);
    res.end();
  };

  // Browser sign-in. The session key is only in memory and the Discord token is used once,
  // then forgotten: a restart asks visitors to sign in again.
  const sessionKey = randomBytes(32), oauthStates = new Map(); // state -> { verifier, next, redirectUri, expires }
  const pruneStates = () => { const now = Date.now(); for (const [state, row] of oauthStates) if (row.expires <= now) oauthStates.delete(state); };
  const signSession = data => {
    const body = Buffer.from(JSON.stringify(data)).toString('base64url');
    return `${body}.${createHmac('sha256', sessionKey).update(body).digest('base64url')}`;
  };
  const readSession = headers => {
    const raw = cookieOf(headers, SESSION_COOKIE);
    if (!raw || raw.length > 1024) return null;
    const [body, signature, ...rest] = raw.split('.');
    if (!body || !signature || rest.length) return null;
    const want = createHmac('sha256', sessionKey).update(body).digest('base64url');
    const a = Buffer.from(signature), b = Buffer.from(want);
    if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
    try {
      const data = JSON.parse(Buffer.from(body, 'base64url').toString('utf8'));
      if (data?.v !== 1 || !isId(data.user) || (data.server !== null && !isId(data.server)) || !(data.exp > Date.now() / 1000)) return null;
      return { user: data.user, server: data.server };
    } catch { return null; }
  };
  const browserUser = headers => readSession(headers);
  const oauthOrigin = req => {
    if (config.public_url) return config.public_url;
    const first = value => String(Array.isArray(value) ? value[0] : value ?? '').split(',')[0].trim();
    const host = first(req.headers['x-forwarded-host']) || first(req.headers.host);
    const local = /^(?:localhost|127(?:\.\d{1,3}){3}|\[::1\])(?::\d+)?$/i.test(host);
    const proto = first(req.headers['x-forwarded-proto']).toLowerCase() || (req.socket.encrypted || !local ? 'https' : 'http');
    if (!['http', 'https'].includes(proto) || !/^(?:\[[0-9a-fA-F:]+\]|[A-Za-z0-9.-]+)(?::\d{1,5})?$/.test(host)) return null;
    try { const url = new URL(`${proto}://${host}`); return url.username || url.password || url.pathname !== '/' ? null : url.origin; } catch { return null; }
  };

  function authLogin(req, res, url) {
    if (req.method !== 'GET') return send(req, res, 405, { error: 'method_not_allowed' });
    const origin = oauthOrigin(req);
    if (!origin) return redirect(res, '/?auth=failed');
    pruneStates();
    if (oauthStates.size >= 1000) return send(req, res, 503, { error: 'busy', message: 'Too many Discord sign-ins are waiting. Try again shortly.' });
    const state = randomBytes(32).toString('base64url'), verifier = randomBytes(48).toString('base64url');
    const challenge = createHash('sha256').update(verifier).digest('base64url');
    const redirectUri = `${origin}/auth/callback`, next = safeNext(url.searchParams.get('next'));
    oauthStates.set(state, { verifier, next, redirectUri, expires: Date.now() + OAUTH_STATE_MS });
    const location = oauth.authorizeUrl({ redirectUri, state, challenge, guilds: !config.everyone && config.servers.length > 0 });
    redirect(res, location, `${STATE_COOKIE}=${state}; Path=/; Max-Age=${Math.floor(OAUTH_STATE_MS / 1000)}; HttpOnly; Secure; SameSite=Lax`);
  }

  async function authCallback(req, res, url) {
    if (req.method !== 'GET') return send(req, res, 405, { error: 'method_not_allowed' });
    const clear = `${STATE_COOKIE}=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax`;
    const fail = reason => redirect(res, `/?auth=${reason}`, clear);
    const state = url.searchParams.get('state'), cookieState = cookieOf(req.headers, STATE_COOKIE);
    if (!state || !cookieState) return fail('failed');
    const a = Buffer.from(state), b = Buffer.from(cookieState);
    if (a.length !== b.length || !timingSafeEqual(a, b)) return fail('failed');
    const row = oauthStates.get(state);
    oauthStates.delete(state);
    if (!row || row.expires <= Date.now()) return fail('failed');
    const iss = url.searchParams.get('iss');
    if (iss !== null && iss !== 'https://discord.com') return fail('failed');
    if (url.searchParams.get('error')) return fail(url.searchParams.get('error') === 'access_denied' ? 'cancelled' : 'failed');
    const code = url.searchParams.get('code');
    if (typeof code !== 'string' || !code || code.length > 512) return fail('failed');
    try {
      const token = await oauth.exchange({ code, redirectUri: row.redirectUri, verifier: row.verifier });
      if (!token) return fail('failed');
      const user = await oauth.user(token);
      if (!user) return fail('failed');
      let server = null;
      if (!config.everyone && !config.players.includes(user)) {
        if (!config.servers.length) return fail('not_invited');
        const guilds = await oauth.guilds(token);
        if (!guilds) return fail('failed');
        server = config.servers.find(id => guilds.includes(id)) ?? null;
        if (!server) return fail('not_invited');
      }
      const session = signSession({ v: 1, user, server, exp: Math.floor(Date.now() / 1000) + SESSION_DAYS * 86400 });
      const cookies = [`${STATE_COOKIE}=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax`, `${SESSION_COOKIE}=${session}; Path=/; Max-Age=${SESSION_DAYS * 86400}; HttpOnly; Secure; SameSite=Lax`];
      return redirect(res, row.next, cookies);
    } catch (error) {
      console.error('Discord sign-in failed:', error?.message ?? error);
      return fail('failed');
    }
  }

  function authLogout(req, res) {
    if (req.method !== 'GET' && req.method !== 'POST') return send(req, res, 405, { error: 'method_not_allowed' });
    res.setHeader('Set-Cookie', `${SESSION_COOKIE}=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax`);
    if (req.method === 'POST') return send(req, res, 200, { ok: true });
    return redirect(res, '/');
  }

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

  /** A file a game window asks for: a picture it was given, or its own game's allowlisted scripts and styles. */
  async function windowFile(url) {
    const three = /^\/window\/([a-z0-9_-]{1,24})\/([a-z0-9_-]{1,24})\/([\w.-]{1,80})$/.exec(url);
    const two = three ? null : /^\/window\/([a-z0-9_-]{1,24})\/([\w.-]{1,80})$/.exec(url);
    const gameId = three ? three[1] : two ? defaultGameId : null;
    const land = three ? three[2] : two ? two[1] : null;
    const name = three ? three[3] : two ? two[2] : null;
    if (!gameId || !land || !name || name === '.' || name === '..' || name.includes('..')) return null;
    const gameEntry = games.get(gameId);
    if (!gameEntry) return null;
    const picture = app.pictures.get(`${gameId}/${land}/${name}`);
    if (picture) {
      const icon = await app.files.load(picture.root, { source: picture.source });
      return icon && { body: pngOf(icon, picture.state), type: 'image/png' };
    }
    const match = gameEntry.tguiRegex.exec(name);
    if (!match) return null;
    const fileName = match[1] && match[2] ? `${match[1]}.${match[2]}` : match[0];
    if (!/^[\w.-]{1,80}\.(?:js|css)$/i.test(fileName) || fileName.includes('..')) return null;
    const ext = path.extname(fileName).toLowerCase();
    if (!TYPES[ext]) return null;
    const roots = [
      path.join(gameEntry.config.group_root, land),
      ...(gameEntry.config.single_world ? [gameEntry.config.group_root] : []),
      ...(gameId === defaultGameId ? [path.join(HERE, '..', '..')] : []),
    ];
    for (const root of roots) {
      try {
        const base = await realpath(path.join(root, ...gameEntry.config.tgui_dir.split('/')));
        const at = await realpath(path.join(base, fileName));
        const rel = path.relative(base, at);
        if (!rel || rel.startsWith('..') || path.isAbsolute(rel) || rel.includes('/') || rel.includes('\\')) continue;
        return { body: await readFile(at), type: TYPES[ext] };
      } catch { /* not kept there */ }
    }
    return null;
  }

  const SOUND_TYPES = { '.ogg': 'audio/ogg', '.mp3': 'audio/mpeg', '.wav': 'audio/wav' };

  /** One of a game's sound files: /sound/<game>/<land>/<path> or legacy /sound/<land>/<path>. */
  async function soundFile(url) {
    let name;
    try { name = decodeURIComponent(url); } catch { return null; }
    const three = /^\/sound\/([a-z0-9_-]{1,24})\/([a-z0-9_-]{1,24})\/([^\\\0]{1,160}\.(?:ogg|mp3|wav))$/i.exec(name);
    const useThree = three && games.has(three[1]);
    const two = useThree ? null : /^\/sound\/([a-z0-9_-]{1,24})\/([^\\\0]{1,160}\.(?:ogg|mp3|wav))$/i.exec(name);
    const gameId = useThree ? three[1] : two ? defaultGameId : null;
    const land = useThree ? three[2] : two ? two[1] : null;
    const file = useThree ? three[3] : two ? two[2] : null;
    if (!gameId || !land || !file) return null;
    const gameEntry = games.get(gameId);
    if (!gameEntry) return null;
    const type = SOUND_TYPES[path.extname(file).toLowerCase()] ?? 'application/octet-stream';
    const roots = [
      path.join(gameEntry.config.group_root, land),
      ...(gameEntry.config.single_world ? [gameEntry.config.group_root] : []),
      ...(gameId === defaultGameId ? [path.join(HERE, '..', '..')] : []),
    ];
    for (const root of roots) {
      try {
        const base = await realpath(path.join(root, 'sound')), at = await realpath(path.join(base, file));
        if (at.startsWith(base + path.sep)) return { body: await readFile(at), type };
      } catch { /* not kept there */ }
    }
    return null;
  }

  /** Asks the first land that answers about a player's BYOND account, and waits there for the bot's word. */
  async function verified(who, ask, targetGame = app.game) {
    let last = new GameError('offline');
    for (const { port } of await targetGame.lands()) {
      let got;
      try { got = await targetGame.play(port, { ...who, ...ask }); } catch (error) {
        if (error.code === 'refused' || error.code === 'banned') throw error;
        last = error;
        continue;
      }
      for (const until = Date.now() + VERIFY_MS; got.busy && Date.now() < until;) {
        await new Promise(r => setTimeout(r, 500));
        got = await targetGame.play(port, who);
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
    if (req.method === 'GET' && url.pathname === '/api/auth/me') {
      const who = signedUser(req.headers, config.application_id, key) ?? browserUser(req.headers);
      return send(req, res, 200, { signed_in: Boolean(who), user: who?.user ?? null, login: '/auth/login' });
    }
    if (req.method === 'POST' && url.pathname === '/api/auth/logout') {
      res.setHeader('Set-Cookie', `${SESSION_COOKIE}=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax`);
      return send(req, res, 200, { ok: true });
    }
    const who = signedUser(req.headers, config.application_id, key) ?? browserUser(req.headers);
    if (!who) return send(req, res, 401, { error: 'signed_out', message: 'Sign in with Discord to use this page, or open it from Discord.', login: '/auth/login' });
    const { user, server } = who;
    if (!config.everyone && !config.servers.includes(server) && !config.players.includes(user)) return send(req, res, 403, { error: 'not_invited', message: "This app isn't open here yet." });
    if (req.method === 'GET' && url.pathname === '/api/games') {
      const list = [...games.values()].map(({ id, config: g }) => ({ id, name: g.name, slots: g.slots, planners: g.planners }));
      return send(req, res, 200, { games: list });
    }
    if (hotel && url.pathname.startsWith('/api/hotel/')) {
      return send(req, res, ...await hotel.answer(user, req.method, url, max => readBody(req, max), res));
    }
    if (req.method === 'POST' && url.pathname === '/api/watch') {
      let slot, fresh, ask, tilt, gameId;
      try { ({ slot = null, fresh = false, ask = false, tilt = false, game: gameId = defaultGameId } = await readBody(req)); } catch { return send(req, res, 400, { error: 'bad_request' }); }
      if (typeof gameId !== 'string' || !games.has(gameId)) return send(req, res, 400, { error: 'bad_request' });
      if (slot !== null && !(Number.isInteger(slot) && slot >= 1 && slot <= 16)) return send(req, res, 400, { error: 'bad_request' });
      const gameEntry = games.get(gameId), key_ = viewerKey(user, gameId);
      for (const [id, v] of viewers) if (Date.now() - v.used > IDLE_MS) { v.close(); viewers.delete(id); }
      if (!viewers.has(key_) && viewers.size >= MAX_VIEWERS) return send(req, res, 503, { error: 'full', message: 'Too many people are watching. Try again later.' });
      const before = viewers.get(key_), viewer = new Viewer(app, gameEntry, user, slot, before, { device: deviceOf(req.headers), fresh: fresh === true, ask: ask === true, tilt: tilt === true });
      before?.close(); // opened again somewhere else
      viewers.set(key_, viewer);
      return send(req, res, 200, { view: viewer.id, game: gameId });
    }
    if (req.method === 'GET' && url.pathname === '/api/frame') {
      const viewer = viewerFor(user, url.searchParams.get('view'));
      if (!viewer) return send(req, res, 410, { error: 'ended', message: 'This view was opened somewhere else or timed out.' });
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
      const viewer = viewerFor(user, body?.view);
      if (!viewer) return send(req, res, 410, { error: 'ended', message: 'This view was opened somewhere else or timed out.' });
      viewer.tilt = body.tilt === true;
      return send(req, res, 200, { tilt: viewer.tilt });
    }
    if (req.method === 'POST' && url.pathname === '/api/play') {
      let body, ask = null;
      try { body = await readBody(req, MAX_PLAY); ask = playRequest(body); } catch { /* refused below */ }
      if (!ask) return send(req, res, 400, { error: 'bad_request' });
      const viewer = viewerFor(user, body.view);
      if (!viewer) return send(req, res, 410, { error: 'ended', message: 'This view was opened somewhere else or timed out.' });
      try {
        return send(req, res, 200, await viewer.play(ask));
      } catch (error) {
        if (!(error instanceof GameError)) throw error;
        return send(req, res, 200, { error: error.code, message: SAID.has(error.code) && error.message || MESSAGES[error.code] || MESSAGES.offline });
      }
    }
    if (req.method === 'POST' && url.pathname === '/api/verify') {
      let name, check, gameId;
      try { ({ name = null, check = false, game: gameId = defaultGameId } = await readBody(req)); } catch { return send(req, res, 400, { error: 'bad_request' }); }
      if (typeof gameId !== 'string' || !games.has(gameId)) return send(req, res, 400, { error: 'bad_request' });
      if (name !== null && !(typeof name === 'string' && name.length <= 64)) return send(req, res, 400, { error: 'bad_request' });
      if (verifying.has(user)) return send(req, res, 409, { error: 'busy', message: 'Your last request is still running.' });
      if (name !== null) verifying.add(user);
      try {
        return send(req, res, 200, await verified({ discord: user, op: 'verify' }, name === null ? {} : { name, check: check ? 1 : 0, ...(deviceOf(req.headers) && { device: deviceOf(req.headers) }) }, games.get(gameId).game));
      } catch (error) {
        if (!(error instanceof GameError)) throw error;
        return send(req, res, 200, { error: error.code, message: SAID.has(error.code) && error.message || MESSAGES.offline });
      } finally { if (name !== null) verifying.delete(user); }
    }
    if (req.method === 'POST' && url.pathname === '/api/plan') {
      let rawBody, ask = null;
      try { rawBody = await readBody(req, MAX_DESIGN); ask = planRequest(rawBody); } catch { /* refused below */ }
      if (!ask) return send(req, res, 400, { error: 'bad_request', message: 'That design is too big for one sheet.' });
      const gameId = rawBody?.game ?? defaultGameId;
      if (typeof gameId !== 'string' || !games.has(gameId)) return send(req, res, 400, { error: 'bad_request' });
      const planners = games.get(gameId).planners;
      if (!planners) return send(req, res, 403, { error: 'forbidden', message: "Planners aren't available for this game." });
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
    if (url.pathname === '/auth/login') return authLogin(req, res, url);
    if (url.pathname === '/auth/callback') return authCallback(req, res, url).catch(error => {
      console.error('Discord sign-in failed:', error?.message ?? error);
      if (!res.headersSent) redirect(res, '/?auth=failed');
      else res.destroy();
    });
    if (url.pathname === '/auth/logout') return authLogout(req, res);
    const file = req.method === 'GET' && Object.hasOwn(statics, url.pathname) ? statics[url.pathname] : null;
    if (file && url.pathname === '/' && !deviceOf(req.headers)) {
      res.setHeader('Set-Cookie', `civ13_device=${randomBytes(16).toString('hex')}; Path=/; Max-Age=${DEVICE_DAYS * 86400}; HttpOnly; Secure; SameSite=None; Partitioned`);
    }
    if (file) return send(req, res, 200, file.body, TYPES[file.type]);
    if (PROFILE_PATHS.test(url.pathname)) return profileProxy(req, res, url);
    if (req.method === 'GET' && url.pathname.startsWith('/plan/')) {
      return (async () => {
        for (const entry of games.values()) {
          if (!entry.planners) continue;
          const png = await entry.planners.picture(url.pathname);
          if (png) return send(req, res, 200, png, 'image/png');
        }
        return send(req, res, 404, { error: 'not_found' });
      })();
    }
    if (req.method === 'GET' && url.pathname.startsWith('/window/')) {
      return windowFile(url.pathname).then(file => file ? send(req, res, 200, file.body, file.type, 'no-store', { 'Access-Control-Allow-Origin': '*' }) : send(req, res, 404, { error: 'not_found' }));
    }
    if (req.method === 'GET' && url.pathname.startsWith('/sound/')) {
      return soundFile(url.pathname).then(file => file ? send(req, res, 200, file.body, file.type, 'public, max-age=86400') : send(req, res, 404, { error: 'not_found' }));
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
  if (!given('--config')) { console.error('Usage: node server.mjs --config <file> [--hotel <land id>] [--hotel-root <folder>]'); process.exit(2); }
  const { server, config } = await createApp({ ...JSON.parse((await readFile(given('--config'), 'utf8')).replace(/^\ufeff/, '')), ...given('--hotel') && { hotel: given('--hotel') }, ...given('--hotel-root') && { hotel_root: given('--hotel-root') } });
  server.listen(config.port, '127.0.0.1', () => console.log(`Civ13 in Discord: listening on 127.0.0.1:${server.address().port}`));
}
