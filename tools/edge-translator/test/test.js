// Offline tests for the Edge translator service: the language detector and the
// HTTP service with a stand-in for Edge. Run: node tools/edge-translator/test/test.js
'use strict';
const assert = require('assert');
const fs = require('fs');
const http = require('http');
const net = require('net');
const os = require('os');
const path = require('path');
const { detect } = require('../detect');
const {
  createService,
  parseArgs,
  launchWithRetry,
  PAGE,
  readIpcInfo,
  rm01Encode,
  clampMeshTimeoutMs,
  translateViaMesh,
  MeshFallbackBackend,
} = require('../edge_translator');
const vm = require('vm');
const MESH_TOKEN = 'b'.repeat(64);

const cases = [
  ['hola amigo, vendo hierro junto al rio', 'es'], ['¿dónde está el barco?', 'es'],
  ['Bonjour, quelqu\'un a du pain ?', 'fr'], ['привет, где лодка?', 'ru'], ['привіт, де човен? Її', 'uk'],
  ['danke für das Eisen, wo ist der Fluss', 'de'], ['obrigado, não tenho pão', 'pt'], ['ciao, dove sono le barche', 'it'],
  ['dzień dobry, gdzie jest łódź', 'pl'], ['merhaba, tekne nerede değil', 'tr'], ['hej, tack för hjälpen', 'sv'],
  ['こんにちは', 'ja'], ['你好朋友', 'zh'], ['안녕하세요', 'ko'], ['γεια σου', 'el'], ['مرحبا', 'ar'], ['नमस्ते', 'hi'], ['สวัสดี', 'th'],
  // Short greetings, the most common foreign OOC lines (Gaia playtest 2026-11-22).
  ['hola', 'es'], ['hola!', 'es'], ['buenos dias', 'es'], ['guten morgen', 'de'], ['gute nacht', 'de'],
  ['wie geht es dir', 'de'], ['bonsoir', 'fr'], ['au revoir', 'fr'], ['buongiorno', 'it'], ['bom dia', 'pt'],
  ['goedemorgen', 'nl'], ['dobranoc', 'pl'], ['gunaydin', 'tr'], ['god morgon', 'sv'], ['good morning', 'en'],
  // Game messages and short noise never count as another language (2026-11-22:
  // "Thibault Sommer makes a trench." came back as Portuguese).
  ['Thibault Sommer makes a trench.', 'en'], ['Thibault Sommer digs', 'und'], ['ok', 'und'], ['xd', 'und'],
  ['xin chào, cảm ơn bạn', 'vi'], ['the storm is coming, get inside', 'en'], ['!!! 123', 'und'], ['', 'und'],
];
for (const [text, want] of cases) assert.strictEqual(detect(text), want, text);

function post(port, body) {
  return new Promise((resolve, reject) => {
    const data = typeof body === 'string' ? body : JSON.stringify(body);
    const req = http.request({ host: '127.0.0.1', port, path: '/translate', method: 'POST', headers: { 'Content-Type': 'application/json' } }, res => {
      let raw = ''; res.setEncoding('utf8'); res.on('data', c => { raw += c; });
      res.on('end', () => resolve({ status: res.statusCode, body: raw ? JSON.parse(raw) : null }));
    });
    req.on('error', reject); req.end(data);
  });
}

