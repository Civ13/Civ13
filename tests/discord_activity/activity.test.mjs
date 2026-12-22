// The Discord Activity's service against a pretend world on 127.0.0.1. No BYOND, no Discord,
// no byond-devtools: its two files are stand-ins here.
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign } from 'node:crypto';
import { mkdir, mkdtemp, rm, symlink, writeFile } from 'node:fs/promises';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { after, before, beforeEach, test } from 'node:test';
import { checkConfig, createApp } from '../../tools/discord_activity/server.mjs';
import { forApp, pageForApp, planRequest } from '../../tools/discord_activity/planners.mjs';
import { iconPath, spriteOf } from '../../tools/discord_activity/sprites.mjs';
import { decodeTopic, encodeTopic, Game } from '../../tools/discord_activity/topic.mjs';

const APP = '1111111111111111111', SERVER = '3333333333333333333', ADA = '2222222222222222222', TOM = '2222222222222222223';
const TOKEN = 'a'.repeat(48);
const keys = generateKeyPairSync('ed25519'), other = generateKeyPairSync('ed25519');
const PUBLIC = keys.publicKey.export({ format: 'der', type: 'spki' }).subarray(-32).toString('hex');
let root, world, app, base, asked, answer;

/** The headers Discord's proxy adds. */
function signed(change = {}, key = keys.privateKey) {
  const now = Math.floor(Date.now() / 1000), who = { application_id: APP, user_id: ADA, guild_id: SERVER, created_at: now, expires_at: now + 3600, ...change };
  const bytes = Buffer.from(JSON.stringify(who));
  return { 'X-Signature-Ed25519': sign(null, bytes, key).toString('base64'), 'X-Signature-Timestamp': String(who.created_at), 'X-Discord-Proxy-Payload': bytes.toString('base64') };
}
const reply = body => { const text = Buffer.from(JSON.stringify(body)), out = Buffer.alloc(text.length + 6); out.writeUInt16BE(0x83, 0); out.writeUInt16BE(text.length + 2, 2); out[4] = 6; text.copy(out, 5); return out; };
const status = regions => writeFile(path.join(root, 'launcher-host-status.json'), JSON.stringify({ schema: 1, sampled_at: Date.now() / 1000, status: { regions } }));
const open = async (headers = signed(), body = { slot: 1 }) => { const r = await fetch(base + '/api/watch', { method: 'POST', headers, body: JSON.stringify(body) }); return { status: r.status, ...await r.json() }; };
const frame = async (view, number = 0, headers = signed()) => { const r = await fetch(`${base}/api/frame?view=${view}&after=${number}`, { headers }); return { status: r.status, ...await r.json() }; };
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
  world = net.createServer(socket => socket.once('data', data => {
    const query = new URLSearchParams(data.subarray(10, -1).toString('latin1')), args = JSON.parse(query.get('args'));
    asked.push({ agent: query.get('agent'), token: query.get('token'), action: query.get('action'), args });
    socket.write(reply(answer(args)));
  }));
  await new Promise(r => world.listen(0, '127.0.0.1', r));
  app = await createApp({ port: 0, application_id: APP, public_key: PUBLIC, group_root: root, devtools: path.join(root, 'devtools'), servers: [SERVER] });
  await new Promise(r => app.server.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${app.server.address().port}`;
});
beforeEach(async () => { asked = []; answer = () => whole(scene()); app.viewers.clear(); await status({ gaia: { state: 'awake', port: world.address().port }, sleepy: { state: 'asleep', port: 1 } }); });
after(async () => { app.server.closeAllConnections(); app.server.close(); world.close(); await rm(root, { recursive: true, force: true }); });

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
  assert.deepEqual(got.sprites, [{ icon: 1, state: 'x', width: 1, height: 1, dirs: { 2: 0 }, pictures: ['AQID/w=='] }]);
  assert.deepEqual(asked.map(a => [a.agent, a.action, a.args]), [
    ['discordplay', 'discord_watch', { discord: ADA, slot: 1 }],
    ['discordplay', 'discord_watch', { discord: ADA, watch: 7, frame: 1, part: 2 }]]);
  assert.ok(!JSON.stringify(got).includes(TOKEN));
});

test('an answer that never arrived is sent again, and the next one only holds what is new', async () => {
  const { view } = await open();
  const first = await frame(view);
  assert.deepEqual(await frame(view, 0), first);
  answer = () => whole(scene({ reset: 0, icons: [], appearances: [{ icon: 1, icon_state: 'x' }] }));
  const next = await frame(view, first.number);
  assert.equal(next.number, first.number + 1);
  assert.deepEqual(next.sprites, []);
});

test('the reasons there is nothing to see are told apart, in plain words', async () => {
  const { view } = await open(signed(), {});
  answer = () => ({ ok: 0, error: 'absent', detail: 'x' });
  assert.match((await frame(view)).message, /None of your characters/);
  answer = () => ({ ok: 0, error: 'not_found', detail: 'x' });
  assert.match((await frame(view)).message, /Verify Discord/);
  await status({});
  assert.equal((await frame(view)).waiting, 'absent');
  assert.match((await frame((await open()).view)).message, /That character isn't in the open/);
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

const plan = async (body, headers = signed()) => { const r = await fetch(base + '/api/plan', { method: 'POST', headers, body: JSON.stringify(body) }); return { status: r.status, ...await r.json() }; };
const planned = body => ({ ok: 1, result: { answer: '1', part: 1, parts: 1, text: JSON.stringify(body) } });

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
    ['discord_plan', { op: 'check', kind: 'CAR', code: 'C13CAR/1/a', name: 'a' }],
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
  assert.deepEqual(page.match(/<script[^>]*>/gi), ['<script src="/plan-page.js">', '<script type="text/planner">', '<script type="text/planner">']);
});
