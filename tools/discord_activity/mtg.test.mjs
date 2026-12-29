import assert from 'node:assert/strict';
import { access, mkdir, mkdtemp, rm, writeFile, utimes } from 'node:fs/promises';
import http from 'node:http';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { describe, it } from 'node:test';
import vm from 'node:vm';
import { knowGuest } from './guest_names.mjs';
import { MtgGateway, ScryfallImageCache, clientBridgeJs, isOwnOrigin, parseCardImageRequest } from './mtg.mjs';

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
          assert.equal(url, `https://cards.scryfall.io/small/front/a/a/${VALID_ID}.jpg`);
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

describe('ScryfallImageCache (card backs)', () => {
  it('fetches the back of cards from the host that has them, and keeps it apart from the sides of a card', async () => {
    assert.deepEqual(parseCardImageRequest(`/mtg/cards/small/cardback/${VALID_ID}.webp`), { size: 'small', face: 'cardback', id: VALID_ID });
    const cache = new ScryfallImageCache({ cacheDir: os.tmpdir() });
    assert.equal(cache.upstreamUrl({ size: 'small', face: 'cardback', id: VALID_ID }), `https://backs.scryfall.io/small/a/a/${VALID_ID}.jpg`);
    assert.equal(cache.upstreamUrl({ size: 'small', face: 'back', id: VALID_ID }), `https://cards.scryfall.io/small/back/a/a/${VALID_ID}.jpg`);
    assert.notEqual(cache.diskPath({ size: 'small', face: 'cardback', id: VALID_ID }), cache.diskPath({ size: 'small', face: 'back', id: VALID_ID }));
  });
});

