/**
 * The page's agent (`discordplay`, scopes discord_watch, discord_play and discord_plan) on each land's loopback world/Topic
 * (docs/agent-control.md, "Discord Activity"), and the lands the host service says are awake.
 * Only 127.0.0.1 is ever contacted, and the token is never logged or sent anywhere else.
 */
import { readFile } from 'node:fs/promises';
import net from 'node:net';
import path from 'node:path';

export const AGENT = 'discordplay';
const TIMEOUT_MS = 5000, SLOW_MS = 25000, WIRE_IDLE_MS = 20000, STATUS_MAX_AGE_S = 120;
// Five refused logins lock every tool on this machine out of a world for ten minutes, so a world
// that refused ours is left alone this long.
const REFUSED_MS = { unauthorized: 600000, locked_out: 60000 };
const PER_SECOND = 25; // every world allows an agent 30 requests a second; one that says its `rate` allows more

/** A refusal with the world's error code (`absent`, `not_found`, `watch_gone`, ...) or our own. */
export class GameError extends Error {
  constructor(code, message = '') { super(message || code); this.code = code; }
}

/** The packet asking a world for `query`. */
export function encodeTopic(query) {
  const data = Buffer.from('?' + query, 'latin1'), packet = Buffer.alloc(data.length + 10);
  if (data.length + 6 > 0xffff) throw new GameError('too_large');
  packet.writeUInt16BE(0x0083, 0);
  packet.writeUInt16BE(data.length + 6, 2);
  data.copy(packet, 9);
  return packet;
}

/** The text of a whole reply packet, null for an empty or numeric one, undefined while bytes are missing. */
export function decodeTopic(buffer) {
  if (buffer.length < 4) return undefined;
  if (buffer.readUInt16BE(0) !== 0x0083) throw new GameError('no_reply');
  const length = buffer.readUInt16BE(2);
  if (buffer.length < 4 + length) return undefined;
  if (!length || buffer[4] !== 6) return null;
  const end = buffer.indexOf(0, 5);
  return buffer.toString('utf8', 5, end < 0 || end > 4 + length ? 4 + length : end);
}

/**
 * One kept connection to a world. It carries one request at a time: an answer the game has to wait for
 * (the bot's word on a visitor, say) is overtaken by later ones, and nothing in a reply says whose it is.
 */
class Wire {
  #socket; #waiting = null; #buffer = Buffer.alloc(0);
  constructor(port) {
    this.port = port;
    this.used = Date.now();
    this.over = false;
    this.#socket = net.connect({ host: '127.0.0.1', port, noDelay: true });
    this.#socket.on('timeout', () => this.busy && this.end(new GameError('offline')));
    this.#socket.on('error', () => this.end(new GameError('offline')));
    this.#socket.on('close', () => this.end(new GameError('no_reply')));
    this.#socket.on('data', chunk => this.#read(chunk));
  }

