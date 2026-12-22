/**
 * Room and setting rules for staged sets and planned buildings. Pure: a set description and a
 * profile in, a list of rule breaks out. No files, no maps, no game code.
 *
 * The rules are the set-design rules Civ13 uses for its showcase videos and planned rooms
 * (`civ13-set-design-rules`): every room has a way in, a way up, a clear route to what it holds,
 * the furniture its purpose needs, light, enough (and not too much) furnishing, hearths on outside
 * walls with chimneys above, and upgrades only where they fit; outdoors, every thing belongs to its
 * setting, paths and doors stay clear, utilities stand in easements and wild growth covers open grass.
 * Film-only rules (line of sight, animation, held items, motion of actors) are not checked here.
 *
 * Coordinates are plan tiles: x grows east, y grows SOUTH (y = 0 is the top row), as a drawing or a
 * stage is laid out. They are not BYOND map coordinates; a caller placing a plan on a map converts.
 *
 * A set is JSON: {kind: 'byond-devtools-room-set', schemaVersion: 1, houses: [...], yards: [...]}.
 *   house: {name, box: [x0, y0, x1, y1] (outer wall rectangle), street: [[x, y]...] (path tiles
 *          outside), partial? (only a strip is on the set), electric? (default true), links: [...],
 *          levels: [...]}
 *   link:  {kind: 'stairs' | 'lift', lower, cell, top, foot}: stairs on storey `lower` at `cell`,
 *          climbed from `foot` to `top` (the stair head on the storey above); a lift has top = foot = cell
 *   level: {purpose, items: [{kind, x, y, d?}], doors: [{x, y, open?, style?}], windows, ledges, holes,
 *          rows (declared window rows), pairs (double doors), shutters, carpets: [{x0, y0, x1, y1}],
 *          paintings: [{x, y}], cables, pipes, drains (tile paths), waterWall: [x, y] | null}
 *   yard:  {name, setting, path, props: [{kind, x, y}], zones, easements, sidewalks,
 *          extent: [w, h] | null, grown: [{kind, x, y}]}
 *
 * Every break is {rule, where, storey?, message, text}; `text` is the one-line form
 * ("the forge, storey 0: R4 bench at (3, 4) cannot be reached").
 */

export class RoomSetError extends Error { constructor(message) { super(message); this.name = 'RoomSetError'; } }

const STEP = { N: [0, -1], S: [0, 1], E: [1, 0], W: [-1, 0] };
const STEPS = Object.values(STEP);
const MAX_TILES = 1 << 20, MAX_THINGS = 100000;

