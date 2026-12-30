/**
 * MTGPocket Arena gateway plugin for Civ13's Discord Activity & Browser server.
 *
 * Serves:
 * - GET /mtg                                         (browser + Discord Activity launcher shell)
 * - GET /mtg/client.js                               (CSP-safe browser window.Civ13Tgui bridge)
 * - GET /mtg/civ13-tgui.js, /mtg/civ13-tgui.css      (React 19 TGUI bundle served directly)
 * - GET /mtg/cards/{size}/{face}/{scryfallId}.webp   (same-origin pictures of cards and their backs, fetched when first asked for)
 * - GET /api/v1/matches                              (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/matches/create                      (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/pocket                             (authenticated proxy: packs, cards, decks, shop, missions)
 * - GET /api/v1/matches/{id}/view                    (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/matches/{id}/command                (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/matches/{id}/join                   (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/sessions/mint                       (authenticated proxy to mtgpocket-server)
 * - WS  /ws/v1/matches/{id}                          (authenticated WebSocket tunnel to mtgpocket-server)
 *
 * Every /api/v1 address also answers under /mtg, where the page asks for it: the core's service passes on all of /mtg,
 * but only some of /api/v1.
 *
 * Standard library only (node:fs, node:http, node:net, node:path, node:crypto, node:url).
 */
import { createHash, randomBytes } from 'node:crypto';
import { mkdir, readFile, readdir, rename, stat, unlink, utimes, writeFile } from 'node:fs/promises';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { guestName } from './guest_names.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_REPO_ROOT = path.resolve(HERE, '..', '..');

const ALLOWED_SIZES = new Set(['small', 'normal', 'large', 'art_crop', 'border_crop']);
const ALLOWED_FACES = new Set(['front', 'back', 'cardback']);
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const MATCH_ID_RE = /^[A-Za-z0-9_-]{1,64}$/;
const TICKET_RE = /^[A-Za-z0-9._-]{16,256}$/;
const MAX_CARD_BYTES = 5 * 1024 * 1024;
const MAX_CACHE_BYTES = 256 * 1024 * 1024;
const MAX_MEMORY_CACHE_BYTES = 32 * 1024 * 1024;
const DEFAULT_FETCH_CONCURRENCY = 4;
const DEFAULT_FETCH_TIMEOUT_MS = 10_000;
const RETRY_DELAY_MS = 250;
const MAX_API_BODY = 64 * 1024;
const CARD_ROUTE_RE = /^\/mtg\/cards\/([a-z_]{4,12})\/(front|back|cardback)\/([0-9a-f-]{36})\.webp$/i;
const API_VIEW_RE = /^\/api\/v1\/matches\/([A-Za-z0-9_-]{1,64})\/view$/;
const API_CMD_RE = /^\/api\/v1\/matches\/([A-Za-z0-9_-]{1,64})\/command$/;
const API_JOIN_RE = /^\/api\/v1\/matches\/([A-Za-z0-9_-]{1,64})\/join$/;
const WS_MATCH_RE = /^\/ws\/v1\/matches\/([A-Za-z0-9_-]{1,64})$/;

const STATIC_TGUI_FILES = {
  '/mtg/civ13-tgui.js': { file: 'civ13-tgui.js', type: 'text/javascript; charset=utf-8' },
  '/mtg/civ13-tgui.css': { file: 'civ13-tgui.css', type: 'text/css; charset=utf-8' },
};

/** RFC 9110 weak comparison for comma-delimited If-None-Match values against a quoted ETag. */
function matchesIfNoneMatch(header, etag) {
  if (!header || !etag) return false;
  const trimmed = String(header).trim();
  if (trimmed === '*') return true;
  return trimmed.split(',').some(token => {
    const candidate = token.trim();
    return candidate === etag || candidate === `W/${etag}`;
  });
}

/**
 * Strictly validates `/mtg/cards/{size}/{face}/{scryfallId}.webp`. The face `cardback` is the back that
 * cards of a kind were printed with, which has an id of its own; `back` is the other side of one card.
 * Returns normalized `{ size, face, id }` or `null` on any invalid/traversal attempt.
 */
