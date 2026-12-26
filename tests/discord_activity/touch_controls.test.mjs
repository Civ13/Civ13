// Headless Edge/Chrome CDP acceptance tests for mobile touch controls in tools/discord_activity.
// Uses Node 24 built-in WebSocket and local createApp + mock TCP world server (zero npm installs).
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { generateKeyPairSync, sign } from 'node:crypto';
import { access, mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import http from 'node:http';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { after, before, test } from 'node:test';
import { createApp } from '../../tools/discord_activity/server.mjs';

const APP = '1111111111111111111';
const SERVER = '3333333333333333333';
const ADA = '2222222222222222222';
const TOKEN = 'a'.repeat(48);
const keys = generateKeyPairSync('ed25519');
const PUBLIC = keys.publicKey.export({ format: 'der', type: 'spki' }).subarray(-32).toString('hex');

const DEFAULT_SCREENSHOT_PATH = String.raw`C:\Users\valza\.gemini\antigravity\brain\11b0aa98-8a3e-4834-86d9-54be208b89da\scratch\.agents\teamwork\orchestrator\touch_controls_mobile.png`;
const SCREENSHOT_PATH = process.env.TOUCH_CONTROLS_SCREENSHOT || DEFAULT_SCREENSHOT_PATH;

const BROWSER_CANDIDATES = [
  process.env.BROWSER_BIN,
  String.raw`C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe`,
  String.raw`C:\Program Files\Google\Chrome\Application\chrome.exe`,
  '/usr/bin/chromium',
  '/usr/bin/google-chrome',
].filter(Boolean);

async function findBrowser() {
  for (const candidate of BROWSER_CANDIDATES) {
    try {
      await access(candidate);
      return candidate;
    } catch {
      // try next candidate
    }
  }
  throw new Error(`No Edge/Chrome binary found in: ${BROWSER_CANDIDATES.join(', ')}`);
}

function signedHeaders() {
  const now = Math.floor(Date.now() / 1000);
  const who = {
    application_id: APP,
    user_id: ADA,
    guild_id: SERVER,
    created_at: now,
    expires_at: now + 3600,
  };
  const bytes = Buffer.from(JSON.stringify(who));
  return {
    'X-Signature-Ed25519': sign(null, bytes, keys.privateKey).toString('base64'),
    'X-Signature-Timestamp': String(who.created_at),
    'X-Discord-Proxy-Payload': bytes.toString('base64'),
  };
}

function encodeReply(body) {
  const text = Buffer.from(JSON.stringify(body));
  const out = Buffer.alloc(text.length + 6);
  out.writeUInt16BE(0x83, 0);
  out.writeUInt16BE(text.length + 2, 2);
  out[4] = 6;
  text.copy(out, 5);
  return out;
}

class CdpClient {
  #ws;
  #nextId = 1;
  #touchId = 1;
  #pending = new Map();

  constructor(ws) {
    this.#ws = ws;
    ws.addEventListener('message', event => {
      const msg = JSON.parse(String(event.data));
      if (msg.id && this.#pending.has(msg.id)) {
        const { resolve, reject } = this.#pending.get(msg.id);
        this.#pending.delete(msg.id);
        if (msg.error) reject(new Error(`CDP ${msg.error.message ?? JSON.stringify(msg.error)}`));
        else resolve(msg.result);
      }
    });
    ws.addEventListener('close', () => {
      for (const { reject } of this.#pending.values()) reject(new Error('CDP WebSocket closed'));
      this.#pending.clear();
    });
  }

  static async connect(wsUrl) {
    const ws = new WebSocket(wsUrl);
    await new Promise((resolve, reject) => {
      ws.addEventListener('open', resolve, { once: true });
      ws.addEventListener('error', err => reject(err.error ?? new Error('WebSocket error')), { once: true });
    });
    return new CdpClient(ws);
  }

  send(method, params = {}) {
    const id = this.#nextId++;
    return new Promise((resolve, reject) => {
      this.#pending.set(id, { resolve, reject });
      this.#ws.send(JSON.stringify({ id, method, params }));
    });
  }

  async eval(expression) {
    const res = await this.send('Runtime.evaluate', {
      expression,
      awaitPromise: true,
      returnByValue: true,
    });
    if (res.exceptionDetails) {
      const text = res.exceptionDetails.exception?.description || res.exceptionDetails.text || 'Evaluation failed';
      throw new Error(`Browser eval error: ${text}`);
    }
    return res.result?.value;
  }

  async tap(x, y) {
    const id = this.#touchId++;
    await this.send('Input.dispatchTouchEvent', {
      type: 'touchStart',
      touchPoints: [{ x: Math.round(x), y: Math.round(y), id }],
    });
    await this.send('Input.dispatchTouchEvent', {
      type: 'touchEnd',
      touchPoints: [],
    });
  }

  nextTouchId() {
    return this.#touchId++;
  }

  close() {
    this.#ws.close();
  }
}

async function launchBrowser(userDataDir) {
  const bin = await findBrowser();
  const proc = spawn(bin, [
    '--headless=new',
    '--disable-gpu',
    '--no-first-run',
    '--no-default-browser-check',
    '--mute-audio',
    '--remote-debugging-port=0',
    `--user-data-dir=${userDataDir}`,
    'about:blank',
  ], { stdio: ['ignore', 'ignore', 'pipe'] });

  let stderr = '';
  const port = await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`Timed out waiting for CDP port. stderr: ${stderr}`)), 15000);
    const checkPortFile = async () => {
      try {
        const txt = await readFile(path.join(userDataDir, 'DevToolsActivePort'), 'utf8');
        const firstLine = Number(txt.split(/\r?\n/)[0]?.trim());
        if (Number.isInteger(firstLine) && firstLine > 0) {
          clearTimeout(timer);
          resolve(firstLine);
        }
      } catch {
        // not written yet
      }
    };
    const poller = setInterval(checkPortFile, 100);
    proc.stderr.on('data', chunk => {
      stderr += String(chunk);
      const match = /DevTools listening on ws:\/\/127\.0\.0\.1:(\d+)\//.exec(stderr);
      if (match) {
        clearInterval(poller);
        clearTimeout(timer);
        resolve(Number(match[1]));
      }
    });
    proc.once('exit', code => {
      clearInterval(poller);
      clearTimeout(timer);
      reject(new Error(`Browser exited early (${code}). stderr: ${stderr}`));
    });
  });

  const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  const page = targets.find(t => t.type === 'page' && t.webSocketDebuggerUrl) ?? targets[0];
  assert.ok(page?.webSocketDebuggerUrl, 'Expected page CDP target');
  const client = await CdpClient.connect(page.webSocketDebuggerUrl);
  return { proc, client };
}