/** The Civ13 profile: furniture roles, door styles, purposes and outdoor settings. */
const CIV13 = {
  name: 'civ13',
  // kind: role and whether it blocks walking; icon and state name the game's own picture
  furniture: {
    table: { icon: 'icons/obj/structures.dmi', state: 'wood_table', role: 'table', blocks: true },
    desk: { icon: 'icons/obj/structures.dmi', state: 'good_desk', role: 'table', blocks: true },
    chair: { icon: 'icons/obj/bed_chair.dmi', state: 'chair', role: 'seat', blocks: false },
    stool: { icon: 'icons/obj/bed_chair.dmi', state: 'stool_wood', role: 'seat', blocks: false },
    bed: { icon: 'icons/obj/bed_chair.dmi', state: 'bed', role: 'bed', blocks: false },
    dresser: { icon: 'icons/obj/closet.dmi', state: 'dresser', role: 'storage', blocks: true },
    chest: { icon: 'icons/obj/storage.dmi', state: 'wood_chest', role: 'storage', blocks: true },
    shelf: { icon: 'icons/obj/structures.dmi', state: 'shelfwood', role: 'storage', blocks: true },
    rack: { icon: 'icons/obj/structures.dmi', state: 'storeshelf', role: 'storage', blocks: true },
    crate: { icon: 'icons/obj/storage.dmi', state: 'crate', role: 'storage', blocks: true },
    barrel: { icon: 'icons/obj/barrel.dmi', state: 'barrel_wood', role: 'storage', blocks: true },
    keg: { icon: 'icons/obj/barrel.dmi', state: 'barrel_wood_drinks1', role: 'storage', blocks: true },
    workbench: { icon: 'icons/obj/structures.dmi', state: 'workbench', role: 'work', blocks: true },
    anvil: { icon: 'icons/obj/metallurgy.dmi', state: 'iron_anvil', role: 'work', blocks: true },
    loom: { icon: 'icons/obj/structures.dmi', state: 'new_loom', role: 'work', blocks: true },
    stove: { icon: 'icons/obj/kitchen.dmi', state: 'potbelly_stove', role: 'hearth', blocks: true },
    forge: { icon: 'icons/obj/metallurgy.dmi', state: 'bloomery', role: 'hearth', blocks: true },
    oven: { icon: 'icons/obj/kitchen.dmi', state: 'oven', role: 'hearth', blocks: true },
    pot: { icon: 'icons/obj/kitchen.dmi', state: 'stew_pot', role: 'cooking', blocks: true },
    lamp: { icon: 'icons/obj/lighting.dmi', state: 'lampdesk_on', role: 'light', blocks: false },
    pendant: { icon: 'icons/obj/light_fixtures.dmi', state: 'electric_pendant_on', role: 'light', blocks: false },
    chandelier: { icon: 'icons/obj/light_fixtures.dmi', state: 'electric_chandelier_on', role: 'light', blocks: false },
    bell: { icon: 'icons/obj/lifts.dmi', state: 'lift_bell', role: 'fitting', blocks: false },
    engine: { icon: 'icons/obj/lifts.dmi', state: 'steam_lift_engine', role: 'fitting', blocks: true },
    chimney: { icon: 'icons/obj/storey_fittings.dmi', state: 'chimney', role: 'chimney', blocks: true },
    hatch: { icon: 'icons/obj/loft_storeys.dmi', state: 'crawl_hatch', role: 'fitting', blocks: false },
    switch: { icon: 'icons/obj/light_fixtures.dmi', state: 'light_switch_on', role: 'power', blocks: false },
    outlet: { icon: 'icons/obj/power_distribution.dmi', state: 'wall_outlet_live', role: 'power', blocks: false },
    fusebox: { icon: 'icons/obj/power_grid.dmi', state: 'fuse_box_flush', role: 'power', blocks: false },
    sink: { icon: 'icons/obj/watercloset.dmi', state: 'sink_alt', role: 'plumbing', blocks: false },
    shower: { icon: 'icons/obj/watercloset.dmi', state: 'shower', role: 'plumbing', blocks: false },
    cabinet: { icon: 'icons/obj/parts_cabinet.dmi', state: 'parts_cabinet_full', role: 'storage', blocks: true },
    toolbench: { icon: 'icons/obj/assembly_benches.dmi', state: 'tool_bench', role: 'work', blocks: true },
    tv: { icon: 'icons/obj/modern_structures.dmi', state: 'TV', role: 'fitting', blocks: true },
    ventilator: { icon: 'icons/obj/late_medicine.dmi', state: 'ventilator', role: 'fitting', blocks: true },
    monitor: { icon: 'icons/obj/patient_monitor.dmi', state: 'monitor_on', role: 'fitting', blocks: true },
    filing: { icon: 'icons/obj/bureaucracy.dmi', state: 'filingcabinet', role: 'storage', blocks: true },
    pew: { icon: 'icons/obj/objects.dmi', state: 'pews', role: 'seat', blocks: true },
    switchboard: { icon: 'icons/obj/modern_structures.dmi', state: 'a10', role: 'fitting', blocks: true },
    fridge: { icon: 'icons/obj/closet.dmi', state: 'fridge', role: 'storage', blocks: true },
    cooler: { icon: 'icons/obj/barrel.dmi', state: 'water_cooler', role: 'fitting', blocks: true },
  },
  // style: purposes it fits (null = any) and whether it may only be a street entrance
  doors: { plain: { fits: null, streetOnly: false }, glazed: { fits: ['kitchen', 'living', 'inn'], streetOnly: true },
    shop: { fits: ['store'], streetOnly: true }, gate: { fits: ['workshop', 'smithy', 'store'], streetOnly: true } },
  purposes: { bedroom: ['bed', 'storage'], kitchen: ['hearth', 'table', 'seat', 'storage'], living: ['table', 'seat', 'storage'],
    washroom: ['plumbing', 'storage'], hall: ['table', 'seat', 'storage'], ward: ['bed', 'storage'],
    workshop: ['work', 'storage'], smithy: ['hearth', 'work', 'storage'], store: ['storage', 'table'], inn: ['hearth', 'table', 'seat', 'storage'] },
  used: ['bed', 'table', 'work', 'hearth', 'storage'],          // roles a person must be able to stand beside (R4)
  soft: ['living', 'bedroom', 'inn'],                            // rooms that take carpet and paintings (U5, U6)
  doubleDoors: ['workshop', 'smithy', 'store', 'inn'],           // U2
  windowRows: ['living', 'workshop', 'smithy', 'store', 'inn'],  // U3
  sinkRooms: ['kitchen', 'inn'],                                 // P3: ground rooms that need a sink
  underCarpet: ['stove', 'oven', 'forge', 'pot', 'workbench', 'anvil', 'barrel', 'keg', 'crate', 'rack', 'engine', 'chimney', 'fridge'],   // U5
  tall: ['shelf', 'rack', 'dresser', 'fridge', 'chimney', 'stove', 'forge'],            // U6: hides a painting behind it
  electric: ['lamp', 'fridge', 'cooler', 'tv', 'ventilator', 'monitor', 'switchboard', 'pendant', 'chandelier'],   // E1
  ceiling: { pendant: 8, chandelier: 10 },                       // ceiling lights and the tiles each serves each way (L1)
  chandelierRooms: ['living', 'inn'],                            // L3: chandeliers here, pendants elsewhere
  wallFixtures: ['outlet', 'fusebox', 'switch'],                 // E2: hang on plain wall
  notFurnishing: ['lamp', 'bell', 'hatch', 'outlet', 'fusebox', 'switch', 'sink'],   // R7: do not count as furnishing
  onTable: ['lamp'],                                             // R9: stand on a table and may share its tile
  outletReach: 3, doorClear: 3, fuseBoxMinFloor: 20, poleSpan: 12,
  // outdoor things: loose goods must stand against a wall, a fence or each other (O3)
  props: {
    barrel: { loose: true }, crate: { loose: true }, lamppost: {}, well: {}, scaffold: {}, septic: {}, cesspit: {}, pole: {},
    cob: { loose: true }, adobe_wet: { loose: true }, adobe: { loose: true }, gravestone: {}, grave: {}, old_grave: {}, cross: {},
    tree: {}, pine: {}, fence: {}, fence_side: {}, gate: {}, pump: {}, flag: {}, rose: {}, coffin: {}, sign: {}, stall: {}, crab: {},
    rails: {}, minecar: {}, oldtree: {}, slipway: {}, keel: {}, crane: {}, launch: {}, turbine: {}, reactor: {}, tower: {},
  },
  settings: {
    street: ['lamppost', 'barrel', 'crate', 'well'], alley: ['barrel', 'crate', 'lamppost'], yard: ['barrel', 'crate', 'well', 'lamppost'],
    'building site': ['scaffold', 'crate', 'barrel', 'cob', 'adobe_wet', 'adobe'],
    churchyard: ['gravestone', 'grave', 'old_grave', 'cross', 'tree', 'pine', 'fence', 'fence_side', 'gate', 'lamppost', 'rose', 'coffin'],
    lane: ['lamppost', 'barrel', 'crate', 'well'], road: ['tree', 'pine', 'fence', 'fence_side', 'lamppost', 'pump', 'sign', 'oldtree'],
    shore: ['barrel', 'crate', 'crab', 'tree', 'pine', 'flag', 'slipway', 'keel', 'crane'], sea: [], sky: [], orbit: [], seabed: [],
    'parade ground': ['flag', 'fence', 'fence_side', 'gate', 'tree'], market: ['stall', 'barrel', 'crate', 'lamppost', 'well', 'sign'],
    railway: ['rails', 'sign', 'lamppost', 'crate', 'barrel', 'tree', 'pine'], mine: ['minecar', 'rails', 'sign', 'crate', 'barrel', 'lamppost'],
    airfield: ['sign', 'lamppost', 'crate', 'barrel', 'pump'], castle: ['barrel', 'crate', 'tower', 'tree', 'pine', 'flag'],
    'launch site': ['launch', 'crate', 'barrel', 'lamppost', 'sign'], 'power house': ['turbine', 'reactor', 'crate', 'barrel'],
    'works yard': ['crane', 'crate', 'barrel', 'scaffold', 'lamppost', 'sign'],
    field: ['tree', 'pine', 'fence', 'fence_side', 'barrel', 'crate', 'lamppost', 'sign'],
  },
  everywhere: ['pole', 'septic', 'cesspit'],                     // utilities any setting may hold (in an easement)
  utilities: ['pole', 'lamppost', 'septic', 'cesspit'],          // S1
  fences: ['fence', 'fence_side', 'gate'],                       // may stand in an easement (S5)
  onPath: ['scaffold', 'gate'],                                  // may stand on a path (O2)
  tanks: ['septic', 'cesspit'],                                  // P1: where drains end
};

