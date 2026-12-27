// The Discord Activity's service against a pretend world on 127.0.0.1. No BYOND, no Discord,
// no byond-devtools: its two files are stand-ins here.
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign } from 'node:crypto';
import { copyFile, mkdir, mkdtemp, rm, symlink, writeFile, readFile } from 'node:fs/promises';
import http from 'node:http';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { after, before, beforeEach, test } from 'node:test';
import { pathToFileURL } from 'node:url';
import { checkConfig, createApp, spacing, deviceOf, playRequest } from '../../tools/discord_activity/server.mjs';
import { forApp, pageForApp, planRequest } from '../../tools/discord_activity/planners.mjs';
import { iconPath, pngOf, spriteOf } from '../../tools/discord_activity/sprites.mjs';
import { decodeTopic, encodeTopic, Game } from '../../tools/discord_activity/topic.mjs';

const APP = '1111111111111111111', SERVER = '3333333333333333333', ADA = '2222222222222222222', TOM = '2222222222222222223';
const TOKEN = 'a'.repeat(48);
const keys = generateKeyPairSync('ed25519'), other = generateKeyPairSync('ed25519');
const PUBLIC = keys.publicKey.export({ format: 'der', type: 'spki' }).subarray(-32).toString('hex');
const worlds = new Set();
let root, world, app, base, asked, answer, profileServer, profileAsked;
const escapeHtml = text => String(text).replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[char]));
const profileReply = (req, res) => {
  profileAsked.push({ method: req.method, url: req.url, host: req.headers.host, cookie: req.headers.cookie,
    language: req.headers['accept-language'], connection: req.headers.connection });
  if (req.url.startsWith('/profile/assets/')) { res.writeHead(200, { 'Content-Type': 'text/css; charset=UTF-8', 'Cache-Control': 'public, max-age=60' }); res.end('body{}'); return; }
  if (/^\/(?:profile|card)(?:\/|\?|$)/.test(req.url)) { res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'Content-Security-Policy': "default-src 'none'; img-src 'self'" }); res.end(`<p>${escapeHtml(req.url)}</p>`); return; }
  res.writeHead(404); res.end();
};

/** The headers Discord's proxy adds. */
function signed(change = {}, key = keys.privateKey) {
  const now = Math.floor(Date.now() / 1000), who = { application_id: APP, user_id: ADA, guild_id: SERVER, created_at: now, expires_at: now + 3600, ...change };
  const bytes = Buffer.from(JSON.stringify(who));
  return { 'X-Signature-Ed25519': sign(null, bytes, key).toString('base64'), 'X-Signature-Timestamp': String(who.created_at), 'X-Discord-Proxy-Payload': bytes.toString('base64') };
}
const reply = body => { const text = Buffer.from(JSON.stringify(body)), out = Buffer.alloc(text.length + 6); out.writeUInt16BE(0x83, 0); out.writeUInt16BE(text.length + 2, 2); out[4] = 6; text.copy(out, 5); return out; };
const status = regions => writeFile(path.join(root, 'launcher-host-status.json'), JSON.stringify({ schema: 1, sampled_at: Date.now() / 1000, status: { regions } }));
const open = async (headers = signed(), body = { slot: 1 }) => { const r = await fetch(base + '/api/watch', { method: 'POST', headers, body: JSON.stringify(body) }); return { status: r.status, ...await r.json() }; };
const frame = async (view, number = 0, headers = signed(), lost = 0) => { const r = await fetch(`${base}/api/frame?view=${view}&got=${number}${lost ? `&lost=${lost}` : ''}`, { headers }); return { status: r.status, ...await r.json() }; };
const scene = (extra = {}) => JSON.stringify({ region: [1, 1, 1, 1], center: [1, 1], cells: [[1, 1, 1, null, []]], name: 'Ada', reset: 1, icons: [{ source: 'icons/a.dmi' }], appearances: [{ icon: 1, icon_state: 'x' }], ...extra });
const whole = text => ({ ok: 1, result: { watch: 7, frame: 1, part: 1, parts: 1, text } });

