/**
 * Room set -> Civ13 house plan code (C13HOUSE/1, code/game/objects/house_plan.dm in Civ13).
 * Pure: a set from the room generator in, the code and what it took out.
 *
 * A house plan is the drawing a player builds from: walls, doors, windows, floors, roofing, stairs and
 * furniture on a 20 by 20 sheet. It must stand up as a building, which a film set need not: every roof
 * tile (the floor of the storey above) needs support in reach, so roof supports stand where src/pillars.js puts
 * them: as few as hold it, in mirrored rows, one over another, clear of doors, stairs and the ways through.
 * What a plan cannot hold is left out: lamps, rugs, shutters, pipes, drains and the yard.
 *
 * The roof rules here are the plan's own (`roof_fault_of`) for a house of one material on ground that
 * carries it. Civ13's design checks stay the authority; its tests read every plan it ships.
 */
import { placePillars, unheld } from './pillars.js';
import { generateRoomSet, RoomGenError } from './room-gen.js';
import { resolveRoomProfile } from './rooms.js';

export class HousePlanError extends Error {
  constructor(message) { super(message); this.name = 'HousePlanError'; }
}

export const HOUSE_PLAN_SIDE = 20;
const NAME_MAX = 40, SEEDS = 40, SOFT_STOREYS = 2;
const FURNITURE = resolveRoomProfile('civ13').furniture, USED = new Set(resolveRoomProfile('civ13').used);
/** Set furniture -> plan furniture. A sink becomes a barrel of water: a plan has no pipes. */
const KEYS = { table: 't', desk: 'e', chair: 'a', stool: 's', bed: 'd', dresser: 'w', crate: 'c', barrel: 'l', keg: 'l', shelf: 'f', rack: 'r', workbench: 'b', stove: 'v', forge: 'g', anvil: 'j', chest: 'n', chimney: 'y', sink: 'l' };
const LEFT_OUT = new Set(['lamp']);
const STEPS = [[0, -1], [0, 1], [1, 0], [-1, 0]];
const at = (x, y) => `${x},${y}`;
const parse = k => k.split(',').map(Number);

/** The storeys of a set's one house as plan tiles: sets of tiles by what stands on them. */
function read(set) {
  if (set?.houses?.length !== 1) throw new HousePlanError('A house plan holds one house');
  const house = set.houses[0], [x0, y0, x1, y1] = house.box;
  const width = x1 - x0 + 1, height = y1 - y0 + 1;
  if (width > HOUSE_PLAN_SIDE || height > HOUSE_PLAN_SIDE) throw new HousePlanError(`The house is ${width} by ${height} with its walls; a sheet is ${HOUSE_PLAN_SIDE} by ${HOUSE_PLAN_SIDE}`);
  // in the middle of the sheet
  const dx = Math.floor((HOUSE_PLAN_SIDE - width) / 2) + 1 - x0, dy = Math.floor((HOUSE_PLAN_SIDE - height) / 2) + 1 - y0;
  const move = ([x, y]) => [x + dx, y + dy], box = [...move([x0, y0]), ...move([x1, y1])];
  const wall = ([x, y]) => x === box[0] || x === box[2] || y === box[1] || y === box[3];
  const tiles = []; for (let y = box[1]; y <= box[3]; y++) for (let x = box[0]; x <= box[2]; x++) tiles.push([x, y]);
  if (house.links.some(l => l.kind !== 'stairs')) throw new HousePlanError('Only stairs join the storeys of a house plan');
  const storeys = house.levels.map((lv, n) => {
    const s = { pieces: new Map(), furniture: new Map(), solid: new Set(), used: [], open: new Set(), keep: new Set(), starts: [] };
    for (const c of tiles) if (wall(c)) s.pieces.set(at(...c), 'wall');
    for (const w of lv.windows) s.pieces.set(at(...move(w)), 'window');
    for (const d of lv.doors) {
      const door = move([d.x, d.y]); s.pieces.set(at(...door), 'door');
      for (const [sx, sy] of STEPS) { const c = [door[0] + sx, door[1] + sy]; if (tiles.some(t => t[0] === c[0] && t[1] === c[1]) && !wall(c)) { s.starts.push(c); s.keep.add(at(...c)); } }
    }
    for (const l of house.links) {
      if (l.lower === n) { s.pieces.set(at(...move(l.cell)), 'stairs'); s.open.add(at(...move(l.cell))); s.keep.add(at(...move(l.foot))); }
      if (l.lower + 1 === n) { const hole = at(...move(l.cell)); s.solid.add(hole); s.keep.add(hole); s.keep.add(at(...move(l.top))); s.starts.push(move(l.top)); }
    }
    for (const i of lv.items) {
      if (LEFT_OUT.has(i.kind)) continue;
      if (!KEYS[i.kind]) throw new HousePlanError(`A house plan has no ${i.kind}`);
      const k = at(...move([i.x, i.y]));
      s.furniture.set(k, KEYS[i.kind]);
      if (FURNITURE[i.kind].blocks || i.kind === 'sink') s.solid.add(k);
      if (USED.has(FURNITURE[i.kind].role) || i.kind === 'sink') s.used.push(k);
    }
    return s;
  });
  return { box, wall, tiles, storeys, pillars: house.pillars?.map(move) };
}