export const ROOM_PROFILES = Object.freeze({ civ13: CIV13 });
export const ROOM_PROFILE_NAMES = Object.freeze(Object.keys(ROOM_PROFILES));

/**
 * A profile by name, or a game's own profile `{extends: 'civ13', ...overrides}`. Every override must
 * be a key the base has; object maps (furniture, doors, purposes, props, settings) merge by key,
 * everything else replaces.
 */
export function resolveRoomProfile(spec) {
  if (spec === undefined || spec === null) return CIV13;
  if (typeof spec === 'string') {
    if (!Object.hasOwn(ROOM_PROFILES, spec)) throw new RoomSetError(`Unknown room profile ${spec} (known: ${ROOM_PROFILE_NAMES.join(', ')})`);
    return ROOM_PROFILES[spec];
  }
  if (!spec || typeof spec !== 'object' || Array.isArray(spec)) throw new RoomSetError('A room profile is a name or an object');
  const base = resolveRoomProfile(spec.extends ?? 'civ13'), out = { ...base, name: spec.name ?? `${base.name}+custom` };
  for (const [k, v] of Object.entries(spec)) {
    if (k === 'extends' || k === 'name') continue;
    if (!Object.hasOwn(base, k)) throw new RoomSetError(`Unknown room profile key ${k}`);
    const merge = base[k] && typeof base[k] === 'object' && !Array.isArray(base[k]);
    if (merge !== (v && typeof v === 'object' && !Array.isArray(v))) throw new RoomSetError(`Room profile key ${k} has the wrong shape`);
    out[k] = merge ? { ...base[k], ...v } : v;
  }
  return out;
}

// ---------------------------------------------------------------- input checking
const key = (x, y) => `${x},${y}`;
const unkey = k => k.split(',').map(Number);
const fmt = ([x, y]) => `(${x}, ${y})`;
const isInt = v => Number.isSafeInteger(v) && Math.abs(v) <= 100000;
function point(p, where) {
  if (!Array.isArray(p) || p.length !== 2 || !isInt(p[0]) || !isInt(p[1])) throw new RoomSetError(`${where}: a tile is [x, y] with integers`);
  return [p[0], p[1]];
}
function points(list, where, budget) {
  if (list === undefined || list === null) return [];
  if (!Array.isArray(list)) throw new RoomSetError(`${where}: expected a list of [x, y] tiles`);
  budget.n += list.length; if (budget.n > MAX_THINGS) throw new RoomSetError('The set is too large');
  return list.map((p, i) => point(p, `${where}[${i}]`));
}
function name(v, where) {
  if (typeof v !== 'string' || !v || v.length > 200) throw new RoomSetError(`${where}: needs a name (1-200 characters)`);
  return v;
}