describe('ScryfallImageCache (what is kept)', () => {
  const ids = [1, 2, 3, 4].map(n => `${n}aaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee`);
  const upstream = calls => async url => {
    calls.push(url);
    return { ok: true, status: 200, headers: new Headers({ 'content-type': 'image/jpeg' }), arrayBuffer: async () => Buffer.alloc(100, 1) };
  };
  const spec = id => ({ size: 'small', face: 'front', id });

  it('fetches a picture once for two pages that want it together', async () => {
    const dir = await mkdtemp(path.join(os.tmpdir(), 'mtg-cache-'));
    try {
      const calls = [];
      const cache = new ScryfallImageCache({ cacheDir: dir, fetchImpl: upstream(calls) });
      await Promise.all([cache.get(spec(ids[0])), cache.get(spec(ids[0]))]);
      assert.equal(calls.length, 1);
    } finally {
      await rm(dir, { recursive: true, force: true });
    }
  });

  it('keeps count right when pictures arrive together, and trims a full folder on its first use', async () => {
    const dir = await mkdtemp(path.join(os.tmpdir(), 'mtg-cache-'));
    try {
      const options = { cacheDir: dir, fetchImpl: upstream([]), maxCacheBytes: 100 };
      const on = async cache => (await Promise.all(ids.map(id => access(cache.diskPath(spec(id))).then(() => 1, () => 0)))).reduce((a, b) => a + b);
      const cache = new ScryfallImageCache(options);
      await Promise.all(ids.map(id => cache.get(spec(id))));
      assert.equal(cache.keptBytes, 100);
      assert.equal(await on(cache), 1);

      const larger = new ScryfallImageCache({ ...options, maxCacheBytes: 1000 });
      for (const id of ids) await larger.get(spec(id));
      assert.equal(await on(larger), 4);
      const restarted = new ScryfallImageCache(options);
      assert.equal((await restarted.get(spec(ids[0]))).cacheHit, true);
      assert.equal(await on(restarted), 1);
    } finally {
      await rm(dir, { recursive: true, force: true });
    }
  });

  it('still counts a picture that could not be removed', async () => {
    const dir = await mkdtemp(path.join(os.tmpdir(), 'mtg-cache-'));
    try {
      const cache = new ScryfallImageCache({ cacheDir: dir, fetchImpl: upstream([]), maxCacheBytes: 100 });
      await cache.get(spec(ids[0]));
      // A folder in its place can't be removed as a file, whoever runs this.
      await rm(cache.diskPath(spec(ids[0])));
      await mkdir(cache.diskPath(spec(ids[0])));
      await cache.get(spec(ids[1]));
      assert.equal(cache.keptBytes, 200);
      await rm(cache.diskPath(spec(ids[0])), { recursive: true });
      await cache.get(spec(ids[2]));
      assert.equal(cache.keptBytes, 100);
    } finally {
      await rm(dir, { recursive: true, force: true });
    }
  });

  it('removes the pictures unused the longest once there are too many, also after a restart', async () => {
    const dir = await mkdtemp(path.join(os.tmpdir(), 'mtg-cache-'));
    try {
      const calls = [];
      const options = { cacheDir: dir, fetchImpl: upstream(calls), maxCacheBytes: 300 };
      const cache = new ScryfallImageCache(options);
      for (const id of ids.slice(0, 3)) await cache.get(spec(id));
      assert.equal((await cache.get(spec(ids[0]))).cacheHit, true); // now the second is unused the longest
      await cache.get(spec(ids[3]));
      const kept = await Promise.all(ids.map(id => access(cache.diskPath(spec(id))).then(() => true, () => false)));
      assert.deepEqual(kept, [true, false, true, true]);

      const past = new Date(Date.now() - 60_000);
      await utimes(cache.diskPath(spec(ids[3])), past, past);
      const restarted = new ScryfallImageCache(options);
      await restarted.get(spec(ids[1]));
      assert.equal(await access(restarted.diskPath(spec(ids[3]))).then(() => true, () => false), false);
      assert.equal(restarted.keptBytes, 300);
    } finally {
      await rm(dir, { recursive: true, force: true });
    }
  });

  it('retries once on transient upstream 429 and serves ETag/304/HEAD', async () => {
    const dir = await mkdtemp(path.join(os.tmpdir(), 'mtg-cache-retry-'));
    try {
      let attempts = 0;
      const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]);
      const cache = new ScryfallImageCache({
        cacheDir: dir,
        fetchImpl: async () => {
          attempts += 1;
          if (attempts === 1) return { ok: false, status: 429, headers: new Headers() };
          return { ok: true, status: 200, headers: new Headers({ 'content-type': 'image/jpeg' }), arrayBuffer: async () => jpeg };
        },
      });
      const first = await cache.get(spec(ids[0]));
      assert.equal(attempts, 2);
      assert.equal(first.cacheHit, false);
      assert.ok(first.etag);
      const second = await cache.get(spec(ids[0]));
      assert.equal(second.cacheHit, true);
      assert.equal(second.etag, first.etag);
      assert.equal(attempts, 2);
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
      authResolver: req => (req.headers['x-test-nameless'] ? { user: req.headers['x-test-user'] } : req.headers['x-test-user'] ? { user: req.headers['x-test-user'], ckey: 'ada', name: 'Bräm 智' } : null),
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
      assert.equal(decodeURIComponent(sidecarCalls[0].headers['x-civ13-name']), 'Bräm 智');

      // 5b. The page cannot ask for another player's hand, and can join a table
      await fetch(`http://127.0.0.1:${frontPort}/api/v1/matches/match-7/view?seat=1&playerId=someone`, {
        headers: { 'x-test-user': '123456789012345678' },
      });
      assert.equal(sidecarCalls.at(-1).url, '/api/v1/matches/match-7/view');
      await fetch(`http://127.0.0.1:${frontPort}/api/v1/matches/match-7/join`, { method: 'POST', headers: { 'x-test-user': '123456789012345678' }, body: '{}' });
      assert.equal(sidecarCalls.at(-1).url, '/api/v1/matches/match-7/join');
      await fetch(`http://127.0.0.1:${frontPort}/api/v1/pocket`, { method: 'POST', headers: { 'x-test-user': '123456789012345678' }, body: '{"request":{"do":"home"}}' });
      assert.equal(sidecarCalls.at(-1).url, '/api/v1/pocket');
      const pocket401 = await fetch(`http://127.0.0.1:${frontPort}/api/v1/pocket`, { method: 'POST', body: '{"playerId":"someone","request":{"do":"home"}}' });
      assert.equal(pocket401.status, 401);

      // 5c. The page asks under /mtg, which the core's service passes on whole
      assert.match(html, /data-mtg-api="\/mtg\/api\/v1"/);
      for (const [method, asked] of [['POST', '/api/v1/pocket'], ['GET', '/api/v1/matches'], ['GET', '/api/v1/matches/match-7/view'], ['POST', '/api/v1/matches/match-7/command']]) {
        const there = await fetch(`http://127.0.0.1:${frontPort}/mtg${asked}`, { method, headers: { 'x-test-user': '123456789012345678' }, ...(method === 'POST' ? { body: '{}' } : {}) });
        assert.equal(there.status, 200);
        assert.equal(sidecarCalls.at(-1).url, asked);
      }
      assert.equal((await fetch(`http://127.0.0.1:${frontPort}/mtg/api/v1/matches`)).status, 401);
      assert.equal((await fetch(`http://127.0.0.1:${frontPort}/mtg/api/internal`)).status, 404);

      // 5d. Somebody Discord gives no name for goes by the one they have in the hotel
      const nameless = { headers: { 'x-test-user': '223456789012345678', 'x-test-nameless': '1' } };
      await fetch(`http://127.0.0.1:${frontPort}/mtg/api/v1/matches`, nameless);
      assert.equal(sidecarCalls.at(-1).headers['x-civ13-name'], '');
      knowGuest('223456789012345678', 'Zoë');
      await fetch(`http://127.0.0.1:${frontPort}/mtg/api/v1/matches`, nameless);
      assert.equal(decodeURIComponent(sidecarCalls.at(-1).headers['x-civ13-name']), 'Zoë');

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

      // 8. Another site's page cannot open the socket with the visitor's sign-in
      const foreign = await new Promise((resolve, reject) => {
        const request = http.request({
          host: '127.0.0.1', port: frontPort, path: '/ws/v1/matches/match-7',
          headers: { Connection: 'Upgrade', Upgrade: 'websocket', Origin: 'https://evil.example', 'x-test-user': '123456789012345678' },
        }, res => { res.resume(); resolve(res.statusCode); });
        request.on('error', reject);
        request.end();
      });
      assert.equal(foreign, 403);
    } finally {
      front.close();
      fakeSidecar.close();
      await rm(dir, { recursive: true, force: true });
      await rm(tguiDir, { recursive: true, force: true });
    }
  });
});

