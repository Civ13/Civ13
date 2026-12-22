/**
 * Where a house's roof pillars stand. Pure: the shell of a house in, pillar tiles out, before any furniture.
 *
 * The roof rules are Civ13's house plan rules (`roof_fault_of`): a wall holds the roof one tile away, a roof
 * support three, and the roof of an upper storey must be held from two sides. Within them, in this order:
 *
 * 1. The fewest pillars that can hold the roof. On one storey the least is ceil((w - 2) / 7) * ceil((h - 2) / 7):
 *    the walls hold the outer ring, and of the tiles left, ones seven apart can never share a pillar. With storeys
 *    above there is no such formula, so scripts/pillar-proof.py asks an exact solver: for the fewest any mirrored
 *    layout can have, proved at every size, and for layouts that do with fewer still (src/pillar-layouts.js).
 * 2. Rows, one pillar over another on every storey, mirrored about both middles of the room: a plain grid, or rows
 *    that take turns between two sets of places. A lopsided layout only where it saves a pillar.
 * 3. Out on the floor the walls do not hold: a pillar against a wall, or one tile off it, spends its reach on roof
 *    that is up already, so it stands there only where the count asks for it, or in a room too narrow to spare its middle. Then off
 *    the door's line.
 * 4. Even bays: the least squared distance from every tile to its nearest pillar.
 *
 * None stands in the way in, on the stairs or at their foot or head. Windows and furniture are placed round them.
 */
import { SPARSE } from './pillar-layouts.js';

export const SUPPORT_REACH = 3;
const LEAST_BAY = 3, MOST_LINES = 6, CRAMPED = 4;

/** The roof tiles that would not hold, for walls round `width` by `height` clear tiles and pillars on 1,1 to width,height. */
export function unheld({ width, height, pillars, upper }) {
  // what each tile has in reach: a bit for each of the eight ways a pillar lies, and one for a pillar beside it
  const BESIDE = 512, reached = new Uint16Array((width + 1) * (height + 1)), out = [];
  for (const [px, py] of pillars) for (let y = Math.max(2, py - SUPPORT_REACH); y <= Math.min(height - 1, py + SUPPORT_REACH); y++) for (let x = Math.max(2, px - SUPPORT_REACH); x <= Math.min(width - 1, px + SUPPORT_REACH); x++) {
    const dx = px - x, dy = py - y;
    reached[y * (width + 1) + x] |= Math.abs(dx) <= 1 && Math.abs(dy) <= 1 ? BESIDE : 1 << (Math.sign(dy) + 1) * 3 + Math.sign(dx) + 1;
  }
  for (let y = 2; y < height; y++) for (let x = 2; x < width; x++) {   // the walls hold the rest
    const by = reached[y * (width + 1) + x];
    if (!(by & BESIDE) && !(upper ? by & (by - 1) : by)) out.push([x, y]);
  }
  return out;
}

/** The fewest pillars that hold the roof of a house with one storey. */
export const fewestOnOneStorey = (width, height) => Math.ceil((width - 2) / (2 * SUPPORT_REACH + 1)) * Math.ceil((height - 2) / (2 * SUPPORT_REACH + 1));

/** The ways to set lines across `size` tiles, places 1..size, `least` apart, mirrored about the middle; one line may stand anywhere across a cramped room. */
function lines(size, least = LEAST_BAY) {
  const found = [], slack = size % 2 ? 0 : 1;   // an even number of tiles has no middle one
  const mirrored = set => set.every((p, i) => Math.abs(p + set[set.length - 1 - i] - size - 1) <= (2 * i === set.length - 1 ? slack : 0));
  const grow = (set, from) => {
    if (set.length && (mirrored(set) || (size <= CRAMPED && set.length === 1))) found.push(set);
    if (set.length < MOST_LINES) for (let p = from; p <= size; p++) grow([...set, p], p + least);
  };
  grow([], 1);
  return found;
}