async function waitUntil(fn, timeoutMs = 8000, description = 'condition') {
  const deadline = Date.now() + timeoutMs;
  let lastError = null;
  while (Date.now() < deadline) {
    try {
      const value = await fn();
      if (value) return value;
    } catch (err) {
      lastError = err;
    }
    await new Promise(r => setTimeout(r, 40));
  }
  throw new Error(`Timed out waiting for ${description}${lastError ? `: ${lastError.message}` : ''}`);
}

let root;
let profileDir;
let world;
let profileServer;
let app;
let base;
let browser;
const worldSockets = new Set();
let recordedInputs = [];
let watchFrameSent = false;
let tguiOpen = true;
let playDelayMs = 0;

const CHAT_LINES = Array.from({ length: 48 }, (_, i) =>
  `<div><span class="notice">[Station]</span> Line ${i + 1}: Engineering status report in sector ${(i % 4) + 1} — atmospheric pressure nominal.</div>`,
);

function initialScenePayload() {
  return JSON.stringify({
    region: [1, 1, 15, 15, 1],
    center: [8, 8],
    see_invisible: 0,
    plane_masters: [],
    me: 5,
    delta: 1,
    flat: 1,
    reset: 1,
    playing: 1,
    name: 'Ada',
    icons: [{ source: 'icons/a.dmi' }],
    appearances: [{
      icon: 1,
      icon_state: 'x',
      dir: 2,
      layer: 4,
      plane: 0,
      alpha: 255,
      overlays: [],
      underlays: [],
      mouse_opacity: 2,
    }],
    cells: [[8, 8, 0, 1, 1, 0, 0, 5, 0]],
    names: { 5: 'Ada' },
    turf_names: { '8,8': 'deck plating' },
    gone: [],
    play: {
      on: ['help'],
      lines: CHAT_LINES,
      asks: {},
      loops: {},
      sounds: [],
      data: {},
      open: tguiOpen ? ['tgui_test'] : [],
      pages: tguiOpen ? {
        tgui_test: {
          title: 'Airlock Control',
          width: 320,
          height: 220,
          html: '<body style="margin:0"><a id="tgui-ping" href="byond://?tgui=1&type=act&payload=cycle" style="display:block;width:100vw;height:100vh;color:#e9dfc8">Cycle Airlock</a></body>',
        },
      } : {},
    },
  });
}