/** Whether every clear tile of a storey can be walked to and every piece in use stood beside. */
function walkable(h, s) {
  const blocked = k => s.solid.has(k) || s.pieces.get(k) === 'support';
  const inside = ([x, y]) => x > h.box[0] && x < h.box[2] && y > h.box[1] && y < h.box[3];
  const seen = new Set(), todo = s.starts.filter(c => !blocked(at(...c))); for (const c of todo) seen.add(at(...c));
  while (todo.length) {
    const [x, y] = todo.pop();
    for (const [dx, dy] of STEPS) { const c = [x + dx, y + dy], k = at(...c); if (inside(c) && !seen.has(k) && !blocked(k)) { seen.add(k); todo.push(c); } }
  }
  if (h.tiles.some(c => inside(c) && !blocked(at(...c)) && !seen.has(at(...c)))) return false;
  return s.used.every(k => { const [x, y] = parse(k); return STEPS.some(([dx, dy]) => seen.has(at(x + dx, y + dy))); });
}

/** Stands the house's pillars, the same on every storey: those the set names, or the best that clear all it holds. */
function support(h) {
  const [x0, y0, x1, y1] = h.box, width = x1 - x0 - 1, height = y1 - y0 - 1, storeys = h.storeys.length;
  const here = k => { const [x, y] = parse(k); return [x - x0, y - y0]; };
  const taken = h.storeys.flatMap(s => [...s.pieces].filter(([, kind]) => kind === 'stairs').map(([k]) => k).concat([...s.furniture.keys()], [...s.solid], [...s.keep]));
  const door = here([...h.storeys[0].pieces].find(([, kind]) => kind === 'door')?.[0] ?? at(x0, y0));
  const pillars = h.pillars?.map(([x, y]) => [x - x0, y - y0]) ?? placePillars({ width, height, storeys, door, keep: taken.map(here), holes: h.storeys.flatMap(s => [...s.open]).map(here) });
  if (!pillars) return false;
  const shut = new Set(taken.map(k => String(here(k))));
  if (pillars.some(c => shut.has(String(c)) || c[0] < 1 || c[1] < 1 || c[0] > width || c[1] > height) || unheld({ width, height, pillars, upper: storeys > 1 }).length) return false;
  for (const s of h.storeys) for (const [x, y] of pillars) s.pieces.set(at(x + x0, y + y0), 'support');
  return h.storeys.every(s => walkable(h, s));
}

const PIECES = { timber: { wall: 'T', window: 'N' }, stone: { wall: 'S', window: 'M' } };
const cleanName = name => name.replace(/[^A-Za-z0-9 '-]/g, '').trim().slice(0, NAME_MAX).replace(/ /g, '_') || 'house';

/**
 * The house plan code of a room set. material is timber or stone. Returns {code, storeys, tiles,
 * supports}, or throws HousePlanError when the set does not fit a sheet or no supports fit in it.
 */
export function housePlanFromSet(set, { material = 'timber', name = set?.houses?.[0]?.name ?? 'house' } = {}) {
  const parts = PIECES[material]; if (!parts) throw new HousePlanError('material: timber or stone');
  const h = read(set);
  if (!support(h)) throw new HousePlanError('No room for the roof supports this house needs');
  const letter = { ...parts, door: 'D', support: 'R', stairs: 'U' };
  // a third storey needs a foundation under what carries it
  const founded = material === 'stone' || h.storeys.length > SOFT_STOREYS;
  const runs = []; let tiles = 0, supports = 0;
  h.storeys.forEach((s, n) => {
    let last = null;
    for (const [x, y] of h.tiles) {
      const k = at(x, y), piece = s.pieces.get(k), hole = n && h.storeys[n - 1].open.has(k);
      if (piece === 'support') supports++;
      const floor = n ? '-' : founded && (material === 'stone' || (piece && piece !== 'stairs')) ? 's' : 'w';
      const keys = `${floor}${piece ? letter[piece] : '-'}${s.open.has(k) ? '-' : 'w'}${s.furniture.get(k) ?? ''}`;
      if (hole && keys === '---') { last = null; continue; }
      tiles++;
      if (last && last.y === y && last.x + last.n === x && last.keys === keys) last.n++;
      else runs.push(last = { s: n + 1, x, y, n: 1, keys });
    }
  });
  return { code: `C13HOUSE/1/${cleanName(name)}/${runs.map(r => [r.s, r.x, r.y, r.n, r.keys].join()).join(';')}/`, storeys: h.storeys.length, tiles, supports };
}

/** A house plan for a brief: the first layout the generator makes that also stands up as a building. */
export function generateHousePlan(brief, options = {}) {
  const seed = String(brief?.seed ?? 'room'); let last;
  for (let i = 0; i < SEEDS; i++) {
    const made = generateRoomSet({ ...brief, seed: i ? `${seed}+${i}` : seed });
    try { return { ...housePlanFromSet(made.set, options), seed: made.seed, set: made.set }; }
    catch (e) { if (!(e instanceof HousePlanError) || !/No room/.test(e.message)) throw e; last = e; }
  }
  throw new RoomGenError(`${last.message} (${SEEDS} layouts tried)`);
}
