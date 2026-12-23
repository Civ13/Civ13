// Hotel Delphine's side of the service, against a pretend game. No BYOND, no Discord.
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { mkdir, mkdtemp, rm, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { Hotel, hotelRequest } from '../../tools/discord_activity/hotel.mjs';
import { checkConfig, createApp } from '../../tools/discord_activity/server.mjs';
import { GameError } from '../../tools/discord_activity/topic.mjs';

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
  for (const body of [null, {}, { do: 'constructor' }, { do: 'walk', x: 'a' }, { do: 'walk', x: 1.5 }, { do: 'say', text: 'x'.repeat(201) }, { do: 'say', text: ['x'] }]) assert.equal(hotelRequest(body, 'me'), null);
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
  const root = await mkdtemp(path.join(os.tmpdir(), 'civ13-hotel-')), raw = { port: 0, application_id: '1111111111111111111', public_key: 'a'.repeat(64), group_root: root, devtools: root };
  await mkdir(path.join(root, 'src'));
  await writeFile(path.join(root, 'package.json'), '{"type":"module"}');
  await writeFile(path.join(root, 'src', 'dmi.js'), 'export const decodeDmi = () => null;');
  await writeFile(path.join(root, 'src', 'ingame-render.js'), 'export {};');
  const look = async (more, use) => {
    const { server } = await createApp({ ...raw, ...more });
    await new Promise(r => server.listen(0, '127.0.0.1', r));
    try { await use(async at => { const r = await fetch(`http://127.0.0.1:${server.address().port}${at}`); return { status: r.status, text: await r.text() }; }); }
    finally { server.closeAllConnections(); server.close(); }
  };
  try {
    await look({ hotel: 'delphine' }, async get => {
      const game = await get('/'), hotel = await get('/hotel/');
      assert.match(game.text, /<a href="hotel\/">Hotel<\/a>/);
      assert.match(game.text, /id="tab-live"/);
      assert.match(hotel.text, /<a href="\.\.\/">Back to Civ13<\/a>/);
      assert.match(hotel.text, /data-application="1111111111111111111"/);
      for (const [, name] of hotel.text.matchAll(/(?:src|href)="([\w.]+\.(?:js|css))"/g)) assert.equal((await get(`/hotel/${name}`)).status, 200);
      assert.notEqual((await get('/app.js')).text, (await get('/hotel/app.js')).text);
      assert.equal((await get('/api/hotel/start')).status, 401);
    });
    await look({}, async get => {
      assert.doesNotMatch((await get('/')).text, /hotel/i);
      assert.equal((await get('/hotel/')).status, 404);
    });
  } finally { await rm(root, { recursive: true, force: true }); }
});

test('the config names the land the hotel is in, and none by default', () => {
  const raw = { application_id: '1111111111111111111', public_key: 'a'.repeat(64), group_root: '/x', devtools: '/y' };
  assert.equal(checkConfig(raw).hotel, null);
  assert.equal(checkConfig({ ...raw, hotel: 'delphine' }).hotel, 'delphine');
  for (const hotel of ['../x', 5, '']) assert.throws(() => checkConfig({ ...raw, hotel }));
});