(async () => {
  const calls = [];
  let active = 0, maxActive = 0;
  const backend = { async translate(s, t, text) {
    calls.push(s + '>' + t + ':' + text); active++; maxActive = Math.max(maxActive, active);
    await new Promise(r => setTimeout(r, 20)); active--;
    if (text.includes('fail')) throw new Error('boom');
    if (text.includes('download')) return null;
    return text === 'hola amigo' ? 'hello friend' : '[' + t + '] ' + text;
  } };
  const server = createService(backend);
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  const port = server.address().port;
  let r = await post(port, { text: 'hola amigo', target: 'en' });
  assert.deepStrictEqual(r, { status: 200, body: { source: 'es', translation: 'hello friend' } });
  r = await post(port, { text: 'the storm is coming', target: 'en' });
  assert.deepStrictEqual(r.body, { source: 'en', translation: '' });
  assert.strictEqual(calls.length, 1, 'same-language line never reaches Edge');
  r = await post(port, { text: 'the storm is coming', target: 'de' });
  assert.strictEqual(r.body.translation, '[de] the storm is coming');
  r = await post(port, { text: 'hola download', target: 'en' });
  assert.deepStrictEqual(r.body, { source: 'es', translation: '' }, 'pack still downloading: empty');
  r = await post(port, { text: 'hola fail', target: 'en' });
  assert.strictEqual(r.status, 500);
  assert.strictEqual((await post(port, { text: 'hola', target: 'xx' })).status, 400);
  assert.strictEqual((await post(port, 'nope')).status, 400);
  assert.strictEqual((await post(port, { text: 'x'.repeat(9000), target: 'en' })).status, 413);
  const burst = await Promise.all([1, 2, 3, 4, 5].map(i => post(port, { text: 'hola amigo ' + i, target: 'en' })));
  assert.ok(burst.every(b => b.status === 200) && maxActive === 1, 'one line at a time through Edge');
  // Cache hit: identical already-translated line never hits backend again.
  const callsBeforeCache = calls.length;
  r = await post(port, { text: 'hola amigo', target: 'en' });
  assert.deepStrictEqual(r, { status: 200, body: { source: 'es', translation: 'hello friend' } });
  assert.strictEqual(calls.length, callsBeforeCache, 'cached translation skips Edge');
  // Concurrent in-flight dedup: identical parallel lines coalesce to one backend call.
  const callsBeforeDedup = calls.length;
  const dupes = await Promise.all([1, 2, 3, 4, 5].map(() => post(port, { text: 'buenos dias amigos', target: 'en' })));
  assert.ok(dupes.every(b => b.status === 200 && b.body.translation === '[en] buenos dias amigos'), 'deduped requests all receive translation');
  assert.strictEqual(calls.length, callsBeforeDedup + 1, 'concurrent identical requests share one Edge call');
  // Cold/downloading empty answers are never cached; later requests retry.
  const callsBeforeCold = calls.length;
  r = await post(port, { text: 'hola download', target: 'en' });
  assert.deepStrictEqual(r.body, { source: 'es', translation: '' });
  assert.strictEqual(calls.length, callsBeforeCold + 1, 'cold empty reply was not cached');
  const long = await post(port, { text: 'hola ' + 'a'.repeat(600), target: 'en' });
  assert.ok(calls[calls.length - 1].length <= 'es>en:'.length + 500, 'text capped at 500 characters');
  assert.strictEqual(long.status, 200);
  await new Promise(r => server.close(r));

  // The hidden Edge page: a translator that fails is dropped and reported
  // stale so the service makes it again (Gaia 2026-11-22: a stale translator
  // hung instead of failing).
  const script = PAGE.slice(PAGE.indexOf('<script>') + 8, PAGE.lastIndexOf('</script>'));
  let click = null;
  let mode = 'ok';
  const timers = [];
  const win = { Translator: { availability: async () => 'available', create: async () => ({
    translate: async x => { if (mode === 'fail') throw new Error('gone'); return 'EN:' + x; }, destroy() {} }) } };
  const sandbox = { window: win, Translator: win.Translator, setTimeout, Date, Promise, Object,
    setInterval: (f, ms) => { timers.push(f); return 1; },
    document: { getElementById: () => ({ addEventListener: (_, f) => { click = f; } }) } };
  vm.runInNewContext(script, sandbox);
  assert.deepStrictEqual(JSON.parse(JSON.stringify(await win.translateWith('es', 'en', 'hola'))), { pending: true });
  win.__pair = { s: 'es', t: 'en' };
  click();
  await new Promise(r => setTimeout(r, 10));
  assert.deepStrictEqual(JSON.parse(JSON.stringify(await win.translateWith('es', 'en', 'hola'))), { text: 'EN:hola' });
  assert.strictEqual(timers.length, 1, 'keep-warm timer');
  mode = 'fail';
  assert.deepStrictEqual(JSON.parse(JSON.stringify(await win.translateWith('es', 'en', 'hola'))), { stale: true });
  assert.deepStrictEqual(JSON.parse(JSON.stringify(await win.translateWith('es', 'en', 'hola'))), { pending: true }, 'dropped after failing');
  mode = 'ok';
  click();
  await new Promise(r => setTimeout(r, 10));
  assert.deepStrictEqual(JSON.parse(JSON.stringify(await win.translateWith('es', 'en', 'hola'))), { text: 'EN:hola' }, 'made again');
  // An Edge start that dies (Edge swapping in an update) is tried again.
  let starts = 0;
  const logged = [];
  const flaky = async () => { if (++starts < 3) throw new Error('Target page, context or browser has been closed\nBrowser logs:'); return 'context'; };
  assert.strictEqual(await launchWithRetry(flaky, 3, 1, m => logged.push(m)), 'context');
  assert.strictEqual(starts, 3);
  assert.strictEqual(logged.length, 2);
  assert.ok(!logged[0].includes('Browser logs'), 'only the first line is logged');
  starts = 0;
  await assert.rejects(launchWithRetry(async () => { starts++; throw new Error('no Edge'); }, 2, 1, () => {}), /no Edge/);
  assert.strictEqual(starts, 2, 'gives up after the last attempt');

  // CLI argument parsing and timeout bounds.
  assert.strictEqual(parseArgs([]).meshState, null);
  assert.strictEqual(parseArgs(['--mesh-state']).meshState, '');
  const parsedArgs = parseArgs(['--mesh-state', '/tmp/mesh-dir', '--mesh-timeout-ms', '900']);
  assert.strictEqual(parsedArgs.meshState, '/tmp/mesh-dir');
  assert.strictEqual(parsedArgs.meshTimeoutMs, 900);
  assert.strictEqual(clampMeshTimeoutMs(99999), 5000);
  assert.strictEqual(clampMeshTimeoutMs(250), 250);
  for (const bad of [0, -1, NaN, Infinity, '1000']) {
    assert.throws(() => clampMeshTimeoutMs(bad));
  }

  function makeStateDir() {
    return fs.mkdtempSync(path.join(os.tmpdir(), 'civ13-edge-mesh-'));
  }

  function writeIpc(dir, port, overrides = {}) {
    const info = Object.assign({
      schema: 'rigmesh.ipc.v1',
      host: '127.0.0.1',
      port,
      token_file: 'ipc-token',
    }, overrides.info || {});
    fs.writeFileSync(path.join(dir, 'ipc.json'), JSON.stringify(info), 'utf8');
    fs.writeFileSync(path.join(dir, 'ipc-token'), overrides.token !== undefined ? overrides.token : MESH_TOKEN, 'utf8');
  }

  async function withMockRm01(handler, fn) {
    const received = [];
    const serverSockets = new Set();
    const timers = new Set();
    const tcp = net.createServer(socket => {
      serverSockets.add(socket);
      socket.on('close', () => serverSockets.delete(socket));
      socket.on('error', () => {});
      let chunks = [];
      let buffered = 0;
      let handled = false;
      socket.on('data', chunk => {
        if (handled) return;
        chunks.push(chunk);
        buffered += chunk.length;
        if (buffered < 12) return;
        const all = Buffer.concat(chunks, buffered);
        const headLen = all.readUInt32BE(4);
        const payloadLen = all.readUInt32BE(8);
        if (buffered < 12 + headLen + payloadLen) return;
        handled = true;
        const header = JSON.parse(all.subarray(12, 12 + headLen).toString('utf8'));
        received.push(header);
        const out = handler(header, socket, timers);
        if (Buffer.isBuffer(out)) socket.end(out);
      });
    });
    await new Promise(r => tcp.listen(0, '127.0.0.1', r));
    const meshPort = tcp.address().port;
    try {
      await fn(meshPort, received);
    } finally {
      for (const t of timers) clearTimeout(t);
      for (const s of serverSockets) s.destroy();
      await new Promise(r => tcp.close(r));
    }
  }

  // Happy path: delegated ai.translate bypasses local Edge fallback and preserves emoji.
  {
    const dir = makeStateDir();
    const edgeCalls = [];
    const fallback = { async translate(s, t, text) { edgeCalls.push(text); return 'fallback'; } };
    const captured = [];
    const origLog = console.log;
    const origErr = console.error;
    const origOut = process.stdout.write;
    const origErrW = process.stderr.write;
    const secretText = 'hola amigo PRIVACY_CHAT_8831';
    const secretOut = 'hello friend PRIVACY_OUT_8831';
    try {
      await withMockRm01(header => {
        if (header.text.includes('😀')) return rm01Encode({ ok: true, source: 'es', translation: 'hello friend 😀' });
        return rm01Encode({ ok: true, source: 'es', translation: secretOut });
      }, async (meshPort, received) => {
        writeIpc(dir, meshPort);
        const wrapped = new MeshFallbackBackend(fallback, dir, 1500);
        const svc = createService(wrapped);
        await new Promise(r => svc.listen(0, '127.0.0.1', r));
        const svcPort = svc.address().port;
        console.log = (...a) => captured.push(a.join(' '));
        console.error = (...a) => captured.push(a.join(' '));
        process.stdout.write = c => { captured.push(String(c)); return true; };
        process.stderr.write = c => { captured.push(String(c)); return true; };
        try {
          const res = await post(svcPort, { text: secretText, target: 'en' });
          assert.deepStrictEqual(res, { status: 200, body: { source: 'es', translation: secretOut } });
          const emojiRes = await post(svcPort, { text: 'hola amigo 😀', target: 'en' });
          assert.deepStrictEqual(emojiRes, { status: 200, body: { source: 'es', translation: 'hello friend 😀' } });
        } finally {
          console.log = origLog;
          console.error = origErr;
          process.stdout.write = origOut;
          process.stderr.write = origErrW;
          await new Promise(r => svc.close(r));
        }
        assert.strictEqual(edgeCalls.length, 0, 'local Edge never called on delegated success');
        assert.strictEqual(received.length, 2);
        assert.strictEqual(received[0].op, 'ai.translate');
        assert.strictEqual(received[0].token, MESH_TOKEN);
        assert.strictEqual(received[0].source, 'es');
        assert.strictEqual(received[0].target, 'en');
        assert.strictEqual(received[0].text, secretText);
        assert.strictEqual(received[0].timeout_ms, 1500);
        const joined = captured.join('\n');
        assert.ok(!joined.includes(secretText) && !joined.includes(secretOut), 'chat text never logged');
      });
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  }

  // Timeout, error, offline, and malformed reply fallback to local Edge without logging chat text.
  {
    const dir = makeStateDir();
    const edgeCalls = [];
    const fallback = { async translate(s, t, text) { edgeCalls.push(s + '>' + t + ':' + text); return 'edge-fallback'; } };
    const secret = 'hola secreto PRIVACY_ERR_991';
    const captured = [];
    const origLog = console.log;
    const origErr = console.error;
    try {
      // Missing ipc.json -> offline fallback.
      let wrapped = new MeshFallbackBackend(fallback, dir, 200);
      assert.strictEqual(await wrapped.translate('es', 'en', 'hola amigo'), 'edge-fallback');

      // Timeout fallback.
      await withMockRm01((header, socket, timers) => {
        const t = setTimeout(() => socket.end(rm01Encode({ ok: true, translation: 'too late' })), 1000);
        timers.add(t);
        return null;
      }, async meshPort => {
        writeIpc(dir, meshPort);
        wrapped = new MeshFallbackBackend(fallback, dir, 150);
        const started = Date.now();
        assert.strictEqual(await wrapped.translate('es', 'en', 'hola amigo'), 'edge-fallback');
        const elapsed = Date.now() - started;
        assert.ok(elapsed < 700, 'timeout fired promptly');
      });

      // Error & malformed replies -> fallback.
      const replies = [
        h => rm01Encode({ ok: false, error: 'echo ' + h.text }),
        () => rm01Encode({ ok: true, source: 'xx', translation: 'bad source' }),
        () => rm01Encode({ ok: true, source: 'es' }),
        () => rm01Encode({ ok: true, source: 'es', translation: 'z'.repeat(2001) }),
        () => Buffer.from('NOPE\x00\x00\x00\x02\x00\x00\x00\x00{}'),
        () => Buffer.concat([Buffer.from('RM01'), Buffer.from([0, 0, 0, 2, 0, 0, 0, 0]), Buffer.from('{x')]),
        () => rm01Encode({ ok: true, source: 'es', translation: '   ' }),
      ];
      console.log = (...a) => captured.push(a.join(' '));
      console.error = (...a) => captured.push(a.join(' '));
      try {
        for (const makeReply of replies) {
          await withMockRm01(makeReply, async meshPort => {
            writeIpc(dir, meshPort);
            wrapped = new MeshFallbackBackend(fallback, dir, 500);
            assert.strictEqual(await wrapped.translate('es', 'en', secret), 'edge-fallback');
          });
        }
      } finally {
        console.log = origLog;
        console.error = origErr;
      }
      assert.strictEqual(edgeCalls.length, 2 + replies.length);
      assert.ok(!captured.join('\n').includes(secret), 'chat text never logged on fallback');
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  }

  // Invalid language / oversized text refusal and non-loopback ipc.json refusal never contact RM01.
  {
    const dir = makeStateDir();
    try {
      await withMockRm01(() => rm01Encode({ ok: true, translation: 'should not happen' }), async (meshPort, received) => {
        writeIpc(dir, meshPort);
        for (const [s, t, text] of [
          ['xx', 'en', 'hola'],
          ['es', 'xx', 'hola'],
          ['und', 'en', 'hola'],
          ['en', 'en', 'hello'],
          ['es', 'en', ''],
          ['es', 'en', 'a'.repeat(501)],
          ['es', 'en', 'hola\namigo'],
          ['es', 'en', 'hola\uD800'],
        ]) {
          await assert.rejects(translateViaMesh(dir, s, t, text, { timeoutMs: 500 }));
        }
        assert.strictEqual(received.length, 0, 'invalid lang/text refused before connecting');

        for (const badHost of ['0.0.0.0', 'localhost', '::1', '192.0.2.10']) {
          writeIpc(dir, meshPort, { info: { host: badHost } });
          assert.throws(() => readIpcInfo(dir), /127\.0\.0\.1/);
          await assert.rejects(translateViaMesh(dir, 'es', 'en', 'hola amigo', { timeoutMs: 500 }));
        }
        writeIpc(dir, meshPort, { info: { schema: 'wrong.v1' } });
        assert.throws(() => readIpcInfo(dir));
        writeIpc(dir, meshPort, { info: { token_file: '../ipc-token' } });
        assert.throws(() => readIpcInfo(dir));
        writeIpc(dir, meshPort, { token: 'not-hex' });
        assert.throws(() => readIpcInfo(dir));
        const realInfo = path.join(dir, 'real-ipc.json');
        fs.writeFileSync(realInfo, JSON.stringify({ schema: 'rigmesh.ipc.v1', host: '127.0.0.1', port: meshPort, token_file: 'ipc-token' }));
        fs.unlinkSync(path.join(dir, 'ipc.json'));
        fs.symlinkSync(realInfo, path.join(dir, 'ipc.json'));
        assert.throws(() => readIpcInfo(dir));
        assert.strictEqual(received.length, 0, 'non-loopback/malformed/symlink ipc.json refused before connecting');
      });
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  }

  console.log('edge translator: all checks passed');
})().catch(e => { console.error(e); process.exit(1); });