describe('isOwnOrigin', () => {
  const from = (origin, host, forwarded) => isOwnOrigin({ headers: { origin, host, 'x-forwarded-host': forwarded } });

  it('takes our own page, also behind a proxy and inside Discord, and nothing else', () => {
    assert.equal(from(undefined, 'play.example'), true);
    assert.equal(from('https://play.example', 'play.example'), true);
    assert.equal(from('https://play.example', '127.0.0.1:47302', 'play.example'), true);
    assert.equal(from('https://1234.discordsays.com', 'play.example'), true);
    assert.equal(from('https://evil.example', 'play.example'), false);
    assert.equal(from('https://discordsays.com.evil.example', 'play.example'), false);
    assert.equal(from('null', 'play.example'), false);
  });
});

describe('clientBridgeJs', () => {
  /** Runs the page's script against made-up answers, and tells what it asked and showed. */
  function page(answer, search = '') {
    const asked = [], told = [];
    let shown = null;
    const location = new URL(`https://play.example/mtg${search}`);
    const window = { receiveUpdateData: payload => { shown = JSON.parse(payload).data; } };
    window.parent = { postMessage: (message, origin) => told.push([message.mtg, origin]) };
    vm.runInNewContext(clientBridgeJs(), {
      window, location, URL, URLSearchParams,
      history: { replaceState: (_state, _title, url) => { location.href = url; } },
      document: { body: { dataset: {} }, getElementById: () => null },
      fetch: async (url, options) => {
        const body = options.body && JSON.parse(options.body);
        asked.push([options.method, url, body]);
        const [status, data] = await answer(options.method, url, body);
        return { ok: status < 400, status, json: async () => data };
      },
    });
    const send = async (action, params) => {
      window.Civ13Tgui.send(`act/${action}`, params);
      await new Promise(resolve => setTimeout(resolve, 5));
    };
    return { asked, told, send, bridge: window.Civ13Tgui, location, shown: () => shown };
  }
  const table = { matchId: 'open1', stage: 'waiting', joinable: true, players: [{ name: 'Bram' }] };

  it('lists the tables, joins the one that was picked and goes back', async () => {
    const { asked, send, shown, location } = page(async (method, url) => (method === 'GET' ? [200, { ok: true, matches: [table] }]
      : [200, { ok: true, matchId: 'open1', view: { matchId: 'open1', seq: 1, stage: 'mulligan' } }]));
    await send('refresh');
    assert.deepEqual(shown().tables, [table]);
    await send('join_match', { value: 'open1' });
    assert.deepEqual(asked.at(-1), ['POST', '/api/v1/matches/open1/join', {}]);
    assert.equal(shown().view.stage, 'mulligan');
    assert.equal(shown().wsUrl, 'wss://play.example/ws/v1/matches/open1');
    assert.equal(location.searchParams.get('match'), 'open1');
    await send('leave');
    assert.equal(shown().view, null);
    assert.equal(location.searchParams.get('match'), null);
  });

  it('tells the hotel which game is on in its window, and opens or joins one as asked', async () => {
    const answer = async (method, url) => (method === 'GET' ? [200, { ok: true, matches: [] }]
      : [200, { ok: true, matchId: 'open1', view: { matchId: 'open1', seq: 1, stage: 'waiting', practice: false, viewerSeat: 0 } }]);
    const settle = () => new Promise(resolve => setTimeout(resolve, 5));
    const opened = page(answer, '?in=hotel&do=table');
    opened.bridge.ready();
    await settle();
    assert.deepEqual(opened.asked[0], ['POST', '/api/v1/matches/create', { practice: false, rulesStrict: true }]);
    assert.equal(JSON.stringify(opened.told.at(-1)), JSON.stringify([{ match: 'open1', seat: 0, practice: false }, 'https://play.example']));
    assert.equal(opened.location.search, '?in=hotel&match=open1'); // loaded again, it only shows the game
    await opened.send('leave');
    assert.equal(opened.told.at(-1)[0].match, null);

    const joined = page(answer, '?in=hotel&match=open1&do=join');
    joined.bridge.ready();
    await settle();
    assert.equal(joined.asked[0][1], '/api/v1/matches/open1/join');

    const alone = page(answer, '?do=table'); // not in the hotel: whoever frames it is told nothing
    alone.bridge.ready();
    await settle();
    assert.deepEqual(alone.told, []);
  });

  it('opens a practice game or a table for two, and sends moves as they are', async () => {
    const { asked, send, shown } = page(async (_method, url) => (url.endsWith('/command')
      ? [400, { error: 'You cannot play that card now.' }] : [200, { ok: true, matchId: 'm1', view: { matchId: 'm1', seq: 1, stage: 'mulligan' } }]));
    await send('create_match', { value: 'table' });
    assert.deepEqual(asked.at(-1)[2], { practice: false, rulesStrict: true });
    await send('create_match', { value: 'practice' });
    assert.deepEqual(asked.at(-1)[2], { practice: true, rulesStrict: true });
    await send('command', { payload: '{"type":"pass","expectedSeq":1}' });
    assert.deepEqual(asked.find(([, url]) => url.endsWith('/command')), ['POST', '/api/v1/matches/m1/command', { command: { type: 'pass', expectedSeq: 1 } }]);
    assert.equal(shown().statusMessage, 'You cannot play that card now.');
    assert.equal(shown().view.matchId, 'm1');
    assert.equal(shown().offline, 0);
  });

  it('asks for packs, cards and decks, numbers the answers and starts solo battles', async () => {
    const { asked, send, shown } = page(async (_method, url, body) => {
      if (url.endsWith('/matches')) return [200, { ok: true, matches: [] }];
      if (url.endsWith('/create')) return [200, { ok: true, matchId: 'm1', view: { matchId: 'm1', seq: 1, stage: 'mulligan' } }];
      return body.request.do === 'buy' ? [400, { error: 'You need 90 points.' }] : [200, { ok: true, home: { points: 5 }, ...(body.request.do === 'open_pack' ? { pack: { cards: [] } } : {}) }];
    });
    await send('refresh');
    assert.deepEqual(asked.at(-1), ['POST', '/api/v1/pocket', { request: { do: 'home' } }]);
    assert.equal(shown().pocket.home.points, 5);
    const before = shown().pocket.nr;
    await send('pocket', { payload: '{"do":"open_pack","with":"free"}' });
    assert.deepEqual(asked.at(-1)[2], { request: { do: 'open_pack', with: 'free' } });
    assert.ok(shown().pocket.pack && shown().pocket.nr > before);
    await send('pocket', { payload: '{"do":"buy","card":"x"}' });
    assert.equal(shown().statusMessage, 'You need 90 points.');
    assert.equal(shown().pocket.home.points, 5);
    await send('create_match', { value: 'battle:goblins' });
    assert.deepEqual(asked.at(-1)[2], { practice: true, rulesStrict: true, battle: 'goblins' });
  });

  it('shows the tables alone when the game server knows nothing of cards yet', async () => {
    const { send, shown } = page(async (_method, url) => (url.endsWith('/matches') ? [200, { ok: true, matches: [table] }] : [404, { error: 'Not found' }]));
    await send('refresh');
    assert.deepEqual([shown().tables.length, shown().pocket, shown().statusMessage], [1, null, null]);
  });

  it('drops a late answer for a game that was left, and says when nothing answers', async () => {
    let release;
    const held = new Promise(resolve => { release = resolve; });
    const slow = page(async (_method, url) => {
      if (!url.includes('/view')) return [200, { ok: true, matches: [] }];
      await held;
      return [200, { matchId: 'busy1', seq: 5, stage: 'playing' }];
    });
    await slow.send('spectate', { value: 'busy1' });
    await slow.send('leave');
    release();
    await new Promise(resolve => setTimeout(resolve, 5));
    assert.equal(slow.shown().view, null);

    const down = page(async () => { throw new Error('refused'); });
    await down.send('refresh');
    assert.equal(down.shown().offline, 1);
    assert.match(down.shown().statusMessage, /did not answer/);
  });
});

