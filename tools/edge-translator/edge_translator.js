// Local chat translation service for Civ13 (docs/chat-translation.md).
// Runs Microsoft Edge with its built-in on-device Translator and answers the
// game world on 127.0.0.1 only:
//   POST /translate {"text": "...", "target": "en"} -> {"source": "es", "translation": "..."}
//   GET  /health -> {"ok": true, ...}
// Nothing is logged or saved except Edge's own language packs in the profile.
//
// Usage: node edge_translator.js [--port 55581] [--profile <dir>] [--edge <msedge.exe>] [--headed] [--mesh-state <dir>] [--mesh-timeout-ms <ms>]
'use strict';
const fs = require('fs');
const http = require('http');
const net = require('net');
const path = require('path');
const { detect, LANGS } = require('./detect');

const MAX_CHARS = 500;
const MAX_BODY = 8192;
const MAX_WAITING = 40;
const MAX_CACHE = 2000;
const TRANSLATE_TIMEOUT_MS = 15000;
const FIRST_LINE_WAIT_MS = 9000; // under TRANSLATE_TIMEOUT_MS, with room for one stale call
const IPC_SCHEMA = 'rigmesh.ipc.v1';
const RM01_MAGIC = Buffer.from('RM01', 'ascii');
const MAX_HEADER_BYTES = 262144;
const MAX_PAYLOAD_BYTES = 16777216;
const MAX_TRANSLATE_REPLY_PAYLOAD_BYTES = 65536;
const MAX_INFO_BYTES = 4096;
const MAX_TOKEN_BYTES = 256;
const TOKEN_RE = /^[0-9a-f]{64}$/;
const MESH_TRANSLATE_OP = 'ai.translate';
const MESH_DEFAULT_TIMEOUT_MS = 1500;
const MESH_MAX_TIMEOUT_MS = 5000;
const MAX_TRANSLATION_CHARS = MAX_CHARS * 4;
const CONTROL_CHAR_RE = /[\u0000-\u001f]/;
const LONE_SURROGATE_RE = /[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/;

const PAGE = `<!doctype html><meta charset="utf-8"><title>Civ13 translator</title>
<button id="go">translate</button>
<script>
  const translators = {};
  const creating = {};
  window.__pair = null;
  window.pairState = async (s, t) => translators[s + '>' + t] ? 'available' : await Translator.availability({ sourceLanguage: s, targetLanguage: t });
  // create() needs a user click when a pack is downloadable; the service clicks this button.
  document.getElementById('go').addEventListener('click', () => {
    const p = window.__pair; if (!p) return;
    const key = p.s + '>' + p.t;
    if (translators[key] || creating[key]) return;
    creating[key] = Translator.create({ sourceLanguage: p.s, targetLanguage: p.t })
      .then(tr => { translators[key] = tr; lastUsed[key] = Date.now(); }).catch(() => {}).finally(() => { delete creating[key]; });
  });
  // Edge unloads a translator it has not used for a while, and the old object
  // then hangs instead of failing (Gaia, 2026-11-22: "hola" waited the full
  // 15 s). So every call has its own deadline; a translator that fails or
  // hangs is dropped and reported stale so the service makes it again, and
  // pairs used in the last half hour are kept warm.
  const lastUsed = {};
  const CALL_MS = 5000, KEEP_WARM_MS = 45000, IDLE_MS = 30 * 60000;
  function drop(key) {
    const tr = translators[key];
    delete translators[key];
    delete lastUsed[key];
    try { if (tr && tr.destroy) tr.destroy(); } catch (e) {}
  }
  function within(promise, ms) {
    return Promise.race([promise, new Promise((_, reject) => setTimeout(() => reject(new Error('timeout')), ms))]);
  }
  window.translateWith = async (s, t, text) => {
    const key = s + '>' + t;
    const tr = translators[key];
    if (!tr) return { pending: true };
    try {
      const out = await within(tr.translate(text), CALL_MS);
      lastUsed[key] = Date.now();
      return { text: out };
    } catch (e) { drop(key); return { stale: true }; }
  };
  setInterval(() => {
    for (const key of Object.keys(translators)) {
      if (Date.now() - (lastUsed[key] || 0) > IDLE_MS) { drop(key); continue; }
      within(translators[key].translate('ok'), CALL_MS).catch(() => drop(key));
    }
  }, KEEP_WARM_MS);
  window.hasTranslator = () => typeof Translator !== 'undefined';
</script>`;

function parseArgs(argv) {
  const opts = {
    port: 55581,
    profile: path.join(__dirname, 'edge-profile'),
    edge: null,
    headed: false,
    meshState: null,
    meshTimeoutMs: MESH_DEFAULT_TIMEOUT_MS,
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--port') opts.port = Number(argv[++i]);
    else if (a === '--profile') opts.profile = argv[++i];
    else if (a === '--edge') opts.edge = argv[++i];
    else if (a === '--headed') opts.headed = true;
    else if (a === '--mesh-state') opts.meshState = argv[++i] || '';
    else if (a === '--mesh-timeout-ms') opts.meshTimeoutMs = Number(argv[++i]);
  }
  return opts;
}

function findEdge() {
  const candidates = [
    process.env['ProgramFiles(x86)'] && path.join(process.env['ProgramFiles(x86)'], 'Microsoft/Edge/Application/msedge.exe'),
    process.env.ProgramFiles && path.join(process.env.ProgramFiles, 'Microsoft/Edge/Application/msedge.exe'),
    '/usr/bin/microsoft-edge',
  ].filter(Boolean);
  return candidates.find(p => fs.existsSync(p)) || null;
}

// Edge updates itself while it runs (and this service keeps it running for days):
// the new version waits as new_msedge.exe, and the next msedge.exe start swaps it in
// and exits at once, so that start fails with "Target page, context or browser has
// been closed" (Gaia host, 2026-12-21). Trying again a few seconds later opens the
// updated Edge, so a failed launch is retried before the service gives up.
const LAUNCH_ATTEMPTS = 3;
const LAUNCH_RETRY_MS = 5000;

async function launchWithRetry(launch, attempts = LAUNCH_ATTEMPTS, waitMs = LAUNCH_RETRY_MS, log = console.error) {
  for (let attempt = 1; ; attempt++) {
    try {
      return await launch();
    } catch (e) {
      if (attempt >= attempts) throw e;
      log('Edge did not open (attempt ' + attempt + ' of ' + attempts + '): ' + String(e.message).split('\n')[0] + '; trying again.');
      await new Promise(r => setTimeout(r, waitMs));
    }
  }
}

// The Edge side: one hidden page that holds a translator per language pair.
class EdgeBackend {
  constructor(opts) { this.opts = opts; this.page = null; this.pending = {}; this.tried = {}; }

  async start() {
    const { chromium } = require('playwright-core');
    const pageServer = http.createServer((req, res) => { res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' }); res.end(PAGE); });
    await new Promise(r => pageServer.listen(0, '127.0.0.1', r));
    this.context = await launchWithRetry(() => chromium.launchPersistentContext(this.opts.profile, {
      executablePath: this.opts.edge || findEdge(),
      headless: !this.opts.headed,
      // Edge fetches its language packs through the component updater, which
      // Playwright turns off by default.
      ignoreDefaultArgs: ['--disable-component-update'],
      args: ['--no-first-run', '--no-default-browser-check'],
    }));
    // Without Edge the service is useless: exit so start.bat starts it again.
    this.context.on('close', () => { console.error('Edge closed; stopping.'); process.exit(1); });
    this.page = this.context.pages()[0] || await this.context.newPage();
    await this.page.goto('http://127.0.0.1:' + pageServer.address().port + '/');
    if (!await this.page.evaluate(() => window.hasTranslator())) throw new Error('This Edge has no Translator API');
  }

  // 'available', 'downloadable', 'downloading' or 'unavailable'.
  async state(source, target) {
    try { return await this.page.evaluate(([s, t]) => window.pairState(s, t), [source, target]); } catch (e) { return 'unavailable'; }
  }

  // Starts creating (and if needed downloading) a pair; never waits for it.
  async prepare(source, target) {
    const key = source + '>' + target;
    if (this.pending[key] && Date.now() - this.pending[key] < 60000) return;
    this.pending[key] = Date.now();
    await this.page.evaluate(([s, t]) => { window.__pair = { s, t }; }, [source, target]);
    await this.page.click('#go');
  }

  async translate(source, target, text) {
    const state = await this.state(source, target);
    if (state === 'unavailable') return null;
    await this.prepare(source, target);
    // Making a translator from a pack already on disk takes a few seconds, so
    // the first line of each pair (and the first after Edge dropped it) waits
    // up to 9 s; while a pack is still downloading later lines wait only
    // briefly. ("downloadable" is reported even for packs on disk.)
    const key = source + '>' + target;
    let deadline = Date.now() + (this.tried[key] ? 500 : FIRST_LINE_WAIT_MS);
    this.tried[key] = true;
    let remade = false;
    while (Date.now() < deadline) {
      const out = await this.page.evaluate(([s, t, x]) => window.translateWith(s, t, x), [source, target, text]);
      if (out && typeof out.text === 'string') return out.text;
      if (out && out.stale && !remade) {
        // Edge dropped this pair: make it again now and give this line the
        // first-line wait, rather than answering empty for the next minute.
        remade = true;
        delete this.pending[key];
        await this.prepare(source, target);
        deadline = Date.now() + FIRST_LINE_WAIT_MS;
        continue;
      }
      await new Promise(r => setTimeout(r, 100));
    }
    return null; // still downloading; later lines will get it
  }

  async close() { if (this.context) await this.context.close(); }
}

function withTimeout(promise, ms) {
  return Promise.race([promise, new Promise((_, reject) => setTimeout(() => reject(new Error('timeout')), ms))]);
}

function clampMeshTimeoutMs(timeoutMs = MESH_DEFAULT_TIMEOUT_MS) {
  if (typeof timeoutMs !== 'number' || !Number.isFinite(timeoutMs) || timeoutMs <= 0) {
    throw new Error('mesh timeout must be a positive finite number');
  }
  return Math.min(timeoutMs, MESH_MAX_TIMEOUT_MS);
}

function hasInvalidTextChars(text) {
  return CONTROL_CHAR_RE.test(text) || LONE_SURROGATE_RE.test(text);
}

function readIpcInfo(stateDir) {
  if (typeof stateDir !== 'string' || !stateDir.trim()) {
    throw new Error('mesh state directory is required');
  }
  const infoPath = path.join(stateDir, 'ipc.json');
  const infoStat = fs.lstatSync(infoPath);
  if (infoStat.isSymbolicLink() || !infoStat.isFile()) {
    throw new Error('mesh node ipc.json not found');
  }
  if (infoStat.size > MAX_INFO_BYTES) {
    throw new Error('mesh node ipc.json exceeds size limit');
  }
  const info = JSON.parse(fs.readFileSync(infoPath, 'utf8'));
  if (!info || typeof info !== 'object' || Array.isArray(info)) {
    throw new Error('mesh node ipc.json must be an object');
  }
  if (info.schema !== IPC_SCHEMA) {
    throw new Error('mesh node ipc.json has unexpected schema');
  }
  if (info.host !== '127.0.0.1') {
    throw new Error('mesh node ipc.json must specify 127.0.0.1');
  }
  if (info.token_file !== 'ipc-token') {
    throw new Error('mesh node ipc.json names unexpected token file');
  }
  if (!Number.isInteger(info.port) || info.port < 1 || info.port > 65535) {
    throw new Error('mesh node ipc.json has invalid port');
  }
  const tokenPath = path.join(stateDir, info.token_file);
  const tokenStat = fs.lstatSync(tokenPath);
  if (tokenStat.isSymbolicLink() || !tokenStat.isFile()) {
    throw new Error('mesh node ipc-token not found');
  }
  if (tokenStat.size > MAX_TOKEN_BYTES) {
    throw new Error('mesh node ipc-token exceeds size limit');
  }
  const token = fs.readFileSync(tokenPath, 'utf8').trim();
  if (!TOKEN_RE.test(token)) {
    throw new Error('mesh node ipc-token is malformed');
  }
  return { host: '127.0.0.1', port: info.port, token };
}

function rm01Encode(header, payload = Buffer.alloc(0)) {
  const head = Buffer.from(JSON.stringify(header), 'utf8');
  const body = Buffer.isBuffer(payload) ? payload : Buffer.from(payload);
  if (head.length < 1 || head.length > MAX_HEADER_BYTES) {
    throw new Error('RM01 header length out of bounds');
  }
  if (body.length > MAX_PAYLOAD_BYTES) {
    throw new Error('RM01 payload length out of bounds');
  }
  const prefix = Buffer.alloc(12);
  RM01_MAGIC.copy(prefix, 0);
  prefix.writeUInt32BE(head.length, 4);
  prefix.writeUInt32BE(body.length, 8);
  return Buffer.concat([prefix, head, body]);
}

function rm01Request(info, op, fields, timeoutMs = MESH_DEFAULT_TIMEOUT_MS, maxPayloadBytes = MAX_PAYLOAD_BYTES) {
  if (!info || info.host !== '127.0.0.1') {
    return Promise.reject(new Error('RM01 IPC only permits 127.0.0.1'));
  }
  const timeout = clampMeshTimeoutMs(timeoutMs);
  const header = {};
  if (fields && typeof fields === 'object' && !Array.isArray(fields)) {
    for (const [k, v] of Object.entries(fields)) {
      if (k !== 'op' && k !== 'token') header[k] = v;
    }
  }
  header.op = op;
  header.token = info.token;
  let frame;
  try {
    frame = rm01Encode(header);
  } catch (e) {
    return Promise.reject(e);
  }
  return new Promise((resolve, reject) => {
    let settled = false;
    let headerLen = null;
    let payloadLen = null;
    let chunks = [];
    let buffered = 0;
    const socket = net.createConnection({ host: '127.0.0.1', port: info.port });
    const timer = setTimeout(() => fail(new Error('mesh request timed out')), timeout);

    function finish(err, value) {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      socket.removeAllListeners();
      socket.on('error', () => {});
      socket.destroy();
      if (err) reject(err);
      else resolve(value);
    }

    function fail(err) {
      finish(err instanceof Error ? err : new Error('mesh request failed'));
    }

    socket.on('connect', () => {
      socket.write(frame);
    });
    socket.on('data', chunk => {
      chunks.push(chunk);
      buffered += chunk.length;
      if (headerLen === null && buffered >= 12) {
        const all = Buffer.concat(chunks, buffered);
        chunks = [all];
        if (!all.subarray(0, 4).equals(RM01_MAGIC)) {
          return fail(new Error('RM01 frame magic mismatch'));
        }
        headerLen = all.readUInt32BE(4);
        payloadLen = all.readUInt32BE(8);
        if (headerLen < 1 || headerLen > MAX_HEADER_BYTES) {
          return fail(new Error('RM01 reply header length out of bounds'));
        }
        if (payloadLen > maxPayloadBytes || payloadLen > MAX_PAYLOAD_BYTES) {
          return fail(new Error('RM01 reply payload length out of bounds'));
        }
      }
      if (headerLen !== null && buffered >= 12 + headerLen + payloadLen) {
        const all = chunks.length === 1 ? chunks[0] : Buffer.concat(chunks, buffered);
        const headBytes = all.subarray(12, 12 + headerLen);
        const payload = all.subarray(12 + headerLen, 12 + headerLen + payloadLen);
        let parsed;
        try {
          parsed = JSON.parse(headBytes.toString('utf8'));
        } catch (e) {
          return fail(new Error('RM01 reply header is not valid JSON'));
        }
        if (Array.isArray(parsed) && parsed.length === 0) parsed = {};
        if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
          return fail(new Error('RM01 reply header must be a JSON object'));
        }
        finish(null, { header: parsed, payload: Buffer.from(payload) });
      }
    });
    socket.on('end', () => {
      if (!settled) fail(new Error('mesh node closed connection before replying'));
    });
    socket.on('close', () => {
      if (!settled) fail(new Error('mesh node closed connection before replying'));
    });
    socket.on('error', () => fail(new Error('mesh IPC connection failed')));
  });
}

async function translateViaMesh(stateDir, source, target, text, opts = {}) {
  const timeoutMs = clampMeshTimeoutMs(opts.timeoutMs !== undefined ? opts.timeoutMs : MESH_DEFAULT_TIMEOUT_MS);
  if (!LANGS.includes(source) || !LANGS.includes(target) || source === target) {
    throw new Error('invalid language pair');
  }
  if (typeof text !== 'string') throw new Error('invalid translation text');
  const cleanText = text.trim();
  if (!cleanText || cleanText.length > MAX_CHARS || hasInvalidTextChars(cleanText)) {
    throw new Error('invalid translation text');
  }
  const info = readIpcInfo(stateDir);
  const { header } = await rm01Request(
    info,
    MESH_TRANSLATE_OP,
    {
      source,
      target,
      text: cleanText,
      timeout_ms: Math.max(1, Math.round(timeoutMs)),
    },
    timeoutMs,
    MAX_TRANSLATE_REPLY_PAYLOAD_BYTES,
  );
  if (header.ok !== true) throw new Error('mesh translation request failed');
  if (header.source !== undefined && !LANGS.includes(header.source)) {
    throw new Error('mesh translation returned invalid source language');
  }
  if (typeof header.translation !== 'string') {
    throw new Error('mesh translation reply missing translation');
  }
  if (header.translation.length > MAX_TRANSLATION_CHARS || hasInvalidTextChars(header.translation)) {
    throw new Error('mesh translation reply out of bounds');
  }
  return header.translation.trim();
}

// Optional loopback rigmesh delegation wrapper with silent fallback to local Edge.
class MeshFallbackBackend {
  constructor(fallback, meshState, meshTimeoutMs = MESH_DEFAULT_TIMEOUT_MS) {
    this.fallback = fallback;
    this.meshState = meshState;
    this.meshTimeoutMs = clampMeshTimeoutMs(meshTimeoutMs);
  }

  async translate(source, target, text) {
    try {
      const out = await translateViaMesh(this.meshState, source, target, text, { timeoutMs: this.meshTimeoutMs });
      if (typeof out === 'string' && out.length > 0) return out;
    } catch (e) {
      // Never log chat text or mesh error payloads; fall back silently to local Edge.
    }
    return this.fallback.translate(source, target, text);
  }

  async close() {
    if (this.fallback && this.fallback.close) await this.fallback.close();
  }
}

// The HTTP side, separate from Edge so it can be tested with a stand-in backend.
function createService(backend) {
  let chain = Promise.resolve();
  let waiting = 0;
  const cache = new Map(); // `${target}\n${text}` -> { source, translation }
  const inflight = new Map(); // `${target}\n${text}` -> Promise<{ source, translation }>
  const stats = { translated: 0, skipped: 0, failed: 0, busy: 0, cacheHits: 0, deduped: 0 };

  function cacheGet(key) {
    const hit = cache.get(key);
    if (!hit) return null;
    // Refresh insertion order for LRU eviction.
    cache.delete(key);
    cache.set(key, hit);
    return hit;
  }

  function cacheSet(key, value) {
    if (cache.has(key)) cache.delete(key);
    else if (cache.size >= MAX_CACHE) cache.delete(cache.keys().next().value);
    cache.set(key, value);
  }

  async function handle(text, target) {
    const source = detect(text);
    if (source === 'und' || source === target) {
      stats.skipped++;
      return { source, translation: '', cacheable: source === target };
    }
    const out = await backend.translate(source, target, text);
    const translation = typeof out === 'string' ? out.trim() : '';
    const changed = Boolean(translation && translation !== text);
    if (changed) stats.translated++; else stats.skipped++;
    // Never cache an empty answer from a cold/downloading language pack.
    return { source, translation: changed ? translation : '', cacheable: changed };
  }

  const server = http.createServer((req, res) => {
    const reply = (code, body) => { res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8' }); res.end(JSON.stringify(body)); };
    if (req.method === 'GET' && req.url === '/health') return reply(200, Object.assign({ ok: true, waiting, cached: cache.size }, stats));
    if (req.method !== 'POST' || req.url !== '/translate') return reply(404, { error: 'not found' });
    let raw = '';
    let size = 0;
    req.setEncoding('utf8');
    req.on('data', chunk => { size += Buffer.byteLength(chunk); if (size > MAX_BODY) { reply(413, { error: 'too large' }); req.destroy(); } else raw += chunk; });
    req.on('end', () => {
      if (size > MAX_BODY) return;
      let body;
      try { body = JSON.parse(raw); } catch (e) { return reply(400, { error: 'bad json' }); }
      const text = typeof body.text === 'string' ? body.text.slice(0, MAX_CHARS).trim() : '';
      const target = typeof body.target === 'string' ? body.target : '';
      if (!text || !LANGS.includes(target)) return reply(400, { error: 'text and a supported target are needed' });
      const key = target + '\n' + text;
      const hit = cacheGet(key);
      if (hit) {
        stats.cacheHits++;
        return reply(200, hit);
      }
      const existing = inflight.get(key);
      if (existing) {
        stats.deduped++;
        existing.then(result => reply(200, result), () => reply(500, { error: 'translation failed' }));
        return;
      }
      if (waiting >= MAX_WAITING) { stats.busy++; return reply(503, { error: 'busy' }); }
      waiting++;
      // One line at a time through Edge.
      const job = chain.then(() => withTimeout(handle(text, target), TRANSLATE_TIMEOUT_MS)).then(res => {
        const answer = { source: res.source, translation: res.translation };
        if (res.cacheable) cacheSet(key, answer);
        return answer;
      });
      inflight.set(key, job);
      chain = job.catch(() => {});
      job.then(result => reply(200, result), () => { stats.failed++; reply(500, { error: 'translation failed' }); })
        .finally(() => {
          if (inflight.get(key) === job) inflight.delete(key);
          waiting--;
        });
    });
  });
  return server;
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  let meshTimeoutMs = MESH_DEFAULT_TIMEOUT_MS;
  if (opts.meshState !== null) {
    if (!opts.meshState) throw new Error('--mesh-state requires a directory');
    meshTimeoutMs = clampMeshTimeoutMs(opts.meshTimeoutMs);
  }
  const edgeBackend = new EdgeBackend(opts);
  await edgeBackend.start();
  const backend = opts.meshState !== null
    ? new MeshFallbackBackend(edgeBackend, opts.meshState, meshTimeoutMs)
    : edgeBackend;
  const server = createService(backend);
  server.listen(opts.port, '127.0.0.1', () => console.log('Civ13 Edge translator listening on http://127.0.0.1:' + opts.port));
  const stop = () => { server.close(); backend.close().finally(() => process.exit(0)); };
  process.on('SIGINT', stop);
  process.on('SIGTERM', stop);
}

if (require.main === module) main().catch(e => { console.error('Civ13 Edge translator could not start: ' + e.message); process.exit(1); });

module.exports = {
  createService,
  parseArgs,
  launchWithRetry,
  PAGE,
  readIpcInfo,
  rm01Encode,
  rm01Request,
  clampMeshTimeoutMs,
  translateViaMesh,
  MeshFallbackBackend,
};