before(async () => {
  root = await mkdtemp(path.join(os.tmpdir(), 'civ13-activity-'));
  await mkdir(path.join(root, 'devtools', 'src'), { recursive: true });
  await writeFile(path.join(root, 'devtools', 'package.json'), '{"type":"module"}');
  await writeFile(path.join(root, 'devtools', 'src', 'ingame-render.js'), 'export {};');
  await writeFile(path.join(root, 'devtools', 'src', 'dmi.js'), `export const decodeDmi = () => ({ width: 1, height: 1, sheet: { width: 1, height: 1 },
    findState: name => name === '' ? { name } : null, frameIndex: (state, dir) => dir === 2 ? 0 : -1, frame: () => new Uint8Array([1, 2, 3, 255]) });`);
  await mkdir(path.join(root, 'gaia', 'icons'), { recursive: true });
  await writeFile(path.join(root, 'gaia', 'icons', 'a.dmi'), 'x');
  await writeFile(path.join(root, 'secret.dmi'), 'x');
  await symlink(path.join(root, 'secret.dmi'), path.join(root, 'gaia', 'icons', 'link.dmi'));
  await writeFile(path.join(root, 'discordplay-token.txt'), TOKEN + '\n');
  world = net.createServer(socket => {
    worlds.add(socket);
    let kept = Buffer.alloc(0);
    socket.on('error', () => {});
    socket.on('data', data => {
      kept = Buffer.concat([kept, data]);
      while (kept.length >= 4 && kept.length >= 4 + kept.readUInt16BE(2)) {
        const packet = kept.subarray(0, 4 + kept.readUInt16BE(2)), query = new URLSearchParams(packet.subarray(10, -1).toString('latin1')), args = JSON.parse(query.get('args'));
        kept = kept.subarray(packet.length);
        asked.push({ agent: query.get('agent'), token: query.get('token'), action: query.get('action'), args, swift: query.get('swift') });
        Promise.resolve(answer(args, query.get('action'))).then(said => socket.write(reply(said)));
      }
    });
  });
  await new Promise(r => world.listen(0, '127.0.0.1', r));
  profileServer = http.createServer((req, res) => profileReply(req, res));
  await new Promise(r => profileServer.listen(0, '127.0.0.1', r));
  app = await createApp({ port: 0, application_id: APP, public_key: PUBLIC, group_root: root, devtools: path.join(root, 'devtools'), servers: [SERVER] }, { profileOrigin: `http://127.0.0.1:${profileServer.address().port}` });
  await new Promise(r => app.server.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${app.server.address().port}`;
});
beforeEach(async () => { asked = []; profileAsked = []; answer = () => whole(scene()); app.viewers.clear(); await status({ gaia: { state: 'awake', port: world.address().port }, sleepy: { state: 'asleep', port: 1 } }); });
after(async () => { app.server.closeAllConnections(); worlds.forEach(s => s.destroy()); app.server.close(); world.close(); profileServer.close(); await rm(root, { recursive: true, force: true }); });

test('an answer the game takes its time over never reaches someone else', async () => {
  const game = new Game(root), port = world.address().port;
  let free;
  const late = new Promise(done => free = done);
  answer = args => args.op === 'start' ? late.then(() => ({ ok: 1, result: { said: 'start' } })) : { ok: 1, result: { said: args.op } };
  await game.play(port, { op: 'menu' });
  const start = game.play(port, { op: 'start' });
  const rest = await Promise.all(['a', 'b', 'c'].map(op => game.play(port, { op })));
  assert.deepEqual(rest.map(r => r.said), ['a', 'b', 'c']);
  free();
  assert.equal((await start).said, 'start');
});

test('viewers of one land share what it says it can take', async () => {
  const game = new Game(root), port = world.address().port;
  assert.equal(game.rate(port), undefined);
  answer = () => ({ ok: 1, result: { rate: 400 } });
  await game.play(port, { op: 'menu' });
  assert.equal(game.rate(port), 400);
  assert.deepEqual([spacing(1, 400), spacing(12, 400), spacing(24, 400), spacing(12)], [50, 50, 100, 100]);
});

test('only a visitor Discord vouches for gets past the page', async () => {
  assert.equal((await fetch(base + '/')).status, 200);
  const old = Math.floor(Date.now() / 1000) - 90000;
  for (const headers of [{}, signed({}, other.privateKey), signed({ expires_at: old }), signed({ application_id: ADA }), { ...signed(), 'X-Signature-Timestamp': '1' }]) {
    assert.equal((await open(headers)).status, 401);
  }
  assert.equal(asked.length, 0);
});

test('everyone in a listed server may use it, and nobody elsewhere unless listed', async () => {
  assert.equal((await open(signed())).status, 200);
  assert.equal((await open(signed({ user_id: TOM }))).status, 200);
  assert.equal((await open(signed({ guild_id: '4444444444444444444' }))).status, 403);
  assert.equal((await open(signed({ guild_id: null }))).status, 403);
});

test("a view asks for the signed visitor's own character and joins the parts", async () => {
  const text = scene();
  answer = args => ({ ok: 1, result: { watch: 7, frame: 1, part: args.part ?? 1, parts: 2, text: args.part === 2 ? text.slice(20) : text.slice(0, 20) } });
  const { view } = await open();
  const got = await frame(view);
  assert.equal(got.name, 'Ada');
  assert.equal(got.land, 'gaia');
  assert.equal(got.icons, undefined);
  assert.deepEqual(got.sprites, [{ icon: 1, state: 'x', width: 1, height: 1, dirs: { 2: [0] }, delays: [100], loop: 0, pictures: ['AQID/w=='] }]);
  assert.deepEqual(asked.map(a => [a.agent, a.action, a.args]), [
    ['discordplay', 'discord_watch', { discord: ADA, slot: 1 }],
    ['discordplay', 'discord_watch', { discord: ADA, watch: 7, frame: 1, part: 2 }]]);
  assert.ok(!JSON.stringify(got).includes(TOKEN));
});

test('an answer that never arrived is sent again, and the next one only holds what is new', async () => {
  const { view } = await open();
  const first = await frame(view);
  assert.deepEqual(await frame(view, 0, signed(), 1), first);
  answer = () => whole(scene({ reset: 0, icons: [], appearances: [{ icon: 1, icon_state: 'x' }] }));
  const next = await frame(view, first.number);
  assert.equal(next.number, first.number + 1);
  assert.deepEqual(next.sprites, []);
  // Confirmed frames are dropped, so a page that lost one of them has to start again.
  assert.equal((await frame(view, 2, signed(), 1)).restart, true);
});

test('requests waiting side by side each get a frame of their own, in order', async () => {
  const { view } = await open(), first = await frame(view), began = Date.now();
  answer = () => whole(scene({ reset: 0, icons: [], appearances: [] }));
  const got = await Promise.all([1, 2, 3, 4].map(() => frame(view, first.number)));
  assert.deepEqual(got.map(f => f.number).sort(), [2, 3, 4, 5]);
  const took = Date.now() - began;
  assert.ok(took >= 140 && took < 1000, `four frames took ${took} ms`); // about fifty each
});

test('what a player does reaches the watch of their own character, and only known inputs do', async () => {
  const { view } = await open();
  assert.equal((await play({ view, op: 'start' })).error, 'absent'); // nobody is on view yet
  await frame(view);
  asked = [];
  answer = (args, action) => action === 'discord_play' ? { ok: 1, result: { done: 1 } } : whole(scene());
  assert.equal((await play({ view, op: 'input', discord: TOM, watch: 1, inputs: [{ do: 'walk', dir: 4, extra: 'x' }] })).done, 1);
  assert.deepEqual(asked.find(a => a.action === 'discord_play').args, { discord: ADA, watch: 7, op: 'input', inputs: [{ do: 'walk', dir: 4 }] });
  assert.equal((await play({ view, op: 'input', inputs: [{ do: 'walk', dir: 4 }] }, signed({ user_id: TOM }))).status, 410);
  assert.equal((await play({ view, op: 'input', inputs: [{ do: 'fly' }] })).status, 400);
  answer = () => ({ ok: 0, error: 'refused', detail: 'You are banned from playing here.' });
  assert.equal((await play({ view, op: 'start' })).message, 'You are banned from playing here.');
  for (const bad of [null, {}, { op: 'input' }, { op: 'input', inputs: [] }, { op: 'input', inputs: Array(13).fill({ do: 'walk' }) }, { op: 'input', inputs: [{ do: 'constructor' }] },
    { op: 'input', inputs: [{ do: 'click', id: {} }] }, { op: 'menu', x: [1] }]) assert.equal(playRequest(bad), null);
});

test("a game window comes ready for its frame, with the pictures it was given and nothing else", async () => {
  await writeFile(path.join(root, 'secret.txt'), 'x');
  const { view } = await open();
  answer = () => whole(scene({ playing: 1, play: { open: ['w'], pictures: { 'craft_1.png': ['icons/a.dmi', 'x'], 'craft_2.png': ['../secret.dmi', 'x'] },
    pages: { w: { title: 'W', html: "<body><a href='byond://?src=1'>x</a><script>window.location='byond://?a=1'</script></body>" } } } }));
  const { play: told } = await frame(view);
  assert.equal(told.pictures, undefined);
  assert.match(told.pages.w.html, /^<head><base href="\/window\/gaia\/"><script src="\/page-shim\.js"><\/script><script src="\/game-page\.js"><\/script><\/head>/);
  assert.match(told.pages.w.html, /<script type="text\/game">civ13\.go='byond:/);
  const file = async name => (await fetch(`${base}/window/gaia/${name}`));
  const png = Buffer.from(await (await file('craft_1.png')).arrayBuffer());
  assert.equal(png.subarray(1, 4).toString(), 'PNG');
  assert.match((await file('civ13-tgui-bootstrap.0123ab.js')).headers.get('content-type'), /javascript/);
  for (const name of ['craft_2.png', 'craft_3.png', '..%2f..%2fsecret.txt', 'other.js']) assert.equal((await file(name)).status, 404);
});

test('an animated icon state sends each of its frames once, with their times', () => {
  const state = { frames: 3, dirs: 1, delay: [1, 2], rewind: true, loop: 0 };
  const icon = { width: 1, height: 1, findState: (_, how) => how?.movement ? null : state, frameIndex: (_, dir, f) => dir === 2 ? f - 1 : -1, frame: (_, dir, f) => new Uint8Array([f, 0, 0, 255]) };
  const sprite = spriteOf(icon, 1, 'x');
  assert.deepEqual([sprite.dirs, sprite.delays, sprite.pictures.length], [{ 2: [0, 1, 2, 1] }, [100, 200, 100, 200], 3]);
  assert.equal(pngOf(icon, 'x').readUInt32BE(16), 1);
});

// scene.js without byond-devtools: what it takes from there, as little as these tests need.
const RENDER = `export const colorMatrix = c => Array.isArray(c) ? c : null, composeMatrix = (a, b) => a ?? b, maptextLines = () => ({}), viewSize = () => [15, 15];
export const parseScreenLoc = loc => { const [x, y] = loc.split(',').map(Number); return [{ tx: x, ty: y, px: 0, py: 0 }]; };`;
test('the page knows what lies under a pointer, and walks slide', async () => {
  await mkdir(path.join(root, 'page'));
  await writeFile(path.join(root, 'page', 'package.json'), '{"type":"module"}');
  await writeFile(path.join(root, 'page', 'ingame-render.js'), RENDER);
  for (const name of ['scene.js', 'limbs.js', 'tilt.js', 'particles.js']) await copyFile(new URL(`../../core/tools/discord_activity/public/${name}`, import.meta.url), path.join(root, 'page', name));
  const { Scene } = await import(pathToFileURL(path.join(root, 'page', 'scene.js')).href), s = new Scene();
  const solid = (icon, alpha = 255) => ({ icon, state: '', width: 32, height: 32, dirs: { 2: [0] }, delays: [100], loop: 0, pixels: [new Uint8Array(4096).fill(alpha)] });
  const look = (icon, layer, extra = {}) => ({ icon, icon_state: '', dir: 2, layer, plane: 0, alpha: 255, overlays: [], underlays: [], mouse_opacity: 1, ...extra });
  const base_ = { region: [1, 1, 15, 15, 1], center: [8, 8], see_invisible: 0, plane_masters: [], me: 5, delta: 1, flat: 1, gone: [], playing: 1 };
  s.apply({ ...base_, reset: 1, sprites: [solid(1), solid(2, 0)], appearances: [look(1, 1), look(1, 4), look(2, 5), look(1, 9, { plane: 15 }), look(2, 6, { mouse_opacity: 2 })],
    cells: [[8, 8, 0, 1, 2, 0, 0, 5, 3], [9, 8, 0, 1, 3, 0, 0, 6, 0], [10, 8, 0, 1, 5, 0, 0, 7, 0]], screen: [[4, '1,1', 9, 'drop']] }, 0);
  assert.equal(s.under(7 * 32 + 5, 7 * 32 + 5, 0).id, 5);
  assert.deepEqual([s.under(8 * 32 + 5, 7 * 32 + 5, 0)].map(h => [h.id, h.x, h.y]), [[0, 9, 8]]); // clear pixels let the tile through
  assert.equal(s.under(9 * 32 + 5, 7 * 32 + 5, 0).id, 7); // unless the thing catches the whole box
  assert.deepEqual([s.under(5, 5, 0).id, s.under(5, 5, 0).name, s.under(100, 5, 0)], [9, 'drop', null]);
  s.apply({ ...base_, region: [2, 1, 16, 15, 1], center: [9, 8], sprites: [], appearances: [], cells: [[8, 8, 0, 1], [9, 8, 0, 1, 2, 0, 0, 5, 3]] }, 1000);
  assert.deepEqual(s.places.get(5).at(1150), [8.5 * 32, 8 * 32]); // half way, and the view with it
  assert.deepEqual(s.corner(1150), [1.5 * 32, 32]);
  assert.equal(s.moving(1150), true);
  assert.equal(s.moving(1301), false);
});

test('the reasons there is nothing to see are told apart, in plain words', async () => {
  const { view } = await open(signed(), {});
  answer = () => ({ ok: 0, error: 'absent', detail: 'x' });
  assert.match((await frame(view)).message, /None of your characters/);
  answer = () => ({ ok: 0, error: 'not_found', detail: 'x' });
  assert.match((await frame(view)).message, /did not say who you are/);
  await status({});
  assert.equal((await frame(view)).waiting, 'absent');
  assert.match((await frame((await open()).view)).message, /That character isn't in the open/);
});

test('a page is told who died, unless another of their characters takes the view', async () => {
  const { view } = await open(signed(), {});
  await frame(view);
  answer = args => 'watch' in args ? { ok: 0, error: 'died', detail: 'Bea has died.' } : { ok: 0, error: 'absent', detail: 'x' };
  const said = await frame(view, 1);
  assert.deepEqual([said.waiting, said.message], ['died', 'Bea has died.']);
  answer = () => whole(scene({ name: 'Bea' }));
  const next = (await open(signed(), {})).view;
  await frame(next);
  answer = args => 'watch' in args ? { ok: 0, error: 'died', detail: 'Bea has died.' } : args.slot === 2 ? whole(scene({ name: 'Cy' })) : { ok: 0, error: 'absent', detail: 'x' };
  assert.equal((await frame(next, 1)).name, 'Cy');
});

test('the page gets a device id once, and every look at the game carries it', async () => {
  const cookie = (await fetch(base + '/')).headers.get('set-cookie');
  assert.match(cookie, /^civ13_device=[0-9a-f]{32}; Path=\/; .*HttpOnly; Secure; SameSite=None; Partitioned$/);
  const device = cookie.slice(13, 45), headers = { ...signed(), Cookie: `a=b; civ13_device=${device}` };
  assert.equal((await fetch(base + '/', { headers })).headers.get('set-cookie'), null);
  await frame((await open(headers)).view, 0, headers);
  assert.equal(asked[0].args.device, device);
  assert.equal(deviceOf({ cookie: 'civ13_device=me' }), null);
});

test('a new character is made in the land the world directory names, and staff are asked only when told to', async () => {
  answer = () => ({ ok: 0, error: 'review', detail: 'Staff must let you in first.' });
  const refused = await frame((await open(signed(), { fresh: true })).view);
  assert.deepEqual([refused.waiting, refused.message], ['review', 'Staff must let you in first.']);
  assert.deepEqual(asked.map(a => a.args), [{ discord: ADA, new: 1 }]);
  asked = [];
  await frame((await open(signed(), { fresh: true, ask: true })).view);
  assert.deepEqual(asked.map(a => a.args), [{ discord: ADA, new: 1, ask: 1 }]);
  answer = () => ({ ok: 0, error: 'elsewhere', detail: 'sleepy' });
  assert.match((await frame((await open(signed(), { fresh: true })).view)).message, /asleep now/);
  answer = (args, action) => action === 'discord_play' ? { ok: 1, result: { playing: 1 } } : whole(scene({ lobby: 1, playing: 1 }));
  const { view } = await open(signed(), { fresh: true });
  assert.equal((await frame(view)).lobby, 1);
  asked = [];
  for (const op of ['setup', 'join']) assert.equal((await play({ view, op })).playing, 1);
  assert.deepEqual(asked.filter(a => a.action === 'discord_play').map(a => a.args.op), ['setup', 'join']);
});

test('a banned player is told so by the first land asked', async () => {
  answer = () => ({ ok: 0, error: 'banned', detail: 'You are banned from playing.' });
  assert.equal((await frame((await open(signed(), {})).view)).message, 'You are banned from playing.');
  assert.equal(asked.length, 1);
});

test('with no slot picked, a saved character is shown while none is being played', async () => {
  answer = args => args.slot === 2 ? whole(scene({ name: 'Bea' })) : ({ ok: 0, error: 'absent', detail: 'x' });
  const { view } = await open(signed(), {});
  assert.equal((await frame(view)).name, 'Bea');
  assert.deepEqual(asked.map(a => a.args.slot), [undefined, 1, 2]);
});

test("a view belongs to whoever opened it and ends when they open another", async () => {
  const { view } = await open();
  assert.equal((await frame(view, 0, signed({ user_id: TOM }))).status, 410);
  const again = await open();
  assert.equal((await frame(view)).status, 410);
  assert.equal((await frame(again.view)).status, 200);
});

test('icons are only read from the icons folder', async () => {
  const land = path.join(root, 'gaia');
  assert.ok(await iconPath(land, 'icons/a.dmi'));
  for (const bad of ['../secret.dmi', 'icons/../../secret.dmi', 'icons/link.dmi', path.join(root, 'secret.dmi'), 'icons/a.txt', null]) assert.equal(await iconPath(land, bad), null);
});

test('a state an icon lacks shows its unnamed one, or nothing', () => {
  const icon = names => ({ width: 1, height: 1, findState: n => names.includes(n) ? { n } : null, frameIndex: () => 0, frame: () => new Uint8Array(4) });
  assert.equal(spriteOf(icon(['']), 1, 'human').state, 'human');
  assert.equal(spriteOf(icon(['a']), 1, 'human'), null);
});

const play = async (body, headers = signed()) => { const r = await fetch(base + '/api/play', { method: 'POST', headers, body: JSON.stringify(body) }); return { status: r.status, ...await r.json() }; };
const plan = async (body, headers = signed()) => { const r = await fetch(base + '/api/plan', { method: 'POST', headers, body: JSON.stringify(body) }); return { status: r.status, ...await r.json() }; };
const planned = body => ({ ok: 1, result: { answer: '1', part: 1, parts: 1, text: JSON.stringify(body) } });

const verify = async (body, headers = signed()) => { const r = await fetch(base + '/api/verify', { method: 'POST', headers, body: JSON.stringify(body) }); return { status: r.status, ...await r.json() }; };

test("a BYOND account is verified through the land that answers, which waits for the bot's word", async () => {
  assert.equal((await verify({}, {})).status, 401);
  assert.equal((await verify({ name: 'x'.repeat(65) })).status, 400);
  answer = () => ({ ok: 1, result: { linked: 'ada', busy: 0 } });
  assert.equal((await verify({})).linked, 'ada');
  assert.deepEqual(asked.map(a => [a.action, a.args]), [['discord_play', { discord: ADA, op: 'verify' }]]);
  asked = [];
  answer = args => ({ ok: 1, result: args.name ? { busy: 1 } : { busy: 0, answer: { ok: 0, message: '', code: 'abc' } } });
  const [first, second] = await Promise.all([verify({ name: 'Ada L', check: true, discord: TOM }), new Promise(r => setTimeout(r, 200)).then(() => verify({ name: 'Ada L' }))]);
  assert.equal(first.answer.code, 'abc');
  assert.equal(second.status, 409);
  assert.deepEqual(asked.map(a => a.args), [{ discord: ADA, op: 'verify', name: 'Ada L', check: 1 }, { discord: ADA, op: 'verify' }]);
  answer = () => ({ ok: 0, error: 'banned', detail: 'You are banned from playing.' });
  assert.equal((await verify({ name: 'ada' })).message, 'You are banned from playing.');
});

test('a planner opens for anyone let in, and only the pictures it names are served', async () => {
  await writeFile(path.join(root, 'gaia', 'icons', 'wheel.png'), 'png');
  answer = () => planned({ html: "<html><head></head><script>location.href='byond://?src='+REF;</script></html>", calls: [['carStatus', 'Saved on the sheet.']], pictures: { 'vehd_wheel.png': 'icons/wheel.png', 'bad.png': '../discordplay-token.txt' } });
  assert.equal((await plan({ op: 'page', kind: 'CAR' }, {})).status, 401);
  assert.equal((await fetch(base + '/plan/CAR/vehd_wheel.png')).status, 404);
  const page = await plan({ op: 'page', kind: 'CAR' });
  assert.match(page.html, /civ13\.go='byond:/);
  assert.match(page.html, /<base href="\/plan\/CAR\/">/);
  assert.equal(page.pictures, undefined);
  assert.deepEqual(page.calls, [['carStatus', 'Saved in the app.']]);
  assert.equal((await fetch(base + '/plan/CAR/vehd_wheel.png')).status, 200);
  for (const name of ['bad.png', 'other.png', '..%2f..%2fdiscordplay-token.txt']) assert.equal((await fetch(`${base}/plan/CAR/${name}`)).status, 404);
  const before = asked.length;
  await plan({ op: 'page', kind: 'CAR' });
  assert.equal(asked.length, before); // a blank page is kept
});

test('a design is checked by the game, in as many parts as it takes', async () => {
  const text = JSON.stringify({ calls: [], code: 'C13CAR/1/a' });
  answer = args => ({ ok: 1, result: { answer: '9', part: args.part ?? 1, parts: 2, text: args.part === 2 ? text.slice(9) : text.slice(0, 9) } });
  assert.equal((await plan({ op: 'check', kind: 'CAR', code: 'C13CAR/1/a', name: 'a', discord: TOM })).code, 'C13CAR/1/a');
  assert.deepEqual(asked.map(a => [a.action, a.args]), [
    ['discord_plan', { op: 'check', kind: 'CAR', code: 'C13CAR/1/a', name: 'a', format: 'json' }],
    ['discord_plan', { answer: '9', part: 2 }]]);
  answer = () => ({ ok: 0, error: 'bad_design', detail: 'x' });
  assert.match((await plan({ op: 'check', kind: 'CAR', code: 'x' })).message, /couldn't be read/);
});

test('only planner requests reach the game', () => {
  for (const bad of [null, {}, { op: 'kinds', kind: 'CAR' }, { op: 'page', kind: 'car' }, { op: 'page', kind: 'CAR', code: 5 }, { op: 'check', kind: 'CAR', code: 'x'.repeat(16001) }]) assert.equal(planRequest(bad), null);
  assert.deepEqual(planRequest({ op: 'step', kind: 'MECH', action: 'cell', value: '2,2', selection: null, answer: '1' }), { op: 'step', kind: 'MECH', action: 'cell', value: '2,2' });
});

test('page links to the game are led to the app, and comparisons are left alone', () => {
  const page = pageForApp("<html><head><script>window.location='a';if(location.href=='b')location.href = 'c';</script></head></html>", 'SHIP');
  assert.ok(page.includes("civ13.go='a';if(location.href=='b')civ13.go= 'c';"), page);
  assert.equal(forApp("<button>Save to the sheet</button>"), '<button>Save in the app</button>');
});

test('Topic packets', () => {
  assert.equal(encodeTopic('a=1').toString('hex'), '0083000a00000000003f613d3100');
  assert.equal(decodeTopic(reply({ a: 'é' }).subarray(0, 8)), undefined);
  assert.equal(decodeTopic(reply({ a: 'é' })), '{"a":"é"}');
  assert.equal(decodeTopic(Buffer.from([0, 0x83, 0, 0])), null);
});

test('a config that would open the wrong door is refused', () => {
  const good = { application_id: APP, public_key: PUBLIC, group_root: 'a', devtools: 'b' };
  assert.equal(checkConfig(good).everyone, false);
  for (const bad of [{ public_key: 'x' }, { everyone: 'yes' }, { servers: 'all' }, { players: [1] }, { port: 'x' }, { application_id: '' }]) assert.throws(() => checkConfig({ ...good, ...bad }));
});

test('a world that refuses the login is asked once, however many people are waiting', async () => {
  const game = new Game(root), port = world.address().port, tries = () => Promise.allSettled([1, 2, 3, 4, 5, 6].map(() => game.ask(port, 'discord_plan', { op: 'kinds' })));
  answer = () => ({ ok: 0, error: 'unauthorized' });
  for (const result of [...await tries(), ...await tries()]) assert.equal(result.reason?.code, 'unauthorized');
  assert.equal(asked.length, 1);
  answer = () => whole('{}');
  const other = new Game(root);
  assert.ok((await Promise.all([other.ask(port, 'discord_plan', {}), other.ask(port, 'discord_plan', {})])).every(r => r.watch === 7));
  assert.equal(asked.length, 3);
});

test("a planner page keeps no script that Discord's page rules would block", () => {
  const page = pageForApp('<html><head></head><body><script>a();</script><script type="text/javascript">b();</script></body></html>', 'SHIP');
  assert.deepEqual(page.match(/<script[^>]*>/gi), ['<script src="/page-shim.js">', '<script src="/plan-page.js">', '<script type="text/game">', '<script type="text/game">']);
});

test('every key means one thing, the game knows it, and other keyboards reach it too', async () => {
  const { ACTIONS, PAGE, meaning, shown } = await import('../../core/tools/discord_activity/public/keys.js');
  const game = await readFile(new URL('../../code/modules/agent_control/agent_discord_play.dm', import.meta.url), 'utf8'), press = game.split('/proc/press(key)')[1].split('\n/')[0];
  const keys = [...ACTIONS, ...PAGE].map(a => a.key);
  assert.equal(new Set(keys).size, keys.length);
  for (const { id } of ACTIONS) assert.ok(press.includes(`"${id}"`), id);
  for (const zone of '1234568') assert.ok(press.includes(`"zone${zone}"`), zone);
  assert.deepEqual(meaning({ key: 'W', code: 'KeyW', shiftKey: true }), { walk: 1 });
  assert.deepEqual(meaning({ key: '<', code: 'Comma', shiftKey: true }), { press: 'crouch' });
  assert.deepEqual(meaning({ key: ',', code: 'Comma' }), { press: 'prone' });
  assert.deepEqual(meaning({ key: '&', code: 'Digit1' }), { press: 'help' });
  assert.deepEqual(meaning({ key: '/', code: 'Digit7', shiftKey: true }), { page: 'command' });
  assert.deepEqual(meaning({ key: '8', code: 'Numpad8' }), { press: 'zone8' });
  assert.deepEqual(meaning({ key: 'b', code: 'KeyB', ctrlKey: true }), { press: 'resist' });
  assert.equal(meaning({ key: 'c', code: 'KeyC', ctrlKey: true }), null); // copying stays copying
  assert.equal(meaning({ key: 'Tab', code: 'Tab', shiftKey: true }), null);
  assert.equal(shown('shift+c'), '⇧C');
});

test('a phone hides only the overlay buttons it has itself, and only for a land that takes them', async () => {
  const { ACTIONS, covering, PHONE, saying, spare } = await import('../../core/tools/discord_activity/public/keys.js');
  const { Scene } = await import(pathToFileURL(path.join(root, 'page', 'scene.js')).href);
  const names = ['Back', 'Right Hand', 'toggle inventory', 'health', 'needs', 'damage zone', 'random damage zone', 'Climb up the ladder', 'swap hand', 'm_intent', 'stance: standing', 'combat stance: Low line', 'Go up (no way up here)', 'tap step', 'constructor'];
  const ids = ['use', ...PHONE.flat()], hud = names.map((name, i) => [1, '1,1', i + 1, name]);
  assert.equal(new Set(ids).size, ids.length);
  for (const { id, name } of ACTIONS) if (name) assert.ok(ids.includes(id), id);
  for (const name of names) if (covering(name)) assert.ok(ids.includes(covering(name)), name);
  assert.deepEqual([saying('combat stance: Low line'), saying('mode', 'parry'), saying('drop', 'x')], ['Stance: Low line', 'Parry', undefined]);
  const frame = { region: [1, 1, 15, 15, 1], center: [8, 8], see_invisible: 0, me: 5, delta: 1, flat: 1, playing: 1, sprites: [], appearances: [], cells: [] };
  const seen = (hide, play) => { const s = new Scene(hide); s.apply({ ...frame, reset: 1, screen: hud, play }, 0); s.apply(frame, 1); return s.hud.map(row => row[3]); };
  assert.deepEqual(seen(spare, { on: ['help'] }), [...names.slice(0, 8), 'constructor']);
  assert.deepEqual(seen(spare, {}), names);
  assert.deepEqual(seen(null, { on: ['help'] }), names);
});

test('commands are sorted by what they are for, and none is lost', async () => {
  const { topics } = await import('../../core/tools/discord_activity/public/commands.js');
  const sorted = topics({ IC: { whisper: 'Whisper', pray: 'Pray', brand_new: 'Brand New' }, Rocketry: { launch: 'Launch' } });
  assert.deepEqual(sorted.map(([topic, rows]) => [topic, rows.map(row => row.name)]), [['Talk and people', ['Pray', 'Whisper']], ['Other', ['Brand New']], ['Rocketry', ['Launch']]]);
  const withItems = topics({ Session: { discord_who: 'Who', discord_ooc: 'OOC' } }, [{ id: 42, item: 'Rifle', verb: 'unload', name: 'Unload', label: 'Rifle: Unload' }]);
  assert.deepEqual(withItems, [
    ['Session', [{ id: 'discord_ooc', name: 'OOC' }, { id: 'discord_who', name: 'Who' }]],
    ['Carried', [{ id: 'unload', name: 'Rifle: Unload', itemId: 42 }]],
  ]);
});

test('playRequest forwards verb onto target id and fitting searches carried items', async () => {
  const { fitting } = await import('../../core/tools/discord_activity/public/commands.js');
  assert.deepEqual(playRequest({ op: 'input', inputs: [{ do: 'verb', verb: 'give', id: 5, onto: 9 }] }), {
    op: 'input', inputs: [{ do: 'verb', verb: 'give', id: 5, onto: 9 }],
  });
  const items = [{ id: 17, item: 'Satchel', verb: 'name_storage', name: 'Name', label: 'Satchel: Name' }];
  assert.deepEqual(fitting({ IC: { lay_down: 'Rest' } }, 'satchel', items), [
    { id: 'name_storage', name: 'Satchel: Name', tab: 'Satchel', itemId: 17 },
  ]);
});

test('a sound file is served only from the sound folder, and fades with distance', async () => {
  const good = await fetch(`${base}/sound/gaia/effects/pop.ogg`);
  assert.equal(good.status, 200);
  assert.equal(good.headers.get('content-type'), 'audio/ogg');
  assert.match(good.headers.get('cache-control'), /max-age/);
  for (const bad of ['gaia/..%2Fciv13.dme', 'gaia/..%2F..%2Fpackage.json', 'gaia/instruments-credits.txt', 'gaia/%2Fetc%2Fpasswd.ogg', 'gaia/none.ogg', 'gaia/%zz.ogg']) assert.equal((await fetch(`${base}/sound/${bad}`)).status, 404, bad);
  const { heard } = await import('../../core/tools/discord_activity/public/sound.js');
  assert.deepEqual(heard(40, 0, 0, 0), { gain: 0.4, pan: 0 }); // from nowhere: the game's own pings
  assert.equal(heard(50, 0, 0, 0.5).gain, 0.5);
  assert.ok(heard(50, 10, 0, 0.5).gain < heard(50, 3, 0, 0.5).gain);
  assert.ok(heard(50, 5, 0, 0.5).pan > 0 && heard(50, -5, 0, 0.5).pan < 0);
});

test('multi-game sound route serves single_world game roots with matching content-type', async () => {
  const { mkdtemp, mkdir, writeFile, rm } = await import('node:fs/promises');
  const { tmpdir } = await import('node:os');
  const keplerRoot = await mkdtemp(path.join(tmpdir(), 'da-sound-'));
  let multiApp;
  try {
    await mkdir(path.join(keplerRoot, 'sound', 'effects'), { recursive: true });
    await writeFile(path.join(keplerRoot, 'sound', 'effects', 'ping.wav'), Buffer.from('RIFF'));
    await writeFile(path.join(keplerRoot, 'sound', 'effects', 'note.mp3'), Buffer.from('ID3'));
    multiApp = await createApp({
      port: 0,
      application_id: APP,
      public_key: PUBLIC,
      devtools: path.join(root, 'devtools'),
      servers: [SERVER],
      games: {
        kepler: {
          name: 'Kepler',
          group_root: keplerRoot,
          single_world: { id: 'station', port: 1925 },
          slots: [],
          planners: false,
        },
      },
    });
    await new Promise(resolve => multiApp.server.listen(0, '127.0.0.1', resolve));
    const mbase = `http://127.0.0.1:${multiApp.server.address().port}`;
    const wav = await fetch(`${mbase}/sound/kepler/station/effects/ping.wav`);
    assert.equal(wav.status, 200);
    assert.equal(wav.headers.get('content-type'), 'audio/wav');
    const mp3 = await fetch(`${mbase}/sound/kepler/station/effects/note.mp3`);
    assert.equal(mp3.status, 200);
    assert.equal(mp3.headers.get('content-type'), 'audio/mpeg');
    const bad = await fetch(`${mbase}/sound/kepler/station/..%2Fsecret.wav`);
    assert.equal(bad.status, 404);
  } finally {
    if (multiApp) { multiApp.server.closeAllConnections(); await new Promise(resolve => multiApp.server.close(resolve)); }
    await rm(keplerRoot, { recursive: true, force: true });
  }
});