/** Checks a set's shape and returns it normalised. Throws RoomSetError with the path to the problem. */
export function validateRoomSet(set, profileSpec) {
  const profile = resolveRoomProfile(profileSpec);
  if (!set || typeof set !== 'object' || set.kind !== 'byond-devtools-room-set' || set.schemaVersion !== 1) throw new RoomSetError("A room set is {kind: 'byond-devtools-room-set', schemaVersion: 1, houses, yards}");
  const budget = { n: 0 };
  const houses = (set.houses ?? []).map((h, hi) => {
    const where = `houses[${hi}]`;
    if (!h || typeof h !== 'object') throw new RoomSetError(`${where}: not an object`);
    const box = h.box;
    if (!Array.isArray(box) || box.length !== 4 || !box.every(isInt) || box[2] - box[0] < 2 || box[3] - box[1] < 2) throw new RoomSetError(`${where}.box: [x0, y0, x1, y1] with at least one floor tile inside`);
    if ((box[2] - box[0] + 1) * (box[3] - box[1] + 1) > MAX_TILES) throw new RoomSetError(`${where}.box: too large`);
    if (!Array.isArray(h.levels) || !h.levels.length || h.levels.length > 64) throw new RoomSetError(`${where}.levels: 1 to 64 storeys`);
    const levels = h.levels.map((lv, n) => {
      const w = `${where}.levels[${n}]`;
      if (!lv || typeof lv !== 'object') throw new RoomSetError(`${w}: not an object`);
      const items = (lv.items ?? []).map((it, i) => {
        if (!it || typeof it !== 'object' || !Object.hasOwn(profile.furniture, it.kind)) throw new RoomSetError(`${w}.items[${i}]: unknown furniture ${JSON.stringify(it?.kind)}`);
        const [x, y] = point([it.x, it.y], `${w}.items[${i}]`);
        if (it.d !== undefined && !Object.hasOwn(STEP, it.d)) throw new RoomSetError(`${w}.items[${i}].d: N, S, E or W`);
        return { kind: it.kind, x, y, d: it.d ?? 'S' };
      });
      budget.n += items.length;
      const doors = (lv.doors ?? []).map((d, i) => {
        const [x, y] = point([d?.x, d?.y], `${w}.doors[${i}]`), style = d.style ?? 'plain';
        if (!Object.hasOwn(profile.doors, style)) throw new RoomSetError(`${w}.doors[${i}]: unknown door style ${JSON.stringify(style)}`);
        return { x, y, open: !!d.open, style };
      });
      const run = (list, label) => (list ?? []).map((r, i) => points(r, `${w}.${label}[${i}]`, budget));
      const carpets = (lv.carpets ?? []).map((c, i) => {
        if (!c || ![c.x0, c.y0, c.x1, c.y1].every(isInt) || c.x1 < c.x0 || c.y1 < c.y0) throw new RoomSetError(`${w}.carpets[${i}]: {x0, y0, x1, y1}`);
        return { x0: c.x0, y0: c.y0, x1: c.x1, y1: c.y1 };
      });
      const pairs = (lv.pairs ?? []).map((p, i) => { const q = points(p, `${w}.pairs[${i}]`, budget); if (q.length !== 2) throw new RoomSetError(`${w}.pairs[${i}]: two door tiles`); return q; });
      return { n, purpose: typeof lv.purpose === 'string' ? lv.purpose : String(lv.purpose), items, doors,
        windows: points(lv.windows, `${w}.windows`, budget), ledges: points(lv.ledges, `${w}.ledges`, budget), holes: points(lv.holes, `${w}.holes`, budget),
        rows: run(lv.rows, 'rows'), pairs, shutters: points(lv.shutters, `${w}.shutters`, budget), carpets,
        paintings: (lv.paintings ?? []).map((p, i) => point([p?.x, p?.y], `${w}.paintings[${i}]`)),
        cables: run(lv.cables, 'cables'), pipes: run(lv.pipes, 'pipes'), drains: run(lv.drains, 'drains'),
        waterWall: lv.waterWall ? point(lv.waterWall, `${w}.waterWall`) : null };
    });
    const links = (h.links ?? []).map((l, i) => {
      const w = `${where}.links[${i}]`;
      if (!l || !['stairs', 'lift'].includes(l.kind) || !Number.isSafeInteger(l.lower) || l.lower < 0 || l.lower + 1 >= levels.length) throw new RoomSetError(`${w}: {kind: stairs|lift, lower (a storey with one above), cell, top, foot}`);
      return { kind: l.kind, lower: l.lower, cell: point(l.cell, `${w}.cell`), top: point(l.top, `${w}.top`), foot: point(l.foot, `${w}.foot`) };
    });
    return { name: name(h.name, `${where}.name`), box: [...box], street: points(h.street, `${where}.street`, budget), partial: !!h.partial,
      electric: h.electric !== false, links, levels };
  });
  const yards = (set.yards ?? []).map((y, yi) => {
    const where = `yards[${yi}]`;
    if (!y || typeof y !== 'object') throw new RoomSetError(`${where}: not an object`);
    if (y.extent !== undefined && y.extent !== null && (!Array.isArray(y.extent) || y.extent.length !== 2 || !y.extent.every(v => isInt(v) && v > 0) || y.extent[0] * y.extent[1] > MAX_TILES)) throw new RoomSetError(`${where}.extent: [w, h]`);
    const props = (y.props ?? []).map((p, i) => ({ kind: String(p?.kind), ...Object.fromEntries(['x', 'y'].map((k, j) => [k, point([p?.x, p?.y], `${where}.props[${i}]`)[j]])) }));
    const grown = (y.grown ?? []).map((g, i) => ({ kind: String(g?.kind), ...Object.fromEntries(['x', 'y'].map((k, j) => [k, point([g?.x, g?.y], `${where}.grown[${i}]`)[j]])) }));
    budget.n += props.length + grown.length; if (budget.n > MAX_THINGS) throw new RoomSetError('The set is too large');
    return { name: name(y.name, `${where}.name`), setting: String(y.setting), path: points(y.path, `${where}.path`, budget), props, grown,
      zones: points(y.zones, `${where}.zones`, budget), easements: points(y.easements, `${where}.easements`, budget),
      sidewalks: points(y.sidewalks, `${where}.sidewalks`, budget), extent: y.extent ? [...y.extent] : null };
  });
  return { profile, houses, yards };
}

// ---------------------------------------------------------------- geometry
const setOf = list => new Set(list.map(([x, y]) => key(x, y)));
const sortTiles = tiles => [...tiles].map(t => typeof t === 'string' ? unkey(t) : t).sort((a, b) => a[0] - b[0] || a[1] - b[1]);

function shape(h) {
  const [x0, y0, x1, y1] = h.box, ring = new Set(), inside = new Set();
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) (x === x0 || x === x1 || y === y0 || y === y1 ? ring : inside).add(key(x, y));
  const corners = new Set([key(x0, y0), key(x0, y1), key(x1, y0), key(x1, y1)]);
  const sides = ([x, y]) => {   // a wall tile: inside neighbour, outside neighbour, the two wall neighbours
    if (x === x0) return [[x + 1, y], [x - 1, y], [[x, y - 1], [x, y + 1]]];
    if (x === x1) return [[x - 1, y], [x + 1, y], [[x, y - 1], [x, y + 1]]];
    if (y === y0) return [[x, y + 1], [x, y - 1], [[x - 1, y], [x + 1, y]]];
    return [[x, y - 1], [x, y + 1], [[x - 1, y], [x + 1, y]]];
  };
  return { ring, inside, corners, sides };
}

