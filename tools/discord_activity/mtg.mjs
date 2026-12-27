/**
 * MTGPocket Arena gateway plugin for Civ13's Discord Activity & Browser server.
 *
 * Serves:
 * - GET /mtg                                         (browser + Discord Activity launcher shell)
 * - GET /mtg/client.js                               (CSP-safe browser window.Civ13Tgui bridge)
 * - GET /mtg/civ13-tgui.js, /mtg/civ13-tgui.css      (React 19 TGUI bundle served directly)
 * - GET /mtg/cards/{size}/{face}/{scryfallId}.webp   (same-origin disk-caching Scryfall WebP proxy)
 * - GET /api/v1/matches                              (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/matches/create                      (authenticated proxy to mtgpocket-server)
 * - GET /api/v1/matches/{id}/view                    (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/matches/{id}/command                (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/sessions/mint                       (authenticated proxy to mtgpocket-server)
 * - WS  /ws/v1/matches/{id}                          (authenticated WebSocket tunnel to mtgpocket-server)
 *
 * Standard library only (node:fs, node:http, node:net, node:path, node:crypto, node:url).
 */
import { randomBytes } from 'node:crypto';
import { mkdir, readFile, rename, unlink, writeFile } from 'node:fs/promises';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_REPO_ROOT = path.resolve(HERE, '..', '..');

const ALLOWED_SIZES = new Set(['small', 'normal', 'large', 'art_crop', 'border_crop']);
const ALLOWED_FACES = new Set(['front', 'back']);
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const MATCH_ID_RE = /^[A-Za-z0-9_-]{1,64}$/;
const TICKET_RE = /^[A-Za-z0-9._-]{16,256}$/;
const MAX_CARD_BYTES = 5 * 1024 * 1024;
const MAX_API_BODY = 64 * 1024;
const CARD_ROUTE_RE = /^\/mtg\/cards\/([a-z_]{4,12})\/(front|back)\/([0-9a-f-]{36})\.webp$/i;
const API_VIEW_RE = /^\/api\/v1\/matches\/([A-Za-z0-9_-]{1,64})\/view$/;
const API_CMD_RE = /^\/api\/v1\/matches\/([A-Za-z0-9_-]{1,64})\/command$/;
const WS_MATCH_RE = /^\/ws\/v1\/matches\/([A-Za-z0-9_-]{1,64})$/;

const STATIC_TGUI_FILES = {
  '/mtg/civ13-tgui.js': { file: 'civ13-tgui.js', type: 'text/javascript; charset=utf-8' },
  '/mtg/civ13-tgui.css': { file: 'civ13-tgui.css', type: 'text/css; charset=utf-8' },
};

/**
 * Strictly validates `/mtg/cards/{size}/{face}/{scryfallId}.webp`.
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
 * Same-origin Scryfall WebP disk-caching proxy.
 * Uses strict allowlists + resolved-path containment to prevent SSRF and path traversal.
 */