before(async () => {
  root = await mkdtemp(path.join(os.tmpdir(), 'civ13-touch-root-'));
  profileDir = await mkdtemp(path.join(os.tmpdir(), 'civ13-touch-edge-'));

  await mkdir(path.join(root, 'devtools', 'src'), { recursive: true });
  await writeFile(path.join(root, 'devtools', 'package.json'), '{"type":"module"}');
  await writeFile(
    path.join(root, 'devtools', 'src', 'ingame-render.js'),
    `export const colorMatrix = c => Array.isArray(c) ? c : null, composeMatrix = (a, b) => a ?? b, maptextLines = () => ({}), viewSize = () => [15, 15];
export const parseScreenLoc = loc => { const [x, y] = loc.split(',').map(Number); return [{ tx: x, ty: y, px: 0, py: 0 }]; };`,
  );
  await writeFile(
    path.join(root, 'devtools', 'src', 'dmi.js'),
    `const SOLID = new Uint8Array(32 * 32 * 4).fill(255);
export const decodeDmi = () => ({
  width: 32,
  height: 32,
  sheet: { width: 32, height: 32 },
  findState: name => (name === '' || name === 'x' ? { name, frames: 1, dirs: 1 } : null),
  frameIndex: (state, dir) => (dir === 2 ? 0 : -1),
  frame: () => SOLID,
});`,
  );

  await mkdir(path.join(root, 'gaia', 'icons'), { recursive: true });
  await writeFile(path.join(root, 'gaia', 'icons', 'a.dmi'), 'x');
  await writeFile(path.join(root, 'discordplay-token.txt'), TOKEN + '\n');

  world = net.createServer(socket => {
    worldSockets.add(socket);
    let kept = Buffer.alloc(0);
    socket.on('error', () => {});
    socket.on('data', data => {
      kept = Buffer.concat([kept, data]);
      while (kept.length >= 4 && kept.length >= 4 + kept.readUInt16BE(2)) {
        const packet = kept.subarray(0, 4 + kept.readUInt16BE(2));
        const query = new URLSearchParams(packet.subarray(10, -1).toString('latin1'));
        const action = query.get('action');
        const args = JSON.parse(query.get('args'));
        kept = kept.subarray(packet.length);

        let replyBody;
        let replyDelay = 0;
        if (action === 'discord_watch') {
          if (!watchFrameSent || args.watch == null) {
            watchFrameSent = true;
            replyBody = { ok: 1, result: { watch: 7, frame: 1, part: 1, parts: 1, text: initialScenePayload() } };
          } else {
            replyBody = { ok: 1, result: { watch: 7, same: 1 } };
          }
        } else if (action === 'discord_play') {
          if (args.op === 'input' && Array.isArray(args.inputs)) {
            recordedInputs.push(...args.inputs);
            if (args.inputs.some(i => i.do === 'close' && i.window === 'tgui_test')) tguiOpen = false;
          } else {
            recordedInputs.push(args);
          }
          if (args.op === 'menu') {
            replyBody = { ok: 1, result: { things: [{ id: 5, name: 'Ada', here: 1, commands: { examinate: 'Examine' } }] } };
          } else {
            replyBody = { ok: 1, result: { done: 1 } };
          }
          replyDelay = playDelayMs;
        } else {
          replyBody = { ok: 0, error: 'unknown_action' };
        }
        if (replyDelay > 0) {
          setTimeout(() => {
            if (!socket.destroyed) socket.write(encodeReply(replyBody));
          }, replyDelay);
        } else {
          socket.write(encodeReply(replyBody));
        }
      }
    });
  });
  await new Promise(resolve => world.listen(0, '127.0.0.1', resolve));
  await writeFile(
    path.join(root, 'launcher-host-status.json'),
    JSON.stringify({
      schema: 1,
      sampled_at: Date.now() / 1000,
      status: { regions: { gaia: { state: 'awake', port: world.address().port } } },
    }),
  );

  profileServer = http.createServer((_req, res) => {
    res.writeHead(404);
    res.end();
  });
  await new Promise(resolve => profileServer.listen(0, '127.0.0.1', resolve));

  app = await createApp(
    {
      port: 0,
      application_id: APP,
      public_key: PUBLIC,
      group_root: root,
      devtools: path.join(root, 'devtools'),
      servers: [SERVER],
    },
    { profileOrigin: `http://127.0.0.1:${profileServer.address().port}` },
  );
  await new Promise(resolve => app.server.listen(0, '127.0.0.1', resolve));
  base = `http://127.0.0.1:${app.server.address().port}`;

  browser = await launchBrowser(profileDir);
  await browser.client.send('Page.enable');
  await browser.client.send('Runtime.enable');
  await browser.client.send('Network.enable');
  await browser.client.send('Network.setExtraHTTPHeaders', { headers: signedHeaders() });
  await browser.client.send('Emulation.setDeviceMetricsOverride', {
    width: 390,
    height: 844,
    deviceScaleFactor: 2,
    mobile: true,
  });
  await browser.client.send('Emulation.setTouchEmulationEnabled', {
    enabled: true,
    maxTouchPoints: 5,
  });
  await browser.client.send('Page.navigate', { url: `${base}/` });

  await waitUntil(
    () => browser.client.eval(`Boolean(
      document.body.classList.contains('playing') &&
      document.querySelector('#touch-overlay') &&
      !document.querySelector('#touch-overlay').hidden &&
      document.querySelector('#log')?.children.length >= 40 &&
      document.querySelector('.window iframe')
    )`),
    10000,
    'initial playing frame with #log lines, #touch-overlay, and TGUI .window',
  );
});