/** Where a storey's ceiling lights belong (L1-L3): an even grid by the room's size, whatever stands below. */
export function lightPlan(house, levelIndex, profileSpec) {
  const profile = resolveRoomProfile(profileSpec);
  return planLights(house, house.levels[levelIndex], shape(house), profile);
}
function planLights(h, lv, g, profile) {
  const lights = Object.keys(profile.ceiling);
  const kind = profile.chandelierRooms.includes(lv.purpose) && lights.includes('chandelier') ? 'chandelier' : lights.find(k => k !== 'chandelier') ?? lights[0];
  const span = profile.ceiling[kind], holes = setOf(lv.holes);
  let floor = [...g.inside].filter(k => !holes.has(k)); if (!floor.length) floor = [...g.inside];
  const xs = floor.map(k => unkey(k)[0]), ys = floor.map(k => unkey(k)[1]);
  const x0 = Math.min(...xs) - 1, y0 = Math.min(...ys) - 1, w = Math.max(...xs) - x0, hgt = Math.max(...ys) - y0;
  const nx = Math.max(1, Math.ceil(w / span)), ny = Math.max(1, Math.ceil(hgt / span));
  const bad = new Set(holes);
  for (const ln of h.links) if (ln.lower === lv.n || ln.lower === lv.n - 1) bad.add(key(...ln.cell));
  const out = [];
  for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
    let c = [x0 + 1 + Math.floor(w * (i + 0.5) / nx), y0 + 1 + Math.floor(hgt * (j + 0.5) / ny)];
    if (bad.has(key(...c))) {
      const taken = new Set(out.map(p => key(...p)));
      const free = sortTiles([...g.inside].filter(k => !bad.has(k) && !taken.has(k))).sort((a, b) => (Math.abs(a[0] - c[0]) + Math.abs(a[1] - c[1])) - (Math.abs(b[0] - c[0]) + Math.abs(b[1] - c[1])) || a[0] - b[0] || a[1] - b[1]);
      if (!free.length) continue;
      c = free[0];
    }
    out.push(c);
  }
  return { kind, cells: out };
}