describe('MtgGateway TGUI bundle freshness', () => {
  it('revalidates /mtg/civ13-tgui.{js,css} with ETag/no-cache and serves rebuilt bundles immediately', async () => {
    const cacheDir = await mkdtemp(path.join(os.tmpdir(), 'mtg-tgui-cache-'));
    const tguiDir = await mkdtemp(path.join(os.tmpdir(), 'mtg-tgui-dir-'));
    const jsPath = path.join(tguiDir, 'civ13-tgui.js');
    const cssPath = path.join(tguiDir, 'civ13-tgui.css');
    await writeFile(jsPath, '/* tgui v1 */');
    await writeFile(cssPath, '/* css  v1 */');

    const gateway = new MtgGateway({ cacheDir, tguiDir });
    const front = http.createServer(async (req, res) => {
      if (!(await gateway.handleHttp(req, res))) {
        res.writeHead(404);
        res.end();
      }
    });
    await new Promise(resolve => front.listen(0, '127.0.0.1', resolve));
    const port = front.address().port;

    try {
      const first = await fetch(`http://127.0.0.1:${port}/mtg/civ13-tgui.js`);
      assert.equal(first.status, 200);
      assert.equal(first.headers.get('cache-control'), 'no-cache');
      const etag1 = first.headers.get('etag');
      assert.ok(etag1);
      assert.equal(await first.text(), '/* tgui v1 */');

      // HEAD and conditional GET return 200 (empty body) and 304 when unchanged
      const head = await fetch(`http://127.0.0.1:${port}/mtg/civ13-tgui.js`, { method: 'HEAD' });
      assert.equal(head.status, 200);
      assert.equal(head.headers.get('etag'), etag1);
      assert.equal(await head.text(), '');

      const cached = await fetch(`http://127.0.0.1:${port}/mtg/civ13-tgui.js`, {
        headers: { 'if-none-match': etag1 },
      });
      assert.equal(cached.status, 304);
      assert.equal(cached.headers.get('etag'), etag1);
      assert.equal(cached.headers.get('cache-control'), 'no-cache');

      // Weak ETags (e.g. proxy-compressed) and conditional HEAD also revalidate cleanly
      const weakCached = await fetch(`http://127.0.0.1:${port}/mtg/civ13-tgui.js`, {
        headers: { 'if-none-match': `"stale", W/${etag1}` },
      });
      assert.equal(weakCached.status, 304);

      // Malformed substring tokens must not false-match as 304
      const malformedInm = await fetch(`http://127.0.0.1:${port}/mtg/civ13-tgui.js`, {
        headers: { 'if-none-match': `X/${etag1}` },
      });
      assert.equal(malformedInm.status, 200);

      const headCached = await fetch(`http://127.0.0.1:${port}/mtg/civ13-tgui.js`, {
        method: 'HEAD',
        headers: { 'if-none-match': etag1 },
      });
      assert.equal(headCached.status, 304);

      // Overwrite with the exact same byte length in the same tick: must immediately serve v2
      await writeFile(jsPath, '/* tgui v2 */');
      const updated = await fetch(`http://127.0.0.1:${port}/mtg/civ13-tgui.js`, {
        headers: { 'if-none-match': etag1 },
      });
      assert.equal(updated.status, 200);
      assert.notEqual(updated.headers.get('etag'), etag1);
      assert.equal(await updated.text(), '/* tgui v2 */');

      // CSS also revalidates and returns 404 when absent
      const cssRes = await fetch(`http://127.0.0.1:${port}/mtg/civ13-tgui.css`);
      assert.equal(cssRes.status, 200);
      assert.equal(cssRes.headers.get('cache-control'), 'no-cache');
      assert.ok(cssRes.headers.get('etag'));

      await rm(cssPath, { force: true });
      const missing = await fetch(`http://127.0.0.1:${port}/mtg/civ13-tgui.css`);
      assert.equal(missing.status, 404);
    } finally {
      await new Promise(resolve => front.close(resolve));
      await rm(cacheDir, { recursive: true, force: true });
      await rm(tguiDir, { recursive: true, force: true });
    }
  });
});
