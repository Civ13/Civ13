/**
 * Room generator: a furnished, checked set from a short brief. Pure: brief in, set out.
 *
 * A brief is {name?, width, height, storeys: [purpose, ...], door?: 'S'|'N'|'E'|'W', seed?, upgrades?}:
 * the inside floor size (3-18 by 3-18), one purpose per storey (bottom first, at most 4), the wall the
 * front door is in. The generator lays a room out in groups (tables with their seats, racks in aisles or
 * benches in rows down the middle; runs of storage, beds or kitchen along the walls; a rug), cuts windows
 * into the walls without the door, carries stairs up through the storeys and chimneys up from the
 * hearths, plumbs a kitchen or inn on the ground with a sink, pipe, drain and cesspit, and lays a yard
 * round the house (path from the door, kept verge, wild growth on the open grass).
 *
 * The pillars that hold the roof come before any furniture (src/pillars.js, in the house's `pillars`): the same tiles
 * on every storey, with the door set to suit them and windows and furniture laid out round them.
 *
 * Every candidate is checked with `checkRoomSet`; it tries other arrangements from the seed until one
 * passes, and throws RoomGenError with the last breaks when none does. The output is an ordinary
 * room set (src/rooms.js), so it can be checked, drawn or turned into a game's own plan format.
 * Nothing here is electric: lights are windows (and lamps on tables where a room has no window).
 */
import { placePillars } from './pillars.js';
import { checkRoomSet, resolveRoomProfile } from './rooms.js';

export class RoomGenError extends Error {
  constructor(message, problems = []) { super(message); this.name = 'RoomGenError'; this.problems = problems; }
}

// What a room of each purpose holds. `wall` pieces stand against a wall, one `centre` piece in the open
// with `seats` round it, `fill` lines the remaining wall: that is all a small room gets, piece by piece.
// A larger one is laid out in groups first: `runs` stand side by side along the walls (a bench gets a
// stool in front), and `group` repeats in rows down the middle, each a grid of rows ('T' the centre piece,
// 's' a seat, 'r' a rack, 'W' a workbench, 'c' a crate, '.' clear floor) with `gap` tiles between them.
// `limit` is the most of a kind the room takes, a number or as many as it has of another kind;
// `more` is what goes in once every kind is at its limit.
const FIT = {
  kitchen: { wall: ['stove', 'shelf', 'barrel'], centre: 'table', seats: 'stool', fill: ['barrel', 'shelf', 'crate'],
    runs: [['shelf', 'stove', 'shelf', 'barrel'], ['crate', 'barrel', 'barrel'], ['shelf', 'shelf', 'crate']], group: ['sTTs'], gap: [1, 2], most: 3 },
  living: { wall: ['shelf', 'dresser'], centre: 'table', seats: 'chair', fill: ['shelf', 'dresser'], soft: true,
    runs: [['shelf', 'shelf', 'shelf', 'dresser'], ['dresser', 'chair', 'dresser'], ['shelf', 'chair', 'shelf']], group: ['.s.', 'sTs', '.s.'], gap: [2, 1], most: 4 },
  bedroom: { wall: ['bed', 'dresser', 'bed'], fill: ['chest', 'shelf', 'dresser', 'stool'], limit: { dresser: 'bed', chest: 'bed', stool: 1, shelf: 3 }, more: 'bed', soft: true,
    runs: [['bed', 'dresser', 'bed', 'dresser', 'bed'], ['shelf', 'chest', 'shelf'], ['bed', 'dresser', 'bed']], centre: 'desk', seats: 'chair', bare: true, group: ['sT'], gap: [3, 2], most: 1 },
  workshop: { wall: ['workbench', 'shelf', 'workbench', 'crate'], seats: 'stool', fill: ['crate', 'barrel', 'rack', 'shelf'],
    runs: [['workbench', 'crate', 'workbench'], ['rack', 'rack', 'rack', 'barrel'], ['shelf', 'shelf', 'crate', 'crate']], group: ['WcW', 's.s'], gap: [1, 1], most: 6 },
  smithy: { wall: ['forge', 'crate', 'workbench'], centre: 'anvil', fill: ['crate', 'barrel', 'rack', 'shelf'],
    runs: [['crate', 'forge', 'barrel', 'crate'], ['rack', 'rack', 'shelf', 'crate'], ['workbench', 'shelf', 'workbench']], group: ['T'], gap: [3, 3], most: 0 },
  store: { wall: ['rack', 'rack', 'crate'], centre: 'table', fill: ['crate', 'barrel', 'rack'],
    runs: [['rack', 'rack', 'rack', 'rack'], ['crate', 'crate', 'barrel', 'barrel'], ['rack', 'rack', 'crate']], group: ['rrr'], gap: [1, 2], most: 12 },
  inn: { wall: ['stove', 'keg', 'shelf'], centre: 'table', seats: 'stool', fill: ['keg', 'barrel', 'shelf'], soft: true, tables: 2,
    runs: [['keg', 'keg', 'shelf', 'keg'], ['shelf', 'stove', 'barrel'], ['barrel', 'barrel', 'keg']], group: ['sTs'], gap: [1, 1], most: 12 },
  hall: { wall: ['shelf'], centre: 'table', seats: 'chair', fill: ['shelf', 'crate'], tables: 2,
    runs: [['shelf', 'shelf', 'shelf'], ['chair', 'chair', 'chair'], ['chair', 'chair', 'chair']], group: ['sss', 'TTT', 'sss'], gap: [1, 1], most: 8 },
};
export const ROOM_GEN_PURPOSES = Object.freeze(Object.keys(FIT));
const SIDES = { N: [0, -1], S: [0, 1], E: [1, 0], W: [-1, 0] };
const NEAR = [-1, 0, 1].flatMap(dx => [-1, 0, 1].map(dy => [dx, dy]));
const MARGIN = 3, TRIES = 200;
const PROFILE = resolveRoomProfile('civ13'), FURNITURE = PROFILE.furniture, USED = new Set(PROFILE.used);