// ---------------------------------------------------------------- the rules
function houseProblems(h, profile, outdoorBlocked) {
  const out = [], F = profile.furniture, g = shape(h), { ring, inside, corners, sides } = g;
  const say = (lv, rule, message) => out.push({ rule, where: h.name, storey: lv.n, message, text: `${h.name}, storey ${lv.n}: ${rule} ${message}` });
  const ceiling = k => Object.hasOwn(profile.ceiling, k);
  const near1 = ([x, y], set) => STEPS.some(([dx, dy]) => set.has(key(x + dx, y + dy)));
  for (const lv of h.levels) {
    const doorSet = new Set(lv.doors.map(d => key(d.x, d.y))), windows = setOf(lv.windows), holes = setOf(lv.holes);
    const blocked = new Set([...lv.items.filter(i => F[i.kind].blocks).map(i => key(i.x, i.y)), ...holes]);
    for (const d of lv.doors) {                                                              // R2, U1, U2, R9, O2, R10
      const c = [d.x, d.y], ck = key(...c);
      if (!ring.has(ck) || corners.has(ck)) { say(lv, 'R2', `door ${fmt(c)} is not in a wall run`); continue; }
      const [inn, outw, along] = sides(c);
      const mate = lv.pairs.filter(p => p.some(q => key(...q) === ck)).flatMap(p => p).filter(q => key(...q) !== ck).map(q => key(...q));
      if (along.some(a => (doorSet.has(key(...a)) && !mate.includes(key(...a))) || windows.has(key(...a)))) say(lv, 'R2', `door ${fmt(c)} has no wall on both sides`);
      const style = profile.doors[d.style], street = setOf(h.street);
      if (style.fits && !style.fits.includes(lv.purpose)) say(lv, 'U1', `a ${d.style} door does not fit a ${lv.purpose}`);
      if (style.streetOnly && !(lv.n === 0 && street.has(key(...outw)))) say(lv, 'U1', `the ${d.style} door ${fmt(c)} is not a street entrance`);
      if (mate.length) {
        if (lv.n !== 0 || !profile.doubleDoors.includes(lv.purpose)) say(lv, 'U2', `double doors do not fit a ${lv.purpose} on storey ${lv.n}`);
        if (!street.has(key(...outw))) say(lv, 'U2', `no path outside the door leaf ${fmt(c)}`);
      }
      if (blocked.has(key(...inn))) say(lv, 'R9', `something stands inside door ${fmt(c)}`);
      if (lv.n === 0 && outdoorBlocked.has(key(...outw))) say(lv, 'O2', `something stands outside door ${fmt(c)}`);
      if (lv.n > 0 && !setOf(lv.ledges).has(key(...outw))) say(lv, 'R10', `door ${fmt(c)} opens onto nothing`);
    }
    for (const c of lv.windows) {                                                            // R11
      const ck = key(...c);
      if (!ring.has(ck) || corners.has(ck)) say(lv, 'R11', `window ${fmt(c)} is not in an outside wall run`);
      if (doorSet.has(ck)) say(lv, 'R9', `window and door share ${fmt(c)}`);
    }
    const rowed = new Set(lv.rows.flat().map(c => key(...c)));                               // U3
    for (const r of lv.rows) if (r.length < 2 || r.length > 3 || !profile.windowRows.includes(lv.purpose)) say(lv, 'U3', `a window row of ${r.length} does not fit a ${lv.purpose}`);
    for (const c of lv.windows) {
      const ck = key(...c);
      if (ring.has(ck) && !corners.has(ck) && !rowed.has(ck) && sides(c)[2].some(a => windows.has(key(...a)))) say(lv, 'U3', `window ${fmt(c)} touches another but is not a declared row`);
    }
    const shut = setOf(lv.shutters);                                                         // U4
    for (const c of lv.shutters) if (!windows.has(key(...c)) || lv.n !== 0) say(lv, 'U4', `shutters at ${fmt(c)} are not on a ground window`);
    const wallOf = c => c[0] === h.box[0] || c[0] === h.box[2] ? `x${c[0]}` : `y${c[1]}`;
    for (const c of lv.windows) if (shut.size && !shut.has(key(...c)) && lv.shutters.some(q => wallOf(c) === wallOf(q))) say(lv, 'U4', `window ${fmt(c)} has no shutters but others on its wall do`);
    const hard = new Set([...lv.items.filter(i => profile.underCarpet.includes(i.kind)).map(i => key(i.x, i.y)), ...holes,
      ...h.links.filter(ln => ln.lower === lv.n).map(ln => key(...ln.cell))]);
    for (const cp of lv.carpets) {                                                           // U5
      const cells = []; for (let y = cp.y0; y <= cp.y1; y++) for (let x = cp.x0; x <= cp.x1; x++) cells.push(key(x, y));
      const cs = new Set(cells);
      if (!profile.soft.includes(lv.purpose)) say(lv, 'U5', `carpet does not fit a ${lv.purpose}`);
      if (!cells.every(k => inside.has(k))) say(lv, 'U5', 'carpet runs off the floor');
      const under = sortTiles(cells.filter(k => hard.has(k)));
      if (under.length) say(lv, 'U5', `carpet lies under ${fmt(under[0])}`);
      if (lv.doors.some(d => ring.has(key(d.x, d.y)) && !corners.has(key(d.x, d.y)) && cs.has(key(...sides([d.x, d.y])[0])))) say(lv, 'U5', 'carpet lies across a doorway');
    }
    const tall = new Set(lv.items.filter(i => profile.tall.includes(i.kind)).map(i => key(i.x, i.y)));
    for (const c of lv.paintings) {                                                          // U6
      const ck = key(...c);
      if (!profile.soft.includes(lv.purpose)) say(lv, 'U6', `a painting does not fit a ${lv.purpose}`);
      if (!ring.has(ck) || corners.has(ck) || doorSet.has(ck) || windows.has(ck)) say(lv, 'U6', `painting at ${fmt(c)} is not on plain wall`);
      else if (tall.has(key(...sides(c)[0]))) say(lv, 'U6', `painting at ${fmt(c)} is hidden behind furniture`);
    }
    const sinks = lv.items.filter(i => i.kind === 'sink').map(i => [i.x, i.y]);              // P1-P3
    for (const [x, y] of sinks) {
      const ww = lv.waterWall;
      if (!ww || Math.abs(ww[0] - x) + Math.abs(ww[1] - y) !== 1 || !lv.pipes.length) say(lv, 'P1', `sink at ${fmt([x, y])} has no water pipe beside it`);
      if (!lv.drains.length || !lv.drains[0].slice(0, 1).some(([a, b]) => Math.abs(a - x) + Math.abs(b - y) === 1)) say(lv, 'P1', `sink at ${fmt([x, y])} has no drain beside it`);
      if (!near1([x, y], ring)) say(lv, 'P2', `sink at ${fmt([x, y])} is not against a wall`);
    }
    if (lv.n === 0 && profile.sinkRooms.includes(lv.purpose) && !sinks.length && !h.partial) say(lv, 'P3', `a ${lv.purpose} with no sink (call plumb), or declare a well or pump`);
    const outlets = lv.items.filter(i => i.kind === 'outlet').map(i => [i.x, i.y]);          // E1, E2, E6
    const plainWall = new Set([...ring].filter(k => !doorSet.has(k) && !windows.has(k)));
    const loads = lv.items.filter(i => profile.electric.includes(i.kind) && !ceiling(i.kind));
    const inReach = (a, b) => Math.max(Math.abs(a[0] - b[0]), Math.abs(a[1] - b[1])) <= profile.outletReach;
    for (const i of lv.items) {
      if (profile.electric.includes(i.kind) && !ceiling(i.kind) && !outlets.some(o => inReach([i.x, i.y], o))) say(lv, 'E1', `${i.kind} at ${fmt([i.x, i.y])} has no outlet within ${profile.outletReach} tiles`);
      if (profile.wallFixtures.includes(i.kind) && !near1([i.x, i.y], plainWall)) say(lv, 'E2', `${i.kind} at ${fmt([i.x, i.y])} has no plain wall to hang on`);
    }
    for (const o of outlets) if (!loads.some(i => inReach([i.x, i.y], o))) say(lv, 'E6', `outlet at ${fmt(o)} feeds nothing`);
    if (lv.n === 0 && h.electric && !lv.items.some(i => i.kind === 'fusebox')) say(lv, 'E2', 'a powered building with no fuse box');
    if (lv.n === 0 && h.electric && !lv.cables.length) say(lv, 'E2', 'no supply cable to the fuse box (call wire)');
    const ways = lv.doors.filter(d => ring.has(key(d.x, d.y)) && !corners.has(key(d.x, d.y))).map(d => sides([d.x, d.y])[0]);
    for (const i of lv.items) {                                                              // E8
      if (i.kind === 'fusebox' && ways.some(w => Math.abs(i.x - w[0]) + Math.abs(i.y - w[1]) < profile.doorClear) && inside.size > profile.fuseBoxMinFloor) say(lv, 'E8', `fuse box at ${fmt([i.x, i.y])} is beside a doorway`);
    }
    if (lv.items.some(i => ceiling(i.kind)) && h.electric && !lv.items.some(i => i.kind === 'switch')) say(lv, 'L4', 'ceiling lights with no light switch by the way in (call wire)');
    const seen = new Set(); let plan = null;                                                 // R9, L1
    for (const i of lv.items) {
      const c = [i.x, i.y], ck = key(...c);
      if (!inside.has(ck)) say(lv, 'R9', `${i.kind} at ${fmt(c)} is not on the floor inside`);
      if (ceiling(i.kind)) {
        plan ??= planLights(h, lv, g, profile);
        if (!plan.cells.some(p => key(...p) === ck)) say(lv, 'L1', `${i.kind} at ${fmt(c)} is not where the room's size puts it`);
        continue;
      }
      const onTable = profile.onTable.includes(i.kind);
      if (!onTable && seen.has(ck)) say(lv, 'R9', `two things share ${fmt(c)}`);
      if (onTable && !lv.items.some(j => F[j.kind].role === 'table' && j.x === i.x && j.y === i.y)) say(lv, 'R9', `${i.kind} at ${fmt(c)} is not on a table`);
      if (!onTable) seen.add(ck);
      if (holes.has(ck)) say(lv, 'R9', `${i.kind} at ${fmt(c)} is in a stair opening`);
    }
    if (h.partial) continue;
    const at = c => lv.items.some(i => i.x === c[0] && i.y === c[1]);
    let starts = [];
    if (lv.n === 0) {                                                                        // R1
      const street = setOf(h.street);
      const front = lv.doors.map(d => [d.x, d.y]).filter(c => ring.has(key(...c)) && !corners.has(key(...c)) && street.has(key(...sides(c)[1])));
      if (!front.length) say(lv, 'R1', 'no ground entrance opening onto a path');
      starts = front;
    }
    for (const ln of h.links) {                                                              // R3, R9
      if (ln.lower === lv.n) for (const c of new Map([[key(...ln.cell), ln.cell], [key(...ln.foot), ln.foot]]).values()) {
        if (!inside.has(key(...c))) say(lv, 'R3', `${ln.kind} at ${fmt(c)} is not inside`);
        if (at(c)) say(lv, 'R9', `something stands on the ${ln.kind} at ${fmt(c)}`);
      }
      if (ln.lower === lv.n - 1) {
        if (!inside.has(key(...ln.top)) || at(ln.top)) say(lv, 'R9', `the ${ln.kind} head at ${fmt(ln.top)} is not clear floor`);
        if (ln.kind === 'stairs') starts.push(ln.top);
      }
    }
    if (lv.n > 0 && !h.links.some(ln => ln.kind === 'stairs' && ln.lower === lv.n - 1)) say(lv, 'R3', 'no stairs up from the storey below');
    const flight = new Set(h.links.filter(ln => ln.kind === 'stairs' && ln.lower === lv.n).map(ln => key(...ln.cell)));   // no way through: they are climbed from the foot
    const walkOk = new Set([...[...inside].filter(k => !blocked.has(k) && !flight.has(k)), ...doorSet]);      // R4
    const reach = new Set(), todo = starts.map(c => key(...c)).filter(k => walkOk.has(k));
    while (todo.length) {
      const k = todo.pop(); if (reach.has(k)) continue; reach.add(k);
      const [x, y] = unkey(k);
      for (const [dx, dy] of STEPS) { const n = key(x + dx, y + dy); if (walkOk.has(n) && !reach.has(n)) todo.push(n); }
    }
    for (const d of lv.doors) if (!reach.has(key(d.x, d.y))) say(lv, 'R4', `door ${fmt([d.x, d.y])} cannot be walked to`);
    for (const ln of h.links) {
      if (ln.lower === lv.n && !reach.has(key(...ln.foot))) say(lv, 'R4', `the ${ln.kind} at ${fmt(ln.cell)} cannot be walked to`);
      if (ln.lower === lv.n - 1 && !reach.has(key(...ln.top))) say(lv, 'R4', `the ${ln.kind} head at ${fmt(ln.top)} is cut off`);
    }
    for (const i of lv.items) if (profile.used.includes(F[i.kind].role) && !reach.has(key(i.x, i.y)) && !near1([i.x, i.y], reach)) say(lv, 'R4', `${i.kind} at ${fmt([i.x, i.y])} cannot be reached`);
    const sealed = [...walkOk].filter(k => !reach.has(k) && !doorSet.has(k));
    if (sealed.length && reach.size) say(lv, 'R4', `${sealed.length} floor tiles are sealed off, e.g. ${fmt(sortTiles(sealed)[0])}`);
    const roles = lv.items.map(i => F[i.kind].role);                                         // R5, R6
    if (!Object.hasOwn(profile.purposes, lv.purpose)) say(lv, 'R5', `no known purpose ('${lv.purpose}')`);
    for (const r of profile.purposes[lv.purpose] ?? []) if (!roles.includes(r)) say(lv, 'R5', `a ${lv.purpose} needs a ${r}`);
    if (!lv.windows.length && !roles.includes('light')) say(lv, 'R6', 'no window and no lamp');
    const things = new Set(lv.items.filter(i => !profile.notFurnishing.includes(i.kind) && !ceiling(i.kind)).map(i => key(i.x, i.y)));   // R7, R11
    const floor = [...inside].filter(k => !holes.has(k));
    const share = things.size / Math.max(1, floor.length);
    if (share < 0.10) say(lv, 'R7', `barren: only ${things.size} things on ${floor.length} tiles`);
    if (share > 0.5) say(lv, 'R11', `crammed: ${things.size} things on ${inside.size} tiles`);
    const [x0, y0, x1, y1] = h.box, mx = (x0 + x1) / 2, my = (y0 + y1) / 2;
    for (const [qx, qy, nm] of [[0, 0, 'north-west'], [1, 0, 'north-east'], [0, 1, 'south-west'], [1, 1, 'south-east']]) {
      const inQ = k => { const [x, y] = unkey(k); return (x > mx) === !!qx && (y > my) === !!qy; };
      if (floor.some(inQ) && ![...things, ...flight].some(inQ)) say(lv, 'R7', `the ${nm} quarter is empty`);
    }
    for (const i of lv.items) {                                                              // R8
      if (F[i.kind].role !== 'hearth') continue;
      if (!near1([i.x, i.y], ring)) say(lv, 'R8', `${i.kind} at ${fmt([i.x, i.y])} is not against an outside wall`);
      for (const up of h.levels.slice(lv.n + 1)) if (!up.items.some(j => j.kind === 'chimney' && j.x === i.x && j.y === i.y)) say(up, 'R8', `no chimney over the ${i.kind} at ${fmt([i.x, i.y])}`);
    }
  }
  return out;
}