export function parseCardImageRequest(pathname) {
  if (typeof pathname !== 'string' || pathname.includes('..') || pathname.includes('\\') || pathname.includes('\0')) {
    return null;
  }
  const match = CARD_ROUTE_RE.exec(pathname);
  if (!match) return null;
  const size = match[1].toLowerCase();
  const face = match[2].toLowerCase();
  const id = match[3].toLowerCase();
  if (!ALLOWED_SIZES.has(size) || !ALLOWED_FACES.has(face) || !UUID_RE.test(id)) return null;
  return { size, face, id };
}

/** Validates a match identifier against the canonical v1 format. */
export function isValidMatchId(id) {
  return typeof id === 'string' && MATCH_ID_RE.test(id);
}

/**
 * Card pictures from Scryfall, for pages that may only load from their own address. Each is fetched
 * when a page first asks for it and kept on disk; past maxCacheBytes the ones unused the longest go.
 * Uses strict allowlists + resolved-path containment to prevent SSRF and path traversal.
 */
export class ScryfallImageCache {
  constructor({
    cacheDir,
    fetchImpl = globalThis.fetch,
    upstreamBaseUrl = 'https://cards.scryfall.io',
    upstreamBacksUrl = 'https://backs.scryfall.io',
    userAgent = 'Civ13-MTGPocket-Proxy/1.0',
    maxCacheBytes = MAX_CACHE_BYTES,
    maxMemoryBytes = MAX_MEMORY_CACHE_BYTES,
    maxConcurrency = DEFAULT_FETCH_CONCURRENCY,
    fetchTimeoutMs = DEFAULT_FETCH_TIMEOUT_MS,
    minSpacingMs = fetchImpl === globalThis.fetch ? 60 : 0,
  } = {}) {
    if (!cacheDir || typeof cacheDir !== 'string') throw new Error('cacheDir is required');
    this.cacheDir = path.resolve(cacheDir);
    this.fetchImpl = fetchImpl;
    this.upstreamBaseUrl = upstreamBaseUrl.replace(/\/+$/, '');
    this.upstreamBacksUrl = upstreamBacksUrl.replace(/\/+$/, '');
    this.userAgent = userAgent;
    this.maxCacheBytes = maxCacheBytes;
    this.maxMemoryBytes = Math.max(0, maxMemoryBytes);
    this.maxConcurrency = Math.max(1, maxConcurrency);
    this.fetchTimeoutMs = Math.max(500, fetchTimeoutMs);
    this.minSpacingMs = Math.max(0, minSpacingMs);
    /** Path = the fetch that is under way for it, so that a picture two pages want is fetched once. */
    this.pending = new Map();
    /** Hot in-memory LRU: target path => { body, contentType, etag }. */
    this.memory = new Map();
    this.memoryBytes = 0;
    /** Upstream fetch queue & pacing state. */
    this.fetchQueue = [];
    this.activeFetches = 0;
    this.lastFetchAt = 0;
    /** Path = size, the longest unused first; read from disk with the first picture asked for. */
    this.kept = null;
    this.keptBytes = 0;
    /** The last change to what is kept: one follows the other, so that none removes what another is just adding. */
    this.changing = Promise.resolve();
  }

  diskPath({ size, face, id }) {
    const dir = path.resolve(this.cacheDir, size, face, id[0], id[1]);
    const target = path.resolve(dir, `${id}.webp`);
    const rootWithSep = this.cacheDir.endsWith(path.sep) ? this.cacheDir : `${this.cacheDir}${path.sep}`;
    if (!target.startsWith(rootWithSep)) {
      throw new Error('Resolved card cache path escapes cacheDir');
    }
    return target;
  }

  upstreamUrl({ size, face, id }) {
    const folder = face === 'cardback' ? `${this.upstreamBacksUrl}/${size}` : `${this.upstreamBaseUrl}/${size}/${face}`;
    return `${folder}/${id[0]}/${id[1]}/${id}.jpg`;
  }

  static makeEtag(target, body) {
    return `"${createHash('sha256').update(target).update(':').update(body).digest('hex').slice(0, 24)}"`;
  }

  putMemory(target, body, contentType, etag) {
    if (this.maxMemoryBytes <= 0 || body.length > this.maxMemoryBytes) return;
    const prev = this.memory.get(target);
    if (prev) {
      this.memoryBytes -= prev.body.length;
      this.memory.delete(target);
    }
    this.memory.set(target, { body, contentType, etag });
    this.memoryBytes += body.length;
    while (this.memoryBytes > this.maxMemoryBytes && this.memory.size > 1) {
      const [oldest, entry] = this.memory.entries().next().value;
      this.memory.delete(oldest);
      this.memoryBytes -= entry.body.length;
    }
  }