test('Sounds wakes on mobile click/touchend/pointerup, resumes suspended play, and retries failed fetches', async () => {
  const listeners = new Map();
  let starts = 0, resumes = 0;
  let fetchCalls = 0;
  const fakeBuffer = { length: 16, numberOfChannels: 1 };
  const fakeNode = () => ({ gain: { value: 1, setTargetAtTime() {} }, pan: { value: 0 }, buffer: null, playbackRate: { value: 1 }, loop: false, onended: null, connect() { return this; }, start() { starts++; }, stop() {} });
  class FakeAudioContext {
    constructor() { this.state = 'suspended'; this.currentTime = 0; this.sampleRate = 48000; this.destination = {}; }
    resume() { resumes++; this.state = 'running'; return Promise.resolve(); }
    suspend() { this.state = 'suspended'; return Promise.resolve(); }
    createGain() { return fakeNode(); }
    createDynamicsCompressor() { return fakeNode(); }
    createStereoPanner() { return fakeNode(); }
    createBuffer() { return fakeBuffer; }
    createBufferSource() { return fakeNode(); }
    decodeAudioData() { return Promise.resolve(fakeBuffer); }
  }
  const origWin = globalThis.window, origDoc = globalThis.document, origAdd = globalThis.addEventListener, origFetch = globalThis.fetch, origLS = globalThis.localStorage;
  try {
    globalThis.window = { AudioContext: FakeAudioContext };
    globalThis.document = { hidden: false, addEventListener() {} };
    globalThis.localStorage = { getItem: () => null, setItem() {} };
    globalThis.addEventListener = (type, fn) => { listeners.set(type, fn); };
    globalThis.fetch = () => {
      fetchCalls++;
      if (fetchCalls === 1) return Promise.resolve({ ok: false, arrayBuffer: async () => new ArrayBuffer(0) });
      return Promise.resolve({ ok: true, arrayBuffer: async () => new ArrayBuffer(8) });
    };
    const { Sounds } = await import(`../../core/tools/discord_activity/public/sound.js?t=${Date.now()}`);
    const s = new Sounds();
    for (const evt of ['pointerdown', 'pointerup', 'touchend', 'click', 'keydown']) assert.ok(listeners.has(evt), `missing ${evt} wake listener`);
    listeners.get('touchend')();
    assert.equal(resumes, 1);
    assert.equal(starts, 1); // 1-sample silent unlock buffer played once
    await s.play('kepler/station', ['effects/test.ogg', 50, 0, 0, 0, 1]);
    assert.equal(fetchCalls, 1);
    assert.equal(starts, 1);
    await s.play('kepler/station', ['effects/test.ogg', 50, 0, 0, 0, 1]);
    assert.equal(fetchCalls, 2); // transient failure was evicted and retried
    assert.equal(starts, 2);
  } finally {
    globalThis.window = origWin; globalThis.document = origDoc; globalThis.addEventListener = origAdd; globalThis.fetch = origFetch; globalThis.localStorage = origLS;
  }
});