function yardProblems(yd, houses, profile) {
  const out = [], say = (rule, message) => out.push({ rule, where: yd.name, message, text: `${yd.name}: ${rule} ${message}` });
  const walls = new Set(), doorsOut = new Set(), inside = new Set(), shapes = houses.map(shape);
  houses.forEach((h, i) => {
    const g = shapes[i]; g.ring.forEach(k => walls.add(k)); g.inside.forEach(k => inside.add(k));
    for (const d of h.levels[0].doors) doorsOut.add(key(...g.sides([d.x, d.y])[1]));
  });
  const path = setOf(yd.path), zones = setOf(yd.zones), easements = setOf(yd.easements), sidewalks = setOf(yd.sidewalks);
  const mine = new Set(yd.props.map(p => key(p.x, p.y)));
  if (!Object.hasOwn(profile.settings, yd.setting)) say('O1', `unknown setting '${yd.setting}'`);
  if (yd.setting === 'street') houses.forEach((h, i) => {                                    // Z1
    const g = shapes[i];
    for (const d of h.levels[0].doors) {
      const c = [d.x, d.y], ck = key(...c);
      if (g.ring.has(ck) && !g.corners.has(ck) && !sidewalks.has(key(...g.sides(c)[1]))) say('Z1', `the door of ${h.name} at ${fmt(c)} does not open onto a sidewalk`);
    }
  });
  if (!yd.extent) say('G1', 'open ground not declared (call grow)');                        // G1, G3, G4
  else {
    const taken = new Set([...path, ...zones, ...mine]);
    houses.forEach((h, i) => { shapes[i].ring.forEach(k => taken.add(k)); shapes[i].inside.forEach(k => taken.add(k)); for (const d of h.levels[0].doors) taken.add(key(...shapes[i].sides([d.x, d.y])[1])); });
    let grass = 0; const got = new Set(yd.grown.map(g => key(g.x, g.y)));
    let grownOnGrass = 0;
    for (let y = 0; y < yd.extent[1]; y++) for (let x = 0; x < yd.extent[0]; x++) { const k = key(x, y); if (!taken.has(k)) { grass++; if (got.has(k)) grownOnGrass++; } }
    if (grass >= 6 && grownOnGrass < grass / 5) say('G1', `open grass is bare (${grownOnGrass} of ${grass} tiles grown)`);
    for (const g of yd.grown) {
      if (zones.has(key(g.x, g.y))) say('G4', `wild ${g.kind} in kept ground at ${fmt([g.x, g.y])}`);
      if (path.has(key(g.x, g.y))) say('G3', `${g.kind} grows on the path at ${fmt([g.x, g.y])}`);
    }
  }
  const allowed = new Set([...(profile.settings[yd.setting] ?? []), ...(Object.hasOwn(profile.settings, yd.setting) ? profile.everywhere : [])]);
  for (const p of yd.props) {
    const c = [p.x, p.y], ck = key(...c), at = `${p.kind} at ${fmt(c)}`;
    if (!Object.hasOwn(profile.props, p.kind)) { say('O4', `${at} is not an outdoor thing`); continue; }
    if (!allowed.has(p.kind)) say('O1', `a ${yd.setting} has no ${p.kind}`);
    if (walls.has(ck) || inside.has(ck)) say('O1', `${at} is on a house, not outdoors`);
    const utility = profile.utilities.includes(p.kind);
    if (utility && (!easements.has(ck) || path.has(ck))) say('S1', `${at} is not in an easement beside the street`);
    if (!utility && easements.has(ck) && !path.has(ck) && !profile.fences.includes(p.kind)) say('S5', `${at} stands in an easement`);
    if (doorsOut.has(ck)) say('O2', `${at} stands in front of a door`);
    if (path.has(ck) && !profile.onPath.includes(p.kind)) say('O2', `${at} stands on the path`);
    if (profile.props[p.kind].loose) {
      let leaning = false;
      for (let dx = -1; dx <= 1 && !leaning; dx++) for (let dy = -1; dy <= 1; dy++) { if (!dx && !dy) continue; const n = key(p.x + dx, p.y + dy); if (walls.has(n) || mine.has(n)) { leaning = true; break; } }
      if (!leaning) say('O3', `${at} stands alone in the open`);
    }
  }
  return out;
}

