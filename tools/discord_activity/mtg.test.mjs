import assert from 'node:assert/strict';
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import http from 'node:http';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { describe, it } from 'node:test';
import { MtgGateway, ScryfallImageCache, clientBridgeJs, parseCardImageRequest } from './mtg.mjs';

const VALID_ID = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

describe('parseCardImageRequest (SSRF & path traversal protection)', () => {
  it('accepts valid Scryfall WebP routes and normalizes case', () => {
    const parsed = parseCardImageRequest(`/mtg/cards/normal/front/${VALID_ID.toUpperCase()}.webp`);
    assert.deepEqual(parsed, { size: 'normal', face: 'front', id: VALID_ID });
  });

  it('rejects path traversal, invalid sizes, non-UUIDs, and non-webp extensions', () => {
    assert.equal(parseCardImageRequest(`/mtg/cards/../../etc/passwd`), null);
    assert.equal(parseCardImageRequest(`/mtg/cards/normal/front/../../../secret.webp`), null);
    assert.equal(parseCardImageRequest(`/mtg/cards/huge/front/${VALID_ID}.webp`), null);
    assert.equal(parseCardImageRequest(`/mtg/cards/normal/side/${VALID_ID}.webp`), null);
    assert.equal(parseCardImageRequest(`/mtg/cards/normal/front/not-a-uuid.webp`), null);
    assert.equal(parseCardImageRequest(`/mtg/cards/normal/front/${VALID_ID}.png`), null);
    assert.equal(parseCardImageRequest(`/mtg/cards/normal/front/${VALID_ID}.webp?x=1`), null);
  });
});

describe('ScryfallImageCache (disk caching & upstream validation)', () => {
  it('fetches once from upstream and serves subsequent requests from disk cache', async () => {
    const dir = await mkdtemp(path.join(os.tmpdir(), 'mtg-cache-'));
    try {
      let fetchCalls = 0;
      const fakeWebp = Buffer.from('RIFFxxxxWEBPfakeimagebytes');
      const cache = new ScryfallImageCache({
        cacheDir: dir,
        fetchImpl: async (url, opts) => {
          fetchCalls += 1;
          assert.equal(url, `https://cards.scryfall.io/small/front/a/a/${VALID_ID}.webp`);
          assert.match(opts.headers['User-Agent'], /Civ13-MTGPocket-Proxy/);
          return {
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'image/webp' }),
            arrayBuffer: async () => fakeWebp,
          };
        },
      });

      const first = await cache.get({ size: 'small', face: 'front', id: VALID_ID });
      assert.equal(first.cacheHit, false);
      assert.deepEqual(first.body, fakeWebp);
      assert.equal(fetchCalls, 1);

      const second = await cache.get({ size: 'small', face: 'front', id: VALID_ID });
      assert.equal(second.cacheHit, true);
      assert.deepEqual(second.body, fakeWebp);
      assert.equal(fetchCalls, 1);
    } finally {
      await rm(dir, { recursive: true, force: true });
    }
  });
});

