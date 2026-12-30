// Hotel Delphine's side of the service, against a pretend game. No BYOND, no Discord.
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign } from 'node:crypto';
import { EventEmitter } from 'node:events';
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { Hotel, hotelRequest } from '../../tools/discord_activity/hotel.mjs';
import { guestName } from '../../tools/discord_activity/guest_names.mjs';
import { checkConfig, createApp } from '../../tools/discord_activity/server.mjs';
import { GameError } from '../../tools/discord_activity/topic.mjs';

const root = fileURLToPath(new URL('../..', import.meta.url));
const icon = { width: 1, height: 1, states: [{ name: '', dirs: 1, frames: 1 }], sheet: { width: 1, height: 1 }, findState: name => name === '' ? icon.states[0] : null, frameIndex: (s, dir) => dir === 2 ? 0 : -1, frame: () => new Uint8Array([1, 2, 3, 255]) };

/** A game with one room, whose events are the list `events`. */
function pretend() {
  const asked = [], events = [], game = { asked, events, now: 100,
    lands: async () => [{ id: 'delphine', port: 1 }],
    async ask(port, action, args) {
      asked.push([action, args]);
      if (action === 'hotel_do') return { said: null };
      if (args.what === 'lists') return { rooms: [{ id: 'lobby', name: 'Lobby', guests: 0 }], dances: [], gestures: [], kinds: {} };
      if (args.what === 'look') { if (asked.filter(([, a]) => a.what === 'look').length < 3) throw new GameError('absent'); return { icon: 'AA==', hem: 0, wide: 0, held: { source: '', icon: 'AA==', state: '', x: 0, y: 0, holds: {} } }; }
      if (args.what === 'move') return { steps: {}, loop: 1 };
      const news = { room: 'lobby', number: events.length, now: game.now++ };
      if (!args.after || args.after > events.length) return { ...news, whole: { name: 'Lobby', things: [], guests: [] } };
      const fresh = events.slice(args.after);
      return fresh.length ? { ...news, events: fresh } : news; // the game leaves an empty list out
    } };
  const hotel = new Hotel(game, { load: async () => icon }, 'delphine', '/nowhere');
  const get = (user, path, res = new EventEmitter()) => hotel.answer(user, 'GET', new URL(`http://x/api/hotel/${path}`), null, res);
  const happen = (...event) => events.push([events.length + 1, ...event]);
  return { game, hotel, get, happen };
}

test('the game is asked only for what a guest can do, always as the player who asks', () => {
  assert.deepEqual(hotelRequest({ do: 'walk', x: 3, y: 4, player: 'somebody', more: 1 }, 'me'), { player: 'me', do: 'walk', x: 3, y: 4 });
  assert.deepEqual(hotelRequest({ do: 'walk', x: 3, y: 4, z: 2 }, 'me'), { player: 'me', do: 'walk', x: 3, y: 4, z: 2 });
  for (const body of [null, {}, { do: 'constructor' }, { do: 'walk', x: 'a' }, { do: 'walk', x: 1.5 }, { do: 'say', text: 'x'.repeat(201) }, { do: 'say', text: ['x'] }]) assert.equal(hotelRequest(body, 'me'), null);
});

test('a card game is noted at a table by its id, and the card game learns what guests are called', async () => {
  assert.deepEqual(hotelRequest({ do: 'cards_sit', thing: '5', game: 'e53ed906f417', names: ['x'] }, 'me'), { player: 'me', do: 'cards_sit', thing: '5', game: 'e53ed906f417' });
  const { game, hotel } = pretend(), plain = game.ask;
  game.ask = async (port, action, args) => (action === 'hotel_do' && args.do === 'enter' ? { me: '1', room: 'lobby', profile: { name: 'Zoë' } } : plain(port, action, args));
  await hotel.answer('323456789012345678', 'POST', new URL('http://x/api/hotel/do'), async () => ({ do: 'enter', name: 'zoë' }), new EventEmitter());
  assert.equal(guestName('323456789012345678'), 'Zoë');
  assert.equal(guestName('423456789012345678'), '');
});

