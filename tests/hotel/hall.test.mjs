// The page's own view of a hall with several storeys (hall.js), held against a small one: a stage to the north, a gallery
// all round one storey up, a flight of stairs at the west wall and a roof.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { Hall, STOREY } from '../../tools/discord_activity/hotel/hall.js';
import { EAST, NORTH, SOUTH } from '../../tools/discord_activity/hotel/limbs.js';
import { project } from '../../tools/discord_activity/hotel/view.js';

const PLAN = {
  width: 6, depth: 8, storeys: 3, flights: [[1, 4, 0, NORTH]], lights: 0,
  paint: { b: '#4A3A33', c: '#6A6A6E', d: '#3A3942', l: '#1E1E24', s: '#2F2F35', v: '#1E1E24' },
  rig: [['mover', 2, 5, 1, NORTH, '#7A5CFF', '#22A6C8'], ['mover', 5, 5, 1, SOUTH, '#C64B9A', '#4A62E0'], ['mover', 1, 6, 1, EAST, '#E0934A', '#C64B9A'], ['ball', 3.5, 4, 1], ['wash', 3, 5, 0, '#E0934A'], ['truss', 1, 5, 1, 6]],
  look: [
    ['########', '#dvvvvd#', '#dssssd#', '#dssssd#', '#dlllld#', '#dddddd#', '#dddddd#', '#dddddd#', '#dddddd#', '###++###'],
    ['########', '#bbbbbb#', '#bbbbbb#', '#b    b#', '#b    b#', '#b    b#', '#b    b#', '#bbbbbb#', '#bbbbbb#', '########'],
    ['~~~~~~~~', '~cccccc~', '~~~~~~~~', '        ', '        ', '        ', '        ', '        ', '        ', '        '],
  ],
};
const chair = { id: '1', kind: 'dining_chair', x: 5, y: 3, z: 0, dir: SOUTH }, table = { id: '2', kind: 'glass_table', x: 5, y: 1, z: 1, dir: SOUTH };
const hall = (calm = false) => { const made = new Hall(PLAN, calm); made.furnish([chair, table], thing => [[thing.x, thing.y]], () => [0, 0]); return made; };
const cell = { w: 8, h: 8, x: 0, y: 0, width: 8, height: 8 };
/** Something to draw on that only counts. */
const painter = () => { const p = { drawn: 0, camera: { x: 0, y: 200, scale: 1 }, canvas: { width: 1200, height: 900 }, white: cell, glow: cell, soft: cell, beam: cell, ball: cell, add() { return cell; }, piece() { p.drawn++; }, shade() { p.drawn++; } }; return new Proxy(p, { get: (o, key) => key in o ? o[key] : cell }); };
const show = { thing() {}, guest() {} };

test('people walk on floors and through doors, not on the edge of the stage, the stairs or what stands there', () => {
  const h = hall();
  for (const spot of [[3, 3, 0], [3, 0, 0], [3, 6, 0], [1, 5, 1], [3, 1, 1]]) assert.ok(h.free(...spot), String(spot));
  for (const spot of [[0, 3, 0], [3, 5, 0], [3, 8, 0], [1, 4, 0], [1, 4, 1], [5, 3, 0], [5, 1, 1], [3, 4, 1], [9, 9, 0], [3, 3, 5]]) assert.equal(h.free(...spot), false, String(spot));
});

test('a key leads up the stairs and down again, also from halfway', () => {
  const h = hall();
  assert.deepEqual(h.step({ x: 1, y: 3, z: 0 }, 0, 1), [1, 5, 1]);
  assert.deepEqual(h.step({ x: 1, y: 5, z: 1 }, 0, -1), [1, 3, 0]);
  assert.deepEqual(h.step({ x: 1, y: 4, z: 0.5 }, 0, 1), [1, 5, 1]);
  assert.deepEqual(h.step({ x: 1, y: 4, z: 0.5 }, 0, -1), [1, 3, 0]);
  assert.deepEqual(h.step({ x: 3, y: 3, z: 0 }, 0, -1), [3, 1, 0]);
  assert.equal(h.step({ x: 4, y: 3, z: 0 }, 1, 0), null);
  assert.deepEqual(h.step({ x: 4, y: 3, z: 0 }, 1, 1), [6, 5, 0]);
});

