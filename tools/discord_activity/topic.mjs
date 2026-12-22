/**
 * The page's agent (`discordplay`, scopes discord_watch and discord_plan) on each land's loopback world/Topic
 * (docs/agent-control.md, "Discord Activity"), and the lands the host service says are awake.
 * Only 127.0.0.1 is ever contacted, and the token is never logged or sent anywhere else.
 */
import { readFile } from 'node:fs/promises';
import net from 'node:net';
import path from 'node:path';

export const AGENT = 'discordplay';
const TIMEOUT_MS = 5000, MAX_REPLY = 65540, STATUS_MAX_AGE_S = 120;
const PER_SECOND = 25; // the world allows an agent 30 requests a second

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

function topic(port, query) {
  return new Promise((resolve, reject) => {
    const socket = net.connect({ host: '127.0.0.1', port });
    let buffer = Buffer.alloc(0);
    const done = (error, value) => { socket.destroy(); error ? reject(error) : resolve(value); };
    socket.setTimeout(TIMEOUT_MS, () => done(new GameError('offline')));
    socket.on('error', () => done(new GameError('offline')));
    socket.on('close', () => done(new GameError('no_reply')));
    socket.on('connect', () => socket.write(encodeTopic(query)));
    socket.on('data', chunk => {
      buffer = Buffer.concat([buffer, chunk]);
      try {
        const text = decodeTopic(buffer);
        if (text !== undefined) done(null, text);
        else if (buffer.length > MAX_REPLY) done(new GameError('too_large'));
      } catch (error) { done(error); }
    });
  });
}

export class Game {
  #token = null; #next = 0;
  /** root: the shard group's root folder, holding discordplay-token.txt and launcher-host-status.json. */
  constructor(root) { this.root = root; }

  /** Awake lands and oceans: [{id, port}], in the group's order. */
  async lands(now = Date.now() / 1000) {
    let status;
    try { status = JSON.parse(await readFile(path.join(this.root, 'launcher-host-status.json'), 'utf8')); } catch { return []; }
    const age = now - status?.sampled_at;
    if (status?.schema !== 1 || !(age <= STATUS_MAX_AGE_S && age >= -60)) return [];
    return Object.entries(status.status?.regions ?? {})
      .filter(([id, r]) => /^[a-z0-9_-]{1,24}$/.test(id) && r?.state === 'awake' && !r.keep_down && Number.isInteger(r.port) && r.port > 0 && r.port < 65536)
      .map(([id, r]) => ({ id, port: r.port }));
  }

  async #readToken() {
    if (this.#token) return this.#token;
    let text = '';
    try { text = (await readFile(path.join(this.root, 'discordplay-token.txt'), 'utf8')).trim(); } catch { /* not set up */ }
    if (!/^[A-Za-z0-9_-]{32,128}$/.test(text)) throw new GameError('unconfigured');
    return this.#token = text;
  }

  /** One request, spaced so that all visitors together stay under the world's limit. */
  async ask(port, action, args) {
    const token = await this.#readToken(), now = Date.now(), at = Math.max(now, this.#next);
    this.#next = at + 1000 / PER_SECOND;
    if (at > now) await new Promise(r => setTimeout(r, at - now));
    const query = new URLSearchParams({ agent_control: '1', agent: AGENT, token, action, args: JSON.stringify(args) });
    let reply;
    try { reply = JSON.parse(await topic(port, query.toString())); }
    catch (error) { throw error instanceof GameError ? error : new GameError('no_reply'); }
    if (reply?.ok) return reply.result; // BYOND writes TRUE as 1
    if (reply?.error === 'unauthorized') this.#token = null; // a new token is read next time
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

  /** One whole discord_plan answer. */
  async plan(port, args) {
    const first = await this.ask(port, 'discord_plan', args);
    let text = first.text;
    for (let part = 2; part <= first.parts; part++) text += (await this.ask(port, 'discord_plan', { answer: first.answer, part })).text;
    return JSON.parse(text);
  }
}