/** Every arrangement in rows, by how many pillars it takes: plain grids, and rows that take turns between two sets of places. */
function arrangements(width, height, upper) {
  const byCount = [], add = (count, a) => (byCount[count] ??= []).push(a);
  // a tile is held only from a line within reach, whichever way the lines run
  const reach = (size, ...sets) => { for (let p = 2; p < size; p++) if (!sets.some(set => set.some(q => Math.abs(p - q) <= SUPPORT_REACH))) return false; return true; };
  const across = lines(width), down = lines(height);
  for (const c of across) if (reach(width, c)) for (const r of down) if (reach(height, r)) add(c.length * r.length, { turns: 0, tiles: () => r.flatMap(y => c.map(x => [x, y])) });
  // only a storey held from two sides gains by it
  if (upper) for (const flip of [false, true]) {
    const places = flip ? down : across, [size, length] = flip ? [height, width] : [width, height];
    for (const r of lines(length, 2)) if (r.length % 2 && r.length > 1 && reach(length, r)) for (const a of places) for (const b of places) {
      if (a === b || !reach(size, a, b)) continue;
      const half = (r.length + 1) / 2;
      add(half * a.length + (half - 1) * b.length, { turns: 1, tiles: () => r.flatMap((y, i) => (i % 2 ? b : a).map(x => flip ? [y, x] : [x, y])) });
    }
  }
  // the solver's layouts that do with fewer, turned and mirrored every way that fits the room
  if (upper) for (const [name, flip] of [[`${width},${height}`, false], [`${height},${width}`, true]]) if (SPARSE[name] && !(flip && width === height)) {
    for (const turn of width === height ? [false, true] : [flip]) for (const east of [false, true]) for (const south of [false, true]) {
      add(SPARSE[name].length, { turns: 2, tiles: () => SPARSE[name].map(([a, b]) => turn ? [b, a] : [a, b]).map(([x, y]) => [east ? width + 1 - x : x, south ? height + 1 - y : y]) });
    }
  }
  return byCount;
}

// what holds in a room of each size, worked out once: arrangements by count, each count tested when first asked for
const SHAPES = new Map();
function holding(width, height, upper, count) {
  const name = `${width},${height},${upper}`;
  if (!SHAPES.has(name)) SHAPES.set(name, { byCount: arrangements(width, height, upper), held: [] });
  const { byCount, held } = SHAPES.get(name);
  if (count >= byCount.length) return null;
  return held[count] ??= (byCount[count] ?? []).map(a => ({ ...a, pillars: a.tiles() })).filter(({ pillars }) => !unheld({ width, height, pillars, upper }).length);
}

/** Whether every tile a storey leaves clear can be walked to from every other. */
function joined(width, height, blocked) {
  const seen = new Set(blocked.map(String)), clear = width * height - seen.size; let start = null;
  for (let y = 1; y <= height && !start; y++) for (let x = 1; x <= width && !start; x++) if (!seen.has(`${x},${y}`)) start = [x, y];
  const todo = [start]; let reached = 1; seen.add(String(start));
  while (todo.length) {
    const [x, y] = todo.pop();
    for (const c of [[x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]]) if (c[0] >= 1 && c[1] >= 1 && c[0] <= width && c[1] <= height && !seen.has(String(c))) { seen.add(String(c)); reached++; todo.push(c); }
  }
  return reached === clear;
}

/**
 * The pillars of a house `width` by `height` inside with `storeys` storeys, as tiles 1,1 to width,height: [] when the
 * walls hold it all, null when no arrangement does. `door` is the door's tile in the wall ring (0 or width + 1, and
 * so on), `keep` the tiles no pillar may take on any storey, `clear` tiles better left open round them, `holes`
 * the stair openings in the floors, each of which nobody can cross. The same tiles serve every storey.
 */
export function placePillars({ width, height, storeys = 1, door, keep = [], clear = [], holes = [] }) {
  const upper = storeys > 1, least = fewestOnOneStorey(width, height);
  if (!least) return [];
  const shut = new Set(keep.map(String)), crowd = new Set(clear.map(String)), sideways = door[0] === 0 || door[0] === width + 1;
  const byWall = (p, size) => Math.min(p, size + 1 - p) <= 2;   // where the walls hold the roof, and the tile beside
  for (let count = least, group; (group = holding(width, height, upper, count)); count++) {
    const standing = group.filter(({ pillars }) => !pillars.some(c => shut.has(String(c))) && [null, ...holes].every(hole => joined(width, height, hole ? [...pillars, hole] : pillars))).map(({ turns, pillars }) => {
      const number = test => pillars.filter(test).length;
      let bays = 0; for (let y = 1; y <= height; y++) for (let x = 1; x <= width; x++) bays += Math.min(...pillars.map(([px, py]) => (px - x) ** 2 + (py - y) ** 2));
      return { pillars, rank: [number(([x]) => byWall(x, width)) + number(([, y]) => byWall(y, height)), turns, number(([x, y]) => (width <= CRAMPED && x > 1 && x < width) || (height <= CRAMPED && y > 1 && y < height)), number(c => crowd.has(String(c))),
        number(([x, y]) => sideways ? y === door[1] : x === door[0]), bays, -Math.min(...pillars.map(([x, y]) => Math.abs(x - door[0]) + Math.abs(y - door[1])))] };
    });
    if (standing.length) return standing.sort((a, b) => { const i = a.rank.findIndex((v, n) => v !== b.rank[n]); return i < 0 ? 0 : a.rank[i] - b.rank[i]; })[0].pillars.map(c => [...c]);
  }
  return null;
}
