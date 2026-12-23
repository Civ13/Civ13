// The tilted view: the ground seen at an angle, with walls raised and people and things standing up. The land says what
// stands and what walls are built of (code/modules/agent_control/agent_discord_tilt.dm); how it is laid on the screen
// follows the game's own tilted view (docs/tilted-view.md). No drawing here.
export const SQUASH = 0.625; // how deep a tile is on the screen, of its width
export const FOOT = 10; // what stands has its feet on the middle of its tile
export const WALL = 64, STUB = 8, DOOR = 42, WINDOW = 16, TOP = 12; // pixels a wall, one that is cut away, a door, the foot of a window and a table are tall
export const RAISED = 8.5; // the plane of what stands: over the ground and its light, under the overlay
const TILE = 32, TABLE = 1, STANDS = new Set([2, 3, 5, 7, 8, 11, 100]);

/** How a thing of a kind is drawn: 'up' on its feet, 'top' raised like a table, or null flat on the ground. */
export const way = kind => STANDS.has(kind) ? 'up' : kind === TABLE ? 'top' : null;

const tint = (hex, dark) => {
  const [r, g, b] = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255 * (1 - dark));
  return [r, 0, 0, 0, 0, g, 0, 0, 0, 0, b, 0, 0, 0, 0, 1, 0, 0, 0, 0];
};

/** Whether the wall on a tile is cut away: it is nearer than the character in row `mine`, and would hide ground they see. */
export const cutAway = (walls, floor, mine, x, y) => y < mine && !walls.has(`${x},${y + 1}`) && floor(x, y + 1);

/**
 * The faces of the wall on one tile: [{sprite, x, y, width, height, matrix, lit}], from the front left corner of the tile's
 * ground. `lit` is how far south of that corner the light on it falls. bricks: material -> sprite, blank: a white one.
 */
export function faces(walls, floor, mine, bricks, blank, [x, y, material, colour, opening, door]) {
  const cut = cutAway(walls, floor, mine, x, y), tall = cut ? STUB : WALL, sprite = bricks[material] ?? blank, out = [];
  const front = walls.get(`${x},${y - 1}`), hidden = front && !(cutAway(walls, floor, mine, x, y - 1) && !cut);
  const from = opening && door && !cut ? DOOR : 0; // over a door the wall goes on
  if (!hidden) for (let up = from; up < tall; up += sprite.height) {
    const height = Math.min(sprite.height, tall - up);
    out.push({ sprite, x: 0, y: up, width: TILE, height, matrix: tint(colour, 0.1), lit: 10 });
  }
  if (!(opening && door && cut)) out.push({ sprite: blank, x: 0, y: tall, width: TILE, height: TILE * SQUASH, matrix: tint(colour, 0.4), lit: -10 });
  return out;
}