describe('MtgGateway (auth enforcement, browser bridge, TGUI assets, API proxy, Scryfall route, WS upgrade)', () => {
  it('serves /mtg, /mtg/client.js, /mtg/civ13-tgui.{js,css}, /mtg/cards/*, proxies /api/v1/*, and tunnels WS upgrades', async () => {
    const dir = await mkdtemp(path.join(os.tmpdir(), 'mtg-gw-'));
    const tguiDir = await mkdtemp(path.join(os.tmpdir(), 'mtg-tgui-'));
    await writeFile(path.join(tguiDir, 'civ13-tgui.js'), '/* tgui js */');
    await writeFile(path.join(tguiDir, 'civ13-tgui.css'), '/* tgui css */');

    const sidecarCalls = [];
    const fakeSidecar = http.createServer((req, res) => {
      sidecarCalls.push({ method: req.method, url: req.url, headers: req.headers });
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: true, matchId: 'match-7', seq: 3, matches: [] }));
    });
    fakeSidecar.on('upgrade', (req, socket) => {
      sidecarCalls.push({ upgrade: true, url: req.url, headers: req.headers });
      socket.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n');
      socket.end();
    });
    await new Promise(resolve => fakeSidecar.listen(0, '127.0.0.1', resolve));
    const sidecarPort = fakeSidecar.address().port;

    const gateway = new MtgGateway({
      sidecarUrl: `http://127.0.0.1:${sidecarPort}`,
      sidecarToken: 'test-sidecar-secret-token-32bytes',
      cacheDir: dir,
      tguiDir,
      authResolver: req => (req.headers['x-test-user'] ? { user: req.headers['x-test-user'], ckey: 'ada' } : null),
      fetchImpl: (url, opts) => {
        if (String(url).startsWith('https://cards.scryfall.io/')) {
          return Promise.resolve({
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'image/webp' }),
            arrayBuffer: async () => Buffer.from('WEBP_BYTES'),
          });
        }
        return fetch(url, opts);
      },
    });

    const front = http.createServer((req, res) => {
      gateway.handleHttp(req, res).then(handled => {
        if (!handled) {
          res.writeHead(404);
          res.end('not found');
        }
      });
    });
    front.on('upgrade', (req, socket, head) => gateway.handleUpgrade(req, socket, head));
    await new Promise(resolve => front.listen(0, '127.0.0.1', resolve));
    const frontPort = front.address().port;

    try {
      // 1. Launcher page loads /mtg/client.js before /mtg/civ13-tgui.js (no inline script)
      const pageRes = await fetch(`http://127.0.0.1:${frontPort}/mtg`);
      assert.equal(pageRes.status, 200);
      const html = await pageRes.text();
      assert.match(html, /data-mtg-assets="\/mtg\/cards"/);
      assert.match(html, /<script src="\/mtg\/client\.js" defer><\/script>/);
      assert.match(html, /<script src="\/mtg\/civ13-tgui\.js" defer><\/script>/);
      assert.ok(html.indexOf('/mtg/client.js') < html.indexOf('/mtg/civ13-tgui.js'));

      // 1b. Browser bridge script & TGUI bundle assets
      const clientRes = await fetch(`http://127.0.0.1:${frontPort}/mtg/client.js`);
      assert.equal(clientRes.status, 200);
      assert.match(await clientRes.text(), /window\.Civ13Tgui\s*=/);
      assert.match(clientBridgeJs(), /mtg_arena\.tmpl/);

      const tguiJs = await fetch(`http://127.0.0.1:${frontPort}/mtg/civ13-tgui.js`);
      assert.equal(tguiJs.status, 200);
      assert.equal(await tguiJs.text(), '/* tgui js */');

      const tguiCss = await fetch(`http://127.0.0.1:${frontPort}/mtg/civ13-tgui.css`);
      assert.equal(tguiCss.status, 200);
      assert.equal(await tguiCss.text(), '/* tgui css */');

      // 2. Card image proxy + cache hit
      const card1 = await fetch(`http://127.0.0.1:${frontPort}/mtg/cards/normal/front/${VALID_ID}.webp`);
      assert.equal(card1.status, 200);
      assert.equal(card1.headers.get('x-cache'), 'MISS');
      assert.match(card1.headers.get('cache-control'), /immutable/);
      const card2 = await fetch(`http://127.0.0.1:${frontPort}/mtg/cards/normal/front/${VALID_ID}.webp`);
      assert.equal(card2.headers.get('x-cache'), 'HIT');

      // 3. Invalid card path blocked with 400
      const badCard = await fetch(`http://127.0.0.1:${frontPort}/mtg/cards/normal/front/not-a-uuid.webp`);
      assert.equal(badCard.status, 400);

      // 4. Unauthenticated API call rejected with 401
      const unauth = await fetch(`http://127.0.0.1:${frontPort}/api/v1/matches/match-7/view`);
      assert.equal(unauth.status, 401);

      // 5. Authenticated API calls proxied with sidecar token & verified identity headers
      const auth = await fetch(`http://127.0.0.1:${frontPort}/api/v1/matches/match-7/view`, {
        headers: { 'x-test-user': '123456789012345678' },
      });
      assert.equal(auth.status, 200);
      assert.deepEqual(await auth.json(), { ok: true, matchId: 'match-7', seq: 3, matches: [] });
      assert.equal(sidecarCalls[0].headers['x-sidecar-token'], 'test-sidecar-secret-token-32bytes');
      assert.equal(sidecarCalls[0].headers['x-auth-user'], '123456789012345678');
      assert.equal(sidecarCalls[0].headers['x-civ13-user'], '123456789012345678');
      assert.equal(sidecarCalls[0].headers['x-auth-ckey'], 'ada');

      const listRes = await fetch(`http://127.0.0.1:${frontPort}/api/v1/matches`, {
        headers: { 'x-test-user': '123456789012345678' },
      });
      assert.equal(listRes.status, 200);

      const mintRes = await fetch(`http://127.0.0.1:${frontPort}/api/v1/sessions/mint`, {
        method: 'POST',
        headers: { 'x-test-user': '123456789012345678', 'content-type': 'application/json' },
        body: JSON.stringify({ matchId: 'match-7' }),
      });
      assert.equal(mintRes.status, 200);

      // 6. Unauthenticated WS upgrade rejected with 401
      const ws401 = await new Promise(resolve => {
        const sock = net.connect(frontPort, '127.0.0.1', () => {
          sock.write('GET /ws/v1/matches/match-7 HTTP/1.1\r\nHost: localhost\r\nConnection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n');
        });
        let data = '';
        sock.on('data', chunk => { data += chunk.toString('utf8'); });
        sock.on('end', () => resolve(data));
      });
      assert.match(ws401, /^HTTP\/1\.1 401 Unauthorized/);

      // 7. Ticket-authenticated WS upgrade tunneled to sidecar with 101
      const ws101 = await new Promise(resolve => {
        const sock = net.connect(frontPort, '127.0.0.1', () => {
          sock.write('GET /ws/v1/matches/match-7?ticket=valid_ticket_token_12345678 HTTP/1.1\r\nHost: localhost\r\nConnection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n');
        });
        let data = '';
        sock.on('data', chunk => { data += chunk.toString('utf8'); });
        sock.on('end', () => resolve(data));
      });
      assert.match(ws101, /^HTTP\/1\.1 101 Switching Protocols/);
    } finally {
      front.close();
      fakeSidecar.close();
      await rm(dir, { recursive: true, force: true });
      await rm(tguiDir, { recursive: true, force: true });
    }
  });
});