test('a typed command finds the one meant, and say and me speak as in the game', async () => {
  const { fitting, spoken } = await import('../../core/tools/discord_activity/public/commands.js');
  const tabs = { IC: { lay_down: 'Rest', restrain: 'Restrain Self', forest: 'Forest Lore', look_up: 'Look Up' }, Object: { arrest: 'Quick Rest' } };
  const names = typed => fitting(tabs, typed).map(fit => fit.name);
  assert.deepEqual(names('rest'), ['Rest', 'Restrain Self', 'Quick Rest', 'Forest Lore']);
  assert.deepEqual(fitting(tabs, 'LOOK-up'), [{ id: 'look_up', name: 'Look Up', tab: 'IC' }]);
  assert.equal(names('').length, 5);
  assert.deepEqual(names('dance'), []);
  assert.deepEqual(spoken('say "Hello there'), { do: 'say', text: 'Hello there' });
  assert.deepEqual(spoken('Me waves'), { do: 'emote', text: 'waves' });
  assert.equal(spoken('rest'), null);
  assert.equal(spoken('say'), null);
});

test('limbs go where the land sends them, and an outfit is cut along the masks', async () => {
  const { cut, Limbs } = await import('../../core/tools/discord_activity/public/limbs.js');
  const at = (x, y) => [1, 0, x, 0, 1, y], one = new Limbs();
  const row = moves => ({ layer: 4, spot: [0, 0, 0], moves, facing: 2, pieces: [['head', 9, null], ['r_shin', 3, null]] });
  // Straight there in 2 tenths, told 1 tenth late; through two stretches; round a gait of two keys.
  one.apply(row([['head', 1, 1, 2, 'line'], ['torso', 0, 2, 4, 'ease'], ['r_shin', 0, 3, 1, 'loop', 1]]), [[at(8, 0)], [[...at(4, 0), 0.25], [...at(4, 8), 0.75]], [at(0, 0), at(0, 2)]], 1000);
  assert.deepEqual(one.pieces.map(([part]) => part), ['r_shin', 'head']); // back to front
  const spot = (part, now) => { const m = one.affine(part, now); return [m[2], m[5]]; };
  assert.deepEqual([spot('head', 1000), spot('head', 1100), spot('head', 5000)], [[4, 0], [8, 0], [8, 0]]);
  assert.deepEqual([spot('torso', 1050), spot('torso', 1250), spot('torso', 1400)], [[2, 0], [4, 4], [4, 8]]);
  assert.deepEqual([spot('r_shin', 1000), spot('r_shin', 1050), spot('r_shin', 1100), spot('r_shin', 1200)], [[0, 2], [0, 1], [0, 0], [0, 2]]);
  one.apply({ layer: 4, spot: [0, 0, 5], moves: [['head', 0, 1, 1, 'line'], ['r_shin', 0, 3, 0, 'line']] }, [[at(0, 0)], [], [at(0, 0)]], 1150);
  assert.deepEqual([spot('head', 1150), spot('head', 1200)], [[8, 0], [4, 0]]); // from wherever it was
  assert.equal(one.high, true);
  assert.deepEqual([one.moving(1200), one.moving(1500)], [true, false]);

  const pixels = seen => { const p = new Uint8Array(4096); for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) if (seen(x, y)) p.set([x, y, 0, 255], (y * 32 + x) * 4); return p; };
  const shows = (p, x, y) => p[(y * 32 + x) * 4 + 3] > 0, whole = pixels(() => true), masks = () => whole;
  const dress = cut(whole, null, 26, 2, masks), trousers = cut(whole, null, 0, 2, masks);
  assert.deepEqual([shows(dress.r_thigh, 5, 25), shows(dress.r_thigh, 5, 26), shows(dress.r_skirt, 5, 25), shows(dress.r_skirt, 5, 26)], [false, true, true, false]);
  assert.equal(trousers.r_skirt, undefined);
  const wide = cut(whole, pixels((x, y) => y < 5), 28, 2, masks); // the forearms come from the picture without the skirt
  assert.deepEqual([shows(wide.r_fore, 5, 6), shows(wide.torso, 5, 20), shows(wide.torso, 5, 21)], [false, true, false]);
  assert.equal(cut(whole, null, 0, 4, part => part === 'fill' ? whole : new Uint8Array(4096)).fill[(3 * 32 + 10) * 4], 14); // side on, from in front of the arm
});

test('somebody whose limbs move is drawn in pieces, cut off at the water, and found by a click as ever', async () => {
  const { Scene } = await import(pathToFileURL(path.join(root, 'page', 'scene.js')).href), s = new Scene();
  const solid = (icon, state = '') => ({ icon, state, width: 32, height: 32, dirs: { 2: [0] }, delays: [100], loop: 0, pixels: [new Uint8Array(4096).fill(255)] });
  const look = (alpha, more = {}) => ({ icon: 1, icon_state: '', dir: 2, layer: 4, plane: 0, alpha, overlays: [], underlays: [], mouse_opacity: 1, ...more });
  const base_ = { region: [1, 1, 15, 15, 1], center: [8, 8], see_invisible: 0, plane_masters: [], me: 5, delta: 1, flat: 1, gone: [], sprites: [], appearances: [], cells: [] };
  const masks = ['torso', 'lower', 'lower_wide', 'head', 'r_upper', 'r_fore', 'l_upper', 'l_fore', 'r_thigh', 'r_shin', 'l_thigh', 'l_shin', 'fill', 'shadow'].map(state => solid(0, state));
  const body = { spot: [0, 0, 0], layer: 4, moves: [['torso', 0, 1, 0, 'line']], facing: 2, look: [2, 0, 0, 0], pieces: [['torso', 6, null], ['head', 9, null], ['gear', 10, null], ['r_held', 15, null, 3, 2]] };
  s.apply({ ...base_, reset: 1, sprites: [solid(1)], appearances: [look(0), look(255, { underlays: [3] }), look(255)], cells: [[8, 8, 0, 0, 1, 0, 0, 5, 0]], masks, tracks: [[[1, 0, 3, 0, 1, 0]]], limbs: { 5: body }, wet: { 5: 8 } }, 0);
  const drawn = s.list(0).filter(item => item.thing?.id === 5);
  assert.equal(drawn.length, 5); // their own see-through picture, then trunk, head, what is on the head and in the hand
  assert.deepEqual([drawn[1].draw.at(0)[2], drawn[2].draw.at(0)[2]], [3, 0]);
  assert.ok(drawn.every(item => item.wet === 8));
  assert.equal(s.cuts.length, 14 - 2); // thirteen pieces without a skirt's two, and the hat
  assert.equal(s.under(7 * 32 + 5, 7 * 32 + 5, 0).id, 5);
  s.apply({ ...base_, limbs: { 5: 0 }, wet: [] }, 10);
  assert.equal(s.list(10).filter(item => item.thing?.id === 5).length, 1);
});

test('a tilted view raises walls, stands people up and cuts away what hides them', async () => {
  const { Scene } = await import(pathToFileURL(path.join(root, 'page', 'scene.js')).href), s = new Scene();
  const solid = (icon, state = '', height = 32) => ({ icon, state, width: 32, height, dirs: { 2: [0] }, delays: [100], loop: 0, pixels: [new Uint8Array(32 * height * 4).fill(255)] });
  const look = (layer, plane = 0) => ({ icon: 1, icon_state: '', dir: 2, layer, plane, alpha: 255, overlays: [], underlays: [], mouse_opacity: 1 });
  const base_ = { region: [1, 1, 15, 15, 1], center: [8, 8], see_invisible: 0, plane_masters: [], me: 5, delta: 1, flat: 1, gone: [], sprites: [], appearances: [], cells: [] };
  const cell = (x, y, ...things) => [x, y, 0, 1, ...things], thing = (app, id) => [app, 0, 0, id, 0], wall = (x, y, id = 0, door = 0) => [x, y, 'brick', '#808080', id, door];
  s.apply({ ...base_, reset: 1, sprites: [solid(1)], appearances: [look(1), look(4, 1), look(5, 3)], bricks: [solid(0, 'brick', 64)],
    cells: [cell(8, 10), cell(8, 9), cell(8, 8, ...thing(2, 5)), cell(7, 8, ...thing(2, 6), ...thing(2, 7)), cell(8, 7, ...thing(2, 8)), cell(7, 7), cell(9, 7), cell(8, 6)],
    kinds: { 5: 100, 6: 1, 7: 100, 8: 11 }, walls: { '8,10': wall(8, 10), '8,7': wall(8, 7, 8, 1), '7,7': wall(7, 7) } }, 0);
  const of = id => s.list(0).filter(item => item.thing?.id === id), faces = (x, y) => s.list(0).filter(item => item.thing?.id === 0 && item.thing.x === x && item.thing.y === y && item.up === 0);
  assert.deepEqual(faces(8, 10).map(item => item.draw.height), [64, 20]); // behind the character: whole, with its top
  assert.deepEqual(faces(7, 7).map(item => item.draw.height), [8, 20]); // before them: cut away, since there is floor behind it
  assert.deepEqual(of(6).map(item => [item.up, item.flat]), [[12, true]]); // a table is raised, what lies on it stands on top
  assert.equal(of(7)[0].up, 22);
  const corner = s.corner(0), [x, y] = s.spot(of(5)[0], corner, 0);
  assert.deepEqual([x, y], [224, 216]);
  assert.equal(s.under(240, y + 20, 0).id, 5); // clicked where they are drawn
  assert.deepEqual([s.shape(of(8)[0], 0)[4], s.shape(of(5)[0], 0)[4], s.shape(s.list(0)[0], 0)[4]], [42 / 32, 1, 0.625]);
  const order = s.list(0).filter(item => item.deep !== undefined).map(item => item.thing.y);
  assert.deepEqual(order, order.toSorted((a, b) => b - a)); // from the back to the front
  s.apply({ ...base_, reset: 1, sprites: [solid(1)], appearances: [look(1), look(4, 1)], cells: [cell(8, 8, ...thing(2, 5))] }, 10);
  assert.deepEqual(s.spot(s.list(10).at(-1), s.corner(10), 10), [224, 224]); // and flat again
});

