// The page of Hotel Delphine moves limbs with its own copy of the game's arithmetic (limbs.js). This holds it against
// what the game answered (poses.json, written afresh by `python3 tests/hotel/world.py ... --poses`).
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { between, CROWN, EAST, FOOT, KNEE, moveAt, NORTH, SOUTH, WEST, work } from '../../tools/discord_activity/hotel/limbs.js';
import { turnedPicture, workTurned } from '../../tools/discord_activity/hotel/quarter.js';

const rows = JSON.parse(await readFile(new URL('./poses.json', import.meta.url), 'utf8'));

test('every piece of a body goes where the game puts it', () => {
  assert.ok(rows.length > 60);
  assert.equal(new Set(rows.map(row => row.facing)).size, 4);
  for (const { name, facing, hem, wide, pose, placed } of rows) {
    const got = work(pose, facing, { hem, wide: Boolean(wide) });
    assert.ok(Object.keys(placed).length >= (hem ? 14 : 12)); // the skirts only go anywhere under a hem
    for (const [piece, want] of Object.entries(placed)) {
      want.forEach((v, i) => assert.ok(Math.abs(got[piece][i] - v) < 0.02, `${name} facing ${facing}: ${piece} ${got[piece].map(n => n.toFixed(3))} is not ${want}`));
    }
  }
});

test('a movement goes from pose to pose, and round again only when it loops', () => {
  const steps = [[2, 'line', 0, { r_arm: 10 }], [2, 'line', 0, null], [4, 'line', 4, { l_arm: 20 }]], move = { steps: { [SOUTH]: steps }, loop: 1 };
  assert.deepEqual(moveAt(move, SOUTH, 1), { pose: { r_arm: 5 }, facing: SOUTH });
  assert.deepEqual(moveAt(move, SOUTH, 3), { pose: { r_arm: 10 }, facing: SOUTH }); // a step without a pose holds the last one
  assert.deepEqual(moveAt(move, SOUTH, 6), { pose: { r_arm: 5, l_arm: 10 }, facing: 4 });
  assert.deepEqual(moveAt(move, SOUTH, 9), { pose: { l_arm: 10, r_arm: 5 }, facing: 4 });
  assert.equal(moveAt({ ...move, loop: 0 }, SOUTH, 9), null);
  assert.deepEqual(between({ r_leg: 10, lean: 4 }, { lean: 8 }, 0.5, true), { r_leg: 10, lean: 6 }); // only the upper half
});

const at = (m, x, y) => [m[0] * x + m[1] * y + m[2], m[3] * x + m[4] * y + m[5]];

test('a body between two views stands upright at its own height and bends its limbs halfway', () => {
  const still = workTurned({}, SOUTH, {}, EAST), rest = work({}, SOUTH);
  for (const [piece, y] of [['head', CROWN], ['r_shin', FOOT], ['l_shin', KNEE]]) assert.ok(Math.abs(at(still[piece], 0, y)[1] - at(rest[piece], 0, y)[1]) < 0.6, piece);
  const right = workTurned({}, SOUTH, { r_thigh: 40, r_leg: 40, r_arm: 60 }, EAST), left = workTurned({}, SOUTH, { r_thigh: 40, r_leg: 40, r_arm: 60 }, WEST);
  const hand = m => at(m.r_fore, 0, -8)[0];
  assert.ok(Math.abs(hand(right) - hand(still)) > 3);
  assert.ok((hand(right) - hand(still)) * (hand(left) - hand(workTurned({}, SOUTH, {}, WEST))) < 0); // the other way round
});

const row = (...colours) => new Uint8Array(colours.flatMap(c => c ? [c, 0, 0, 255] : [0, 0, 0, 0])), none = row(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
const turned = (ahead, aside, front, side, piece) => { const picture = turnedPicture(ahead, aside, 12, 1, front, side, piece); return Array.from({ length: 12 }, (_, x) => picture[x * 4]).filter(Boolean); };

test('a turned limb has the colours of one picture only, as wide as the two together make it', () => {
  const ahead = row(0, 0, 0, 0, 1, 3, 3, 4, 0, 0, 0, 0), aside = row(0, 0, 0, 7, 7, 7, 7, 7, 7, 0, 0, 0);
  for (const [front, side] of [[SOUTH, EAST], [SOUTH, WEST], [NORTH, EAST], [NORTH, WEST]]) {
    const thigh = turned(ahead, aside, front, side, 'r_thigh');
    assert.ok(thigh.length === 5 || thigh.length === 6);
    assert.deepEqual([...new Set(thigh)], [1, 3, 4]); // light in the middle and dark at the edges once, not twice
  }
  assert.deepEqual([...new Set(turned(none, aside, SOUTH, EAST, 'r_thigh'))], [7]);
  assert.deepEqual(turned(none, none, SOUTH, EAST, 'r_thigh'), []);
});

test('the middle of a turned shirt and face goes to the side they are turned to', () => {
  const ahead = row(0, 1, 2, 2, 2, 2, 9, 2, 2, 2, 3, 0), aside = row(0, 5, 6, 6, 6, 6, 6, 6, 6, 6, 5, 0);
  const place = (front, side, piece) => { const seen = turned(ahead, aside, front, side, piece); return seen.indexOf(9) - (seen.length - 1) / 2; };
  for (const piece of ['torso', 'head']) {
    assert.ok(place(SOUTH, EAST, piece) >= 1.5 && place(SOUTH, WEST, piece) <= -1.5, piece);
    assert.ok(place(NORTH, WEST, piece) >= 1.5 && place(NORTH, EAST, piece) <= -1.5, piece); // from behind it is the other way round
  }
  assert.equal(turned(ahead, aside, SOUTH, EAST, 'torso').some(c => c === 5 || c === 6), false);
  const head = turned(ahead, aside, SOUTH, EAST, 'head');
  assert.ok(head.includes(6) && head.lastIndexOf(6) < head.indexOf(9)); // the hair beside the face, on the far side of where it looks
});
