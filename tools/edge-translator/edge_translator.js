// Local chat translation service for Civ13 (docs/chat-translation.md).
// Runs Microsoft Edge with its built-in on-device Translator and answers the
// game world on 127.0.0.1 only:
//   POST /translate {"text": "...", "target": "en"} -> {"source": "es", "translation": "..."}
//   GET  /health -> {"ok": true, ...}
// Nothing is logged or saved except Edge's own language packs in the profile.
//
// Usage: node edge_translator.js [--port 55581] [--profile <dir>] [--edge <msedge.exe>] [--headed]
'use strict';
const fs = require('fs');
const http = require('http');
const path = require('path');
const { detect, LANGS } = require('./detect');

const MAX_CHARS = 500;
const MAX_BODY = 8192;
const MAX_WAITING = 40;
const TRANSLATE_TIMEOUT_MS = 15000;
const FIRST_LINE_WAIT_MS = 9000; // under TRANSLATE_TIMEOUT_MS, with room for one stale call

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
  const opts = { port: 55581, profile: path.join(__dirname, 'edge-profile'), edge: null, headed: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--port') opts.port = Number(argv[++i]);
    else if (a === '--profile') opts.profile = argv[++i];
    else if (a === '--edge') opts.edge = argv[++i];
    else if (a === '--headed') opts.headed = true;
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

// The HTTP side, separate from Edge so it can be tested with a stand-in backend.
function createService(backend) {
  let chain = Promise.resolve();
  let waiting = 0;
  const stats = { translated: 0, skipped: 0, failed: 0, busy: 0 };

  async function handle(text, target) {
    const source = detect(text);
    if (source === 'und' || source === target) { stats.skipped++; return { source, translation: '' }; }
    const out = await backend.translate(source, target, text);
    const translation = typeof out === 'string' ? out.trim() : '';
    if (translation && translation !== text) stats.translated++; else stats.skipped++;
    return { source, translation: translation && translation !== text ? translation : '' };
  }

  const server = http.createServer((req, res) => {
    const reply = (code, body) => { res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8' }); res.end(JSON.stringify(body)); };
    if (req.method === 'GET' && req.url === '/health') return reply(200, Object.assign({ ok: true, waiting }, stats));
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
      if (waiting >= MAX_WAITING) { stats.busy++; return reply(503, { error: 'busy' }); }
      waiting++;
      // One line at a time through Edge.
      const job = chain.then(() => withTimeout(handle(text, target), TRANSLATE_TIMEOUT_MS));
      chain = job.catch(() => {});
      job.then(result => reply(200, result), () => { stats.failed++; reply(500, { error: 'translation failed' }); })
        .finally(() => { waiting--; });
    });
  });
  return server;
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const backend = new EdgeBackend(opts);
  await backend.start();
  const server = createService(backend);
  server.listen(opts.port, '127.0.0.1', () => console.log('Civ13 Edge translator listening on http://127.0.0.1:' + opts.port));
  const stop = () => { server.close(); backend.close().finally(() => process.exit(0)); };
  process.on('SIGINT', stop);
  process.on('SIGTERM', stop);
}

if (require.main === module) main().catch(e => { console.error('Civ13 Edge translator could not start: ' + e.message); process.exit(1); });

module.exports = { createService, parseArgs, launchWithRetry, PAGE };