  async get(spec) {
    const target = this.diskPath(spec);
    const mem = this.memory.get(target);
    if (mem) {
      this.memory.delete(target);
      this.memory.set(target, mem);
      await this.touch(target);
      return { body: mem.body, contentType: mem.contentType, etag: mem.etag, cacheHit: true };
    }
    try {
      const body = await readFile(target);
      await this.touch(target);
      const isJpeg = body.length >= 2 && body[0] === 0xff && body[1] === 0xd8;
      const contentType = isJpeg ? 'image/jpeg' : 'image/webp';
      const etag = ScryfallImageCache.makeEtag(target, body);
      this.putMemory(target, body, contentType, etag);
      return { body, contentType, etag, cacheHit: true };
    } catch (err) {
      if (err?.code !== 'ENOENT') throw err;
    }

    let fetching = this.pending.get(target);
    if (!fetching) {
      fetching = this.enqueueFetch(spec, target).finally(() => this.pending.delete(target));
      this.pending.set(target, fetching);
    }
    return fetching;
  }

  enqueueFetch(spec, target) {
    return new Promise((resolve, reject) => {
      this.fetchQueue.push({ spec, target, resolve, reject });
      this.pumpQueue();
    });
  }

  pumpQueue() {
    while (this.activeFetches < this.maxConcurrency && this.fetchQueue.length > 0) {
      const now = Date.now();
      const wait = (this.lastFetchAt + this.minSpacingMs) - now;
      if (wait > 0) {
        if (!this._paceTimer) {
          this._paceTimer = setTimeout(() => {
            this._paceTimer = null;
            this.pumpQueue();
          }, wait);
          this._paceTimer.unref?.();
        }
        return;
      }
      const next = this.fetchQueue.shift();
      this.activeFetches += 1;
      this.lastFetchAt = now;
      this.fetchCard(next.spec, next.target)
        .then(next.resolve, next.reject)
        .finally(() => {
          this.activeFetches -= 1;
          this.pumpQueue();
        });
    }
  }

  async fetchCard(spec, target, attempt = 0) {
    const url = this.upstreamUrl(spec);
    let upstream;
    try {
      const opts = {
        method: 'GET',
        headers: {
          'Accept': 'image/jpeg,image/*;q=0.8',
          'User-Agent': this.userAgent,
        },
        redirect: 'follow',
      };
      if (typeof AbortSignal?.timeout === 'function') {
        opts.signal = AbortSignal.timeout(this.fetchTimeoutMs);
      }
      upstream = await this.fetchImpl(url, opts);
    } catch (err) {
      if (attempt === 0) {
        await new Promise(r => setTimeout(r, RETRY_DELAY_MS));
        return this.fetchCard(spec, target, 1);
      }
      const wrapped = new Error(`Upstream card art request failed: ${err?.message ?? 'network error'}`);
      wrapped.statusCode = 502;
      throw wrapped;
    }

    if (!upstream || !upstream.ok) {
      const status = upstream?.status ?? 502;
      if ((status === 429 || status === 502 || status === 503 || status === 504) && attempt === 0) {
        await new Promise(r => setTimeout(r, RETRY_DELAY_MS));
        return this.fetchCard(spec, target, 1);
      }
      const error = new Error(`Upstream card art failed (${status})`);
      error.statusCode = status === 404 ? 404 : 502;
      throw error;
    }

    const contentType = String(upstream.headers?.get?.('content-type') || 'image/webp').split(';')[0].trim().toLowerCase();
    if (!contentType.startsWith('image/')) {
      const error = new Error('Upstream returned non-image content');
      error.statusCode = 502;
      throw error;
    }

    const arrayBuf = await upstream.arrayBuffer();
    const body = Buffer.from(arrayBuf);
    if (body.length === 0 || body.length > MAX_CARD_BYTES) {
      const error = new Error('Upstream card image exceeded size limits');
      error.statusCode = 502;
      throw error;
    }

    await mkdir(path.dirname(target), { recursive: true });
    const tmp = `${target}.${randomBytes(6).toString('hex')}.tmp`;
    try {
      await writeFile(tmp, body);
      await this.inTurn(async () => {
        await rename(tmp, target);
        this.keptBytes += body.length - (this.kept.get(target) ?? 0);
        this.kept.delete(target);
        this.kept.set(target, body.length);
        await this.trim(target);
      });
    } catch (err) {
      await unlink(tmp).catch(() => {});
      throw err;
    }

    const etag = ScryfallImageCache.makeEtag(target, body);
    this.putMemory(target, body, contentType, etag);
    return { body, contentType, etag, cacheHit: false };
  }