test('the furniture of a hall comes as one picture with the names of what is on it', async () => {
  const names = [], hotel = new Hotel({ lands: async () => [] }, { load: async (root, { source }) => { names.push(source); return { ...icon, width: 112, height: 144, states: [{ name: 'decks' }, { name: 'wedge' }] }; } }, 'delphine', root);
  const get = () => hotel.answer('me', 'GET', new URL('http://x/api/hotel/hall'), null, new EventEmitter());
  const [[status, hall]] = await Promise.all([get(), get()]);
  assert.equal(status, 200);
  assert.deepEqual([hall.width, hall.height, hall.foot, hall.states], [112, 144, 40, ['decks', 'wedge']]);
  assert.equal(Buffer.from(hall.png, 'base64').subarray(1, 4).toString(), 'PNG');
  assert.deepEqual(names, ['icons/effects/hotel_hall.dmi']);
});

test('forty pages in a room cost the game no more than one', async () => {
  const { game, get, happen } = pretend();
  happen('in', { id: '1' });
  const pages = Array.from({ length: 40 }, (_, i) => `p${i}`);
  for (const [status, news] of await Promise.all(pages.map(user => get(user, 'room?id=lobby&got=0')))) { assert.equal(status, 200); assert.equal(news.whole.name, 'Lobby'); assert.equal(news.number, 1); }
  await new Promise(r => setTimeout(r, 150));
  game.asked.length = 0;
  const began = Date.now(), waiting = Promise.all(pages.map(user => get(user, 'room?id=lobby&got=1')));
  setTimeout(() => { happen('say', '1', 'Hello'); }, 200);
  for (const [, news] of await waiting) assert.deepEqual(news.events, [[2, 'say', '1', 'Hello']]);
  const reads = game.asked.filter(([, args]) => args.what === 'room').length, most = Math.ceil((Date.now() - began) / 90) + 2;
  assert.ok(reads <= most, `${reads} reads in ${Date.now() - began} ms`);
});

test('a page that is too far behind, or knows more than the game, gets the whole room again', async () => {
  const { get, happen } = pretend();
  happen('in', { id: '1' });
  await get('a', 'room?id=lobby&got=0');
  await new Promise(r => setTimeout(r, 150));
  assert.ok((await get('a', 'room?id=lobby&got=9'))[1].whole);
  assert.equal((await get('a', 'room?id=nowhere&got=0'))[0], 404);
});

test('new clothes are waited for, asked for once, and come with what is in the hand', async () => {
  const { game, get } = pretend();
  const [[, look], [, same]] = await Promise.all([get('a', 'look?id=4'), get('b', 'look?id=4')]);
  assert.equal(look, same);
  assert.equal(look.held.sprite.pictures.length, 1);
  assert.equal(look.icon, undefined);
  assert.equal(game.asked.filter(([, args]) => args.what === 'look').length, 3);
  assert.equal((await get('a', 'look?id=../x'))?.[0] === 200, false);
});

