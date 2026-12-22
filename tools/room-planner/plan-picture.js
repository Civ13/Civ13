/**
 * A house plan code (C13HOUSE/1) -> pictures, one per storey, drawn with the game's own sprites.
 * Pure: the caller hands in `sprite(file, state, dir)`, which returns {width, height, rgba} or null.
 * It draws what the plan's parts look like once built: joined walls and windows, floor, stairs and
 * furniture on open grass. It is a picture of the plan, not a render of a map or a screenshot.
 */
export class PlanPictureError extends Error {
  constructor(message) { super(message); this.name = 'PlanPictureError'; }
}

const T = 32, SIDE = 20;
const STRUCTURES = 'icons/obj/structures.dmi', SEATS = 'icons/obj/bed_chair.dmi', FLOORS = 'icons/turf/floors.dmi', WALLS = 'icons/turf/walls.dmi', WINDOWS = 'icons/obj/windows_joined.dmi';
const S = 2, N = 1, E = 4, W = 8;
/** What stands on a tile: the plan's furniture keys -> [file, state]. */
const FURNITURE = {
  t: [STRUCTURES, 'wood_table'], e: [STRUCTURES, 'good_desk'], a: [SEATS, 'chair'], s: [SEATS, 'stool_wood'], d: [SEATS, 'bed'],
  w: ['icons/obj/closet.dmi', 'cabinet_closed'], c: ['icons/obj/storage.dmi', 'crate'], l: ['icons/obj/barrel.dmi', 'barrel_wood'],
  f: [STRUCTURES, 'shelfwood'], r: [STRUCTURES, 'storeshelf'], b: ['icons/obj/assembly_benches.dmi', 'tool_bench'],
  n: ['icons/obj/storage.dmi', 'wood_chest'], g: ['icons/obj/metallurgy.dmi', 'bloomery'], j: ['icons/obj/metallurgy.dmi', 'iron_anvil'],
  h: ['icons/obj/kitchen.dmi', 'fireplace'], v: ['icons/obj/kitchen.dmi', 'woodstove'], y: ['icons/obj/storey_fittings.dmi', 'chimney_top'],
};
const FLOOR = { w: ['icons/turf/flooring/wood.dmi', 'wood'], s: [FLOORS, 'cobble_vertical_dark'] };
const FAMILY = { T: 'woodwall', N: 'woodwall', S: 'new_stonebrick', M: 'new_stonebrick' };
const WINDOW = new Set(['N', 'M']);
const STEPS = [[N, 0, -1], [S, 0, 1], [E, 1, 0], [W, -1, 0]];

/** The plan's tiles: [Map('x,y' -> {floor, piece, furniture}), ...], ground floor first. */
export function readHousePlan(code) {
  const parts = String(code).split('/');
  if (parts.length < 4 || parts[0] !== 'C13HOUSE' || parts[1] !== '1' || code.length > 20000) throw new PlanPictureError('Not a house plan code');
  const storeys = [];
  for (const run of parts[3].split(';').filter(Boolean)) {
    const [s, x, y, n, keys] = run.split(','), at = [s, x, y, n].map(Number);
    if (at.some(v => !Number.isSafeInteger(v) || v < 1) || at[0] > 6 || at[2] > SIDE || at[1] + at[3] - 1 > SIDE || !/^[-A-Za-z]{3,4}$/.test(keys ?? '')) throw new PlanPictureError(`Unreadable run ${run}`);
    const level = storeys[at[0] - 1] ??= new Map();
    for (let i = 0; i < at[3]; i++) level.set(`${at[1] + i},${at[2]}`, { floor: keys[0], piece: keys[1], furniture: keys[3] ?? '' });
  }
  if (!storeys[0]) throw new PlanPictureError('The plan is empty');
  return Array.from(storeys, s => s ?? new Map());
}

function over(img, pic, px, py, shade = 1) {
  for (let y = 0; y < pic.height; y++) for (let x = 0; x < pic.width; x++) {
    const tx = px + x, ty = py + y; if (tx < 0 || ty < 0 || tx >= img.width || ty >= img.height) continue;
    const s = (y * pic.width + x) * 4, d = (ty * img.width + tx) * 4, a = pic.rgba[s + 3] / 255; if (!a) continue;
    for (let c = 0; c < 3; c++) img.rgba[d + c] = Math.round(pic.rgba[s + c] * shade * a + img.rgba[d + c] * (1 - a));
    img.rgba[d + 3] = 255;
  }
}