  get busy() { return this.#waiting !== null; }

  #read(chunk) {
    this.#buffer = this.#buffer.length ? Buffer.concat([this.#buffer, chunk]) : chunk;
    try {
      const text = decodeTopic(this.#buffer);
      if (text === undefined) return;
      this.#buffer = Buffer.alloc(0);
      const asked = this.#waiting;
      this.#waiting = null;
      asked?.resolve(text);
    } catch (error) { this.end(error); }
  }

  end(error) {
    this.over = true;
    this.#socket.destroy();
    this.#waiting?.reject(error);
    this.#waiting = null;
  }

  ask(query, patience) {
    const packet = encodeTopic(query);
    this.used = Date.now();
    this.#socket.setTimeout(patience); // counts from this request
    return new Promise((resolve, reject) => { this.#waiting = { resolve, reject }; this.#socket.write(packet); });
  }
}

/** Whether the game may ask its bot before it answers. */
const slow = (action, args) => action === 'discord_watch' ? args.watch == null : action === 'discord_play' && ['start', 'join'].includes(args.op);

export class Game {
  #token = null;
  #wires = new Map(); // port -> its kept connections
  #pace = new Map(); // port -> {next: when it may be asked again, rate: how often a second}
  #refused = new Map(); // port -> {code, until}
  #known = new Map(); // port -> the first login there, which the others wait for
  /**
   * root: the shard group's root folder, holding discordplay-token.txt and launcher-host-status.json.
   * singleWorld: optional { id, port } fallback when no launcher-host-status.json exists.
   * tokenFile: optional path to the agent token file.
   */
  constructor(root, { singleWorld = null, tokenFile = null } = {}) {
    this.root = root;
    this.singleWorld = singleWorld ? { id: singleWorld.id, port: singleWorld.port } : null;
    this.tokenFile = tokenFile || path.join(root, 'discordplay-token.txt');
  }

  /** Requests a second a land last said it can take, or undefined before it said. */
  rate(port) { return this.#pace.get(port)?.said; }

  /** Awake lands and oceans: [{id, port}], in the group's order. */
  async lands(now = Date.now() / 1000) {
    let status;
    try { status = JSON.parse(await readFile(path.join(this.root, 'launcher-host-status.json'), 'utf8')); } catch (error) {
      if (error?.code === 'ENOENT' && this.singleWorld && /^[a-z0-9_-]{1,24}$/.test(this.singleWorld.id) &&
        Number.isInteger(this.singleWorld.port) && this.singleWorld.port > 0 && this.singleWorld.port < 65536) {
        return [{ id: this.singleWorld.id, port: this.singleWorld.port }];
      }
      return [];
    }
    const age = now - status?.sampled_at;
    if (status?.schema !== 1 || !(age <= STATUS_MAX_AGE_S && age >= -60)) return [];
    return Object.entries(status.status?.regions ?? {})
      .filter(([id, r]) => /^[a-z0-9_-]{1,24}$/.test(id) && r?.state === 'awake' && !r.keep_down && Number.isInteger(r.port) && r.port > 0 && r.port < 65536)
      .map(([id, r]) => ({ id, port: r.port }));
  }

  async #readToken() {
    if (this.#token) return this.#token;
    let text = '';
    try { text = (await readFile(this.tokenFile, 'utf8')).trim(); } catch { /* not set up */ }
    if (!/^[A-Za-z0-9_-]{32,128}$/.test(text)) throw new GameError('unconfigured');
    return this.#token = text;
  }

  /** One request. Until a world has accepted the login once, only one request at a time tries it. */
  async ask(port, action, args) {
    while (this.#known.get(port) instanceof Promise) await this.#known.get(port);
    if (this.#known.get(port)) return this.#send(port, action, args);
    let settle;
    this.#known.set(port, new Promise(r => settle = r));
    try { return await this.#send(port, action, args); }
    finally {
      if (this.#known.get(port) instanceof Promise) this.#known.delete(port);
      settle();
    }
  }

  #wire(port) {
    const kept = (this.#wires.get(port) ?? []).filter(wire => {
      if (!wire.over && !wire.busy && Date.now() - wire.used >= WIRE_IDLE_MS) wire.end(new GameError('no_reply'));
      return !wire.over;
    });
    let wire = kept.find(w => !w.busy);
    if (!wire) kept.push(wire = new Wire(port));
    this.#wires.set(port, kept);
    return wire;
  }

  /** Spaced so that all visitors together stay under the world's limit. */
  async #send(port, action, args) {
    const refused = this.#refused.get(port);
    if (refused?.until > Date.now()) throw new GameError(refused.code);
    const token = await this.#readToken(), now = Date.now();
    if (!this.#pace.has(port)) this.#pace.set(port, { next: 0, rate: PER_SECOND });
    const pace = this.#pace.get(port), at = Math.max(now, pace.next);
    pace.next = at + 1000 / pace.rate;
    if (at > now) await new Promise(r => setTimeout(r, at - now));
    const query = new URLSearchParams({ agent_control: '1', swift: '1', agent: AGENT, token, action, args: JSON.stringify(args) });
    let reply;
    try { reply = JSON.parse(await this.#wire(port).ask(query.toString(), slow(action, args) ? SLOW_MS : TIMEOUT_MS)); }
    catch (error) { throw error instanceof GameError ? error : new GameError('no_reply'); }
    if (Object.hasOwn(REFUSED_MS, reply?.error)) {
      this.#token = null; // a new token is read next time
      this.#known.delete(port);
      this.#refused.set(port, { code: reply.error, until: Date.now() + REFUSED_MS[reply.error] });
      throw new GameError(reply.error);
    }
    if (reply?.ok || reply?.error) this.#known.set(port, true);
    if (reply?.ok) { // BYOND writes TRUE as 1
      if (reply.result?.rate > 0) pace.said = pace.rate = Math.min(reply.result.rate, 1000);
      return reply.result;
    }
    throw new GameError(typeof reply?.error === 'string' ? reply.error : 'no_reply', typeof reply?.detail === 'string' ? reply.detail : '');
  }

  /** The next whole frame of a watch (a new one without `watch`): {watch, frame} with frame null when nothing changed. */
  async frame(port, args) {
    const first = await this.ask(port, 'discord_watch', args);
    if (first.same) return { watch: first.watch, frame: null };
    let text = first.text;
    for (let part = 2; part <= first.parts; part++) text += (await this.ask(port, 'discord_watch', { discord: args.discord, watch: first.watch, frame: first.frame, part })).text;
    return { watch: first.watch, frame: JSON.parse(text) };
  }

  /** One thing a player does with the character of `watch`, or asks about it. */
  play(port, args) { return this.ask(port, 'discord_play', args); }

  /** One whole discord_plan answer. */
  async plan(port, args) {
    const first = await this.ask(port, 'discord_plan', args);
    let text = first.text;
    for (let part = 2; part <= first.parts; part++) text += (await this.ask(port, 'discord_plan', { answer: first.answer, part })).text;
    return JSON.parse(text);
  }
}
