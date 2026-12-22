/**
 * Civ13 inside Discord: the web page of the Discord Activity, with the live view and the
 * planners behind it.
 *
 *   node tools/discord_activity/server.mjs --config D:/private/discord-activity.json
 *
 * See README.md. It binds 127.0.0.1 and is reached through Discord's proxy and an HTTPS
 * tunnel. Discord signs who is asking; a request without that signature gets nothing but the
 * page itself. Standard library only, plus byond-devtools' icon reader and renderer.
 */
import { createPublicKey, randomBytes, verify } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { gzipSync } from 'node:zlib';
import { Game, GameError } from './topic.mjs';
import { Planners, planRequest } from './planners.mjs';
import { IconFiles, spriteOf } from './sprites.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const FRAME_MS = 200;     // at most five frames a second for one viewer
const HOLD_MS = 15000;    // how long a request waits for something to change
const IDLE_MS = 60000;
const MAX_VIEWERS = 20;
const SLOTS = [1, 2, 3, 4]; // character_slots_max in the game
const REJOIN_MS = 10000;  // how often a view of a saved character looks for one being played
const MAX_BODY = 1024, MAX_DESIGN = 32768;
const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8' };
const MESSAGES = {
  absent: "None of your characters is in the open in a land that is awake now.",
  absent_slot: "That character isn't in the open in a land that is awake now. They may be inside something, away or dead.",
  not_found: 'Your Discord account has no verified BYOND key. Use Verify Discord in the game first.',
  offline: "The game isn't answering right now.",
  no_reply: "The game isn't answering right now.",
  unconfigured: "The game isn't set up for Discord yet.",
  unauthorized: "The game isn't letting this app in right now. It will try again in a few minutes.",
  locked_out: "The game isn't letting this app in right now. It will try again in a few minutes.",
  bad_design: "That design code couldn't be read.",
  too_large: 'There is too much in view to show here.',
};
const isId = v => typeof v === 'string' && /^[1-9]\d{16,19}$/.test(v);