test('the hotel has its own address beside the game, with a way there and back, only where it is set up', async () => {
  const keys = generateKeyPairSync('ed25519');
  const pubHex = keys.publicKey.export({ type: 'spki', format: 'der' }).subarray(-32).toString('hex');
  const root = await mkdtemp(path.join(os.tmpdir(), 'civ13-hotel-')), raw = { port: 0, application_id: '1111111111111111111', public_key: pubHex, group_root: root, devtools: root, everyone: true };
  await mkdir(path.join(root, 'src'));
  await writeFile(path.join(root, 'package.json'), '{"type":"module"}');
  await writeFile(path.join(root, 'src', 'dmi.js'), 'export const decodeDmi = () => null;');
  await writeFile(path.join(root, 'src', 'ingame-render.js'), 'export {};');
  const auth = () => {
    const now = Math.floor(Date.now() / 1000);
    const who = Buffer.from(JSON.stringify({ application_id: '1111111111111111111', user_id: '222222222222222222', guild_id: null, created_at: now, expires_at: now + 3600 }));
    return { 'X-Signature-Ed25519': sign(null, who, keys.privateKey).toString('base64'), 'X-Signature-Timestamp': String(now), 'X-Discord-Proxy-Payload': who.toString('base64') };
  };
  const look = async (more, use) => {
    const { server } = await createApp({ ...raw, ...more });
    await new Promise(r => server.listen(0, '127.0.0.1', r));
    try { await use(async (at, headers = {}) => { const r = await fetch(`http://127.0.0.1:${server.address().port}${at}`, { headers }); return { status: r.status, text: await r.text() }; }); }
    finally { server.closeAllConnections(); server.close(); }
  };
  try {
    await look({ hotel: 'delphine' }, async get => {
      const game = await get('/'), hotel = await get('/hotel/');
      assert.doesNotMatch(game.text, /<a href="hotel\/">Hotel<\/a>/);
      assert.match(game.text, /id="tab-hub"/);
      assert.match(game.text, /id="tab-live"/);
      assert.match(hotel.text, /id="top-modes"/);
      assert.match(hotel.text, /<a href="\.\.\/">Back to Civ13<\/a>/);
      assert.match(hotel.text, /data-application="1111111111111111111"/);
      for (const [, name] of hotel.text.matchAll(/(?:src|href)="([\w.]+\.(?:js|css))"/g)) assert.equal((await get(`/hotel/${name}`)).status, 200);
      assert.notEqual((await get('/app.js')).text, (await get('/hotel/app.js')).text);
      assert.equal((await get('/api/hotel/start')).status, 401);
      const modesRes = await get('/api/modes', auth());
      assert.equal(modesRes.status, 200);
      const hotelMode = JSON.parse(modesRes.text).modes.find(m => m.id === 'hotel');
      assert.deepEqual(
        { id: hotelMode?.id, name: hotelMode?.name, kind: hotelMode?.kind, href: hotelMode?.href, category: hotelMode?.category },
        { id: 'hotel', name: 'Hotel Delphine', kind: 'page', href: '/hotel/', category: 'Social' },
      );
    });
    await look({ hotel: 'delphine', mtgpocket: { sidecar_url: 'http://127.0.0.1:9', sidecar_token: 'x' } }, async get => { // the card game's own addresses get through
      assert.equal((await get('/mtg/api/v1/matches')).status, 401);
      assert.equal((await get('/mtg/api/v1/matches', auth())).status, 502);
    });
    await look({}, async get => {
      assert.doesNotMatch((await get('/')).text, /<a href="hotel\/">Hotel<\/a>/);
      assert.equal((await get('/hotel/')).status, 404);
      const modesRes = await get('/api/modes', auth());
      assert.equal(modesRes.status, 200);
      assert.equal(JSON.parse(modesRes.text).modes.find(m => m.id === 'hotel'), undefined);
    });
  } finally { await rm(root, { recursive: true, force: true }); }
});

test('the config names the land the hotel is in, and none by default', () => {
  const raw = { application_id: '1111111111111111111', public_key: 'a'.repeat(64), group_root: '/x', devtools: '/y' };
  assert.equal(checkConfig(raw).hotel, null);
  assert.equal(checkConfig(raw).hotel_root, null);
  assert.equal(checkConfig({ ...raw, hotel: 'delphine' }).hotel, 'delphine');
  assert.equal(checkConfig({ ...raw, hotel: 'hotel', hotel_root: '/z' }).hotel_root, '/z');
  for (const hotel of ['../x', 5, '']) assert.throws(() => checkConfig({ ...raw, hotel }));
  for (const hotel_root of [5, '']) assert.throws(() => checkConfig({ ...raw, hotel_root }));
});