  /** Changes what is kept once earlier changes are done, and after the first look at the disk. */
  inTurn(change) {
    const done = this.changing.then(async () => {
      if (!this.kept) await this.readKept();
      return change();
    });
    this.changing = done.catch(() => {});
    return done;
  }

  /** Marks a kept picture as just used, on disk as well so that a restart remembers it. */
  async touch(target) {
    const now = new Date();
    utimes(target, now, now).catch(() => {});
    if (!this.kept) {
      await this.inTurn(() => this.trim(target)).catch(() => {});
    }
    const entry = this.kept?.get(target);
    if (!entry) return;
    this.kept.delete(target);
    this.kept.set(target, entry);
  }

  /** Removes the pictures unused the longest while there are too many, but not the one just asked for. */
  async trim(asked) {
    for (const [oldest, bytes] of [...this.kept]) {
      if (this.keptBytes <= this.maxCacheBytes) break;
      if (oldest === asked) continue;
      try {
        await unlink(oldest);
      } catch (err) {
        if (err?.code !== 'ENOENT') continue; // still on the disk, so it still counts and is tried again
      }
      this.kept.delete(oldest);
      this.keptBytes -= bytes;
      const evictedMem = this.memory.get(oldest);
      if (evictedMem) {
        this.memory.delete(oldest);
        this.memoryBytes -= evictedMem.body.length;
      }
    }
  }

  async readKept() {
    const found = [];
    for (const entry of await readdir(this.cacheDir, { recursive: true, withFileTypes: true })) {
      if (!entry.isFile() || !entry.name.endsWith('.webp')) continue;
      const file = path.join(entry.parentPath, entry.name);
      const info = await stat(file).catch(() => null);
      if (info) found.push([file, info.size, info.mtimeMs]);
    }
    found.sort((a, b) => a[2] - b[2]);
    this.kept = new Map(found.map(([file, size]) => [file, size]));
    this.keptBytes = found.reduce((sum, one) => sum + one[1], 0);
  }
}

function sendJson(res, status, payload) {
  const bytes = Buffer.from(JSON.stringify(payload));
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': bytes.length,
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'no-referrer',
  });
  res.end(bytes);
}

