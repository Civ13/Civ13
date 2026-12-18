// TEMPORARY diagnostic, removed before this PR is ready: repeats the opening of
// chat-local-speech.browser.test.js in hub-storage mode with a fresh browser
// each time and prints what the page saw before and after the reload.
'use strict';
const fs = require('fs');
const path = require('path');
const { spawn } = require('child_process');
const testFile = path.join(__dirname, 'chat-local-speech.browser.test.js');
const WORKERS = Number(process.env.CHAT_STRESS_WORKERS || 5);
const BUDGET_MS = Number(process.env.CHAT_STRESS_BUDGET_MS || 40000);

const DIAG = `() => {
  const out = { hubInit: window.__hubInit, runs: window.__hubInitRuns, at: window.__hubInitState, hubType: typeof window.hubStorage };
  try { void window.localStorage; out.ls = 'readable'; } catch (e) { out.ls = 'throws: ' + e.message; }
  try {
    let store = window.__backing;
    if (!store) { store = window.localStorage; out.backing = 'none'; }
    out.keys = Object.keys(store).map(k => k.slice(0, 40));
    out.hubVal = store.getItem('hub:civ13-chat-local-speech-v1');
    out.plainVal = store.getItem('civ13-chat-local-speech-v1');
  } catch (e) { out.storeErr = String(e); }
  out.checked = document.getElementById('chat-tts-on').checked;
  return out;
}`;

function buildChild() {
  const src = fs.readFileSync(testFile, 'utf8');
  const iife = src.indexOf('(async () => {');
  const start = src.indexOf('    const context = await browser.newContext();');
  const end = src.indexOf("    assert.ok(await page.locator('#chat-tts-on').isChecked(), 'choice follows this browser, not the server');");
  if (iife < 0 || start < 0 || end < 0) throw new Error('test layout changed');
  const prelude = src.slice(0, iife);
  let body = src.slice(start, end);
  const swap = (from, to) => {
    if (body.split(from).length !== 2) throw new Error('expected exactly one: ' + from);
    body = body.replace(from, to);
  };
  swap('const backing = window.localStorage;',
    "window.__hubInitRuns = (window.__hubInitRuns || 0) + 1; window.__hubInitState = document.readyState + ' ' + location.protocol;"
    + " let backing; try { backing = window.localStorage; window.__hubInit = 'ok'; } catch (e) { window.__hubInit = 'threw ' + e.name + ': ' + e.message; throw e; }"
    + ' window.__backing = backing;');
  swap('const page = await context.newPage();',
    "const page = await context.newPage(); page.on('console', m => __logs.push(m.type() + ': ' + m.text().slice(0, 200)));");
  swap('await page.reload();', `__pre = await page.evaluate(${DIAG}); await page.reload();`);
  const code = prelude + `
return (async () => {
  const results = [];
  const began = Date.now();
  for (let i = 0; Date.now() - began < ${BUDGET_MS}; i++) {
    const browser = await chromium.launch({ executablePath: chrome, args: ['--no-sandbox'] });
    const __logs = []; let __pre = null; const t0 = Date.now();
    try {
${body}
      const post = await page.evaluate(${DIAG});
      results.push({ i, ms: Date.now() - t0, pre: __pre, post, errors, logs: __logs.slice(-6) });
    } catch (e) {
      results.push({ i, ms: Date.now() - t0, crashed: String((e && e.stack) || e).slice(0, 500), pre: __pre, logs: __logs.slice(-6) });
    } finally { await browser.close().catch(() => {}); }
  }
  return results;
})();`;
  return new Function('require', '__dirname', 'process', code);
}

if (process.argv.includes('--dry')) {
  buildChild();
  console.log('stress child builds');
} else if (process.env.CHAT_STRESS_CHILD === '1') {
  buildChild()(require, __dirname, process).then(results => {
    for (const r of results) console.log('STRESS ' + JSON.stringify(r));
  }, e => { console.log('STRESS ' + JSON.stringify({ fatal: String((e && e.stack) || e).slice(0, 500) })); });
} else {
  const all = [];
  let open = WORKERS;
  const done = () => {
    const odd = r => r.fatal || r.crashed || !r.post || r.post.checked !== true || r.post.hubInit !== 'ok' || (r.pre && r.pre.hubInit !== 'ok');
    const bad = all.filter(odd);
    console.log(`HUB-RELOAD-STRESS samples=${all.length} odd=${bad.length} workers=${WORKERS}`);
    for (const r of bad.slice(0, 12)) console.log('HUB-RELOAD-ODD ' + JSON.stringify(r));
    for (const r of all.filter(r => !odd(r)).slice(0, 2)) console.log('HUB-RELOAD-NORMAL ' + JSON.stringify(r));
  };
  for (let w = 0; w < WORKERS; w++) {
    const child = spawn(process.execPath, [__filename], { env: Object.assign({}, process.env, { CHAT_STRESS_CHILD: '1', CHAT_TEST_HUB_STORAGE: '1' }) });
    let out = '';
    child.stdout.on('data', d => { out += d; });
    child.stderr.on('data', d => { out += d; });
    child.on('close', () => {
      for (const line of out.split('\n')) {
        if (line.startsWith('STRESS ')) { try { all.push(JSON.parse(line.slice(7))); } catch (e) { all.push({ fatal: line.slice(0, 300) }); } }
        else if (line.trim()) all.push({ fatal: 'child output: ' + line.slice(0, 300) });
      }
      if (--open === 0) done();
    });
  }
}