test('a separate hotel_root supplies the hotel world status, token and icons', async () => {
  const mainRoot = await mkdtemp(path.join(os.tmpdir(), 'civ13-hotel-main-'));
  const hotelRoot = await mkdtemp(path.join(os.tmpdir(), 'civ13-hotel-own-'));
  const keys = generateKeyPairSync('ed25519');
  const pubHex = keys.publicKey.export({ type: 'spki', format: 'der' }).subarray(-32).toString('hex');
  const seen = [], sockets = new Set();
  const topic = net.createServer(socket => {
    sockets.add(socket);
    socket.on('close', () => sockets.delete(socket));
    socket.on('data', data => {
      const query = data.subarray(9, data.length - 1).toString('latin1');
      seen.push(new URLSearchParams(query).get('token'));
      const text = Buffer.from(JSON.stringify({ ok: 1, result: { rooms: [{ id: 'lobby', name: 'Lobby', guests: 0 }], dances: [], gestures: [], kinds: {} } }));
      const out = Buffer.alloc(text.length + 6);
      out.writeUInt16BE(0x83, 0);
      out.writeUInt16BE(text.length + 2, 2);
      out[4] = 6;
      text.copy(out, 5);
      socket.write(out);
    });
  });
  await new Promise(r => topic.listen(0, '127.0.0.1', r));
  const hotelPort = topic.address().port;
  try {
    await mkdir(path.join(mainRoot, 'src'));
    await writeFile(path.join(mainRoot, 'package.json'), '{"type":"module"}');
    await writeFile(path.join(mainRoot, 'src', 'dmi.js'), 'export const decodeDmi = () => null;');
    await writeFile(path.join(mainRoot, 'src', 'ingame-render.js'), 'export {};');
    await writeFile(path.join(mainRoot, 'discordplay-token.txt'), 'm'.repeat(32));
    await writeFile(path.join(mainRoot, 'launcher-host-status.json'), JSON.stringify({ schema: 1, sampled_at: Date.now() / 1000, status: { regions: { gaia: { state: 'awake', port: 1 } } } }));
    await writeFile(path.join(hotelRoot, 'discordplay-token.txt'), 'h'.repeat(32));
    await writeFile(path.join(hotelRoot, 'launcher-host-status.json'), JSON.stringify({ schema: 1, sampled_at: Date.now() / 1000, status: { regions: { hotel: { state: 'awake', port: hotelPort } } } }));
    const { server } = await createApp({ port: 0, application_id: '1111111111111111111', public_key: pubHex, group_root: mainRoot, hotel: 'hotel', hotel_root: hotelRoot, devtools: mainRoot, everyone: true });
    await new Promise(r => server.listen(0, '127.0.0.1', r));
    try {
      const now = Math.floor(Date.now() / 1000);
      const who = Buffer.from(JSON.stringify({ application_id: '1111111111111111111', user_id: '222222222222222222', guild_id: null, created_at: now, expires_at: now + 3600 }));
      const headers = { 'X-Signature-Ed25519': sign(null, who, keys.privateKey).toString('base64'), 'X-Signature-Timestamp': String(now), 'X-Discord-Proxy-Payload': who.toString('base64') };
      const r = await fetch(`http://127.0.0.1:${server.address().port}/api/hotel/rooms`, { headers });
      assert.equal(r.status, 200);
      assert.deepEqual(await r.json(), { rooms: [{ id: 'lobby', name: 'Lobby', guests: 0 }] });
      assert.deepEqual(seen, ['h'.repeat(32)]);
    } finally {
      server.closeAllConnections();
      server.close();
    }
  } finally {
    for (const socket of sockets) socket.destroy();
    topic.close();
    await rm(mainRoot, { recursive: true, force: true });
    await rm(hotelRoot, { recursive: true, force: true });
  }
});

test('hotel client reports safe state over the launcher WebView2 bridge when embedded', async () => {
  const src = await readFile(new URL('../../tools/discord_activity/hotel/app.js', import.meta.url), 'utf8');
  assert.match(src, /window\.chrome\?\.webview/);
  assert.match(src, /launcher_hello/);
  assert.match(src, /gameId:\s*'hotel'/);
  assert.match(src, /gameName:\s*'Hotel Delphine'/);
});