export class ScryfallImageCache {
  constructor({ cacheDir, fetchImpl = globalThis.fetch, upstreamBaseUrl = 'https://cards.scryfall.io', userAgent = 'Civ13-MTGPocket-Proxy/1.0' } = {}) {
    if (!cacheDir || typeof cacheDir !== 'string') throw new Error('cacheDir is required');
    this.cacheDir = path.resolve(cacheDir);
    this.fetchImpl = fetchImpl;
    this.upstreamBaseUrl = upstreamBaseUrl.replace(/\/+$/, '');
    this.userAgent = userAgent;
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

  upstreamUrl({ size, face, id }, ext = 'webp') {
    return `${this.upstreamBaseUrl}/${size}/${face}/${id[0]}/${id[1]}/${id}.${ext}`;
  }

  async get(spec) {
    const target = this.diskPath(spec);
    try {
      const body = await readFile(target);
      const isJpeg = body.length >= 2 && body[0] === 0xff && body[1] === 0xd8;
      return { body, contentType: isJpeg ? 'image/jpeg' : 'image/webp', cacheHit: true };
    } catch (err) {
      if (err?.code !== 'ENOENT') throw err;
    }

    const fetchSpec = async ext => this.fetchImpl(this.upstreamUrl(spec, ext), {
      method: 'GET',
      headers: {
        'Accept': 'image/webp,image/jpeg,image/*;q=0.8',
        'User-Agent': this.userAgent,
      },
      redirect: 'follow',
    });

    let upstream = await fetchSpec('webp');
    if (upstream && upstream.status === 404) {
      upstream = await fetchSpec('jpg');
    }

    if (!upstream || !upstream.ok) {
      const status = upstream?.status ?? 502;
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
      await rename(tmp, target);
    } catch (err) {
      await unlink(tmp).catch(() => {});
      throw err;
    }

    return { body, contentType, cacheHit: false };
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
<body data-mtg-assets="/mtg/cards" data-mtg-api="/api/v1" data-mtg-ws="/ws/v1" data-mtg-title="${safeTitle}">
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
 * Defines `window.Civ13Tgui` before `civ13-tgui.js` executes and bridges TGUI
 * actions (`create_match`, `command`, `refresh`, `join_match`, `spectate`,
 * `mint_ticket`) to `/api/v1/*` and `/ws/v1/matches/*`.
 */
export function clientBridgeJs() {
  return `(function () {
  'use strict';
  const body = document.body;
  const assetBaseUrl = (body && body.dataset && body.dataset.mtgAssets) || '/mtg/cards';
  const apiBase = ((body && body.dataset && body.dataset.mtgApi) || '/api/v1').replace(/\\/+$/, '');
  const wsBase = ((body && body.dataset && body.dataset.mtgWs) || '/ws/v1').replace(/\\/+$/, '');
  const title = (body && body.dataset && body.dataset.mtgTitle) || 'MTGPocket Arena';
  const authBanner = document.getElementById('mtg-auth-banner');

  const arena = {
    tableName: title,
    assetBaseUrl: assetBaseUrl,
    matchId: null,
    wsUrl: null,
    sessionTicket: null,
    view: null,
    events: [],
    statusMessage: 'Click "Start Practice Match" to play vs Practice Bot, or "Join Match" to load an active table.',
    offline: 0,
    isGuest: 0,
  };

  function wsUrlFor(matchId) {
    if (!matchId) return null;
    const proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
    return proto + '//' + location.host + wsBase + '/matches/' + encodeURIComponent(matchId);
  }

  function setAuthBanner(show) {
    if (authBanner) authBanner.hidden = !show;
  }

  function pushSnapshot() {
    const payload = JSON.stringify({
      config: {
        template: 'mtg_arena.tmpl',
        title: title,
        status: 2,
        title_bar: 0,
      },
      data: Object.assign({}, arena),
    });
    if (typeof window.receiveUpdateData === 'function') {
      window.receiveUpdateData(payload);
    } else if (window.Civ13Tgui && Array.isArray(window.Civ13Tgui.queue)) {
      window.Civ13Tgui.queue.push(payload);
    }
  }

  function applyServerPayload(res) {
    if (!res || typeof res !== 'object') return;
    if (res.matchId) {
      arena.matchId = String(res.matchId);
      arena.wsUrl = wsUrlFor(arena.matchId);
      try {
        const nextUrl = new URL(location.href);
        nextUrl.searchParams.set('match', arena.matchId);
        history.replaceState(null, '', nextUrl.toString());
      } catch (_) {}
    }
    if (res.ticket) arena.sessionTicket = String(res.ticket);
    if (res.view) arena.view = res.view;
    if (Array.isArray(res.events)) arena.events = res.events.slice(-40);
    arena.offline = 0;
    arena.statusMessage = res.message || null;
    setAuthBanner(false);
    pushSnapshot();
  }

  async function apiJson(method, pathname, bodyObj) {
    const opts = {
      method: method,
      credentials: 'same-origin',
      headers: { 'Accept': 'application/json' },
    };
    if (bodyObj !== undefined) {
      opts.headers['Content-Type'] = 'application/json';
      opts.body = JSON.stringify(bodyObj);
    }
    const resp = await fetch(apiBase + pathname, opts);
    let data = null;
    try { data = await resp.json(); } catch (_) {}
    if (resp.status === 401) {
      setAuthBanner(true);
      arena.statusMessage = (data && data.message) || 'Sign in with Discord to play MTGPocket Arena.';
      pushSnapshot();
      return null;
    }
    if (resp.status === 502 || resp.status === 503) {
      arena.offline = 1;
      arena.statusMessage = (data && data.message) || 'MTGPocket sidecar is currently unreachable.';
      pushSnapshot();
      return null;
    }
    if (!resp.ok) {
      arena.statusMessage = (data && (data.message || data.error)) || ('Request failed (' + resp.status + ')');
      pushSnapshot();
      return null;
    }
    return data;
  }

  async function loadMatchView(matchId) {
    if (!matchId) return;
    const data = await apiJson('GET', '/matches/' + encodeURIComponent(matchId) + '/view');
    if (data) applyServerPayload(Object.assign({ matchId: matchId }, data));
  }

  async function handleSend(route, params) {
    const action = String(route || '').replace(/^act\\//, '');
    try {
      if (action === 'create_match') {
        const mode = (params && params.value) || 'practice';
        const data = await apiJson('POST', '/matches/create', {
          mode: mode,
          practice: mode !== 'table',
          rulesStrict: true,
        });
        if (data) applyServerPayload(data);
        return;
      }
      if (action === 'command') {
        if (!arena.matchId) return;
        let command = params && params.payload;
        if (typeof command === 'string') {
          try { command = JSON.parse(command); } catch (_) { return; }
        }
        const data = await apiJson('POST', '/matches/' + encodeURIComponent(arena.matchId) + '/command', {
          command: command,
        });
        if (data) applyServerPayload(data);
        return;
      }
      if (action === 'mint_ticket') {
        const data = await apiJson('POST', '/sessions/mint', {
          matchId: arena.matchId,
          role: 'player',
        });
        if (data && data.ticket) {
          arena.sessionTicket = String(data.ticket);
          if (arena.matchId) arena.wsUrl = wsUrlFor(arena.matchId);
          pushSnapshot();
        }
        return;
      }
      if (action === 'refresh' || action === 'join_match' || action === 'spectate') {
        if (arena.matchId) {
          await loadMatchView(arena.matchId);
          return;
        }
        const listed = await apiJson('GET', '/matches');
        const matches = listed && Array.isArray(listed.matches) ? listed.matches : [];
        if (matches.length > 0 && matches[0] && matches[0].matchId) {
          await loadMatchView(matches[0].matchId);
        } else {
          arena.statusMessage = 'No active matches at this table yet. Click "Start Practice Match" to begin.';
          pushSnapshot();
        }
      }
    } catch (err) {
      arena.statusMessage = (err && err.message) || 'Action failed.';
      pushSnapshot();
    }
  }

  window.Civ13Tgui = {
    queue: [],
    acceptSnapshot: function () { return true; },
    ready: function () {
      pushSnapshot();
      try {
        const q = new URLSearchParams(location.search);
        const initialMatch = q.get('match');
        if (initialMatch && /^[A-Za-z0-9_-]{1,64}$/.test(initialMatch)) {
          arena.matchId = initialMatch;
          loadMatchView(initialMatch);
        }
      } catch (_) {}
    },
    fallback: function () {},
    send: function (route, params) {
      handleSend(route, params || {});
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

    if (req.method === 'GET' && Object.prototype.hasOwnProperty.call(STATIC_TGUI_FILES, pathname)) {
      const spec = STATIC_TGUI_FILES[pathname];
      const target = path.resolve(this.tguiDir, spec.file);
      const rootWithSep = this.tguiDir.endsWith(path.sep) ? this.tguiDir : `${this.tguiDir}${path.sep}`;
      if (!target.startsWith(rootWithSep)) {
        sendJson(res, 400, { error: 'invalid_asset_path' });
        return true;
      }
      try {
        const body = await readFile(target);
        res.writeHead(200, {
          'Content-Type': spec.type,
          'Content-Length': body.length,
          'Cache-Control': 'public, max-age=300',
          'X-Content-Type-Options': 'nosniff',
        });
        res.end(body);
      } catch (err) {
        sendJson(res, err?.code === 'ENOENT' ? 404 : 500, { error: 'asset_unavailable' });
      }
      return true;
    }

    if (req.method === 'GET' && pathname.startsWith('/mtg/cards/')) {
      const spec = parseCardImageRequest(pathname);
      if (!spec) {
        sendJson(res, 400, { error: 'invalid_card_path' });
        return true;
      }
      try {
        const result = await this.imageCache.get(spec);
        res.writeHead(200, {
          'Content-Type': result.contentType,
          'Content-Length': result.body.length,
          'Cache-Control': 'public, max-age=31536000, immutable',
          'X-Cache': result.cacheHit ? 'HIT' : 'MISS',
          'X-Content-Type-Options': 'nosniff',
        });
        res.end(result.body);
      } catch (err) {
        sendJson(res, err?.statusCode ?? 502, { error: 'card_fetch_failed', message: err?.message ?? 'Card art unavailable' });
      }
      return true;
    }

    const isList = req.method === 'GET' && pathname === '/api/v1/matches';
    const isCreate = req.method === 'POST' && pathname === '/api/v1/matches/create';
    const isMint = req.method === 'POST' && pathname === '/api/v1/sessions/mint';
    const viewMatch = req.method === 'GET' ? API_VIEW_RE.exec(pathname) : null;
    const cmdMatch = req.method === 'POST' ? API_CMD_RE.exec(pathname) : null;
    if (!isList && !isCreate && !isMint && !viewMatch && !cmdMatch) return false;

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

    const targetUrl = new URL(pathname + url.search, this.sidecar);
    const userStr = String(identity.user).replace(/[\r\n]/g, '');
    const nameStr = String(identity.name || identity.ckey || identity.user).replace(/[\r\n]/g, '');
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
      sendJson(res, 502, { error: 'sidecar_offline', message: 'MTGPocket server is unreachable.' });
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
        `GET ${url.pathname}${url.search} HTTP/1.1`,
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