async function readRawBody(req, maxBytes = MAX_API_BODY) {
  const chunks = [];
  let total = 0;
  for await (const chunk of req) {
    total += chunk.length;
    if (total > maxBytes) {
      const err = new Error('Payload too large');
      err.statusCode = 413;
      throw err;
    }
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
}

/** Whether a WebSocket is opened by our own page, also through Discord's proxy; any other page would play with the visitor's sign-in. */
export function isOwnOrigin(req) {
  const origin = req.headers.origin;
  if (!origin) return true; // not a browser
  try {
    const { hostname, host } = new URL(origin);
    return host === req.headers.host || host === req.headers['x-forwarded-host'] || hostname.endsWith('.discordsays.com');
  } catch {
    return false;
  }
}

function escapeHtml(text) {
  return String(text).replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
}

function launcherHtml(appName = 'MTGPocket Arena') {
  const safeTitle = escapeHtml(appName);
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${safeTitle}</title>
  <link rel="stylesheet" href="/mtg/civ13-tgui.css">
</head>
<body data-mtg-assets="/mtg/cards" data-mtg-api="/mtg/api/v1" data-mtg-ws="/ws/v1" data-mtg-title="${safeTitle}">
  <div id="mtg-auth-banner" hidden style="padding:10px 14px;background:#2b1f14;color:#f5e6c8;border-bottom:1px solid #8a6432;font-family:sans-serif;font-size:14px;">
    Sign in with Discord to play MTGPocket Arena:
    <a href="/auth/login?next=/mtg" style="color:#ffd27d;font-weight:700;margin-left:8px;">Sign in with Discord</a>
  </div>
  <div id="root"></div>
  <script src="/mtg/client.js" defer></script>
  <script src="/mtg/civ13-tgui.js" defer></script>
</body>
</html>`;
}

/**
 * CSP-safe browser bootstrap script served at `GET /mtg/client.js`.
 * Defines `window.Civ13Tgui` before `civ13-tgui.js` executes and answers the
 * actions of the MtgArena screen (`create_match`, `join_match`, `spectate`,
 * `refresh`, `leave`, `command`, `pocket`) from `/api/v1/*`. The screen itself opens
 * `/ws/v1/matches/{id}` for as long as it shows a game.
 */
export function clientBridgeJs() {
  return `(function () {
  'use strict';
  const dataset = (document.body && document.body.dataset) || {};
  const apiBase = (dataset.mtgApi || '/api/v1').replace(/\\/+$/, '');
  const wsBase = (dataset.mtgWs || '/ws/v1').replace(/\\/+$/, '');
  const title = dataset.mtgTitle || 'MTGPocket Arena';
  const authBanner = document.getElementById('mtg-auth-banner');
  const MATCH = /^[A-Za-z0-9_-]{1,64}$/;
  // Opened over a room of Hotel Delphine, whose page wants to know which game is on (hotel/app.js).
  const inHotel = new URLSearchParams(location.search).get('in') === 'hotel' && window.parent && window.parent !== window;

  let matchId = null;
  // Every change of what is shown has a number; the answer to an older request is thrown away.
  let shown = 0;
  let asked = 0;
  const arena = {
    tableName: title,
    assetBaseUrl: dataset.mtgAssets || '/mtg/cards',
    wsUrl: null,
    view: null,
    tables: [],
    pocket: null,
    statusMessage: null,
    offline: 0,
    isGuest: 0,
  };

  function push() {
    if (inHotel) {
      const view = arena.view;
      const seat = view && typeof view.viewerSeat === 'number' ? view.viewerSeat : null;
      window.parent.postMessage({ mtg: { match: matchId, seat: seat, practice: Boolean(view && view.practice) } }, location.origin);
    }
    const payload = JSON.stringify({
      config: { template: 'mtg_arena.tmpl', title: title, status: 2, title_bar: 0 },
      data: arena,
    });
    if (typeof window.receiveUpdateData === 'function') {
      window.receiveUpdateData(payload);
    } else {
      window.Civ13Tgui.queue.push(payload);
    }
  }

  function show(id, view) {
    matchId = id;
    arena.view = view;
    arena.wsUrl = id ? (location.protocol === 'https:' ? 'wss:' : 'ws:') + '//' + location.host + wsBase + '/matches/' + encodeURIComponent(id) : null;
    try {
      const url = new URL(location.href);
      if (id) url.searchParams.set('match', id);
      else url.searchParams.delete('match');
      url.searchParams.delete('do');
      history.replaceState(null, '', url.toString());
    } catch (_) {}
  }

  // Returns the answer, or null after saying what went wrong.
  async function ask(method, pathname, body) {
    const options = { method: method, credentials: 'same-origin', headers: { 'Accept': 'application/json' } };
    if (body !== undefined) {
      options.headers['Content-Type'] = 'application/json';
      options.body = JSON.stringify(body);
    }
    let response = null;
    let data = null;
    try {
      response = await fetch(apiBase + pathname, options);
      data = await response.json();
    } catch (_) {}
    const status = response ? response.status : 0;
    if (authBanner) authBanner.hidden = status !== 401;
    arena.offline = status === 0 || status === 502 || status === 503 ? 1 : 0;
    if (response && response.ok && data) return data;
    if (status === 404 && pathname === '/pocket') return null; // an older card game server has none of this
    arena.statusMessage = (data && (data.message || data.error)) || 'The card game did not answer. Try again in a moment.';
    if (status === 404 && matchId) show(null, null);
    return null;
  }

  async function refresh() {
    const at = shown;
    const id = matchId;
    if (id) {
      const view = await ask('GET', '/matches/' + encodeURIComponent(id) + '/view');
      if (at !== shown) return;
      if (view && view.stage === 'closed') show(null, null);
      else if (view) arena.view = view;
      if (matchId) return;
    }
    const listed = await ask('GET', '/matches');
    if (at === shown && listed && Array.isArray(listed.matches)) arena.tables = listed.matches;
    if (at === shown && listed) await pocket('{"do":"home"}');
  }

  // Cards, decks and rewards. They have a number of their own, so that a game that opens meanwhile stays.
  async function pocket(payload) {
    const nr = ++asked;
    const answer = await ask('POST', '/pocket', { request: JSON.parse(payload) });
    if (nr === asked && answer && answer.home) arena.pocket = Object.assign(answer, { nr: nr });
  }

  async function handle(action, params) {
    if (action === 'pocket') {
      arena.statusMessage = null;
      if (params && typeof params.payload === 'string') await pocket(params.payload);
      return;
    }
    if (action !== 'refresh') {
      shown += 1;
      arena.statusMessage = null;
    }
    const at = shown;
    const id = params && String(params.value || '');
    if (action === 'create_match' || action === 'join_match') {
      if (action === 'join_match' && !MATCH.test(id)) return;
      const opened = action === 'create_match'
        ? await ask('POST', '/matches/create', Object.assign({ practice: id !== 'table', rulesStrict: true }, id.startsWith('battle:') ? { battle: id.slice(7) } : {}))
        : await ask('POST', '/matches/' + encodeURIComponent(id) + '/join', {});
      if (at !== shown) return;
      if (opened && opened.view) show(String(opened.matchId), opened.view);
      else await refresh();
    } else if (action === 'spectate') {
      if (!MATCH.test(id)) return;
      show(id, null);
      await refresh();
    } else if (action === 'leave') {
      show(null, null);
      await refresh();
    } else if (action === 'command') {
      if (!matchId || !params || typeof params.payload !== 'string') return;
      const answer = await ask('POST', '/matches/' + encodeURIComponent(matchId) + '/command', { command: JSON.parse(params.payload) });
      if (at !== shown) return;
      if (answer && answer.view && answer.view.stage !== 'closed') {
        arena.view = answer.view;
      } else {
        const told = arena.statusMessage;
        if (answer) show(null, null);
        await refresh();
        arena.statusMessage = told;
      }
    } else {
      await refresh();
    }
  }

  function act(action, params) {
    handle(action, params).catch(function () {
      arena.statusMessage = 'That did not work. Try again.';
    }).then(push);
  }

  window.Civ13Tgui = {
    queue: [],
    acceptSnapshot: function () { return true; },
    ready: function () {
      push();
      const asked = new URLSearchParams(location.search);
      const linked = asked.get('match');
      if (linked && MATCH.test(linked)) act(asked.get('do') === 'join' ? 'join_match' : 'spectate', { value: linked });
      else if (asked.get('do') === 'table') act('create_match', { value: 'table' });
      else act('refresh');
    },
    fallback: function () {},
    send: function (route, params) {
      act(String(route || '').replace(/^act\\//, ''), params || {});
    },
  };
})();
`;
}

/**
 * Browser & Discord Activity gateway plugin for MTGPocket Arena.
 */
export class MtgGateway {
  constructor({
    sidecarUrl = 'http://127.0.0.1:45304',
    sidecarToken = '',
    cacheDir,
    repoRoot = DEFAULT_REPO_ROOT,
    tguiDir = null,
    fetchImpl = globalThis.fetch,
    authResolver = () => null,
    appName = 'MTGPocket Arena',
  } = {}) {
    this.sidecar = new URL(sidecarUrl);
    this.sidecarToken = sidecarToken;
    this.authResolver = authResolver;
    this.appName = appName;
    this.fetchImpl = fetchImpl;
    this.tguiDir = path.resolve(tguiDir ?? path.join(repoRoot, 'UI', 'tgui'));
    this.imageCache = new ScryfallImageCache({ cacheDir, fetchImpl });
  }

  /**
   * Handles HTTP requests for `/mtg`, `/mtg/client.js`, `/mtg/civ13-tgui.{js,css}`,
   * `/mtg/cards/*`, `/api/v1/matches*`, and `/api/v1/sessions/mint`.
   * Returns `true` if the route belonged to MTGPocket, `false` otherwise.
   */
  async handleHttp(req, res, url = new URL(req.url, 'http://localhost')) {
    const pathname = url.pathname;

    if (req.method === 'GET' && (pathname === '/mtg' || pathname === '/mtg/')) {
      const body = Buffer.from(launcherHtml(this.appName));
      res.writeHead(200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Content-Length': body.length,
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
        'Referrer-Policy': 'no-referrer',
      });
      res.end(body);
      return true;
    }

    if (req.method === 'GET' && pathname === '/mtg/client.js') {
      const body = Buffer.from(clientBridgeJs());
      res.writeHead(200, {
        'Content-Type': 'text/javascript; charset=utf-8',
        'Content-Length': body.length,
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
        'Referrer-Policy': 'no-referrer',
      });
      res.end(body);
      return true;
    }

    if ((req.method === 'GET' || req.method === 'HEAD') && Object.prototype.hasOwnProperty.call(STATIC_TGUI_FILES, pathname)) {
      const spec = STATIC_TGUI_FILES[pathname];
      const target = path.resolve(this.tguiDir, spec.file);
      const rootWithSep = this.tguiDir.endsWith(path.sep) ? this.tguiDir : `${this.tguiDir}${path.sep}`;
      if (!target.startsWith(rootWithSep)) {
        sendJson(res, 400, { error: 'invalid_asset_path' });
        return true;
      }
      try {
        const body = await readFile(target);
        const etag = ScryfallImageCache.makeEtag(target, body);
        if (matchesIfNoneMatch(req.headers['if-none-match'], etag)) {
          res.writeHead(304, {
            'ETag': etag,
            'Cache-Control': 'no-cache',
            'X-Content-Type-Options': 'nosniff',
          });
          res.end();
          return true;
        }
        res.writeHead(200, {
          'Content-Type': spec.type,
          'Content-Length': body.length,
          'ETag': etag,
          'Cache-Control': 'no-cache',
          'X-Content-Type-Options': 'nosniff',
        });
        res.end(req.method === 'HEAD' ? undefined : body);
      } catch (err) {
        sendJson(res, err?.code === 'ENOENT' ? 404 : 500, { error: 'asset_unavailable' });
      }
      return true;
    }

    if ((req.method === 'GET' || req.method === 'HEAD') && pathname.startsWith('/mtg/cards/')) {
      const spec = parseCardImageRequest(pathname);
      if (!spec) {
        sendJson(res, 400, { error: 'invalid_card_path' });
        return true;
      }
      try {
        const result = await this.imageCache.get(spec);
        if (matchesIfNoneMatch(req.headers['if-none-match'], result.etag)) {
          res.writeHead(304, {
            'ETag': result.etag,
            'Cache-Control': 'public, max-age=31536000, immutable',
            'X-Cache': result.cacheHit ? 'HIT' : 'MISS',
          });
          res.end();
          return true;
        }
        res.writeHead(200, {
          'Content-Type': result.contentType,
          'Content-Length': result.body.length,
          ...(result.etag ? { 'ETag': result.etag } : {}),
          'Cache-Control': 'public, max-age=31536000, immutable',
          'X-Cache': result.cacheHit ? 'HIT' : 'MISS',
          'X-Content-Type-Options': 'nosniff',
        });
        res.end(req.method === 'HEAD' ? undefined : result.body);
      } catch (err) {
        sendJson(res, err?.statusCode ?? 502, { error: 'card_fetch_failed', message: err?.message ?? 'Card art unavailable' });
      }
      return true;
    }

    const apiPath = pathname.startsWith('/mtg/api/') ? pathname.slice('/mtg'.length) : pathname;
    const isList = req.method === 'GET' && apiPath === '/api/v1/matches';
    const isCreate = req.method === 'POST' && apiPath === '/api/v1/matches/create';
    const isPocket = req.method === 'POST' && apiPath === '/api/v1/pocket';
    const isMint = req.method === 'POST' && apiPath === '/api/v1/sessions/mint';
    const viewMatch = req.method === 'GET' ? API_VIEW_RE.exec(apiPath) : null;
    const moveMatch = req.method === 'POST' ? API_CMD_RE.exec(apiPath) ?? API_JOIN_RE.exec(apiPath) : null;
    if (!isList && !isCreate && !isPocket && !isMint && !viewMatch && !moveMatch) return false;

    const identity = await this.authResolver(req);
    if (!identity || !identity.user) {
      sendJson(res, 401, { error: 'signed_out', message: 'Sign in with Discord or launch from BYOND to play MTGPocket Arena.' });
      return true;
    }

    let bodyBuf = Buffer.alloc(0);
    if (req.method === 'POST') {
      try {
        bodyBuf = await readRawBody(req);
      } catch (err) {
        sendJson(res, err?.statusCode ?? 400, { error: 'bad_request', message: err?.message ?? 'Invalid body' });
        return true;
      }
    }

    // Who asks and what they may see is said by the headers below, never by the page.
    const targetUrl = new URL(apiPath, this.sidecar);
    const userStr = String(identity.user).replace(/[\r\n]/g, '');
    // A header holds Latin letters only, and a Discord name can be anything.
    const nameStr = encodeURIComponent(String(identity.name || identity.ckey || guestName(userStr)).toWellFormed());
    const headers = {
      'Accept': 'application/json',
      'X-Sidecar-Token': this.sidecarToken,
      'X-Auth-Provider': identity.provider || 'discord',
      'X-Auth-User': userStr,
      'X-Civ13-User': userStr,
      'X-Civ13-Name': nameStr,
    };
    if (identity.ckey) headers['X-Auth-Ckey'] = String(identity.ckey).replace(/[\r\n]/g, '');
    if (bodyBuf.length > 0) headers['Content-Type'] = 'application/json';

    try {
      const upstream = await this.fetchImpl(targetUrl.toString(), {
        method: req.method,
        headers,
        body: req.method === 'POST' ? bodyBuf : undefined,
      });
      const out = Buffer.from(await upstream.arrayBuffer());
      res.writeHead(upstream.status, {
        'Content-Type': upstream.headers?.get?.('content-type') || 'application/json; charset=utf-8',
        'Content-Length': out.length,
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
      });
      res.end(out);
    } catch {
      sendJson(res, 502, { error: 'sidecar_offline', message: 'The card game is not available right now. Try again in a moment.' });
    }
    return true;
  }

  /**
   * Handles HTTP Upgrade requests for `WS /ws/v1/matches/{id}` by tunneling
   * authenticated connections to the loopback `mtgpocket-server`.
   * Returns `true` if handled, `false` if path is not an MTG WebSocket route.
   */
  async handleUpgrade(req, socket, head) {
    const url = new URL(req.url, 'http://localhost');
    const wsMatch = WS_MATCH_RE.exec(url.pathname);
    if (!wsMatch) return false;

    if (!isOwnOrigin(req)) {
      socket.write('HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n');
      socket.destroy();
      return true;
    }

    const ticket = url.searchParams.get('ticket');
    const validTicket = typeof ticket === 'string' && TICKET_RE.test(ticket);
    const identity = validTicket ? null : await this.authResolver(req);

    if (!validTicket && (!identity || !identity.user)) {
      socket.write('HTTP/1.1 401 Unauthorized\r\nConnection: close\r\n\r\n');
      socket.destroy();
      return true;
    }

    const port = Number(this.sidecar.port) || (this.sidecar.protocol === 'https:' ? 443 : 80);
    const host = this.sidecar.hostname || '127.0.0.1';
    const upstream = net.connect({ host, port }, () => {
      const lines = [
        `GET ${url.pathname}${validTicket ? `?ticket=${ticket}` : ''} HTTP/1.1`,
        `Host: ${host}:${port}`,
        'Connection: Upgrade',
        'Upgrade: websocket',
        `Sec-WebSocket-Key: ${req.headers['sec-websocket-key'] || ''}`,
        `Sec-WebSocket-Version: ${req.headers['sec-websocket-version'] || '13'}`,
        `X-Sidecar-Token: ${this.sidecarToken}`,
      ];
      if (identity?.user) {
        const safeUser = String(identity.user).replace(/[\r\n]/g, '');
        lines.push(`X-Auth-Provider: ${identity.provider || 'discord'}`);
        lines.push(`X-Auth-User: ${safeUser}`);
        lines.push(`X-Civ13-User: ${safeUser}`);
      }
      if (identity?.ckey) {
        lines.push(`X-Auth-Ckey: ${String(identity.ckey).replace(/[\r\n]/g, '')}`);
      }
      upstream.write(`${lines.join('\r\n')}\r\n\r\n`);
      if (head && head.length) upstream.write(head);
      upstream.pipe(socket);
      socket.pipe(upstream);
    });

    const fail = () => {
      if (!socket.destroyed) {
        socket.write('HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\n\r\n');
        socket.destroy();
      }
    };
    upstream.on('error', fail);
    socket.on('error', () => upstream.destroy());
    return true;
  }
}

/** Helper to attach `MtgGateway` HTTP + WS upgrade routes to an existing `http.Server`. */
export function attachMtgGateway(server, gateway) {
  server.on('upgrade', (req, socket, head) => {
    gateway.handleUpgrade(req, socket, head).catch(() => {
      if (!socket.destroyed) socket.destroy();
    });
  });
}

export { http };