test('the land hears of the tilted view only from who chose it, on or off', async () => {
  const { view } = await open(signed(), { slot: 1 });
  await frame(view);
  assert.equal(asked[0].args.tilt, undefined); // the map decides
  const post = body => fetch(`${base}/api/tilt`, { method: 'POST', headers: { ...signed(), 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  assert.equal((await post({ view: 'other', tilt: false })).status, 410);
  let got = 1;
  for (const tilt of [true, false]) {
    assert.equal((await post({ view, tilt })).status, 200);
    asked = [];
    await frame(view, got++);
    assert.equal(asked[0].args.tilt, tilt ? 1 : 0);
  }
  asked = [];
  await frame((await open(signed(), { slot: 1, tilt: true })).view);
  assert.equal(asked[0].args.tilt, 1);
});

test('player records and their assets are passed through from civ13.com under the same paths', async () => {
  const page = await fetch(`${base}/profile/valzargaming?x=1`, { headers: { Cookie: 'civ13_device=secret' } });
  assert.equal(page.status, 200);
  assert.equal(page.headers.get('content-type'), 'text/html; charset=utf-8');
  assert.equal(page.headers.get('content-security-policy'), "default-src 'none'; img-src 'self'");
  assert.match(await page.text(), /\/profile\/valzargaming\?x=1/);
  assert.equal(profileAsked[0].cookie, undefined);
  assert.deepEqual(profileAsked[0], { method: 'GET', url: '/profile/valzargaming?x=1', host: `127.0.0.1:${profileServer.address().port}`, cookie: undefined, language: '*', connection: 'keep-alive' });
  const css = await fetch(`${base}/profile/assets/site.css?v=1`);
  assert.equal(css.status, 200);
  assert.equal(css.headers.get('content-type'), 'text/css; charset=UTF-8');
  assert.equal(css.headers.get('cache-control'), 'public, max-age=60');
  assert.equal(await css.text(), 'body{}');
  const card = await fetch(`${base}/card/wheat?from=valzargaming`);
  assert.equal(card.status, 200);
  assert.match(await card.text(), /\/card\/wheat\?from=valzargaming/);
  const root = await fetch(`${base}/profile`, { method: 'POST' });
  assert.equal(root.status, 405);
  assert.equal((await fetch(`${base}/profilex/valzargaming`)).status, 404);
  assert.equal(profileAsked.length, 3);
  assert.equal((await fetch(`${base}/profile/%2e%2e/admin`)).status, 404);
  assert.equal((await fetch(`${base}/profile/%zz`)).status, 404);
  assert.equal(profileAsked.length, 3);
  const raw = await new Promise((resolve, reject) => {
    const request = http.request(`${base}/profile/valzargaming`, { headers: {
      'Accept-Language': 'fr', 'Connection': 'accept-language, x-hop', 'X-Hop': 'secret'
    } }, response => { response.resume(); response.on('end', () => resolve(response.statusCode)); });
    request.on('error', reject);
    request.end();
  });
  assert.equal(raw, 200);
  assert.equal(profileAsked[3].language, undefined);
  assert.equal(profileAsked[3].connection, 'keep-alive');
});

test('the dark is drawn as strong as the land says, once it tells the time of day', async () => {
  const { LIGHT, Scene } = await import(pathToFileURL(path.join(root, 'page', 'scene.js')).href), s = new Scene();
  const square = { icon: 1, state: '', width: 32, height: 32, dirs: { 2: [0] }, delays: [100], loop: 0, pixels: [new Uint8Array(4096).fill(255)] };
  // BYOND gives a matrix's own alpha again as `alpha`.
  const look = (plane, color, alpha) => ({ icon: 1, icon_state: '', dir: 2, layer: 13, plane, color, alpha, blend_mode: 1, overlays: [], underlays: [] });
  const dark = [...Array(19).fill(0), 1], day = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0.1, 0.1, 0.2, 0, 0, 0, 0, 1];
  const frame = { reset: 1, region: [1, 1, 15, 15, 1], center: [8, 8], see_invisible: 0, plane_masters: [{ appearance: 3 }], me: 5, delta: 1, flat: 1, gone: [], sprites: [square], appearances: [look(0, null, 255), look(LIGHT, dark, 0), look(LIGHT, day, 0)], cells: [[8, 8, 0, 1, 2, 0, 0, 6, 0]] };
  s.apply({ ...frame, light: 1 }, 0);
  assert.deepEqual(s.list(0).find(item => item.draw.plane === LIGHT).draw.matrix, dark);
  assert.deepEqual(s.masters.get(LIGHT).matrix, day);
  s.apply({ ...frame, light: 1, bricks: [square], kinds: { 6: 100, 7: 1 }, walls: {}, cells: [[8, 8, 0, 1, 2, 0, 0, 6, 0, 1, 0, 0, 7, 0]] }, 5);
  assert.equal(s.list(5).find(item => item.draw.plane === LIGHT).up, undefined); // on the ground, also beside a table
  s.apply(frame, 10); // a land that isn't updated yet tells the light of when it started
  assert.equal(s.list(10).some(item => item.draw.plane === LIGHT), false);
});

test('world atoms and turfs expose display names via Scene.under()', async () => {
  const { Scene } = await import(pathToFileURL(path.join(root, 'page', 'scene.js')).href), s = new Scene();
  const solid = (icon, alpha = 255) => ({ icon, state: '', width: 32, height: 32, dirs: { 2: [0] }, delays: [100], loop: 0, pixels: [new Uint8Array(4096).fill(alpha)] });
  const look = (icon, layer, extra = {}) => ({ icon, icon_state: '', dir: 2, layer, plane: 0, alpha: 255, overlays: [], underlays: [], mouse_opacity: 1, ...extra });
  const frame = { region: [1, 1, 15, 15, 1], center: [8, 8], see_invisible: 0, plane_masters: [], me: 5, delta: 1, flat: 1, gone: [], playing: 1 };
  s.apply({
    ...frame,
    reset: 1,
    sprites: [solid(1)],
    appearances: [look(1, 1), look(1, 4)],
    cells: [[8, 8, 0, 1, 2, 0, 0, 5, 0], [9, 8, 0, 1]],
    names: { 5: 'Ada' },
    turf_names: { '8,8': 'wooden floor', '9,8': 'grass' },
  }, 0);
  assert.equal(s.under(7 * 32 + 5, 7 * 32 + 5, 0).name, 'Ada');
  assert.equal(s.under(8 * 32 + 5, 7 * 32 + 5, 0).name, 'grass');
  s.apply({ ...frame, sprites: [], appearances: [], cells: [], names: { 5: 'Ada Lovelace' } }, 10);
  assert.equal(s.under(7 * 32 + 5, 7 * 32 + 5, 10).name, 'Ada Lovelace');
});

test('inspector helpers: recent commands, menu filtering, keyboard nav, drawer state, status, and hover labels', async () => {
  const {
    createDrawerState,
    filterMenuGroups,
    formatStatusSnapshot,
    handleMenuNavKey,
    hoverLabelForHit,
    nextMenuFocusIndex,
    openTileInspector,
    recordRecentCommand,
    selectDrawerTab,
    shouldShowMenuFilter,
    toggleDrawer,
  } = await import('../../core/tools/discord_activity/public/inspector.js');

  // Recent commands tracking: dedupe, newest first, cap at 6
  let recent = [];
  for (let i = 1; i <= 8; i++) recent = recordRecentCommand(recent, { id: `v${i}`, name: `Verb ${i}` });
  assert.equal(recent.length, 6);
  assert.deepEqual(recent.map(r => r.id), ['v8', 'v7', 'v6', 'v5', 'v4', 'v3']);
  recent = recordRecentCommand(recent, { id: 'v5', name: 'Verb 5' });
  assert.deepEqual(recent.map(r => r.id), ['v5', 'v8', 'v7', 'v6', 'v4', 'v3']);
  recent = recordRecentCommand(recent, { id: 'unload', name: 'Rifle: Unload', own: false, itemId: 42 });
  assert.deepEqual(recent[0], { id: 'unload', name: 'Rifle: Unload', own: false, itemId: 42 });
  assert.equal(recent.length, 6);

  // Menu filter threshold & group filtering
  assert.equal(shouldShowMenuFilter(8), false);
  assert.equal(shouldShowMenuFilter(9), true);
  const groups = [
    { label: 'Wooden crate', items: [{ text: 'Examine' }, { text: 'Pull' }] },
    { label: 'Ada (you)', items: [{ text: 'Examine' }, { text: 'Rest' }] },
  ];
  assert.deepEqual(filterMenuGroups(groups, ''), groups);
  assert.deepEqual(filterMenuGroups(groups, 'pull').map(g => [g.label, g.items.map(i => i.text)]), [['Wooden crate', ['Pull']]]);
  assert.deepEqual(filterMenuGroups(groups, 'crate').map(g => g.items.length), [2]);
  assert.deepEqual(filterMenuGroups(groups, 'zzz'), []);

  // Wrapping index & keyboard nav actions
  assert.equal(nextMenuFocusIndex(0, 4, -1), 3);
  assert.equal(nextMenuFocusIndex(3, 4, 1), 0);
  assert.equal(nextMenuFocusIndex(-1, 4, 1), 0);
  assert.equal(nextMenuFocusIndex(-1, 4, -1), 3);
  assert.equal(nextMenuFocusIndex(0, 0, 1), -1);
  assert.deepEqual(handleMenuNavKey('ArrowDown', { currentIndex: 2, count: 3 }), { type: 'move', index: 0 });
  assert.deepEqual(handleMenuNavKey('ArrowUp', { currentIndex: 0, count: 3 }), { type: 'move', index: 2 });
  assert.deepEqual(handleMenuNavKey('ArrowRight', { isSummary: true, isOpen: false }), { type: 'expand' });
  assert.equal(handleMenuNavKey('ArrowRight', { isSummary: true, isOpen: true }), null);
  assert.deepEqual(handleMenuNavKey('ArrowLeft', { isSummary: true, isOpen: true }), { type: 'collapse' });
  assert.deepEqual(handleMenuNavKey('ArrowLeft', { isSummary: false, isOpen: true }), { type: 'collapse' });
  assert.deepEqual(handleMenuNavKey('Enter', { currentIndex: 1, count: 3 }), { type: 'activate' });
  assert.deepEqual(handleMenuNavKey(' ', { currentIndex: 1, count: 3 }), { type: 'activate' });
  assert.equal(handleMenuNavKey(' ', { currentIndex: -1, count: 3, hasSearchFocus: true }), null);
  assert.deepEqual(handleMenuNavKey('Enter', { currentIndex: -1, count: 3, hasSearchFocus: true }), { type: 'activate' });
  assert.deepEqual(handleMenuNavKey('Escape', { currentIndex: 1, count: 3 }), { type: 'close' });

  // Drawer state: collapsed on narrow, open on wide
  assert.deepEqual(createDrawerState({ narrow: true }), { open: false, tab: 'status' });
  assert.deepEqual(createDrawerState({ narrow: false }), { open: true, tab: 'status' });
  let d = createDrawerState({ narrow: true });
  d = toggleDrawer(d);
  assert.equal(d.open, true);
  d = selectDrawerTab(d, 'verbs');
  assert.deepEqual(d, { open: true, tab: 'verbs' });
  assert.deepEqual(selectDrawerTab(d, 'bogus'), d);
  d = openTileInspector(toggleDrawer(d));
  assert.deepEqual(d, { open: true, tab: 'tile' });

  // Status snapshot formatting
  assert.equal(formatStatusSnapshot(null), null);
  const formatted = formatStatusSnapshot({
    name: 'Ada',
    health: 40,
    max_health: 100,
    stat: 0,
    condition: 'Injured',
    intent: 'grab',
    zone: 'r_arm',
    active_hand: 'spear',
    inactive_hand: '',
    active_side: 'Right',
    area: 'Market',
    resting: 1,
    pulling: 'cart',
    asleep: 1,
    deep_sleep: 0,
    stance: 'crouch',
    speed: 'walk',
    hunger: 15,
    thirst: 60,
    blood: 90,
    stamina: 35,
  });
  assert.equal(formatted.name, 'Ada');
  assert.equal(formatted.condition, 'Injured');
  assert.equal(formatted.bars.find(b => b.key === 'health').tone, 'warn');
  assert.equal(formatted.bars.find(b => b.key === 'hunger').tone, 'bad');
  assert.equal(formatted.bars.find(b => b.key === 'blood').tone, 'good');
  assert.deepEqual(formatted.flags, ['Resting', 'Asleep', 'Pulling: cart']);
  assert.ok(formatted.rows.some(r => r.label === 'Right (active)' && r.value === 'spear'));
  assert.ok(formatted.rows.some(r => r.label === 'Left' && r.value === 'Empty'));

  // Hover labels for HUD vs world atoms vs null
  assert.equal(hoverLabelForHit(null, n => n), '');
  assert.equal(hoverLabelForHit({ hud: true, name: 'drop' }, n => `Drop (${n})`), 'Drop (drop)');
  assert.equal(hoverLabelForHit({ id: 5, name: 'wooden spear' }, n => `HUD ${n}`), 'wooden spear');
  assert.equal(hoverLabelForHit({ id: 0, name: 'grass' }, n => `HUD ${n}`), 'grass');
});

test('dialog bridge validates requests, replays one-shot confirm/prompt grants, and shares one host per dialog', async () => {
  const { createDialogState, createFrameDialogHost, parseDialogRequest } = await import('../../core/tools/discord_activity/public/dialog-bridge.js');
  const shim = await readFile(new URL('../../core/tools/discord_activity/public/page-shim.js', import.meta.url), 'utf8');
  assert.ok(!shim.includes('Press again for yes.'));
  assert.ok(shim.includes("op: 'dialog'"));
  assert.ok(shim.includes("data.op === 'dialog_reply'"));
  assert.ok(shim.includes('if (event.defaultPrevented) return;'));
  assert.ok(!shim.includes('innerHTML =') || shim.includes('DOMParser'));
  const gamePage = await readFile(new URL('../../core/tools/discord_activity/public/game-page.js', import.meta.url), 'utf8');
  assert.ok(gamePage.includes('if (event.defaultPrevented) return;'));

  assert.equal(parseDialogRequest(null), null);
  assert.equal(parseDialogRequest({ op: 'dialog', kind: 'bogus', id: 1, text: 'hi' }), null);
  assert.equal(parseDialogRequest({ op: 'dialog', kind: 'confirm', id: 0, text: 'hi' }), null);
  assert.deepEqual(parseDialogRequest({ op: 'dialog', kind: 'confirm', id: 2, text: 'Sure?' }), { kind: 'confirm', id: 2, text: 'Sure?' });
  assert.deepEqual(parseDialogRequest({ op: 'dialog', kind: 'prompt', id: 3, text: 'Name?', defaultValue: 'Ada' }), { kind: 'prompt', id: 3, text: 'Name?', defaultValue: 'Ada' });

  let clock = 1000;
  const state = createDialogState({ now: () => clock, ttlMs: 500 });
  const a = state.alert('Saved');
  assert.deepEqual(a, { op: 'dialog', kind: 'alert', id: 1, text: 'Saved' });

  // Confirm: first call sends request and returns false; duplicate while pending doesn't spam; OK grants one replay.
  const trigger = { kind: 'click', id: 'btn' };
  const c1 = state.confirm('Delete?', trigger);
  assert.equal(c1.result, false);
  assert.deepEqual(c1.request, { op: 'dialog', kind: 'confirm', id: 2, text: 'Delete?' });
  assert.deepEqual(state.confirm('Delete?', trigger), { result: false, request: null });
  const r1 = state.reply({ op: 'dialog_reply', id: 2, ok: true });
  assert.deepEqual(r1, { replay: true, trigger, kind: 'confirm', text: 'Delete?' });
  assert.deepEqual(state.confirm('Delete?'), { result: true, request: null });
  // One-shot grant is gone on next call.
  const c2 = state.confirm('Delete?', trigger);
  assert.equal(c2.result, false);
  assert.ok(c2.request);
  // Cancel never replays.
  assert.deepEqual(state.reply({ op: 'dialog_reply', id: c2.request.id, ok: false }), { replay: false, trigger: null, kind: 'confirm', text: 'Delete?' });

  // Prompt: returns entered string once, expires if unused past TTL.
  const p1 = state.prompt('Label?', 'Crate', trigger);
  assert.equal(p1.result, null);
  assert.deepEqual(p1.request, { op: 'dialog', kind: 'prompt', id: 4, text: 'Label?', defaultValue: 'Crate' });
  state.reply({ op: 'dialog_reply', id: 4, ok: true, value: 'Tools' });
  assert.deepEqual(state.prompt('Label?', 'Crate'), { result: 'Tools', request: null });
  const p2 = state.prompt('Title?', '', trigger);
  state.reply({ op: 'dialog_reply', id: p2.request.id, ok: true, value: 'Late' });
  clock += 600;
  assert.equal(state.prompt('Title?', '').request !== null, true);

  // Singleton host queues requests and cancels ones for a closed frame.
  const makeEl = () => ({ open: false, hidden: false, textContent: '', value: '', focused: false, selected: false,
    showModal() { this.open = true; }, close() { this.open = false; }, focus() { this.focused = true; }, select() { this.selected = true; } });
  const parts = { dialog: makeEl(), title: makeEl(), text: makeEl(), input: makeEl(), form: {}, ok: makeEl(), cancel: makeEl() };
  const hostA = createFrameDialogHost(parts);
  const hostB = createFrameDialogHost(parts);
  assert.equal(hostA, hostB);
  const sent1 = [], sent2 = [];
  const win1 = { postMessage: msg => sent1.push(msg) }, win2 = { postMessage: msg => sent2.push(msg) };
  hostA.enqueue(win1, { op: 'dialog', kind: 'confirm', id: 10, text: 'First?' }, 'Win 1');
  hostB.enqueue(win2, { op: 'dialog', kind: 'prompt', id: 11, text: 'Second?', defaultValue: 'x' }, 'Win 2');
  assert.equal(parts.dialog.open, true);
  assert.equal(parts.title.textContent, 'Win 1');
  assert.equal(parts.text.textContent, 'First?');
  parts.form.onsubmit({ preventDefault() {} });
  assert.deepEqual(sent1, [{ op: 'dialog_reply', id: 10, ok: true, value: '' }]);
  assert.equal(parts.title.textContent, 'Win 2');
  assert.equal(parts.input.hidden, false);
  assert.equal(parts.input.value, 'x');
  hostA.cancelFor(win2);
  assert.equal(parts.dialog.open, false);
  assert.deepEqual(sent2, []);
});

test('keys.js supports Space sights, saved action_keybindings overrides, and mobile modifier toggles', async () => {
  const { consumeModifiers, createModifierState, cycleModifier, meaning, normalizeBindingKey, resolveBindings, shown } = await import('../../core/tools/discord_activity/public/keys.js');
  assert.deepEqual(meaning({ key: ' ', code: 'Space' }), { press: 'sights' });
  assert.equal(shown('space'), 'Space');
  assert.equal(normalizeBindingKey('CTRL+SHIFT+C'), 'ctrl+shift+c');
  assert.equal(normalizeBindingKey('Space'), 'space');
  assert.equal(normalizeBindingKey('NONE'), 'none');
  assert.equal(normalizeBindingKey('alt+bad+key'), null);

  const custom = resolveBindings({ prone: 'K', storage_belt: 'NONE', craft: 'CTRL+SHIFT+C', crouch: 'w', run: 't', aim: 'bad+!' });
  assert.equal(meaning({ key: 'k', code: 'KeyK' }, custom.map)?.press, 'prone');
  assert.equal(meaning({ key: ',', code: 'Comma' }, custom.map), null);
  assert.equal(custom.keysByAction.get('belt'), null);
  assert.equal(meaning({ key: 'C', code: 'KeyC', ctrlKey: true, shiftKey: true }, custom.map)?.press, 'craft');
  // Walk ('w') and page ('t') collisions and invalid strings are ignored cleanly.
  assert.equal(meaning({ key: 'w', code: 'KeyW' }, custom.map)?.walk, 1);
  assert.equal(meaning({ key: 't', code: 'KeyT' }, custom.map)?.page, 'say');
  assert.equal(custom.keysByAction.get('aim'), 'j');

  // Modifier toggles: off -> once -> lock -> off (including right-click pill)
  let mods = createModifierState();
  assert.equal(mods.right, 'off');
  assert.equal(cycleModifier(mods, 'bogus'), mods);
  mods = cycleModifier(mods, 'shift');
  assert.equal(mods.shift, 'once');
  const first = consumeModifiers(mods, { ctrlKey: true });
  assert.deepEqual([first.shiftKey, first.ctrlKey, first.altKey, first.rightClick, first.next.shift], [true, true, false, false, 'off']);
  mods = cycleModifier(cycleModifier(first.next, 'alt'), 'alt');
  assert.equal(mods.alt, 'lock');
  const locked = consumeModifiers(mods, {});
  assert.deepEqual([locked.altKey, locked.rightClick, locked.next.alt], [true, false, 'lock']);
  assert.equal(cycleModifier(locked.next, 'alt').alt, 'off');

  let rightMods = cycleModifier(createModifierState(), 'right');
  assert.equal(rightMods.right, 'once');
  const rightOnce = consumeModifiers(rightMods, {});
  assert.deepEqual([rightOnce.rightClick, rightOnce.next.right], [true, 'off']);
  rightMods = cycleModifier(cycleModifier(rightOnce.next, 'right'), 'right');
  assert.equal(rightMods.right, 'lock');
  const rightLocked = consumeModifiers(rightMods, {});
  assert.deepEqual([rightLocked.rightClick, rightLocked.next.right], [true, 'lock']);
  assert.equal(consumeModifiers(createModifierState(), { button: 2 }).rightClick, true);
  assert.equal(cycleModifier(rightLocked.next, 'right').right, 'off');
  assert.deepEqual(
    playRequest({ op: 'input', inputs: [{ do: 'click', id: 5, button: 'right', shift: 1, ctrl: 1, alt: 1, ix: 16, iy: 16, sx: 240, sy: 240 }] }),
    { op: 'input', inputs: [{ do: 'click', id: 5, button: 'right', shift: 1, ctrl: 1, alt: 1, ix: 16, iy: 16, sx: 240, sy: 240 }] },
  );
});

test('legacy single-game config synthesizes civ13 and serves /api/games', async () => {
  const cfg = checkConfig({ application_id: APP, public_key: PUBLIC, group_root: root, devtools: path.join(root, 'devtools'), servers: [SERVER] });
  assert.deepEqual(Object.keys(cfg.games), ['civ13']);
  assert.deepEqual(cfg.games.civ13.slots, [1, 2, 3, 4]);
  assert.equal(cfg.games.civ13.planners, true);
  assert.equal(cfg.games.civ13.tgui_dir, 'UI/tgui');
  assert.equal((await fetch(base + '/api/games')).status, 401);
  assert.equal((await fetch(base + '/api/games', { headers: signed({ guild_id: '4444444444444444444' }) })).status, 403);
  const res = await fetch(base + '/api/games', { headers: signed() });
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { games: [{ id: 'civ13', name: 'Civ13', slots: [1, 2, 3, 4], planners: true }] });
});

test('checkConfig validates game IDs, tgui_dir, tgui_regex safety, slots, planners, and single_world ports', () => {
  const baseCfg = { application_id: APP, public_key: PUBLIC, devtools: 'b' };
  const kepler = {
    name: 'Kepler Station',
    group_root: 'k',
    tgui_dir: 'tgui/public',
    tgui_regex: '^(tgui(?:-common|-panel)?\\.bundle)\\.(js|css)$',
    slots: [],
    planners: false,
    single_world: { id: 'station', port: 2506 },
  };
  const valid = checkConfig({ ...baseCfg, games: { 'kepler-station': kepler } });
  assert.equal(valid.group_root, 'k');
  assert.deepEqual(valid.games['kepler-station'].single_world, { id: 'station', port: 2506 });
  for (const badGames of [
    {},
    [],
    { 'Bad ID': kepler },
    { 'a': { ...kepler, tgui_dir: '../escape' } },
    { 'a': { ...kepler, tgui_dir: '/abs/path' } },
    { 'a': { ...kepler, tgui_regex: 'tgui\\.js' } }, // unanchored
    { 'a': { ...kepler, tgui_regex: '^(a+)+$' } }, // nested quantifier ReDoS
    { 'a': { ...kepler, tgui_regex: '^(?=a).*$' } }, // lookahead
    { 'a': { ...kepler, tgui_regex: '^([a$' } }, // invalid syntax
    { 'a': { ...kepler, slots: [0] } },
    { 'a': { ...kepler, planners: 'no' } },
    { 'a': { ...kepler, single_world: { id: 'BAD', port: 2506 } } },
    { 'a': { ...kepler, single_world: { id: 'station', port: 0 } } },
    { 'a': { ...kepler, single_world: { id: 'station', port: 70000 } } },
  ]) assert.throws(() => checkConfig({ ...baseCfg, games: badGames }));
});

test('multi-game viewers, picture namespaces, Kepler tgui/public bundles, and symlink refusal', async () => {
  const keplerRoot = await mkdtemp(path.join(os.tmpdir(), 'kepler-activity-'));
  const keplerToken = 'b'.repeat(48);
  const keplerTokenFile = path.join(keplerRoot, 'custom-kepler-token.txt');
  const keplerAsked = [];
  const keplerSockets = new Set();
  const keplerWorld = net.createServer(socket => {
    keplerSockets.add(socket);
    let kept = Buffer.alloc(0);
    socket.on('error', () => {});
    socket.on('data', data => {
      kept = Buffer.concat([kept, data]);
      while (kept.length >= 4 && kept.length >= 4 + kept.readUInt16BE(2)) {
        const packet = kept.subarray(0, 4 + kept.readUInt16BE(2));
        const query = new URLSearchParams(packet.subarray(10, -1).toString('latin1'));
        const args = JSON.parse(query.get('args'));
        kept = kept.subarray(packet.length);
        keplerAsked.push({ token: query.get('token'), swift: query.get('swift'), action: query.get('action'), args });
        const payload = JSON.stringify({
          region: [1, 1, 1, 1], center: [1, 1], cells: [[1, 1, 1, null, []]], name: 'Cmdr', reset: 1, playing: 1,
          icons: [{ source: 'icons/k.dmi' }], appearances: [{ icon: 1, icon_state: '' }],
          play: { open: ['tgui_1'], pictures: { 'panel.png': ['icons/k.dmi', ''] }, pages: { tgui_1: { title: 'TGUI', html: '<div id="react-root"></div>' } } },
        });
        socket.write(reply({ ok: 1, result: { watch: 99, frame: 1, part: 1, parts: 1, text: payload } }));
      }
    });
  });
  let multiApp;
  try {
    await new Promise(r => keplerWorld.listen(0, '127.0.0.1', r));
    await mkdir(path.join(keplerRoot, 'station', 'icons'), { recursive: true });
    await writeFile(path.join(keplerRoot, 'station', 'icons', 'k.dmi'), 'k');
    const tguiDir = path.join(keplerRoot, 'station', 'tgui', 'public');
    await mkdir(tguiDir, { recursive: true });
    await writeFile(keplerTokenFile, keplerToken + '\n');
    const bundles = [
      ['tgui-common.bundle.js', /javascript/],
      ['tgui.bundle.js', /javascript/],
      ['tgui.bundle.css', /text\/css/],
      ['tgui-panel.bundle.js', /javascript/],
      ['tgui-panel.bundle.css', /text\/css/],
    ];
    for (const [name] of bundles) await writeFile(path.join(tguiDir, name), `/* ${name} */`);
    await writeFile(path.join(keplerRoot, 'escape.js'), 'secret');
    await symlink(path.join(keplerRoot, 'escape.js'), path.join(tguiDir, 'tgui-escape.bundle.js'));

    multiApp = await createApp({
      port: 0,
      application_id: APP,
      public_key: PUBLIC,
      devtools: path.join(root, 'devtools'),
      servers: [SERVER],
      games: {
        civ13: { name: 'Civ13', group_root: root, slots: [1, 2, 3, 4], planners: true },
        'kepler-station': {
          name: 'Kepler Station',
          group_root: keplerRoot,
          token_file: keplerTokenFile,
          tgui_dir: 'tgui/public',
          tgui_regex: '^(tgui(?:-common|-panel|-escape)?\\.bundle)\\.(js|css)$',
          slots: [],
          planners: false,
          single_world: { id: 'station', port: keplerWorld.address().port },
        },
      },
    }, { profileOrigin: `http://127.0.0.1:${profileServer.address().port}` });
    await new Promise(r => multiApp.server.listen(0, '127.0.0.1', r));
    const mBase = `http://127.0.0.1:${multiApp.server.address().port}`;

    // /api/games lists both games
    const gamesRes = await fetch(`${mBase}/api/games`, { headers: signed() });
    assert.deepEqual(await gamesRes.json(), {
      games: [
        { id: 'civ13', name: 'Civ13', slots: [1, 2, 3, 4], planners: true },
        { id: 'kepler-station', name: 'Kepler Station', slots: [], planners: false },
      ],
    });

    // Unknown game rejected; planners rejected for Kepler
    const badWatch = await fetch(`${mBase}/api/watch`, { method: 'POST', headers: signed(), body: JSON.stringify({ game: 'unknown' }) });
    assert.equal(badWatch.status, 400);
    const badPlan = await fetch(`${mBase}/api/plan`, { method: 'POST', headers: signed(), body: JSON.stringify({ game: 'kepler-station', op: 'page', kind: 'CAR' }) });
    assert.equal(badPlan.status, 403);

    // Open Civ13 and Kepler simultaneously for the same user without clobbering either view
    const civWatch = await (await fetch(`${mBase}/api/watch`, { method: 'POST', headers: signed(), body: JSON.stringify({ game: 'civ13', slot: 1 }) })).json();
    const kepWatch = await (await fetch(`${mBase}/api/watch`, { method: 'POST', headers: signed(), body: JSON.stringify({ game: 'kepler-station' }) })).json();
    answer = () => whole(scene({ playing: 1, play: { open: ['w'], pictures: { 'panel.png': ['icons/a.dmi', ''] }, pages: { w: { title: 'W', html: '<div>c</div>' } } } }));
    const civFrame = await (await fetch(`${mBase}/api/frame?view=${civWatch.view}&got=0`, { headers: signed() })).json();
    const kepFrame = await (await fetch(`${mBase}/api/frame?view=${kepWatch.view}&got=0`, { headers: signed() })).json();
    assert.equal(civFrame.game, 'civ13');
    assert.equal(kepFrame.game, 'kepler-station');
    assert.equal(kepFrame.land, 'station');
    assert.equal(keplerAsked[0].token, keplerToken);
    assert.equal(keplerAsked[0].swift, '1');
    assert.equal(keplerAsked[0].args.slot, undefined); // no slot probing when slots: []
    assert.match(civFrame.play.pages.w.html, /^<head><base href="\/window\/gaia\/">/);
    assert.match(kepFrame.play.pages.tgui_1.html, /^<head><base href="\/window\/kepler-station\/station\/">/);

    // Picture namespace isolation
    assert.equal((await fetch(`${mBase}/window/gaia/panel.png`)).status, 200);
    assert.equal((await fetch(`${mBase}/window/civ13/gaia/panel.png`)).status, 200);
    assert.equal((await fetch(`${mBase}/window/kepler-station/station/panel.png`)).status, 200);
    assert.equal((await fetch(`${mBase}/window/station/panel.png`)).status, 404);
    assert.equal((await fetch(`${mBase}/window/civ13/station/panel.png`)).status, 404);
    assert.equal((await fetch(`${mBase}/window/kepler-station/gaia/panel.png`)).status, 404);

    // Reopening Civ13 view does not close Kepler view
    await fetch(`${mBase}/api/watch`, { method: 'POST', headers: signed(), body: JSON.stringify({ game: 'civ13', slot: 2 }) });
    assert.equal((await fetch(`${mBase}/api/frame?view=${civWatch.view}&got=1`, { headers: signed() })).status, 410);
    assert.equal((await fetch(`${mBase}/api/frame?view=${kepWatch.view}&got=0&lost=1`, { headers: signed() })).status, 200);

    // Kepler tgui/public bundle serving and security refusals
    for (const [name, typeRe] of bundles) {
      const r = await fetch(`${mBase}/window/kepler-station/station/${name}`);
      assert.equal(r.status, 200, name);
      assert.match(r.headers.get('content-type'), typeRe);
    }
    for (const bad of ['tgui-escape.bundle.js', 'other.js', 'civ13-tgui.js', '..%2fescape.js', 'tgui..bundle.js']) {
      assert.equal((await fetch(`${mBase}/window/kepler-station/station/${bad}`)).status, 404, bad);
    }

    // Single-world fallback does not override an existing launcher-host-status.json
    const swGame = new Game(keplerRoot, { singleWorld: { id: 'station', port: keplerWorld.address().port }, tokenFile: keplerTokenFile });
    assert.deepEqual(await swGame.lands(), [{ id: 'station', port: keplerWorld.address().port }]);
    await writeFile(path.join(keplerRoot, 'launcher-host-status.json'), JSON.stringify({ schema: 1, sampled_at: Date.now() / 1000, status: { regions: {} } }));
    assert.deepEqual(await swGame.lands(), []);
  } finally {
    multiApp?.server.closeAllConnections();
    multiApp?.server.close();
    keplerSockets.forEach(s => s.destroy());
    keplerWorld.close();
    await rm(keplerRoot, { recursive: true, force: true });
  }
});

test('single_world resolves icons and PNGs directly from group_root when no land subfolder exists', async () => {
  const directRoot = await mkdtemp(path.join(os.tmpdir(), 'civ13-kepler-direct-'));
  const directToken = 'c'.repeat(48);
  const directTokenFile = path.join(directRoot, 'agent.txt');
  const directSockets = new Set();
  const directWorld = net.createServer(socket => {
    directSockets.add(socket);
    let kept = Buffer.alloc(0);
    socket.on('error', () => {});
    socket.on('data', data => {
      kept = Buffer.concat([kept, data]);
      while (kept.length >= 4 && kept.length >= 4 + kept.readUInt16BE(2)) {
        const packet = kept.subarray(0, 4 + kept.readUInt16BE(2));
        kept = kept.subarray(packet.length);
        const payload = JSON.stringify({
          region: [1, 1, 1, 1, 1], center: [1, 1], flat: 1, cells: [[1, 1, 0, 1]], name: 'Cmdr', reset: 1, playing: 1,
          icons: [{ source: 'icons/k.dmi' }], appearances: [{ icon: 1, icon_state: '' }],
          play: { open: [], pictures: { 'panel.png': ['icons/k.dmi', ''] }, pages: {} },
        });
        socket.write(reply({ ok: 1, result: { watch: 101, frame: 1, part: 1, parts: 1, text: payload } }));
      }
    });
  });
  let directApp;
  try {
    await new Promise(r => directWorld.listen(0, '127.0.0.1', r));
    await mkdir(path.join(directRoot, 'icons'), { recursive: true });
    await writeFile(path.join(directRoot, 'icons', 'k.dmi'), 'k');
    await writeFile(directTokenFile, directToken + '\n');
    directApp = await createApp({
      port: 0,
      application_id: APP,
      public_key: PUBLIC,
      devtools: path.join(root, 'devtools'),
      servers: [SERVER],
      games: {
        'kepler-station': {
          name: 'Kepler Station',
          group_root: directRoot,
          token_file: directTokenFile,
          tgui_dir: 'tgui/public',
          tgui_regex: '^(tgui(?:-common|-panel)?\\.bundle)\\.(js|css)$',
          slots: [],
          planners: false,
          single_world: { id: 'station', port: directWorld.address().port },
        },
      },
    }, { profileOrigin: `http://127.0.0.1:${profileServer.address().port}` });
    await new Promise(r => directApp.server.listen(0, '127.0.0.1', r));
    const dBase = `http://127.0.0.1:${directApp.server.address().port}`;
    const watch = await (await fetch(`${dBase}/api/watch`, { method: 'POST', headers: signed(), body: JSON.stringify({ game: 'kepler-station' }) })).json();
    const got = await (await fetch(`${dBase}/api/frame?view=${watch.view}&got=0`, { headers: signed() })).json();
    assert.equal(got.land, 'station');
    assert.equal(got.sprites.length, 1);
    const pic = await fetch(`${dBase}/window/kepler-station/station/panel.png`);
    assert.equal(pic.status, 200);
    assert.equal(pic.headers.get('content-type'), 'image/png');
    const png = Buffer.from(await pic.arrayBuffer());
    assert.equal(png.subarray(1, 4).toString(), 'PNG');
  } finally {
    directApp?.server.closeAllConnections();
    directApp?.server.close();
    directSockets.forEach(s => s.destroy());
    directWorld.close();
    await rm(directRoot, { recursive: true, force: true });
  }
});

test('game-page.js exposes window.Byond bridge shim alongside cef_to_byond', async () => {
  const vm = await import('node:vm');
  const src = await readFile(new URL('../../core/tools/discord_activity/public/game-page.js', import.meta.url), 'utf8');
  const sent = [], listeners = {};
  const parent = { postMessage: () => {} };
  const sandbox = {
    URLSearchParams,
    navigator: { userAgent: 'Chrome/123' },
    civ13: { tell: msg => sent.push(msg), follow() {} },
    parent,
    document: { getElementById: () => null },
    innerWidth: 300,
    innerHeight: 200,
    scrollY: 0,
    scrollTo: () => {},
    setTimeout,
    clearTimeout,
    addEventListener: (type, fn) => { (listeners[type] ??= []).push(fn); },
  };
  sandbox.window = sandbox;
  vm.runInNewContext(src, sandbox);

  sandbox.Byond.sendMessage('act', { action: 'toggle' });
  sandbox.Byond.sendMessage({ type: 'ready', payload: { w: 1 } });
  sandbox.Byond.topic({ tgui: 1, window_id: 'w1', type: 'ping' });
  sandbox.Byond.winset('w1', 'is-visible', 'false');
  sandbox.window.cef_to_byond('byond://?src=42');
  assert.deepEqual(JSON.parse(JSON.stringify(sent.slice(0, 5))), [
    { op: 'tgui', type: 'act', payload: { action: 'toggle' } },
    { op: 'tgui', type: 'ready', payload: { w: 1 } },
    { op: 'link', href: 'byond://?tgui=1&window_id=w1&type=ping' },
    { op: 'close' },
    { op: 'link', href: 'byond://?src=42' },
  ]);
  assert.equal(sandbox.Byond.parseJson('{"n":{"__number__":"3.5"}}').n, 3.5);
  assert.deepEqual(JSON.parse(JSON.stringify(await sandbox.Byond.winget('w1', '*'))), { pos: { x: 0, y: 0 }, size: { x: 300, y: 200 } });

  const got = [], gotTyped = [];
  sandbox.Byond.subscribe((type, payload) => got.push([type, payload]));
  sandbox.Byond.subscribeTo('state', payload => gotTyped.push(payload));
  for (const fn of listeners.message) fn({ source: parent, data: { op: 'tgui', type: 'state', payload: { hp: 100 } } });
  assert.deepEqual(got, [['state', { hp: 100 }]]);
  assert.deepEqual(gotTyped, [{ hp: 100 }]);
});

test('game-page.js ignores is-visible=false/0 for TGUI 5 windows while honoring windowclose and legacy close', async () => {
  const vm = await import('node:vm');
  const src = await readFile(new URL('../../core/tools/discord_activity/public/game-page.js', import.meta.url), 'utf8');
  const makeSandbox = (getElementById, initialByond) => {
    const sent = [];
    const sandbox = {
      URLSearchParams,
      navigator: { userAgent: 'Chrome/123' },
      civ13: { tell: msg => sent.push(msg), follow() {} },
      parent: { postMessage: () => {} },
      document: { getElementById },
      scrollY: 0,
      scrollTo: () => {},
      setTimeout,
      clearTimeout,
      addEventListener: () => {},
    };
    if (initialByond) sandbox.Byond = initialByond;
    sandbox.window = sandbox;
    vm.runInNewContext(src, sandbox);
    return { sandbox, sent };
  };

  // Case 1: TGUI 5 meta tag present
  const metaCase = makeSandbox(id => (id === 'tgui:windowId' ? {} : null));
  metaCase.sandbox.window.cef_to_byond('byond://winset?tgui-window-1.is-visible=false');
  metaCase.sandbox.Byond.winset('tgui-window-1', 'is-visible', false);
  metaCase.sandbox.Byond.winset('tgui-window-1', 'is-visible', 0);
  assert.deepEqual(metaCase.sent, []);
  metaCase.sandbox.window.cef_to_byond('byond://winset?command=windowclose');
  assert.deepEqual(JSON.parse(JSON.stringify(metaCase.sent)), [{ op: 'close' }]);

  // Case 2: No meta tag, window.Byond.windowId set (simulating TGUI's own window.Byond replacement)
  const idCase = makeSandbox(() => null);
  idCase.sandbox.window.Byond = { windowId: 'tgui-window-2' };
  idCase.sandbox.window.cef_to_byond('byond://winset?tgui-window-2.is-visible=false');
  idCase.sandbox.window.cef_to_byond('byond://winset?tgui-window-2.is-visible=0');
  assert.deepEqual(idCase.sent, []);
  idCase.sandbox.window.cef_to_byond('byond://winset?command=windowclose');
  assert.deepEqual(JSON.parse(JSON.stringify(idCase.sent)), [{ op: 'close' }]);

  // Case 3: Legacy non-TGUI page
  const legacyCase = makeSandbox(() => null);
  legacyCase.sandbox.window.cef_to_byond('byond://winset?win.is-visible=0');
  assert.deepEqual(JSON.parse(JSON.stringify(legacyCase.sent)), [{ op: 'close' }]);
});

test('zoom.js handles pinch-to-zoom, two-finger pan, snapping, Ctrl+wheel, and mobile viewport markup', async () => {
  const { DEFAULT_VIEW, formatZoom, pinchMetrics, pinchView, settleView, wheelView } = await import('../../core/tools/discord_activity/public/zoom.js');
  const bounds = { centerX: 200, centerY: 200, stageW: 400, stageH: 400, canvasW: 400, canvasH: 400 };

  // Pinch zoom 2x around off-center focal point (300, 150) keeps focal point fixed
  const startPinch = pinchMetrics({ x: 250, y: 150 }, { x: 350, y: 150 });
  const zoomInPinch = pinchMetrics({ x: 200, y: 150 }, { x: 400, y: 150 });
  const zoomed = pinchView(DEFAULT_VIEW, startPinch, zoomInPinch, bounds);
  assert.equal(zoomed.scale, 2);
  // Focal point offset from center is (100, -50); at 2x without clamp tx=-100, ty=50 (within maxX=200, maxY=200)
  assert.equal(zoomed.tx, -100);
  assert.equal(zoomed.ty, 50);

  // Scale clamps to [1, 4] and pan clamps to canvas edges
  const hugePinch = pinchMetrics({ x: -1000, y: 150 }, { x: 1600, y: 150 });
  const clamped = pinchView(DEFAULT_VIEW, startPinch, hugePinch, bounds);
  assert.equal(clamped.scale, 4);
  assert.ok(clamped.tx >= -600 && clamped.tx <= 600);
  assert.ok(clamped.ty >= -600 && clamped.ty <= 600);

  // Two-finger pan moves tx/ty 1:1 within bounds and clamps at edges
  const panStart = { scale: 2, tx: 0, ty: 0 };
  const panP1 = pinchMetrics({ x: 150, y: 200 }, { x: 250, y: 200 });
  const panP2 = pinchMetrics({ x: 210, y: 160 }, { x: 310, y: 160 });
  const panned = pinchView(panStart, panP1, panP2, bounds);
  assert.equal(panned.scale, 2);
  assert.equal(panned.tx, 60);
  assert.equal(panned.ty, -40);
  const overPanned = pinchView(panStart, panP1, pinchMetrics({ x: 1150, y: 200 }, { x: 1250, y: 200 }), bounds);
  assert.equal(overPanned.tx, 200);

  // settleView snaps < 1.03 back to default and keeps >= 1.03
  assert.deepEqual(settleView({ scale: 1.02, tx: 5, ty: -3 }, bounds), { scale: 1, tx: 0, ty: 0 });
  assert.deepEqual(settleView({ scale: 1.03, tx: 4, ty: -2 }, bounds), { scale: 1.03, tx: 4, ty: -2 });

  // wheelView zooms in on negative deltaY without snapping back on small steps
  const smallIn = wheelView(DEFAULT_VIEW, { clientX: 200, clientY: 200, deltaY: -5 }, bounds);
  assert.ok(smallIn.scale > 1 && smallIn.scale < 1.03);
  const zoomOutSnap = wheelView({ scale: 1.05, tx: 10, ty: 10 }, { clientX: 200, clientY: 200, deltaY: 20 }, bounds);
  assert.deepEqual(zoomOutSnap, { scale: 1, tx: 0, ty: 0 });

  // formatZoom
  assert.equal(formatZoom(1), '1x');
  assert.equal(formatZoom(2), '2.0x');
  assert.equal(formatZoom(2.5), '2.5x');

  // Markup keeps viewport zoomable and includes reset pill + crisp pixelated canvas
  const html = await readFile(new URL('../../core/tools/discord_activity/public/index.html', import.meta.url), 'utf8');
  const css = await readFile(new URL('../../core/tools/discord_activity/public/style.css', import.meta.url), 'utf8');
  const metaMatch = html.match(/<meta\s+name="viewport"\s+content="([^"]+)"/i);
  assert.ok(metaMatch);
  assert.doesNotMatch(metaMatch[1], /user-scalable\s*=\s*no|maximum-scale\s*=\s*1(?:\.0+)?(?:\D|$)/i);
  assert.match(html, /id="view-zoom"/);
  assert.match(css, /#stage\s*\{[^}]*overflow:\s*hidden/);
  assert.match(css, /canvas\s*\{[^}]*image-rendering:\s*pixelated/);
});

test('window bundles allow CORS for sandboxed iframes and Scene restarts loop:1 animations on re-entry', async () => {
  const { mkdtemp, mkdir, writeFile, rm } = await import('node:fs/promises');
  const { tmpdir } = await import('node:os');
  const keplerRoot = await mkdtemp(path.join(tmpdir(), 'da-win-cors-'));
  let multiApp;
  try {
    await mkdir(path.join(keplerRoot, 'tgui', 'public'), { recursive: true });
    await writeFile(path.join(keplerRoot, 'tgui', 'public', 'tgui.bundle.js'), '// ok');
    multiApp = await createApp({
      port: 0,
      application_id: APP,
      public_key: PUBLIC,
      devtools: path.join(root, 'devtools'),
      servers: [SERVER],
      games: {
        kepler: {
          name: 'Kepler',
          group_root: keplerRoot,
          tgui_dir: 'tgui/public',
          tgui_regex: '^(tgui\\.bundle)\\.(js|css)$',
          single_world: { id: 'station', port: 1925 },
          slots: [],
          planners: false,
        },
      },
    });
    await new Promise(resolve => multiApp.server.listen(0, '127.0.0.1', resolve));
    const mbase = `http://127.0.0.1:${multiApp.server.address().port}`;
    const res = await fetch(`${mbase}/window/kepler/station/tgui.bundle.js`);
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('access-control-allow-origin'), '*');
  } finally {
    if (multiApp) { multiApp.server.closeAllConnections(); await new Promise(resolve => multiApp.server.close(resolve)); }
    await rm(keplerRoot, { recursive: true, force: true });
  }

  const { Scene, pictureAt } = await import(pathToFileURL(path.join(root, 'page', 'scene.js')).href);
  const scene = new Scene();
  const baseFrame = {
    reset: 1, delta: 1, flat: 1, region: [1, 1, 1, 1, 1], center: [1, 1], me: 1, playing: 0, see_invisible: 25,
    sprites: [
      { icon: 1, state: 'closed', width: 32, height: 32, dirs: { 2: [0] }, delays: [100], loop: 0, pixels: [new Uint8Array(4)] },
      { icon: 1, state: 'opening', width: 32, height: 32, dirs: { 2: [0, 1, 2] }, delays: [100, 100, 100], loop: 1, pixels: [new Uint8Array(4), new Uint8Array(4), new Uint8Array(4)] },
    ],
    appearances: [
      { icon: 1, icon_state: 'closed', dir: 2, layer: 3, plane: -1, overlays: [], underlays: [] },
      { icon: 1, icon_state: 'opening', dir: 2, layer: 3, plane: -1, overlays: [], underlays: [] },
    ],
    cells: [[1, 1, 0, 1, 1, 0, 0, 10, 0]],
    gone: [],
  };
  scene.apply(baseFrame, 0);
  // First open at t=100 -> plays frames 0..2 over 300ms
  scene.apply({ ...baseFrame, reset: 0, sprites: [], appearances: [], cells: [[1, 1, 0, 1, 2, 0, 0, 10, 0]] }, 100);
  const firstOpen = scene.list(100).find(i => i.thing?.id === 10);
  assert.equal(pictureAt(firstOpen.draw.sprite, 2, 100, firstOpen.since), 0);
  assert.equal(pictureAt(firstOpen.draw.sprite, 2, 500, firstOpen.since), 2);
  // Back to closed at t=600, then re-open at t=1000 -> MUST restart at frame 0, not stay stuck on frame 2
  scene.apply({ ...baseFrame, reset: 0, sprites: [], appearances: [], cells: [[1, 1, 0, 1, 1, 0, 0, 10, 0]] }, 600);
  scene.apply({ ...baseFrame, reset: 0, sprites: [], appearances: [], cells: [[1, 1, 0, 1, 2, 0, 0, 10, 0]] }, 1000);
  const secondOpen = scene.list(1000).find(i => i.thing?.id === 10);
  assert.equal(pictureAt(secondOpen.draw.sprite, 2, 1000, secondOpen.since), 0);
});

