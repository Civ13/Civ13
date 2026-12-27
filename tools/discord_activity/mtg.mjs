/**
 * MTGPocket Arena gateway plugin for Civ13's Discord Activity & Browser server.
 *
 * Serves:
 * - GET /mtg                                         (browser + Discord Activity launcher shell)
 * - GET /mtg/cards/{size}/{face}/{scryfallId}.webp   (same-origin disk-caching Scryfall WebP proxy)
 * - GET /api/v1/matches/{id}/view                    (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/matches/create                      (authenticated proxy to mtgpocket-server)
 * - POST /api/v1/matches/{id}/command                (authenticated proxy to mtgpocket-server)
 * - WS  /ws/v1/matches/{id}                          (authenticated WebSocket tunnel to mtgpocket-server)
 *
 * Standard library only (node:fs, node:http, node:net, node:path, node:crypto).
 */
import { randomBytes } from 'node:crypto';
import { mkdir, readFile, rename, unlink, writeFile } from 'node:fs/promises';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';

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

  upstreamUrl({ size, face, id }) {
    return `${this.upstreamBaseUrl}/${size}/${face}/${id[0]}/${id[1]}/${id}.webp`;
  }

  async get(spec) {
    const target = this.diskPath(spec);
    try {
      const body = await readFile(target);
      return { body, contentType: 'image/webp', cacheHit: true };
    } catch (err) {
      if (err?.code !== 'ENOENT') throw err;
    }

    const url = this.upstreamUrl(spec);
    const upstream = await this.fetchImpl(url, {
      method: 'GET',
      headers: {
        'Accept': 'image/webp,image/*;q=0.8',
        'User-Agent': this.userAgent,
      },
      redirect: 'follow',
    });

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

function launcherHtml(appName = 'MTGPocket Arena') {
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${appName}</title>
  <link rel="stylesheet" href="/window/civ13/civ13-tgui.css">
</head>
<body data-mtg-assets="/mtg/cards" data-mtg-api="/api/v1" data-mtg-ws="/ws/v1">
  <div id="root"></div>
  <script src="/window/civ13/civ13-tgui.js" defer></script>
</body>
</html>`;
}

/**
 * Browser & Discord Activity gateway plugin for MTGPocket Arena.
 */
export class MtgGateway {
  constructor({
    sidecarUrl = 'http://127.0.0.1:45304',
    sidecarToken = '',
    cacheDir,
    fetchImpl = globalThis.fetch,
    authResolver = () => null,
    appName = 'MTGPocket Arena',
  } = {}) {
    this.sidecar = new URL(sidecarUrl);
    this.sidecarToken = sidecarToken;
    this.authResolver = authResolver;
    this.appName = appName;
    this.fetchImpl = fetchImpl;
    this.imageCache = new ScryfallImageCache({ cacheDir, fetchImpl });
  }

  /**
   * Handles HTTP requests for `/mtg`, `/mtg/cards/*`, and `/api/v1/matches/*`.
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

    const isCreate = req.method === 'POST' && pathname === '/api/v1/matches/create';
    const viewMatch = req.method === 'GET' ? API_VIEW_RE.exec(pathname) : null;
    const cmdMatch = req.method === 'POST' ? API_CMD_RE.exec(pathname) : null;
    if (!isCreate && !viewMatch && !cmdMatch) return false;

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
    const headers = {
      'Accept': 'application/json',
      'X-Sidecar-Token': this.sidecarToken,
      'X-Auth-Provider': identity.provider || 'discord',
      'X-Auth-User': String(identity.user),
    };
    if (identity.ckey) headers['X-Auth-Ckey'] = String(identity.ckey);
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
        lines.push(`X-Auth-Provider: ${identity.provider || 'discord'}`);
        lines.push(`X-Auth-User: ${String(identity.user).replace(/[\r\n]/g, '')}`);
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