after(async () => {
  try {
    await browser?.client?.send('Browser.close').catch(() => {});
    browser?.client?.close();
    if (browser?.proc) {
      if (browser.proc.exitCode === null) {
        await Promise.race([
          new Promise(resolve => browser.proc.once('exit', resolve)),
          new Promise(resolve => setTimeout(resolve, 1500)),
        ]);
      }
      if (browser.proc.exitCode === null) {
        browser.proc.kill('SIGKILL');
        await new Promise(resolve => browser.proc.once('exit', resolve));
      }
    }
  } catch {
    // ignore
  }
  app?.server?.closeAllConnections();
  worldSockets.forEach(s => s.destroy());
  app?.server?.close();
  world?.close();
  profileServer?.close();
  await rm(root, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
  await rm(profileDir, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
});

test('mobile 390x844 touch overlay: TGUI z-order, all 8 D-pad targets, pointer slide, stacked modifiers, chat scroll, toggle, and pinch-zoom', async () => {
  const { client } = browser;

  // 1. TGUI .window sits above #touch-overlay and remains interactive, then closes cleanly.
  const tguiCheck = await client.eval(`(() => {
    const win = document.querySelector('.window');
    const overlay = document.querySelector('#touch-overlay');
    const winZ = Number(getComputedStyle(win).zIndex) || 0;
    const overlayZ = Number(getComputedStyle(overlay).zIndex) || 0;
    const iframe = win.querySelector('iframe');
    const winRect = win.getBoundingClientRect();
    const hit = document.elementFromPoint(winRect.left + winRect.width / 2, winRect.top + winRect.height / 2);
    const closeRect = win.querySelector('.bar button').getBoundingClientRect();
    const iframeRect = iframe.getBoundingClientRect();
    return {
      winZ,
      overlayZ,
      hitsWindow: win.contains(hit),
      hitsOverlay: overlay.contains(hit),
      closePoint: { x: closeRect.left + closeRect.width / 2, y: closeRect.top + closeRect.height / 2 },
      btnPoint: { x: iframeRect.left + iframeRect.width / 2, y: iframeRect.top + iframeRect.height / 2 },
    };
  })()`);
  assert.ok(tguiCheck.winZ >= 400 && tguiCheck.winZ > tguiCheck.overlayZ, `Expected .window zIndex (${tguiCheck.winZ}) > #touch-overlay (${tguiCheck.overlayZ})`);
  assert.equal(tguiCheck.hitsWindow, true, 'Center of .window should hit .window/iframe');
  assert.equal(tguiCheck.hitsOverlay, false, '.window must not be occluded by #touch-overlay');

  if (tguiCheck.btnPoint) {
    await new Promise(r => setTimeout(r, 250));
    recordedInputs = [];
    await client.tap(tguiCheck.btnPoint.x, tguiCheck.btnPoint.y);
    await waitUntil(() => recordedInputs.some(i => i.do === 'link' && i.window === 'tgui_test'), 4000, 'TGUI iframe button link input');
  }
  recordedInputs = [];
  await client.tap(tguiCheck.closePoint.x, tguiCheck.closePoint.y);
  await waitUntil(() => client.eval(`!document.querySelector('.window')`), 4000, 'TGUI window closed');
  await waitUntil(() => recordedInputs.some(i => i.do === 'close' && i.window === 'tgui_test'), 4000, 'TGUI close input');

  // 2. Verify all 8 D-pad hit targets (cardinals 1,4,2,8 + diagonals 9,5,10,6) dispatch walk inputs + stop.
  const dpadRects = await client.eval(`(() => {
    const out = {};
    for (const dir of [1, 4, 2, 8, 9, 5, 10, 6]) {
      const btn = document.querySelector('#touch-dpad [data-dir="' + dir + '"]');
      if (!btn) continue;
      const r = btn.getBoundingClientRect();
      out[dir] = { x: r.left + r.width / 2, y: r.top + r.height / 2, w: r.width, h: r.height };
    }
    return out;
  })()`);
  for (const dir of [1, 4, 2, 8, 9, 5, 10, 6]) {
    assert.ok(dpadRects[dir] && dpadRects[dir].w > 0 && dpadRects[dir].h > 0, `Missing D-pad target data-dir="${dir}"`);
    recordedInputs = [];
    const tid = client.nextTouchId();
    await client.send('Input.dispatchTouchEvent', {
      type: 'touchStart',
      touchPoints: [{ x: Math.round(dpadRects[dir].x), y: Math.round(dpadRects[dir].y), id: tid }],
    });
    await waitUntil(
      () => recordedInputs.some(i => i.do === 'walk' && i.dir === dir),
      4000,
      `D-pad dir ${dir} press`,
    );
    await client.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await waitUntil(
      () => recordedInputs.some(i => i.do === 'walk' && i.dir === 0),
      4000,
      `D-pad dir ${dir} release`,
    );
  }

  // 3. Pointer slide / capture across D-pad arms (1 -> 5 -> 4 -> release 0).
  recordedInputs = [];
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchStart',
    touchPoints: [{ x: Math.round(dpadRects[1].x), y: Math.round(dpadRects[1].y), id: 11 }],
  });
  await waitUntil(() => recordedInputs.some(i => i.do === 'walk' && i.dir === 1), 3000, 'slide start dir 1');
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchMove',
    touchPoints: [{ x: Math.round(dpadRects[5].x), y: Math.round(dpadRects[5].y), id: 11 }],
  });
  await waitUntil(() => recordedInputs.some(i => i.do === 'walk' && i.dir === 5), 3000, 'slide move dir 5');
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchMove',
    touchPoints: [{ x: Math.round(dpadRects[4].x), y: Math.round(dpadRects[4].y), id: 11 }],
  });
  await waitUntil(() => recordedInputs.some(i => i.do === 'walk' && i.dir === 4), 3000, 'slide move dir 4');
  await client.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await waitUntil(() => recordedInputs.at(-1)?.do === 'walk' && recordedInputs.at(-1)?.dir === 0, 3000, 'slide end dir 0');

  // 4. Stacked Shift, Ctrl, Alt, Right modifier pills (once and lock states) on canvas clicks.
  const targets = await client.eval(`(() => {
    const view = document.querySelector('#view').getBoundingClientRect();
    const mods = {};
    for (const mod of ['shift', 'ctrl', 'alt', 'right']) {
      const btn = document.querySelector('#touch-mods [data-mod="' + mod + '"]');
      if (!btn) continue;
      const r = btn.getBoundingClientRect();
      mods[mod] = { x: r.left + r.width / 2, y: r.top + r.height / 2, top: r.top };
    }
    return { canvasCenter: { x: view.left + view.width / 2, y: view.top + view.height / 2 }, mods };
  })()`);
  for (const mod of ['shift', 'ctrl', 'alt', 'right']) {
    assert.ok(targets.mods[mod], `Missing #touch-mods [data-mod="${mod}"]`);
  }
  assert.ok(
    targets.mods.shift.top < targets.mods.ctrl.top &&
      targets.mods.ctrl.top < targets.mods.alt.top &&
      targets.mods.alt.top < targets.mods.right.top,
    'Modifier pills must be stacked vertically: Shift, Ctrl, Alt, Right',
  );

  // Single-use ('once') checks for each modifier pill.
  for (const [mod, expected] of [
    ['shift', { shift: 1, button: 'left' }],
    ['ctrl', { ctrl: 1, button: 'left' }],
    ['alt', { alt: 1, button: 'left' }],
    ['right', { button: 'right' }],
  ]) {
    await client.tap(targets.mods[mod].x, targets.mods[mod].y);
    const state = await client.eval(`document.querySelector('#touch-mods [data-mod="${mod}"]')?.dataset.state`);
    assert.equal(state, 'once', `${mod} should enter 'once' after one tap`);
    recordedInputs = [];
    await client.tap(targets.canvasCenter.x, targets.canvasCenter.y);
    const click = await waitUntil(() => recordedInputs.find(i => i.do === 'click'), 4000, `canvas click with ${mod}=once`);
    for (const [k, v] of Object.entries(expected)) assert.equal(click[k], v, `${mod}=once click.${k}`);
    const afterState = await client.eval(`document.querySelector('#touch-mods [data-mod="${mod}"]')?.dataset.state`);
    assert.equal(afterState, 'off', `${mod}=once should clear back to 'off' after click`);
  }

  // Lock state checks: lock Shift + Right, fire two clicks, verify both retain lock & modifiers, then unlock.
  await client.tap(targets.mods.shift.x, targets.mods.shift.y);
  await client.tap(targets.mods.shift.x, targets.mods.shift.y);
  await client.tap(targets.mods.right.x, targets.mods.right.y);
  await client.tap(targets.mods.right.x, targets.mods.right.y);
  assert.deepEqual(
    await client.eval(`[
      document.querySelector('#touch-mods [data-mod="shift"]')?.dataset.state,
      document.querySelector('#touch-mods [data-mod="right"]')?.dataset.state,
    ]`),
    ['lock', 'lock'],
  );
  for (let n = 0; n < 2; n++) {
    recordedInputs = [];
    await client.tap(targets.canvasCenter.x, targets.canvasCenter.y);
    const click = await waitUntil(() => recordedInputs.find(i => i.do === 'click'), 4000, `locked click #${n + 1}`);
    assert.equal(click.shift, 1);
    assert.equal(click.button, 'right');
  }
  assert.deepEqual(
    await client.eval(`[
      document.querySelector('#touch-mods [data-mod="shift"]')?.dataset.state,
      document.querySelector('#touch-mods [data-mod="right"]')?.dataset.state,
    ]`),
    ['lock', 'lock'],
  );
  // Tap once more to return both from lock -> off.
  await client.tap(targets.mods.shift.x, targets.mods.shift.y);
  await client.tap(targets.mods.right.x, targets.mods.right.y);
  assert.deepEqual(
    await client.eval(`[
      document.querySelector('#touch-mods [data-mod="shift"]')?.dataset.state,
      document.querySelector('#touch-mods [data-mod="right"]')?.dataset.state,
    ]`),
    ['off', 'off'],
  );

  // 5. #log scrolls cleanly outside button hit targets while #touch-overlay is visible, and .dpad-center passes through.
  const scrollSetup = await client.eval(`(() => {
    const log = document.querySelector('#log');
    const centerEl = document.querySelector('#touch-dpad .dpad-center');
    const overlay = document.querySelector('#touch-overlay');
    const lr = log.getBoundingClientRect();
    const cr = centerEl.getBoundingClientRect();
    const scrollPoint = { x: lr.left + Math.min(48, lr.width * 0.2), y: lr.top + Math.min(48, lr.height * 0.25) };
    const passHit = document.elementFromPoint(scrollPoint.x, scrollPoint.y);
    const centerHit = document.elementFromPoint(cr.left + cr.width / 2, cr.top + cr.height / 2);
    log.scrollTop = log.scrollHeight;
    return {
      overflows: log.scrollHeight > log.clientHeight,
      initialTop: log.scrollTop,
      passHitsLog: log === passHit || log.contains(passHit),
      passHitsOverlay: overlay === passHit || overlay.contains(passHit),
      centerHitsLog: log === centerHit || log.contains(centerHit),
      scrollPoint,
    };
  })()`);
  assert.equal(scrollSetup.overflows, true, '#log must overflow to verify chat scroll');
  assert.equal(scrollSetup.passHitsLog, true, 'Non-button region of #log must hit #log');
  assert.equal(scrollSetup.passHitsOverlay, false, 'Non-button region must pass through #touch-overlay');
  assert.equal(scrollSetup.centerHitsLog, true, 'D-pad center spacer must pass through to #log');

  await client.send('Input.dispatchMouseEvent', {
    type: 'mouseWheel',
    x: Math.round(scrollSetup.scrollPoint.x),
    y: Math.round(scrollSetup.scrollPoint.y),
    deltaX: 0,
    deltaY: -180,
  });
  await waitUntil(
    () => client.eval(`document.querySelector('#log').scrollTop < ${scrollSetup.initialTop}`),
    3000,
    '#log scrollTop decreases on wheel outside button hit targets',
  );
  await client.eval(`(() => { const log = document.querySelector('#log'); log.scrollTop = log.scrollHeight; })()`);

  // 6. #touch-toggle hides and restores #touch-overlay cleanly.
  const toggleBtn = await client.eval(`(() => {
    const r = document.querySelector('#touch-toggle').getBoundingClientRect();
    return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
  })()`);
  await client.tap(toggleBtn.x, toggleBtn.y);
  assert.equal(await client.eval(`document.querySelector('#touch-overlay').hidden`), true, '#touch-toggle hides #touch-overlay');
  await client.tap(toggleBtn.x, toggleBtn.y);
  assert.equal(await client.eval(`document.querySelector('#touch-overlay').hidden`), false, '#touch-toggle restores #touch-overlay');

  // 7. Pinch-to-zoom on #view still works cleanly and #view-zoom resets it.
  const cx = Math.round(targets.canvasCenter.x);
  const cy = Math.round(targets.canvasCenter.y);
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchStart',
    touchPoints: [{ x: cx - 30, y: cy, id: 21 }],
  });
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchStart',
    touchPoints: [
      { x: cx - 30, y: cy, id: 21 },
      { x: cx + 30, y: cy, id: 22 },
    ],
  });
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchMove',
    touchPoints: [
      { x: cx - 90, y: cy, id: 21 },
      { x: cx + 90, y: cy, id: 22 },
    ],
  });
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchEnd',
    touchPoints: [{ x: cx - 90, y: cy, id: 21 }],
  });
  await client.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  const zoomed = await waitUntil(
    () => client.eval(`(() => {
      const pill = document.querySelector('#view-zoom');
      const tf = document.querySelector('#view').style.transform || '';
      return !pill.hidden && tf.includes('scale(') ? { text: pill.textContent, tf } : null;
    })()`),
    4000,
    'pinch-to-zoom applied to #view',
  );
  assert.notEqual(zoomed.text, '1x');
  const zoomPillPos = await client.eval(`(() => {
    const r = document.querySelector('#view-zoom').getBoundingClientRect();
    return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
  })()`);
  await client.tap(zoomPillPos.x, zoomPillPos.y);
  await waitUntil(() => client.eval(`document.querySelector('#view-zoom').hidden === true`), 3000, 'zoom reset via #view-zoom');

  // 8. Capture mobile-viewport screenshot showing transparent D-pad + stacked modifier pills over #log.
  await client.eval(`new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))`);
  const { data } = await client.send('Page.captureScreenshot', { format: 'png' });
  const png = Buffer.from(data, 'base64');
  assert.ok(png.length > 1000 && png.subarray(1, 4).toString() === 'PNG', 'Captured valid PNG screenshot');
  await mkdir(path.dirname(SCREENSHOT_PATH), { recursive: true });
  await writeFile(SCREENSHOT_PATH, png);
});