/** Checks a config object and fills its defaults. */
export function checkConfig(raw) {
  const c = { port: 47302, everyone: false, servers: [], players: [], ...raw };
  if (!Number.isInteger(c.port) || c.port < 0 || c.port > 65535) throw new Error('port must be a port number');
  if (!isId(c.application_id)) throw new Error('application_id must be the Discord application ID');
  if (!/^[0-9a-f]{64}$/i.test(c.public_key ?? '')) throw new Error("public_key must be the application's public key (64 hex characters)");
  for (const key of ['group_root', 'devtools']) if (typeof c[key] !== 'string' || !c[key]) throw new Error(`${key} must be a folder`);
  if (typeof c.everyone !== 'boolean') throw new Error('everyone must be true or false');
  for (const key of ['servers', 'players']) if (!Array.isArray(c[key]) || !c[key].every(isId)) throw new Error(`${key} must be a list of Discord IDs`);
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

/** An ed25519 public key object from its 32 bytes in hex. */
export const publicKey = hex => createPublicKey({ key: Buffer.concat([Buffer.from('302a300506032b6570032100', 'hex'), Buffer.from(hex, 'hex')]), format: 'der', type: 'spki' });

/** One person's live view. Each answer carries what is new since the last one they confirmed. */
class Viewer {
  constructor(app, user, slot) {
    Object.assign(this, { app, user, slot, at: slot, tried: 0, id: randomBytes(16).toString('hex'), number: 0, last: null, land: null, watch: null, icons: [], sent: new Set(), polled: 0, used: Date.now(), busy: false, closed: false });
  }

  /** The character in one slot, or with none the one being played, in whichever land holds them. */
  async #look(slot) {
    const args = { discord: this.user, ...(slot ? { slot } : {}) };
    let last = new GameError('absent');
    for (const land of await this.app.game.lands()) {
      try {
        const got = await this.app.game.frame(land.port, args);
        this.land = land; this.watch = got.watch; this.at = slot;
        return got.frame;
      } catch (error) {
        if (error.code === 'not_found' || error.code === 'unconfigured') throw error;
        // One land that doesn't answer must not hide a character who is in another.
        if (error.code !== 'absent' && last.code === 'absent') last = error;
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
        if (error.code === 'not_found' || error.code === 'unconfigured') throw error;
        if (last.code === 'absent') last = error;
      }
    }
    throw last;
  }

  async #read() {
    const wait = this.polled + FRAME_MS - Date.now();
    if (wait > 0) await new Promise(r => setTimeout(r, wait));
    this.polled = Date.now();
    if (!this.land) return this.#find();
    if (!this.slot && this.at && Date.now() - this.tried > REJOIN_MS) {
      this.tried = Date.now();
      try { return await this.#look(null); } catch { /* still playing none: keep watching this one */ }
    }
    try {
      return (await this.app.game.frame(this.land.port, { discord: this.user, watch: this.watch, ...(this.at ? { slot: this.at } : {}) })).frame;
    } catch (error) {
      // Travelled, logged off, or the land restarted: look for them again.
      this.land = this.watch = null;
      return this.#find();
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
    const { icons, ...scene } = frame;
    return { number: ++this.number, land: this.land.id, ...scene, sprites };
  }

  /** The answer after number `after`: the one they missed again, or the next thing that changes. */
  async next(after, gone) {
    this.used = Date.now();
    if (this.last && after !== this.last.number) return this.last;
    const until = Date.now() + HOLD_MS;
    while (!gone()) {
      const frame = await this.#read();
      this.used = Date.now();
      if (frame) return this.last = await this.#answer(frame);
      if (Date.now() >= until) break;
    }
    return { same: true };
  }
}

export async function createApp(raw, { game } = {}) {
  const config = checkConfig(raw), key = publicKey(config.public_key);
  const devtools = path.resolve(config.devtools);
  const { decodeDmi } = await import(pathToFileURL(path.join(devtools, 'src', 'dmi.js')));
  const app = { config, game: game ?? new Game(config.group_root), files: new IconFiles(decodeDmi) };
  const viewers = new Map(); // Discord user ID -> their one view
  const planners = new Planners(app.game, config.group_root), planning = new Set();
  const page = async (file, type) => ({ body: await readFile(file), type });
  const statics = {
    '/': await page(path.join(HERE, 'public', 'index.html'), '.html'),
    '/app.js': await page(path.join(HERE, 'public', 'app.js'), '.js'),
    '/planners.js': await page(path.join(HERE, 'public', 'planners.js'), '.js'),
    '/plan-page.js': await page(path.join(HERE, 'public', 'plan-page.js'), '.js'),
    '/draw.js': await page(path.join(HERE, 'public', 'draw.js'), '.js'),
    '/style.css': await page(path.join(HERE, 'public', 'style.css'), '.css'),
    '/ingame-render.js': await page(path.join(devtools, 'src', 'ingame-render.js'), '.js'),
  };
  statics['/'].body = Buffer.from(statics['/'].body.toString('utf8').replace('APPLICATION_ID', config.application_id));

  const send = (req, res, status, body, type = 'application/json; charset=utf-8') => {
    let bytes = Buffer.isBuffer(body) ? body : Buffer.from(JSON.stringify(body));
    const headers = { 'Content-Type': type, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer' };
    if (bytes.length > 1024 && /\bgzip\b/.test(req.headers['accept-encoding'] ?? '')) { bytes = gzipSync(bytes, { level: 4 }); headers['Content-Encoding'] = 'gzip'; }
    res.writeHead(status, { ...headers, 'Content-Length': bytes.length });
    res.end(bytes);
  };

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
    if (req.method === 'POST' && url.pathname === '/api/watch') {
      let slot;
      try { ({ slot = null } = await readBody(req)); } catch { return send(req, res, 400, { error: 'bad_request' }); }
      if (slot !== null && !(Number.isInteger(slot) && slot >= 1 && slot <= 16)) return send(req, res, 400, { error: 'bad_request' });
      for (const [id, v] of viewers) if (Date.now() - v.used > IDLE_MS) { v.closed = true; viewers.delete(id); }
      if (!viewers.has(user) && viewers.size >= MAX_VIEWERS) return send(req, res, 503, { error: 'full', message: 'Too many people are watching. Try again later.' });
      if (viewers.has(user)) viewers.get(user).closed = true; // opened again somewhere else
      const viewer = new Viewer(app, user, slot);
      viewers.set(user, viewer);
      return send(req, res, 200, { view: viewer.id });
    }
    if (req.method === 'GET' && url.pathname === '/api/frame') {
      const viewer = viewers.get(user);
      if (!viewer || viewer.id !== url.searchParams.get('view')) return send(req, res, 410, { error: 'ended', message: 'This view was opened somewhere else or timed out.' });
      if (viewer.busy) return send(req, res, 409, { error: 'busy' });
      viewer.busy = true;
      try {
        return send(req, res, 200, await viewer.next(Number(url.searchParams.get('after')) || 0, () => viewer.closed || res.destroyed));
      } catch (error) {
        if (!(error instanceof GameError)) throw error;
        return send(req, res, 200, { waiting: error.code, message: MESSAGES[error.code === 'absent' && viewer.slot ? 'absent_slot' : error.code] ?? MESSAGES.offline });
      } finally { viewer.busy = false; }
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
    if (file) return send(req, res, 200, file.body, TYPES[file.type]);
    if (req.method === 'GET' && url.pathname.startsWith('/plan/')) {
      return planners.picture(url.pathname).then(png => png ? send(req, res, 200, png, 'image/png') : send(req, res, 404, { error: 'not_found' }));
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
  const at = process.argv.indexOf('--config');
  if (at < 0 || !process.argv[at + 1]) { console.error('Usage: node server.mjs --config <file>'); process.exit(2); }
  const { server, config } = await createApp(JSON.parse((await readFile(process.argv[at + 1], 'utf8')).replace(/^\ufeff/, '')));
  server.listen(config.port, '127.0.0.1', () => console.log(`Civ13 in Discord: listening on 127.0.0.1:${server.address().port}`));
}
