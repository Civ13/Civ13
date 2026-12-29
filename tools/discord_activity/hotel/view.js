// How the tiles of a room lie in the picture: it is seen from its south-west corner and from above.
import { EAST, NORTH, SOUTH, WEST } from './limbs.js';

export const TILE = 32, LEAN = Math.SQRT1_2, FLAT = 0.625; // how much shorter the ground looks from up here
export const DX = { 1: 0, 2: 0, 4: 1, 8: -1 }, DY = { 1: 1, 2: -1, 4: 0, 8: 0 };

/** Where a spot of the room is in the picture, height pixels off the ground. */
export const project = (x, y, height = 0) => [(x - y) * TILE * LEAN, (x + y) * TILE * LEAN * FLAT + height];
export const unproject = (sx, sy) => { const a = sx / TILE / LEAN, b = sy / TILE / LEAN / FLAT; return [(a + b) / 2, (b - a) / 2]; };
export const wayOf = (dx, dy) => (dx > 0 ? EAST : dx < 0 ? WEST : 0) | (dy > 0 ? NORTH : dy < 0 ? SOUTH : 0);
export const hex = color => [1, 3, 5].map(i => parseInt(color.slice(i, i + 2), 16));