test('touch controls regressions: delayed quick tap, simultaneous multi-touch, toggle mid-hold stop, and desktop Alt+Click tile inspector', async () => {
  const { client } = browser;
  const rects = await client.eval(`(() => {
    const view = document.querySelector('#view').getBoundingClientRect();
    const toggle = document.querySelector('#touch-toggle').getBoundingClientRect();
    const d1 = document.querySelector('#touch-dpad [data-dir="1"]').getBoundingClientRect();
    const d8 = document.querySelector('#touch-dpad [data-dir="8"]').getBoundingClientRect();
    const shift = document.querySelector('#touch-mods [data-mod="shift"]').getBoundingClientRect();
    return {
      canvasCenter: { x: view.left + view.width / 2, y: view.top + view.height / 2 },
      toggle: { x: toggle.left + toggle.width / 2, y: toggle.top + toggle.height / 2 },
      dir1: { x: d1.left + d1.width / 2, y: d1.top + d1.height / 2 },
      dir8: { x: d8.left + d8.width / 2, y: d8.top + d8.height / 2 },
      shift: { x: shift.left + shift.width / 2, y: shift.top + shift.height / 2 },
    };
  })()`);

  // R1: Delayed /api/play (~150ms) with fast touchStart+touchEnd on dir 8 while previous /api/play is in-flight.
  playDelayMs = 150;
  try {
    recordedInputs = [];
    // Kick off an in-flight /api/play request via canvas tap.
    await client.tap(rects.canvasCenter.x, rects.canvasCenter.y);
    await new Promise(r => setTimeout(r, 15));
    // Perform fast touchStart + touchEnd on dir 8 while previous /api/play is still in-flight.
    const quickId = client.nextTouchId();
    await client.send('Input.dispatchTouchEvent', {
      type: 'touchStart',
      touchPoints: [{ x: Math.round(rects.dir8.x), y: Math.round(rects.dir8.y), id: quickId }],
    });
    await client.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await waitUntil(() => {
      const idx8 = recordedInputs.findIndex(i => i.do === 'walk' && i.dir === 8);
      const idx0 = idx8 === -1 ? -1 : recordedInputs.findIndex((i, idx) => idx > idx8 && i.do === 'walk' && i.dir === 0);
      return idx8 !== -1 && idx0 > idx8;
    }, 4000, 'fast dir 8 press and dir 0 release in order while /api/play delayed');
  } finally {
    playDelayMs = 0;
  }

  // R2: Simultaneous multi-touch — hold D-pad dir 1 while tapping Shift modifier pill.
  recordedInputs = [];
  const holdId = client.nextTouchId();
  const shiftId = client.nextTouchId();
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchStart',
    touchPoints: [{ x: Math.round(rects.dir1.x), y: Math.round(rects.dir1.y), id: holdId }],
  });
  await waitUntil(() => recordedInputs.some(i => i.do === 'walk' && i.dir === 1), 3000, 'multi-touch D-pad dir 1 hold');
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchStart',
    touchPoints: [
      { x: Math.round(rects.dir1.x), y: Math.round(rects.dir1.y), id: holdId },
      { x: Math.round(rects.shift.x), y: Math.round(rects.shift.y), id: shiftId },
    ],
  });
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchEnd',
    touchPoints: [{ x: Math.round(rects.shift.x), y: Math.round(rects.shift.y), id: shiftId }],
  });
  await waitUntil(
    () => client.eval(`document.querySelector('#touch-mods [data-mod="shift"]')?.dataset.state === 'once'`),
    3000,
    'Shift activates to once while D-pad touch remains held',
  );
  assert.equal(recordedInputs.some(i => i.do === 'walk' && i.dir === 0), false, 'D-pad walk must not stop while hold touch remains active');
  await client.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await waitUntil(() => recordedInputs.some(i => i.do === 'walk' && i.dir === 0), 3000, 'multi-touch D-pad release dir 0');
  // Clear Shift back to off (once -> lock -> off).
  await client.tap(rects.shift.x, rects.shift.y);
  await client.tap(rects.shift.x, rects.shift.y);
  assert.equal(await client.eval(`document.querySelector('#touch-mods [data-mod="shift"]')?.dataset.state`), 'off');

  // R3: Toggle hide mid-hold stops walk and suppresses further walk ticks.
  recordedInputs = [];
  const midHoldId = client.nextTouchId();
  const toggleTouchId = client.nextTouchId();
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchStart',
    touchPoints: [{ x: Math.round(rects.dir1.x), y: Math.round(rects.dir1.y), id: midHoldId }],
  });
  await waitUntil(() => recordedInputs.some(i => i.do === 'walk' && i.dir === 1), 3000, 'mid-hold D-pad dir 1 start');
  recordedInputs = [];
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchStart',
    touchPoints: [
      { x: Math.round(rects.dir1.x), y: Math.round(rects.dir1.y), id: midHoldId },
      { x: Math.round(rects.toggle.x), y: Math.round(rects.toggle.y), id: toggleTouchId },
    ],
  });
  await client.send('Input.dispatchTouchEvent', {
    type: 'touchEnd',
    touchPoints: [{ x: Math.round(rects.toggle.x), y: Math.round(rects.toggle.y), id: toggleTouchId }],
  });
  await waitUntil(() => client.eval(`document.querySelector('#touch-overlay').hidden === true`), 3000, '#touch-overlay hidden mid-hold');
  await waitUntil(() => recordedInputs.some(i => i.do === 'walk' && i.dir === 0), 3000, 'toggle hide mid-hold emits walk dir 0');
  recordedInputs = [];
  await new Promise(r => setTimeout(r, 700));
  assert.equal(recordedInputs.some(i => i.do === 'walk' && i.dir === 1), false, 'No walk dir 1 ticks may arrive after hiding overlay mid-hold');
  await client.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await client.tap(rects.toggle.x, rects.toggle.y);
  assert.equal(await client.eval(`document.querySelector('#touch-overlay').hidden`), false);

  // R4: Desktop physical altKey click triggers tile inspector without sending game click.
  recordedInputs = [];
  const mx = Math.round(rects.canvasCenter.x);
  const my = Math.round(rects.canvasCenter.y);
  await client.send('Input.dispatchMouseEvent', {
    type: 'mousePressed',
    x: mx,
    y: my,
    button: 'left',
    clickCount: 1,
    modifiers: 1, // Alt
  });
  await client.send('Input.dispatchMouseEvent', {
    type: 'mouseReleased',
    x: mx,
    y: my,
    button: 'left',
    clickCount: 1,
    modifiers: 1, // Alt
  });
  await waitUntil(() => recordedInputs.some(i => i.op === 'menu'), 3000, 'Alt+Click dispatches op=menu tile inspect');
  assert.equal(recordedInputs.some(i => i.do === 'click'), false, 'Physical Alt+Click must open tile inspector instead of sending canvas click');
  const inspectorState = await waitUntil(
    () => client.eval(`(() => {
      const sec = document.querySelector('#inspector');
      const tile = document.querySelector('#inspector-tile');
      return !sec.classList.contains('collapsed') && !tile.hidden && tile.textContent.includes('Ada')
        ? { text: tile.textContent }
        : null;
    })()`),
    3000,
    '#inspector-tile renders Ada after desktop Alt+Click',
  );
  assert.match(inspectorState.text, /1 atom/);
});