test('feet stay on the floor, on the stage and on every part of the stairs', () => {
  const h = hall();
  assert.equal(h.level(3, 3, 0), 0);
  assert.ok(h.level(3, 6, 0) > 5);
  assert.equal(h.level(1, 5, 1), STOREY);
  const up = [];
  for (const [from, to] of [[[1, 3, 0], [1, 4, 0.5]], [[1, 4, 0.5], [1, 5, 1]]]) for (let t = 0; t <= 1; t += 0.05) up.push(h.between(from, to, t));
  assert.equal(up[0], 0);
  assert.equal(up.at(-1), STOREY);
  up.forEach((v, i) => assert.ok(!i || (v >= up[i - 1] && v - up[i - 1] < STOREY / 8), 'no jump on the way up'));
});

test('from the floor of the hall the gallery across it shows, and from the gallery the floor below but never the roof', () => {
  const h = hall(), across = h.cell(3, 8), near = h.cell(3, 1);
  h.look({ x: 5, y: 2, z: 0 }, null);
  assert.equal(h.shows(near, 0), 1);
  assert.equal(h.shows(near, 1), 0);
  assert.equal(h.shows(across, 1), 1);
  h.look({ x: 3, y: 1, z: 1 }, null);
  for (const [c, z] of [[near, 0], [near, 1], [across, 1]]) assert.equal(h.shows(c, z), 1);
  assert.equal(h.shows(across, 2), 0);
});

test('a tap finds the floor, the stairs, a thing with the floor it stands on, and nothing in a wall', () => {
  const h = hall(), drawn = (thing, x, y, up) => { const [px, py] = project(thing.x, thing.y, up); return Math.abs(px - x) < 9 && y >= py - 4 && y < py + 24; };
  h.look({ x: 5, y: 2, z: 0 }, null);
  assert.deepEqual(h.hit(...project(3, 3, 0), [], drawn), { tile: [3, 3, 0] });
  assert.equal(h.hit(...project(1, 4, 10), [], drawn).flight.x, 1);
  const found = h.hit(...project(5, 3, 2), [], drawn);
  assert.equal(found.thing, chair);
  assert.deepEqual(found.tile, [5, 3, 0]);
  h.look({ x: 3, y: 1, z: 1 }, null);
  assert.deepEqual(h.hit(...project(2, 1, STOREY), [], drawn), { tile: [2, 1, 1] });
  assert.equal(h.hit(...project(5, 1, STOREY + 2), [], drawn).thing, table);
  assert.deepEqual(h.hit(...project(3, 9, STOREY + 30), [], drawn), { tile: [0, 0, 0] });
});

test('the lights are calm: no colour or lamp ever changes fast, not even when the light desk is used', () => {
  const h = hall(), p = painter(), was = [];
  h.look({ x: 5, y: 2, z: 0 }, null);
  h.draw(p, 0, null, [], show);
  assert.ok(p.drawn > 50);
  for (let clock = 1; clock < 900; clock++) { // a tenth of a second each
    if (clock % 200 === 0) h.lights = (h.lights + 1) % 4;
    h.draw(p, clock, 100, [], show);
    const now = [...h.lamps.flatMap(lamp => lamp.color.map(v => v / 255)), ...h.strip, ...h.shades.flat(), h.power, h.more];
    was.push(now);
    const before = was.at(-11); // a second ago
    if (before) now.forEach((v, i) => assert.ok(Math.abs(v - before[i]) < 0.6, `${i} went from ${before[i]} to ${v} in a second`));
    if (was.length > 1) now.forEach((v, i) => assert.ok(Math.abs(v - was.at(-2)[i]) < 0.09, `${i} jumped from ${was.at(-2)[i]} to ${v}`));
  }
  const turns = was[0].map((_, i) => { let way = 0, count = 0; for (let k = 1; k < was.length; k++) { const d = Math.sign(Math.round((was[k][i] - was[k - 1][i]) * 1e4)); if (d && way && d !== way) count++; if (d) way = d; } return count; });
  assert.ok(Math.max(...turns) <= 24, `up and down ${Math.max(...turns)} times in 90 seconds`);
});

test('with less motion asked for, the lamps stand still', () => {
  const h = hall(true), p = painter();
  h.look({ x: 5, y: 2, z: 0 }, null);
  h.draw(p, 0, null, [], show);
  const at = JSON.stringify(h.lamps);
  h.draw(p, 500, 100, [], show);
  assert.equal(JSON.stringify(h.lamps), at);
});