test('serves /api/modes with Civ13 defaults, companion modes_file entries, and join job validation', async () => {
  assert.deepEqual(playRequest({ op: 'join', job: 'Engineer' }), { op: 'join', job: 'Engineer' });
  const modesRoot = await mkdtemp(path.join(os.tmpdir(), 'civ13-modes-'));
  const modesFile = path.join(modesRoot, 'modes.json');
  let modesApp;
  try {
    const now = Date.now() / 1000;
    await writeFile(path.join(modesRoot, 'launcher-host-status.json'), JSON.stringify({
      schema: 1,
      sampled_at: now,
      status: { regions: { barracks: { state: 'awake', port: 1961, region_view: { players: 8 } } } },
    }));
    await writeFile(modesFile, JSON.stringify({
      modes: {
        tdm: {
          name: 'TDM Barracks',
          description: 'Team deathmatch staging barracks.',
          category: 'Matches',
          kind: 'live',
          group_root: modesRoot,
          slots: [],
          planners: false,
          join_url: 'byond://play.example.test:1961',
        },
        'pocket-stronghold': {
          name: 'Pocket Stronghold 13',
          description: 'Round-based fortress siege.',
          category: 'Stronghold',
          kind: 'external',
          group_root: modesRoot,
          join_url: 'byond://play.example.test:1981',
        },
      },
    }));
    modesApp = await createApp({
      port: 0,
      application_id: APP,
      public_key: PUBLIC,
      group_root: root,
      devtools: path.join(root, 'devtools'),
      servers: [SERVER],
      modes_file: modesFile,
    });
    await new Promise(resolve => modesApp.server.listen(0, '127.0.0.1', resolve));
    const mbase = `http://127.0.0.1:${modesApp.server.address().port}`;
    assert.equal((await fetch(`${mbase}/api/modes`)).status, 401);
    const res = await fetch(`${mbase}/api/modes`, { headers: signed() });
    assert.equal(res.status, 200);
    const body = await res.json();
    const byId = Object.fromEntries(body.modes.map(m => [m.id, m]));
    assert.equal(byId.civ13.primary, true);
    assert.equal(byId.civ13.category, 'Persistent');
    assert.equal(byId.tdm.kind, 'live');
    assert.equal(byId.tdm.status, 'awake');
    assert.equal(byId.tdm.players, 8);
    assert.equal(byId['pocket-stronghold'].kind, 'external');
    assert.equal(byId['pocket-stronghold'].join_url, 'byond://play.example.test:1981');
  } finally {
    if (modesApp) { modesApp.server.closeAllConnections(); await new Promise(resolve => modesApp.server.close(resolve)); }
    await rm(modesRoot, { recursive: true, force: true });
  }
});