function rng(seed) {   // mulberry32 over a string seed: the same brief always gives the same set
  let h = 1779033703;
  for (const ch of String(seed)) h = Math.imul(h ^ ch.charCodeAt(0), 3432918353), h = (h << 13) | (h >>> 19);
  return () => { h += 0x6D2B79F5; let t = h; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
const shuffle = (list, r) => { const a = [...list]; for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
const key = (x, y) => `${x},${y}`;

/** Checks a brief and fills in its defaults. */
export function validateBrief(brief) {
  if (!brief || typeof brief !== 'object') throw new RoomGenError('A brief is {width, height, storeys: [purpose, ...]}');
  for (const k of Object.keys(brief)) if (!['name', 'width', 'height', 'storeys', 'door', 'seed', 'upgrades'].includes(k)) throw new RoomGenError(`Unknown brief key ${k}`);
  const { width, height } = brief;
  if (!Number.isSafeInteger(width) || !Number.isSafeInteger(height) || width < 3 || height < 3 || width > 18 || height > 18) throw new RoomGenError('width and height are the inside floor size, 3 to 18 tiles');
  const storeys = brief.storeys ?? ['workshop'];
  if (!Array.isArray(storeys) || !storeys.length || storeys.length > 4) throw new RoomGenError('storeys: 1 to 4 purposes, bottom first');
  for (const p of storeys) if (!Object.hasOwn(FIT, p)) throw new RoomGenError(`Unknown purpose ${JSON.stringify(p)} (known: ${ROOM_GEN_PURPOSES.join(', ')})`);
  if (storeys.length > 1 && (width < 4 || height < 4)) throw new RoomGenError('A house with stairs needs at least 4 by 4 inside');
  const door = brief.door ?? 'S';
  if (!Object.hasOwn(SIDES, door)) throw new RoomGenError('door: N, S, E or W');
  const name = brief.name ?? `the ${storeys[0]}`;
  if (typeof name !== 'string' || !name || name.length > 60) throw new RoomGenError('name: 1 to 60 characters');
  return { name, width, height, storeys: [...storeys], door, seed: String(brief.seed ?? 'room'), upgrades: brief.upgrades !== false };
}

function attempt(b, r, frames) {
  const x0 = MARGIN, y0 = MARGIN, x1 = x0 + b.width + 1, y1 = y0 + b.height + 1;
  const W = x1 + MARGIN + 1, H = y1 + MARGIN + 1;
  const inside = [], ringSet = new Set();
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) (x === x0 || x === x1 || y === y0 || y === y1 ? ringSet.add(key(x, y)) : inside.push([x, y]));
  const corner = (x, y) => (x === x0 || x === x1) && (y === y0 || y === y1);
  const wallOf = ([x, y]) => x === x0 ? 'W' : x === x1 ? 'E' : y === y0 ? 'N' : 'S';
  // stairs: along the wall opposite the door on even storeys and beside it on odd ones, climbing along it
  const links = [];
  const stairRow = n => {
    const away = (n % 2 === 0) === (b.door === 'S' || b.door === 'E');
    if (b.door === 'S' || b.door === 'N') { const y = away ? y0 + 1 : y1 - 1; return { cell: [x0 + 2, y], foot: [x0 + 1, y], top: [x0 + 3, y] }; }
    const x = away ? x0 + 1 : x1 - 1; return { cell: [x, y0 + 2], foot: [x, y0 + 1], top: [x, y0 + 3] };
  };
  for (let n = 0; n + 1 < b.storeys.length; n++) links.push({ kind: 'stairs', lower: n, ...stairRow(n) });
  // a small room can't spare more than the tiles themselves; a larger one leaves room round them
  const small = Math.min(b.width, b.height) < 6;
  // the front door: the middle of its wall, give or take one, whichever the fewest pillars leave clearest
  const [ox, oy] = SIDES[b.door], [low, high] = oy ? [x0, x1] : [y0, y1];
  const swing = high - low < 4 ? [0] : r() < 0.5 ? [0, 1, -1] : r() < 0.5 ? [-1, 0, 1] : [1, 0, -1];
  const frame = swing.map(by => {
    if (!frames.has(by)) {
      const along = Math.floor((low + high) / 2) + by, door = { S: [along, y1], N: [along, y0], E: [x1, along], W: [x0, along] }[b.door], doorIn = [door[0] - ox, door[1] - oy];
      const here = ([x, y]) => [x - x0, y - y0], round = ([x, y], out) => out.map(([dx, dy]) => [x + dx, y + dy]);
      const keep = [doorIn, ...links.flatMap(ln => [ln.cell, ln.foot, ln.top])], clear = small ? [] : [...round(doorIn, NEAR), ...links.flatMap(ln => [ln.foot, ln.top].flatMap(c => round(c, Object.values(SIDES))))];
      const pillars = placePillars({ width: b.width, height: b.height, storeys: b.storeys.length, door: here(door), keep: keep.map(here), clear: clear.map(here), holes: links.map(ln => here(ln.cell)) })?.map(([x, y]) => [x + x0, y + y0]);
      const ahead = pillars?.filter(([x, y]) => Math.abs(x - doorIn[0]) <= 2 && Math.abs(y - doorIn[1]) <= 2 && (oy ? x === doorIn[0] : y === doorIn[1])).length;
      frames.set(by, pillars && { door, doorIn, pillars, cost: pillars.length * 4 + ahead });
    }
    return frames.get(by);
  }).filter(Boolean).sort((p, q) => p.cost - q.cost)[0];
  if (!frame) return null;
  const { door, doorIn, pillars } = frame, doorOut = [door[0] + ox, door[1] + oy], pillarSet = new Set(pillars.map(c => key(...c)));
  const path = []; for (let p = doorOut; p[0] >= 0 && p[1] >= 0 && p[0] < W && p[1] < H; p = [p[0] + ox, p[1] + oy]) path.push(p);
  const levels = b.storeys.map((purpose, n) => ({ purpose, items: [], doors: [], windows: [], holes: [], ledges: [], rows: [], pairs: [], shutters: [], carpets: [], paintings: [], cables: [], pipes: [], drains: [], waterWall: null }));
  levels[0].doors.push({ x: door[0], y: door[1] });
  for (const ln of links) levels[ln.lower + 1].holes.push(ln.cell);
  // tiles no furniture may take on each storey: the stairs, their foot and head, the door's way in
  const keep = levels.map(() => new Set());
  for (const ln of links) { for (const c of [ln.cell, ln.foot]) keep[ln.lower].add(key(...c)); for (const c of [ln.cell, ln.top]) keep[ln.lower + 1].add(key(...c)); }
  keep[0].add(key(...doorIn));
  for (const k of keep) for (const c of pillars) k.add(key(...c));
  if (!small) for (const dx of [-1, 0, 1]) for (const dy of [-1, 0, 1]) keep[0].add(key(doorIn[0] + dx, doorIn[1] + dy));
  if (!small) for (const ln of links) for (const c of [ln.foot, ln.top]) for (const [dx, dy] of Object.values(SIDES)) keep[ln.lower + (c === ln.top ? 1 : 0)].add(key(c[0] + dx, c[1] + dy));
  // windows: every few tiles along each wall without the door, never in a corner or touching another
  for (const lv of levels) {
    const walls = Object.keys(SIDES).filter(s => !(lv === levels[0] && s === b.door));
    for (const s of shuffle(walls, r).slice(0, lv.purpose === 'store' ? 1 : 2)) {
      const run = [...ringSet].map(k => k.split(',').map(Number)).filter(c => wallOf(c) === s && !corner(...c) && !pillarSet.has(key(c[0] - SIDES[s][0], c[1] - SIDES[s][1]))).sort((a, c) => a[0] - c[0] || a[1] - c[1]);
      for (let i = 1; i < run.length; i += 4) lv.windows.push(run[Math.min(i + Math.floor(r() * 2), run.length - 1)]);
    }
    const seen = new Set(); lv.windows = lv.windows.filter(c => { const k = key(...c); if (seen.has(k)) return false; seen.add(k); return true; });
    lv.windows = lv.windows.filter((c, i) => !lv.windows.some((d, j) => j < i && Math.abs(c[0] - d[0]) + Math.abs(c[1] - d[1]) === 1));
  }
  const byWall = c => Object.values(SIDES).some(([dx, dy]) => ringSet.has(key(c[0] + dx, c[1] + dy)));
  const plainWall = (lv, c) => Object.values(SIDES).map(([dx, dy]) => [c[0] + dx, c[1] + dy]).find(w => ringSet.has(key(...w)) && !corner(...w) && !lv.windows.some(q => q[0] === w[0] && q[1] === w[1]) && !lv.doors.some(d => d.x === w[0] && d.y === w[1]));
  const hearths = [];
  levels.forEach((lv, n) => {
    const fit = FIT[lv.purpose], taken = new Set(keep[n]);
    for (const h of hearths) taken.add(key(...h));                       // the chimney rises here
    for (const c of lv.holes) taken.add(key(...c));
    const put = (kind, c) => { lv.items.push({ kind, x: c[0], y: c[1] }); taken.add(key(...c)); };
    const free = c => !taken.has(key(...c)) && c[0] > x0 && c[0] < x1 && c[1] > y0 && c[1] < y1;
    // a blocking piece goes down only where everyone can still walk to every floor tile and stand
    // beside every piece in use (R4); the start is the way in on the ground and the stair head above, and
    // nobody crosses the stairs: their foot has to be open from the room (a house plan has a water barrel for a sink)
    const flight = links.filter(ln => ln.lower === n).map(ln => key(...ln.cell));
    const starts = n === 0 ? [doorIn] : links.filter(ln => ln.lower + 1 === n).map(ln => ln.top);
    const walkable = () => {
      const solid = new Set([...lv.items.filter(i => FURNITURE[i.kind].blocks || i.kind === 'sink').map(i => key(i.x, i.y)), ...lv.holes.map(c => key(...c)), ...flight, ...pillarSet]);
      const seen = new Set(), todo = [];
      for (const s of starts) if (!solid.has(key(...s))) { seen.add(key(...s)); todo.push(s); }
      while (todo.length) {
        const c = todo.pop();
        for (const [dx, dy] of Object.values(SIDES)) { const q = [c[0] + dx, c[1] + dy], k = key(...q); if (!seen.has(k) && !solid.has(k) && q[0] > x0 && q[0] < x1 && q[1] > y0 && q[1] < y1) { seen.add(k); todo.push(q); } }
      }
      if (inside.some(c => !solid.has(key(...c)) && !seen.has(key(...c)))) return false;
      return lv.items.every(i => !USED.has(FURNITURE[i.kind].role) || Object.values(SIDES).some(([dx, dy]) => seen.has(key(i.x + dx, i.y + dy))));
    };
    const mx = (x0 + x1) / 2, my = (y0 + y1) / 2, quarter = c => `${c[0] > mx ? 'E' : 'W'}${c[1] > my ? 'S' : 'N'}`;
    const floor = inside.length - lv.holes.length - pillars.length, things = () => lv.items.filter(i => !['lamp', 'sink'].includes(i.kind)).length;
    const climbs = small ? links.filter(ln => ln.lower === n).map(ln => quarter(ln.cell)) : [];   // the stairs fill their own quarter of a small room
    const empty = q => !climbs.includes(q) && !lv.items.some(i => quarter([i.x, i.y]) === q && !['lamp', 'sink'].includes(i.kind));
    // in a small room every piece has to open up a new quarter (R7) and half the floor stays clear (R11)
    // elsewhere a tall piece keeps off the windows
    const tall = kind => PROFILE.tall.includes(kind);
    const prefer = (kind, spots) => tall(kind) && !small ? [...spots.filter(c => plainWall(lv, c)), ...spots.filter(c => !plainWall(lv, c))] : small ? [...spots.filter(c => empty(quarter(c))), ...spots.filter(c => !empty(quarter(c)))] : spots;
    const place = (kind, spots) => {
      if (things() + 1 > floor / 2) return null;
      for (const c of prefer(kind, spots)) {
        if (!free(c)) continue;
        put(kind, c);
        if (walkable()) return c;
        lv.items.pop(); taken.delete(key(...c));
      }
      return null;
    };
    const wallSpots = shuffle(inside.filter(c => byWall(c) && free(c)), r);
    for (const h of hearths) put('chimney', h);
    // a sink on the ground floor of a kitchen or inn: against plain wall, nearest the door
    if (n === 0 && (lv.purpose === 'kitchen' || lv.purpose === 'inn')) {
      const spot = inside.filter(c => free(c) && plainWall(lv, c)).sort((a, c) => (Math.abs(a[0] - doorIn[0]) + Math.abs(a[1] - doorIn[1])) - (Math.abs(c[0] - doorIn[0]) + Math.abs(c[1] - doorIn[1])))[Math.floor(r() * 2)];
      if (spot) { put('sink', spot); lv.waterWall = plainWall(lv, spot); }
    }
    // a hearth's chimney rises through every storey above, so it stays off their stairs too
    const flue = c => !levels.some((_, m) => m > n && keep[m].has(key(...c)));
    // put a whole group down, or nothing
    const placeAll = pieces => {
      if (!pieces.every(([, c]) => free(c)) || things() + pieces.length > floor / 2) return false;
      for (const [kind, c] of pieces) put(kind, c);
      if (walkable()) return true;
      for (const [, c] of pieces) { lv.items.pop(); taken.delete(key(...c)); }
      return false;
    };
    const fire = kind => FURNITURE[kind].role === 'hearth';
    const count = kind => lv.items.filter(i => i.kind === kind).length;
    // what may still line the walls: a kind at its limit is left out
    const fills = () => { const left = fit.fill.filter(kind => { const most = fit.limit?.[kind]; return most === undefined || count(kind) < (typeof most === 'number' ? most : count(most)); }); return left.length || !fit.more ? left : [fit.more]; };
    const have = role => lv.items.some(i => FURNITURE[i.kind].role === role);
    if (!small) {
      // the middle first: rows of the group, centred, with a clear walk between them and the walls
      const gw = fit.group[0].length, gh = fit.group.length, [gx, gy] = fit.gap;
      const rx = x0 + 3, ry = y0 + 3, rw = x1 - 2 - rx, rh = y1 - 2 - ry;
      const cols = Math.floor((rw + gx) / (gw + gx)), rows = Math.floor((rh + gy) / (gh + gy));
      // the rows stand in the middle, moved over by as little as clears the most groups of the pillars
      const spareX = rw - cols * (gw + gx) + gx, spareY = rh - rows * (gh + gy) + gy;
      const at = (ox, oy) => { const out = []; for (let row = 0; row < rows; row++) for (let col = 0; col < cols; col++) out.push([ox + col * (gw + gx), oy + row * (gh + gy)]); return out; };
      const meets = ([cx, cy], steps) => fit.group.some((line, dy) => [...line].some((ch, dx) => ch !== '.' && steps.some(([sx, sy]) => pillarSet.has(key(cx + dx + sx, cy + dy + sy)))));
      const grids = []; for (let i = 0; i <= spareX; i++) for (let j = 0; j <= spareY; j++) { const set = at(rx + i, ry + j); grids.push({ set, struck: set.filter(c => meets(c, [[0, 0]])).length, close: set.filter(c => meets(c, Object.values(SIDES))).length, off: Math.abs(i - Math.floor(spareX / 2)) + Math.abs(j - Math.floor(spareY / 2)) }); }
      const kinds = { T: fit.centre, s: fit.seats, r: 'rack', W: 'workbench', c: 'crate' };
      const cells = grids.sort((p, q) => p.struck - q.struck || p.off - q.off || p.close - q.close)[0]?.set ?? [];
      const middle = c => Math.abs(c[0] + gw / 2 - (x0 + x1 + 1) / 2) + Math.abs(c[1] + gh / 2 - (y0 + y1 + 1) / 2);
      let laid = 0;
      for (const [cx, cy] of cells.sort((p, q) => middle(p) - middle(q))) {
        if (laid >= fit.most || things() > floor * 0.36) break;
        if (placeAll(fit.group.flatMap((line, dy) => [...line].flatMap((ch, dx) => ch === '.' ? [] : [[kinds[ch], [cx + dx, cy + dy]]])))) laid++;
      }
      // then runs of furniture along the walls, corner to corner, off the windows and one kind of run a wall
      const wallRuns = shuffle(Object.keys(SIDES), r);
      for (const [i, side] of wallRuns.entries()) {
        const pieces = fit.runs[i % fit.runs.length]; if (i >= fit.runs.length && b.width * b.height < 100) break;
        const along = side === 'N' || side === 'S', line = inside.filter(c => c[along ? 1 : 0] === { N: y0 + 1, S: y1 - 1, W: x0 + 1, E: x1 - 1 }[side]);
        const spans = []; for (let at = 0; at + pieces.length <= line.length; at++) spans.push(line.slice(at, at + pieces.length));
        const [ix, iy] = [-SIDES[side][0], -SIDES[side][1]];
        const shaded = span => span.filter((c, k) => tall(pieces[k]) && lv.windows.some(w => w[0] === c[0] - ix && w[1] === c[1] - iy)).length;
        for (const span of shuffle(spans, r).sort((p, q) => shaded(p) - shaded(q))) {
          if (span.some((c, k) => fire(pieces[k]) && !flue(c))) continue;
          const set = span.map((c, k) => [pieces[k], c]);
          for (const [kind, c] of [...set]) if (kind === 'workbench') set.push(['stool', [c[0] + ix, c[1] + iy]]);
          if (pieces.some(fire) && have('hearth')) break;
          if (placeAll(set)) { for (const [kind, c] of set) if (fire(kind)) hearths.push(c); break; }
        }
      }
    }
    for (const kind of small ? fit.wall.slice(0, fire(fit.wall[0]) || !fit.centre ? 2 : 1) : fit.wall) {
      if (!small && have(FURNITURE[kind].role)) continue;                // a run already brought one
      const c = place(kind, fire(kind) ? wallSpots.filter(flue) : wallSpots); if (!c) continue;
      if (fire(kind)) hearths.push(c);
      if (fit.seats && (kind === 'workbench')) { const s = Object.values(SIDES).map(([dx, dy]) => [c[0] + dx, c[1] + dy]).find(q => free(q) && !byWall(q)); if (s) put(fit.seats, s); }
    }
    if (fit.centre && !(fit.bare && small) && !count(fit.centre) && !have('table')) {
      // in the open with room round it where there is room, else nearer the wall, else against it
      const sides = q => Object.values(SIDES).filter(([dx, dy]) => free([q[0] + dx, q[1] + dy])).length;
      const open = shuffle(inside.filter(c => free(c) && !byWall(c)), r);
      for (let t = 0; t < (small ? 1 : fit.tables ?? 1); t++) {
        // a store's table is its counter, by the door
        const counter = lv.purpose === 'store' && n === 0 && !small ? inside.filter(q => sides(q) >= 3 && Math.abs(q[0] - doorIn[0]) + Math.abs(q[1] - doorIn[1]) >= 2).sort((p, q) => Math.hypot(p[0] - doorIn[0], p[1] - doorIn[1]) - Math.hypot(q[0] - doorIn[0], q[1] - doorIn[1])) : [];
        // an anvil stands a step from its fire
        const near = fit.centre === 'anvil' && hearths.length ? hearths.at(-1) : null;
        if (near) for (const list of [open, wallSpots]) list.sort((p, q) => Math.hypot(p[0] - near[0], p[1] - near[1]) - Math.hypot(q[0] - near[0], q[1] - near[1]));
        const c = place(fit.centre, [...counter, ...(near ? open.filter(q => sides(q) >= 2) : []), ...open.filter(q => sides(q) >= 3), ...open.filter(q => sides(q) === 2), ...open, ...wallSpots]);
        if (!c) break;
        if (!fit.seats) continue;
        const beside = shuffle(Object.values(SIDES), r).map(([dx, dy]) => [c[0] + dx, c[1] + dy]);
        for (let seats = 0; seats < (small ? 1 : 2) && place(fit.seats, beside); seats++);
      }
    }
    if (!lv.windows.length) { const t = lv.items.find(i => i.kind === 'table' || i.kind === 'desk'); if (t) lv.items.push({ kind: 'lamp', x: t.x, y: t.y }); }
    // line the walls until the room is furnished: a tenth of the floor and something in every quarter
    for (const q of ['WN', 'EN', 'WS', 'ES']) {
      if (!inside.some(c => quarter(c) === q) || !empty(q)) continue;
      const kinds = fills(); if (!kinds.length) break;
      place(kinds[Math.floor(r() * kinds.length)], [...wallSpots, ...inside].filter(s => quarter(s) === q));
    }
    // stored goods stand together: a new piece goes beside one already there, up to three in a run
    const storage = (x, y) => lv.items.find(i => i.x === x && i.y === y && FURNITURE[i.kind].role === 'storage');
    const run = c => Math.max(...[[1, 0], [0, 1]].map(([dx, dy]) => { let k = 0; for (const s of [1, -1]) for (let d = s; storage(c[0] + dx * d, c[1] + dy * d); d += s) k++; return k; }));
    const want = Math.ceil(floor * (0.16 + r() * 0.06));
    while (things() < want) {
      const spots = wallSpots.filter(free), beside = spots.filter(c => run(c) > 0 && run(c) < 3);
      const mate = beside.length && Object.values(SIDES).map(([dx, dy]) => storage(beside[0][0] + dx, beside[0][1] + dy)).find(Boolean);
      const kinds = fills(); if (!kinds.length) break;
      const kind = mate && kinds.includes(mate.kind) && r() < 0.6 ? mate.kind : kinds[Math.floor(r() * kinds.length)];
      if (!place(kind, [...beside, ...spots])) break;
    }
    // upgrades that fit: a carpet under the seating of a soft room, shutters on the ground windows
    if (b.upgrades && fit.soft && !small) {
      // one rug over the middle of the room, a tile or two in from the walls, clear of anything it may not lie under
      const inset = Math.min(b.width, b.height) > 8 ? 3 : 2;
      const rug = { x0: x0 + inset, y0: y0 + inset, x1: x1 - inset, y1: y1 - inset };
      const lies = (x, y) => x >= rug.x0 && x <= rug.x1 && y >= rug.y0 && y <= rug.y1;
      if (!lv.items.some(i => PROFILE.underCarpet.includes(i.kind) && lies(i.x, i.y)) && !lv.holes.some(c => lies(...c))) lv.carpets.push(rug);
    }
    if (b.upgrades && n === 0 && lv.windows.length && r() < 0.5) lv.shutters = lv.windows.map(c => [...c]);
  });
  // plumbing: the pipe comes in through the wall behind the sink, the drain runs out of the door to a cesspit
  const yard = { name: `${b.name}'s yard`, setting: 'yard', path: path.map(c => [...c]), props: [], zones: [], easements: [], sidewalks: [], extent: [W, H], grown: [] };
  const ground = levels[0], sink = ground.items.find(i => i.kind === 'sink');
  if (sink) {
    const ww = ground.waterWall, dx = ww[0] - sink.x, dy = ww[1] - sink.y, run = [ww];
    for (let q = [ww[0] + dx, ww[1] + dy]; q[0] >= 0 && q[1] >= 0 && q[0] < W && q[1] < H; q = [q[0] + dx, q[1] + dy]) run.push(q);
    ground.pipes = [run];
    const blocked = new Set(ground.items.filter(i => FURNITURE[i.kind].blocks).map(i => key(i.x, i.y)).concat([...pillarSet]));
    const first = Object.values(SIDES).map(([a, c]) => [sink.x + a, sink.y + c]).find(q => inside.some(i => i[0] === q[0] && i[1] === q[1]) && !blocked.has(key(...q)));
    if (!first) return null;
    const prev = new Map([[key(...first), null]]), todo = [first];
    while (todo.length) {
      const c = todo.shift(); if (c[0] === doorIn[0] && c[1] === doorIn[1]) break;
      for (const [a, d] of Object.values(SIDES)) { const q = [c[0] + a, c[1] + d], k = key(...q); if (!prev.has(k) && !blocked.has(k) && q[0] > x0 && q[0] < x1 && q[1] > y0 && q[1] < y1 && !(q[0] === sink.x && q[1] === sink.y)) { prev.set(k, c); todo.push(q); } }
    }
    if (!prev.has(key(...doorIn))) return null;
    const inner = []; for (let c = doorIn; c; c = prev.get(key(...c))) inner.unshift(c);
    // the cesspit stands in the verge beside the path, one tile in from the edge of the plot
    const end = path[path.length - 1], side = b.door === 'S' || b.door === 'N' ? [1, 0] : [0, 1];
    const pit = [end[0] + side[0], end[1] + side[1]];
    const out = path.map(c => [...c]); out.push(pit);
    ground.drains = [[...inner, door, ...out]];
    yard.props.push({ kind: 'cesspit', x: pit[0], y: pit[1] });
    yard.easements.push(pit); yard.zones.push(pit);
  }
  // wild growth on the open grass, as the game's own: mostly tall grass, some flowers, bushes clear of paths
  const takenOut = new Set([...ringSet, ...inside.map(c => key(...c)), ...path.map(c => key(...c)), ...yard.zones.map(c => key(...c)), key(...doorOut)]);
  const near = (x, y) => { for (let dx = -1; dx <= 1; dx++) for (let dy = -1; dy <= 1; dy++) if (takenOut.has(key(x + dx, y + dy))) return true; return false; };
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (takenOut.has(key(x, y))) continue;
    const v = r();
    if (v < 0.30) yard.grown.push({ kind: 'tall_grass', x, y });
    else if (v < 0.35) yard.grown.push({ kind: 'flowers', x, y });
    else if (v < 0.40) yard.grown.push({ kind: near(x, y) ? 'tall_grass' : 'bush', x, y });
  }
  return { kind: 'byond-devtools-room-set', schemaVersion: 1,
    houses: [{ name: b.name, box: [x0, y0, x1, y1], street: [[...doorOut]], electric: false, links, pillars, levels }], yards: [yard] };
}

/**
 * A furnished set for a brief that passes every room rule, or RoomGenError. Returns
 * {set, attempt, seed, upgrades} where upgrades lists the optional patterns each storey took.
 */
export function generateRoomSet(brief) {
  const b = validateBrief(brief);
  let last = []; const frames = new Map();
  for (let i = 0; i < TRIES; i++) {
    const set = attempt(b, rng(`${b.seed}/${i}`), frames);
    if (!set) continue;
    const report = checkRoomSet(set, 'civ13');
    if (report.passed) {
      const upgrades = set.houses[0].levels.map((lv, n) => ({ storey: n, purpose: lv.purpose, carpet: lv.carpets.length > 0, shutters: lv.shutters.length > 0 }));
      return { set, attempt: i + 1, seed: b.seed, upgrades };
    }
    last = report.problems;
  }
  throw new RoomGenError(`No arrangement of ${b.storeys.join(' over ')} at ${b.width} by ${b.height} passed the room rules in ${TRIES} tries`, last.slice(0, 20));
}
