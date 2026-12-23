// The page of Hotel Delphine moves limbs with its own copy of the game's arithmetic (limbs.js). This holds it against
// what the game answered (poses.json, written afresh by `python3 tests/hotel/world.py ... --poses`).
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { between, moveAt, SOUTH, work } from '../../tools/discord_activity/hotel/limbs.js';

const rows = JSON.parse(await readFile(new URL('./poses.json', import.meta.url), 'utf8'));

test('every piece of a body goes where the game puts it', () => {
  assert.ok(rows.length > 60);
  assert.equal(new Set(rows.map(row => row.facing)).size, 4);
  for (const { name, facing, hem, wide, pose, placed } of rows) {
    const got = work(pose, facing, { hem, wide: Boolean(wide) });
    assert.ok(Object.keys(placed).length > 12);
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