/** Every rule break in a set, sorted by its text. */
export function checkRoomSet(input, profileSpec) {
  const { profile, houses, yards } = validateRoomSet(input, profileSpec);
  const blocked = new Set(yards.flatMap(y => y.props.map(p => key(p.x, p.y))));
  const out = [];
  for (const h of houses) out.push(...houseProblems(h, profile, blocked));
  for (const y of yards) out.push(...yardProblems(y, houses, profile));
  const general = (rule, message, where) => out.push({ rule, ...(where ? { where } : {}), message, text: `${where ? `${where}: ` : ''}${rule} ${message}` });
  const props = yards.flatMap(y => y.props);
  const poles = props.filter(p => p.kind === 'pole').map(p => [p.x, p.y]);                  // E3
  const tanks = new Set(props.filter(p => profile.tanks.includes(p.kind)).map(p => key(p.x, p.y)));   // P1, P4
  for (const h of houses) for (const run of h.levels[0].drains) {
    const end = run[run.length - 1];
    if (!end || !tanks.has(key(...end))) general('P1', `the drain ends at ${end ? fmt(end) : 'nowhere'}, not at a septic tank or cesspit`, h.name);
  }
  if (tanks.size && !houses.some(h => h.levels[0].drains.length)) general('P4', 'a septic tank with no drain to it');
  for (const h of houses) {
    if (!h.electric) continue;
    const [x0, y0, x1, y1] = h.box;
    if (!poles.some(([px, py]) => Math.max(x0 - px, px - x1, 0) <= profile.poleSpan && Math.max(y0 - py, py - y1, 0) <= profile.poleSpan)) general('E3', 'a powered building with no pole or transformer near it', h.name);
  }
  for (let i = 0; i + 1 < poles.length; i++) {
    const [a, b] = [poles[i], poles[i + 1]];
    if (Math.max(Math.abs(a[0] - b[0]), Math.abs(a[1] - b[1])) > profile.poleSpan) general('E3', `the wire from pole ${fmt(a)} to ${fmt(b)} is longer than ${profile.poleSpan} tiles`);
  }
  if (poles.length && !houses.some(h => h.electric)) general('E6', 'poles feed nothing');
  out.sort((a, b) => a.text < b.text ? -1 : a.text > b.text ? 1 : 0);
  const rules = {}; for (const p of out) rules[p.rule] = (rules[p.rule] ?? 0) + 1;
  return { profile: profile.name, passed: !out.length, houses: houses.length, yards: yards.length, rules, problems: out };
}
