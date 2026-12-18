// TEMPORARY diagnostic, removed before this PR is ready: repeats the opening of
// chat-local-speech.browser.test.js in hub-storage mode with a fresh browser
// each time and prints what the page saw before and after the reload.
'use strict';
const fs = require('fs');
const path = require('path');
const { spawn } = require('child_process');
const testFile = path.join(__dirname, 'chat-local-speech.browser.test.js');
const MODES = ['early', 'early', 'lazy', 'lazy', 'lazy', 'plain', 'plain', 'plain'];
const BUDGET_MS = Number(process.env.CHAT_STRESS_BUDGET_MS || 40000);

const DIAG = `() => {
  const out = { hubInit: window.__hubInit, runs: window.__hubInitRuns, at: window.__hubInitState, hubType: typeof window.hubStorage };
  try { void window.localStorage; out.ls = 'readable'; } catch (e) { out.ls = 'throws: ' + e.message; }
  try {
    let store = window.__backing || (window.__backingGet && window.__backingGet());
    if (!store) { store = window.localStorage; out.backing = 'page'; }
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
  const mode = process.env.CHAT_STRESS_MODE || 'early';
  const note = "window.__hubInitRuns = (window.__hubInitRuns || 0) + 1; window.__hubInitState = document.readyState + ' ' + location.protocol;";
  if (mode === 'early') {
    // The stub as the test has it: take the Storage object at document start.
    swap('const backing = window.localStorage;', note
      + " let backing; try { backing = window.localStorage; window.__hubInit = 'ok'; } catch (e) { window.__hubInit = 'threw ' + e.name + ': ' + e.message; throw e; }"
      + ' window.__backing = backing;');
  } else if (mode === 'lazy') {
    // Candidate fix: keep the native getter and ask for the Storage object on each use.
    swap('const backing = window.localStorage;', note
      + " let owner = window, found = null; while (owner && !(found = Object.getOwnPropertyDescriptor(owner, 'localStorage'))) owner = Object.getPrototypeOf(owner);"
      + " const native = () => found.get.call(window); window.__hubInit = found && found.get ? 'ok' : 'no getter'; window.__backingGet = native;"
      + ' const backing = { getItem: k => native().getItem(k), setItem: (k, v) => native().setItem(k, v), removeItem: k => native().removeItem(k) };');
  }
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
  let open = MODES.length;
  const odd = r => r.fatal || r.crashed || !r.post || r.post.checked !== true;
  const done = () => {
    for (const mode of ['early', 'lazy', 'plain']) {
      const mine = all.filter(r => r.mode === mode);
      const bad = mine.filter(odd);
      console.log(`HUB-RELOAD-STRESS mode=${mode} samples=${mine.length} odd=${bad.length}`);
      for (const r of bad.slice(0, 5)) console.log('HUB-RELOAD-ODD ' + JSON.stringify(r));
      for (const r of mine.filter(r => !odd(r)).slice(0, 1)) console.log('HUB-RELOAD-NORMAL ' + JSON.stringify(r));
    }
  };
  MODES.forEach(mode => {
    const env = Object.assign({}, process.env, { CHAT_STRESS_CHILD: '1', CHAT_STRESS_MODE: mode, CHAT_TEST_HUB_STORAGE: mode === 'plain' ? '0' : '1' });
    const child = spawn(process.execPath, [__filename], { env });
    let out = '';
    child.stdout.on('data', d => { out += d; });
    child.stderr.on('data', d => { out += d; });
    child.on('close', () => {
      for (const line of out.split('\n')) {
        let r = null;
        if (line.startsWith('STRESS ')) { try { r = JSON.parse(line.slice(7)); } catch (e) { r = { fatal: line.slice(0, 300) }; } }
        else if (line.trim()) r = { fatal: 'child output: ' + line.slice(0, 300) };
        if (r) { r.mode = mode; all.push(r); }
      }
      if (--open === 0) done();
    });
  });
}