/**
 * The way the stairs at x,y of storey n (from 0) climb. A plan doesn't store it, so: a way with clear floor to walk
 * on from and clear floor above to step off onto, the generator's own (east, then south) first.
 */
export function stairsClimb(storeys, n, x, y) {
  const clear = (level, dx, dy) => { const c = level?.get(`${x + dx},${y + dy}`); return !!c && c.piece === '-' && ['', 'a', 's'].includes(c.furniture); };
  return ([STEPS[2], STEPS[1], STEPS[3], STEPS[0]].find(([, dx, dy]) => clear(storeys[n], -dx, -dy) && clear(storeys[n + 1], dx, dy)) ?? STEPS[2])[0];
}

/** [{storey, width, height, rgba}, ...]: each storey, with one tile of ground (or dark, upstairs) round the house. */
export function drawHousePlan(code, sprite) {
  const storeys = readHousePlan(code), cells = storeys.flatMap(s => [...s.keys()].map(k => k.split(',').map(Number)));
  const x0 = Math.min(...cells.map(c => c[0])) - 1, y0 = Math.min(...cells.map(c => c[1])) - 1;
  const across = Math.max(...cells.map(c => c[0])) + 1 - x0 + 1, down = Math.max(...cells.map(c => c[1])) + 1 - y0 + 1;
  const need = (file, state, dir = S) => { const p = sprite(file, state, dir); if (!p) throw new PlanPictureError(`No sprite ${state} in ${file}`); return p; };
  return storeys.map((level, n) => {
    const img = { storey: n + 1, width: across * T, height: down * T, rgba: new Uint8Array(across * down * T * T * 4) };
    for (let i = 0; i < img.rgba.length; i += 4) img.rgba.set([24, 26, 30, 255], i);
    const put = (x, y, file, state, dir = S, shade = 1) => { const p = need(file, state, dir); over(img, p, (x - x0) * T + Math.floor((T - p.width) / 2), (y - y0 + 1) * T - p.height, shade); };
    if (!n) for (let y = 0; y < down; y++) for (let x = 0; x < across; x++) put(x + x0, y + y0, FLOORS, `grass${(x * 7 + y * 5) % 4}`);
    const joins = (x, y) => STEPS.reduce((m, [bit, dx, dy]) => m | (FAMILY[level.get(`${x + dx},${y + dy}`)?.piece] ? bit : 0), 0);
    const tiles = [...level].map(([k, c]) => [...k.split(',').map(Number), c]);
    for (const [x, y, c] of tiles) put(x, y, ...(FLOOR[c.floor] ?? FLOOR.w));
    // the stairwell: the top of the flight, seen through the opening
    for (const [k, c] of storeys[n - 1] ?? []) if (c.piece === 'U') { const [x, y] = k.split(',').map(Number); put(x, y, 'icons/obj/stairs.dmi', 'wood_stairs', stairsClimb(storeys, n - 1, x, y), 0.55); }
    for (const [x, y, c] of tiles.sort((a, b) => a[1] - b[1] || a[0] - b[0])) {
      const family = FAMILY[c.piece];
      if (family && WINDOW.has(c.piece)) put(x, y, WINDOWS, `${family}_window${joins(x, y)}`);
      else if (family) put(x, y, WALLS, `${family}${joins(x, y)}`);
      else if (c.piece === 'D') put(x, y, 'icons/obj/doors/material_doors_leonister.dmi', 'wood', joins(x, y) & (N | S) ? E : S);
      else if (c.piece === 'U') put(x, y, 'icons/obj/stairs.dmi', 'wood_stairs', stairsClimb(storeys, n, x, y));
      else if (c.piece === 'R') put(x, y, STRUCTURES, 'support_h');
      if (c.furniture === 'a') {
        // a chair faces the table beside it
        const face = STEPS.find(([, dx, dy]) => ['t', 'e'].includes(level.get(`${x + dx},${y + dy}`)?.furniture));
        put(x, y, ...FURNITURE.a, face ? face[0] : S);
      } else if (FURNITURE[c.furniture]) put(x, y, ...FURNITURE[c.furniture]);
      if (c.furniture === 'd') put(x, y, SEATS, 'bed_padding');
    }
    return img;
  });
}
