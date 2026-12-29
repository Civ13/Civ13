// A room of the hotel: who and what is in it, where everybody is at any moment, and how it is drawn from its corner.
import { Hall, STOREY } from './hall.js';
import { isQuarter, QUARTERS, turnedPieces, workTurned } from './quarter.js';
import { between, both, EAST, gaitAt, LAYERS, lengthOf, moveAt, NORTH, SOUTH, WEST, work } from './limbs.js';
import { DX, DY, FLAT, hex, LEAN, project, TILE, unproject, wayOf } from './view.js';

export { project };
const WALL = 70, FEET = 14; // a wall's height, and the middle of a standing body above its feet
const STEP = 5, ACROSS = 7, STAIRS = 9; // tenths of a second a step takes, as in the game (HOTEL_STEP)
const BLEND = 2.5; // tenths of a second from one way of moving to another
const LINEN = [0.96, 0.93, 0.87];
/** How high a seat lifts whoever sits on it, and how far it moves them towards its front. */
const SEATS = { sofa: [5, 2], sofa_left: [5, 2], sofa_right: [5, 2], sofa_one: [5, 2], armchair: [5, 2], dining_chair: [5, 1], office_chair: [6, 1], bar_stool: [11, 0], pool_lounger: [4, 2], toilet: [5, 1], bench: [5, 1] };
const GLOWS = { table_lamp: 34, floor_lamp: 50, fireplace: 18, jukebox: 36 };
const STAND = 30; // furniture pictures stand 30 up from their lower edge
/** Which side of a body shows for a direction of the room, seen from its south-west corner: along the walls it is halfway between two. */
const SIDES = { ...QUARTERS, 5: [NORTH, NORTH], 6: [EAST, EAST], 9: [WEST, WEST], 10: [SOUTH, SOUTH] };
const LYING = { 1: NORTH, 2: SOUTH, 4: EAST, 8: WEST };
export const turnedOnce = dir => ({ 1: 4, 4: 2, 2: 8, 8: 1 })[dir];

/** The pictures of the game in the painter's sheet. */
export class Art {
  things = {}; walls = {}; hall = {}; #raw = {}; #looks = new Map(); #moves = new Map(); #painted = new Map(); #asked = false;
  /** ask(path): an answer of the service. */
  constructor(painter, ask) { Object.assign(this, { painter, ask }); }

  #take(sprite, solid = false) {
    const kept = sprite.pictures.map(text => Uint8Array.from(atob(text), c => c.charCodeAt(0)));
    const drawn = kept.map(rgba => this.painter.add(rgba, sprite.width, sprite.height, solid));
    if (drawn.includes(undefined)) throw new Error('the sheet is full');
    return { width: sprite.width, height: sprite.height, dirs: Object.fromEntries(Object.entries(sprite.dirs).map(([dir, [first]]) => [dir, drawn[first]])), kept, first: Object.fromEntries(Object.entries(sprite.dirs).map(([dir, [first]]) => [dir, first])) };
  }

  /** start: the service's first answer. */
  start({ things, walls }) {
    this.#raw = { things, walls };
    this.things = Object.fromEntries(Object.entries(things).map(([name, sprite]) => [name, this.#take(sprite)]));
    this.walls = Object.fromEntries(Object.entries(walls).map(([name, sprite]) => [name, this.#take(sprite, true)]));
    this.#painted.clear();
  }

  /** Fetches the furniture that only halls have, once. It comes as one picture, cut up here. */
  async fetchHall() {
    if (this.#asked) return;
    this.#asked = true;
    try {
      const { width, height, foot, states, png } = await this.ask('hall');
      const whole = await createImageBitmap(new Blob([Uint8Array.from(atob(png), c => c.charCodeAt(0))], { type: 'image/png' }), { premultiplyAlpha: 'none', colorSpaceConversion: 'none' });
      const canvas = Object.assign(document.createElement('canvas'), { width: whole.width, height: whole.height }), pen = canvas.getContext('2d', { willReadFrequently: true });
      pen.drawImage(whole, 0, 0);
      const across = whole.width / width;
      this.hall = Object.fromEntries(states.map((name, s) => [name, { width, height, foot, dirs: {}, kept: Object.fromEntries([SOUTH, NORTH, EAST, WEST].map((dir, d) => {
        const n = s * 4 + d;
        return [dir, pen.getImageData(n % across * width, Math.floor(n / across) * height, width, height).data];
      })) }]));
      whole.close();
    } catch { this.#asked = false; setTimeout(() => this.fetchHall(), 3000); }
  }

  /** The picture of a thing turned one way: {pic, width, height, foot, rgba}, or null when there is none yet. */
  thing(kind, dir) {
    const sprite = this.things[kind];
    if (sprite) { const way = sprite.dirs[dir] ? dir : Object.keys(sprite.dirs)[0]; return { pic: sprite.dirs[way], width: sprite.width, height: sprite.height, foot: STAND, rgba: sprite.kept[sprite.first[way]] }; }
    const hall = this.hall[kind];
    if (!hall) return null;
    // Few of them are ever seen from every side, so each goes onto the sheet when it is first drawn.
    if (hall.dirs[dir] === undefined) { hall.dirs[dir] = this.painter.add(hall.kept[dir], hall.width, hall.height); if (hall.dirs[dir] === undefined) { this.#fresh(); return null; } }
    return { pic: hall.dirs[dir], width: hall.width, height: hall.height, foot: hall.foot, rgba: hall.kept[dir] };
  }

  /** The walls in a room's own colour. */
  painted(color) {
    if (!this.#painted.has(color)) {
      const paint = hex(color);
      this.#painted.set(color, Object.fromEntries(Object.entries(this.walls).map(([name, { kept, width, height }]) => {
        const rgba = kept[0].slice();
        for (let i = 0; i < rgba.length; i += 4) if (rgba[i] === 200 && rgba[i + 1] === 200 && rgba[i + 2] === 200) rgba.set(paint, i);
        return [name, this.painter.add(rgba, width, height, true)];
      })));
    }
    return this.#painted.get(color);
  }

  /** A guest's limbs, or null until they are here. */
  look(id) {
    if (!this.#looks.has(id)) {
      this.#looks.set(id, null);
      this.ask(`look?id=${id}`).then(look => {
        if (look.error) { setTimeout(() => this.#looks.delete(id), 2000); return; }
        try { this.#looks.set(id, { ...look, pieces: Object.fromEntries(Object.entries(look.pieces).map(([name, s]) => [name, this.#take(s)])), held: look.held && { ...look.held, sprite: this.#take(look.held.sprite) } }); }
        catch { this.#fresh(); }
      }, () => this.#looks.delete(id));
    }
    return this.#looks.get(id);
  }

  /** The limbs of a look from between two sides, or null when the sheet has no room for them. */
  turned(look, front, side) {
    const key = `${front} ${side}`, made = look.turned ??= {};
    if (!made[key]) {
      const pieces = turnedPieces(look.pieces, (name, way) => { const s = look.pieces[name]; return s.kept[s.first[way]]; }, front, side);
      made[key] = Object.fromEntries(Object.entries(pieces).map(([name, { rgba, width, height }]) => [name, { width, picture: this.painter.add(rgba, width, height), height }]));
      if (Object.values(made[key]).some(p => p.picture === undefined)) { this.#fresh(); return null; }
    }
    return made[key];
  }

  /** The sheet is full of clothes nobody wears any more: begin again. */
  #fresh() {
    this.painter.clear();
    this.#looks.clear();
    for (const sprite of Object.values(this.hall)) sprite.dirs = {};
    this.start(this.#raw);
  }

  /** A movement of the game, or null until it is here. */
  move(name) {
    if (!this.#moves.has(name)) {
      this.#moves.set(name, null);
      this.ask(`move?name=${encodeURIComponent(name)}`).then(move => { if (move.error) setTimeout(() => this.#moves.delete(name), 2000); else this.#moves.set(name, move); }, () => this.#moves.delete(name));
    }
    return this.#moves.get(name);
  }
}

/** Somebody in the room. hall: the building they are in, when it has storeys. */
class Guest {
  constructor(row, clock, hall = null) {
    Object.assign(this, { hall, id: row.id, name: row.name, player: row.player ?? null, look: row.look, x: row.x, y: row.y, z: row.z ?? 0, dir: row.dir, doing: row.doing ?? null, since: row.since ?? 0, on: row.on ?? null, drink: row.drink ?? null, badge: row.badge ?? null, muted: Boolean(row.muted), typing: false });
    Object.assign(this, { walks: [], act: null, tracks: [{ pose: {}, from: {} }, { pose: {}, from: {} }], changed: -100, was: null, off: [0, 0, 0], lift: 0, ahead: 0, idle: clock + 20 + Math.random() * 60, seen: null, walked: 0 });
    if (row.path) this.walk(row.path, row.at, clock);
  }

  /** Sets off along a path at a moment. Its first tile is the one they stand on or are stepping onto. */
  walk(path, start, clock) {
    const before = this.at(clock);
    let time = start;
    const steps = path.slice(1).map(([x, y, z = 0], i) => {
      const [fx, fy, fz = 0] = path[i], dx = x - fx, dy = y - fy, takes = z !== fz ? STAIRS : dx && dy ? ACROSS : STEP, step = { x: fx, y: fy, z: fz, dx, dy, dz: z - fz, time, takes };
      time += takes;
      return step;
    });
    // What was under way until then goes on: the last step to that first tile.
    this.walks = [...this.walks.filter(step => step.time < start - 0.01), ...steps];
    [this.x, this.y, this.z = 0] = path.at(-1);
    this.doing = this.on = null;
    this.#ease(before, clock);
  }

  /** What they do from now on, standing where the game says. */
  start([doing, since, x, y, dir, on, z], clock) {
    const before = this.at(clock);
    Object.assign(this, { doing: doing ?? null, since, x, y, z: z ?? 0, dir, on: on ?? null });
    this.walks = [];
    this.#ease(before, clock);
  }

  /** News comes a little late: the picture catches up instead of jumping. */
  #ease(before, clock) {
    const after = this.at(clock);
    this.off = [before.x - after.x, before.y - after.y, before.up - after.up];
    if (Math.hypot(this.off[0], this.off[1], this.off[2] / TILE) > 3) this.off = [0, 0, 0];
    this.eased = clock;
  }

  /** Where they are at a moment: {x, y, z, up, dir, walking}. z: their storey, up: how many pixels above the ground they stand. */
  at(clock) {
    const fade = this.eased === undefined ? 0 : Math.max(0, 1 - (clock - this.eased) / 4), [ox, oy, high] = this.off.map(v => v * fade), up = (x, y, z) => (this.hall?.level(x, y, z) ?? 0) + high;
    const step = this.walks.findLast(s => s.time <= clock) ?? this.walks[0];
    if (!step) return { x: this.x + ox, y: this.y + oy, z: this.z, up: up(this.x, this.y, this.z), dir: this.dir, walking: false };
    const t = Math.min(1, Math.max(0, (clock - step.time) / step.takes)), dir = wayOf(step.dx, step.dy);
    if (step === this.walks.at(-1) && t >= 1) { this.dir = dir; return { x: step.x + step.dx + ox, y: step.y + step.dy + oy, z: step.z + step.dz, up: up(step.x + step.dx, step.y + step.dy, step.z + step.dz), dir, walking: false }; }
    const climbed = this.hall ? this.hall.between([step.x, step.y, step.z], [step.x + step.dx, step.y + step.dy, step.z + step.dz], t) : 0;
    return { x: step.x + step.dx * t + ox, y: step.y + step.dy * t + oy, z: step.dz ? climbed / STOREY : step.z, up: climbed + high, dir, walking: true };
  }
}

export class Room {
  guests = new Map(); things = new Map(); plan = null; hall = null; offset = null; bell = null; chosen = null; mark = null; ghost = null;
  camera = { x: 0, y: 0, scale: 2 };
  constructor(painter, art) { Object.assign(this, { painter, art }); }

  /** The world's clock at a moment of the page, in tenths of a second. */
  clock(now = performance.now()) { return now / 100 + (this.offset ?? 0); }

  /** Takes an answer of the service. on(what, ...) hears of what the page shows itself. */
  take(news, on) {
    const offset = news.now - performance.now() / 100;
    // The quickest answer is nearest the truth; slowly forgotten in case the clocks drift.
    this.offset = this.offset === null || Math.abs(offset - this.offset) > 20 ? offset : Math.max(offset, this.offset - 0.02);
    const clock = this.clock();
    if (news.whole) {
      this.plan = news.whole;
      this.hall = this.plan.storeys > 1 ? new Hall(this.plan, matchMedia('(prefers-reduced-motion: reduce)').matches) : null;
      if (this.hall) this.art.fetchHall();
      // A hall has so many things that they come kind by kind.
      const things = this.hall ? Object.entries(this.plan.things).flatMap(([kind, rows]) => rows.map(([id, x, y, z, dir, on]) => ({ id, kind, x, y, z, dir, on }))) : this.plan.things;
      this.things = new Map(things.map(thing => [thing.id, thing]));
      const before = this.guests;
      this.guests = new Map(news.whole.guests.map(row => [row.id, new Guest(row, clock, this.hall)]));
      for (const [id, guest] of this.guests) if (before.get(id)) guest.tracks = before.get(id).tracks;
      this.#note();
      on('whole');
      return;
    }
    for (const [, what, id, ...rest] of news.events) {
      const guest = this.guests.get(id);
      if (what === 'in') this.guests.set(id.id, new Guest(id, clock, this.hall));
      else if (what === 'thing' || what === 'thing_add') { this.things.set(id.id, id); this.#note(); }
      else if (what === 'thing_remove') { this.things.delete(id); if (this.picked === id) this.picked = null; this.#note(); }
      else if (what === 'room_meta') { if (this.plan && id) Object.assign(this.plan, id); }
      else if (what === 'radio') { if (this.plan) this.plan.radio_station = id; }
      else if (what === 'ttt') { if (this.plan) this.plan.game = { ...(this.plan.game ?? {}), ttt: id }; }
      else if (what === 'cards') { if (this.plan) this.plan.game = { ...(this.plan.game ?? {}), cards: { ...(this.plan.game?.cards ?? {}), [rest[0]]: rest[1] } }; }
      else if (what === 'jukebox') { if (this.plan) this.plan.jukebox = id; }
      else if (what === 'dance_prompt') { if (this.plan) this.plan.dance_prompt = id ? { dance: id, ends_at: rest[0] } : null; }
      else if (what === 'lights') { if (this.hall) this.hall.lights = id; }
      else if (what === 'ring') this.bell = { thing: id, time: clock };
      else if (what === 'piano' || what === 'dice' || what === 'dance_match') { /* handled by page callback */ }
      else if (!guest) continue;
      else if (what === 'out') this.guests.delete(id);
      else if (what === 'walk') guest.walk(rest[0], rest[1], clock);
      else if (what === 'do') guest.start(rest, clock);
      else if (what === 'act') guest.act = { name: rest[0], time: Math.max(rest[1], clock - 3) };
      else if (what === 'look') guest.look = rest[0];
      else if (what === 'name') guest.name = rest[0];
      else if (what === 'typing') guest.typing = Boolean(rest[0]);
      else if (what === 'badge') guest.badge = rest[0] ?? null;
      else if (what === 'drink') guest.drink = rest[0] ?? null;
      else if (what === 'muted') guest.muted = Boolean(rest[0]);
      on(what, id, ...rest);
    }
  }

  /** Notes which tiles things stand on. */
  #note() {
    if (this.hall) { this.hall.furnish([...this.things.values()], thing => this.tiles(thing), thing => this.beside(thing)); return; }
    this.taken = new Map();
    for (const thing of this.things.values()) for (const [x, y] of this.tiles(thing)) this.taken.set(`${x},${y}`, thing);
  }

  /** How far the other half of a thing two tiles wide lies from its own tile: on its left. */
  beside({ kind, dir }) { return (this.kinds?.[kind]?.[3] ?? 1) > 1 ? [-DY[dir], DX[dir]] : [0, 0]; }
  tiles(thing, x = thing.x, y = thing.y, dir = thing.dir) {
    const [ox, oy] = this.beside({ kind: thing.kind, dir });
    return [[x, y], ...((this.kinds?.[thing.kind]?.[2] ?? 1) > 1 ? [[x - DX[dir], y - DY[dir]]] : []), ...(ox || oy ? [[x + ox, y + oy]] : [])];
  }
  inside(x, y) { return x >= 1 && y >= 1 && x <= this.plan.width && y <= this.plan.depth; }
  free(x, y, z = 0) { return this.hall ? this.hall.free(x, y, z) : this.inside(x, y) && !this.taken.has(`${x},${y}`); }

  /** Whether a thing would fit there, as far as the page can tell. The game has the last word. */
  fits(thing, x, y, dir) {
    if (this.kinds?.[thing.kind]?.[1] === 'seat' && !this.inside(x + DX[dir], y + DY[dir])) return false;
    return this.tiles(thing, x, y, dir).every(([tx, ty]) => this.inside(tx, ty) && [undefined, thing].includes(this.taken.get(`${tx},${ty}`)) && ![...this.guests.values()].some(g => g.x === tx && g.y === ty));
  }

  /** The tile a key leads somebody to, [x, y, storey], or null. */
  step(who, dx, dy) {
    const at = who.at(this.clock());
    if (this.hall) return this.hall.step(at, dx, dy);
    for (const [a, b] of [[2 * dx, 2 * dy], [dx, dy], [dx, 0], [0, dy]]) { const x = Math.round(at.x) + a, y = Math.round(at.y) + b; if (this.free(x, y)) return [x, y, 0]; }
    return null;
  }

  // ---- The picture ----

  /** Shows the whole room, or as much as fits around somebody. width, height: of the picture; the room keeps clear of rims. */
  frame(me, width, height, zoom, rims, ease = 1) {
    const { width: w, depth: d } = this.plan, wide = (w + d) * TILE * LEAN + 24, high = (w + d) * TILE * LEAN * FLAT + WALL + 24;
    const roomy = height - rims.top - rims.bottom, dpr = Math.max(1, devicePixelRatio), all = Math.min(width / wide, roomy / high);
    const scale = Math.min(6 * dpr, all >= 1.15 * dpr ? all : 1.7 * dpr) * zoom;
    const [left] = project(0.5, d + 0.5), [right] = project(w + 0.5, 0.5), [, low] = project(0.5, 0.5), top = project(w + 0.5, d + 0.5)[1] + (this.hall ? STOREY * (this.plan.storeys - 1) : WALL);
    const at = me?.at(this.clock()), [mx, my] = at ? project(at.x, at.y, at.up + 20) : [(left + right) / 2, (low + top) / 2];
    const fit = (want, from, to, room) => to - from <= room ? (from + to) / 2 : Math.min(to - room / 2, Math.max(from + room / 2, want));
    const x = fit(mx + (this.pan?.[0] ?? 0), left - 12, right + 12, width / scale), y = fit(my + (this.pan?.[1] ?? 0), low - 12, top + 12, roomy / scale) + (rims.top - rims.bottom) / 2 / scale;
    this.viewer = at ?? null;
    this.camera = { scale: this.camera.scale + (scale - this.camera.scale) * ease, x: this.camera.x + (x - this.camera.x) * ease, y: this.camera.y + (y - this.camera.y) * ease };
  }

  /** Where a point of the picture is on the canvas, in its pixels. */
  shown(x, y) { const { canvas } = this.painter, c = this.camera; return [canvas.width / 2 + (x - c.x) * c.scale, canvas.height / 2 - (y - c.y) * c.scale]; }
  #under(px, py) { const { canvas } = this.painter, c = this.camera; return [(px - canvas.width / 2) / c.scale + c.x, (canvas.height / 2 - py) / c.scale + c.y]; }

  /** The tile at a point of the canvas. */
  tileAt(px, py) { return unproject(...this.#under(px, py)).map(Math.round); }

  /** What is at a point of the canvas: {guest}, {thing} or {tile}. */
  hit(px, py) {
    const [sx, sy] = this.#under(px, py), shown = [];
    const drawn = (thing, up) => { // whether the thing's picture has something at that point
      const art = this.art.thing(thing.kind, thing.dir);
      if (!art) return false;
      const [x, y] = project(thing.x, thing.y, up), left = Math.floor(sx - x + art.width / 2), down = Math.floor(art.height - (sy - y + art.foot));
      return left >= 0 && down >= 0 && left < art.width && down < art.height && art.rgba[(down * art.width + left) * 4 + 3] > 60;
    };
    if (this.hall) {
      const hit = this.hall.hit(sx, sy, this.guests.values(), (thing, x, y, up) => drawn(thing, up));
      return hit.flight ? { tile: this.hall.ends(hit.flight)[this.viewer?.z > hit.flight.z ? 0 : 1] } : hit;
    }
    for (const guest of this.guests.values()) if (guest.seen) {
      const [gx, gy] = guest.seen;
      if (Math.abs(sx - gx) < 9 && sy > gy - 2 && sy < gy + 32) shown.push([guest.depth, { guest }]);
    }
    for (const thing of this.things.values()) if (drawn(thing, 0)) shown.push([thing.x + thing.y, { thing }]);
    shown.sort((a, b) => a[0] - b[0]);
    return shown[0]?.[1] ?? { tile: this.tileAt(px, py) };
  }

  #flat(x, y, w, d, [r, g, b], alpha = 1, up = 0) {
    const R = this.painter.white, [ox, oy] = project(x, y, up), [ax, ay] = project(1, 0), [bx, by] = project(0, 1), a = w / R.w, c = d / R.h;
    this.painter.piece({ ...R, x: 0, y: 0 }, [ax * a, bx * c, ox, ay * a, by * c, oy], r, g, b, alpha);
  }

  #shell(p, plan) {
    const [ax, ay] = project(1 / TILE, 0), [bx, by] = project(0, 1 / TILE);
    const floorWall = this.art.walls[plan.floor] ?? this.art.walls.boards ?? Object.values(this.art.walls)[0];
    const floor = floorWall.dirs[SOUTH] ?? Object.values(floorWall.dirs)[0];
    // The edge of the floor, cut open towards the viewer.
    const { width: w, depth: d } = plan;
    for (const [from, to, shade] of [[[0.5, 0.5], [0.5, d + 0.5], 0.42], [[0.5, 0.5], [w + 0.5, 0.5], 0.34]]) {
      const a = project(...from), b = project(...to), R = p.white;
      p.piece({ ...R, x: 0, y: 0 }, [(b[0] - a[0]) / R.w, 0, a[0], (b[1] - a[1]) / R.w, 9 / R.h, a[1] - 9], shade, shade * 0.78, shade * 0.62);
    }
    for (let x = 1; x <= w; x++) for (let y = 1; y <= d; y++) {
      const [ox, oy] = project(x - 0.51, y - 0.51), wide = 1.02;
      p.piece({ ...floor, x: 0, y: 0 }, [ax * wide, bx * wide, ox, ay * wide, by * wide, oy]);
    }
    for (const [x, y, rw, rd, color, edge] of plan.rugs ?? []) {
      const [r, g, b] = hex(color).map(v => v / 255), [er, eg, eb] = hex(edge).map(v => v / 255);
      this.#flat(x - 0.42, y - 0.42, rw - 0.16, rd - 0.16, [r * 0.82, g * 0.82, b * 0.82]);
      this.#flat(x - 0.34, y - 0.34, rw - 0.32, rd - 0.32, [er, eg, eb]);
      this.#flat(x - 0.28, y - 0.28, rw - 0.44, rd - 0.44, [r, g, b]);
    }
    const walls = this.art.painted(plan.wall), on = Object.fromEntries((plan.walls ?? []).map(([side, at, name]) => [`${side}${at}`, name])), tall = WALL / 64;
    for (let y = d; y >= 1; y--) {
      const [ox, oy] = project(w + 0.5, y + 0.5);
      p.piece({ ...(walls[on[`e${y}`] ?? 'plain'] ?? walls.plain), x: 0, y: 0 }, [-bx * 1.01, 0, ox, -by * 1.01, tall, oy], 0.84, 0.84, 0.88);
    }
    for (let x = 1; x <= w; x++) {
      const [ox, oy] = project(x - 0.5, d + 0.5);
      p.piece({ ...(walls[on[`n${x}`] ?? 'plain'] ?? walls.plain), x: 0, y: 0 }, [ax * 1.01, 0, ox, ay * 1.01, tall, oy]);
    }
    // The tops of the walls, and where they meet the floor a little shade.
    const lay = (x, y, lw, ld, color, height, alpha = 1) => {
      const R = p.white, [ox, oy] = project(x, y, height);
      p.piece({ ...R, x: 0, y: 0 }, [ax * TILE * lw / R.w, bx * TILE * ld / R.h, ox, ay * TILE * lw / R.w, by * TILE * ld / R.h, oy], ...color, alpha);
    };
    lay(0.5, d + 0.5, w + 0.2, 0.2, LINEN, WALL);
    lay(w + 0.5, 0.5, 0.2, d + 0.2, LINEN.map(v => v * 0.92), WALL);
    lay(0.5, d + 0.3, w, 0.2, [0, 0, 0], 0, 0.13);
    lay(w + 0.3, 0.5, 0.2, d - 0.2, [0, 0, 0], 0, 0.13);
  }

  #thing(p, thing, clock, tint = [1, 1, 1], alpha = 1, up = 0) {
    const art = this.art.thing(thing.kind, thing.dir);
    if (!art) return;
    const [x, y] = project(thing.x, thing.y, up), ringing = this.bell && this.bell.thing === thing.id ? clock - this.bell.time : 99, shake = ringing < 6 ? Math.sin(ringing * 9) * (1 - ringing / 6) : 0;
    p.piece(art.pic, [1, 0, x - art.width / 2 + shake, 0, 1, y - art.foot], tint[0], tint[1], tint[2], alpha);
    const plays = (thing.kind === 'radio' && thing.on) || (thing.kind === 'jukebox' && (thing.on || this.plan?.jukebox?.current));
    if (plays) for (let i = 0; i < 2; i++) {
      const t = (clock / 14 + i / 2) % 1, R = p.white; // notes that rise from it
      const nx = x + 5 + Math.sin(t * 6 + i * 2) * 4 + i * 4, ny = y + 24 + t * 20, fade = Math.min(1, (1 - t) * 2) * Math.min(1, t * 6);
      p.piece({ ...R, x: 0, y: 0 }, [1.5, 0, nx, 0, 1, ny], 0.98, 0.85, 0.5, fade);
      p.piece({ ...R, x: 0, y: 0 }, [0.4, 0, nx + 2.2, 0, 3, ny], 0.98, 0.85, 0.5, fade);
    }
  }

  /** The pose of a guest for one side they are seen from, eased over from what they did before. track keeps it: {pose, from}. */
  #pose(guest, track, side, clock, doing, move, walking) {
    let pose = {}, facing = side;
    if (move && walking) pose = gaitAt(move, side, guest.walked);
    else if (move) ({ pose, facing } = moveAt(move, side, doing.startsWith('dance:') ? clock - guest.since : Math.max(0, clock - guest.changed), track.from) ?? { pose: {}, facing: side });
    const act = guest.act && this.art.move(guest.act.name);
    if (act) {
      const length = lengthOf(act), age = clock - guest.act.time;
      if (age <= length + BLEND) pose = between(pose, moveAt(act, facing, Math.min(age, length - 0.001), pose).pose, age > length ? 1 - (age - length) / BLEND : 1, Boolean(doing));
    }
    const fresh = Math.min(1, (clock - guest.changed) / BLEND);
    if (fresh < 1) pose = between(track.from, pose, fresh * fresh * (3 - 2 * fresh));
    track.pose = pose;
    return facing;
  }

  /** Works out how a guest stands, and draws them. */
  #guest(p, guest, clock, light = [1, 1, 1], alpha = 1) {
    const at = guest.at(clock), look = this.art.look(guest.look), thing = guest.on && !at.walking ? this.things.get(guest.on) : null;
    const lying = !at.walking && guest.doing === 'lie' && thing, moved = guest.last ? Math.hypot(at.x - guest.last[0], at.y - guest.last[1]) * TILE : 0;
    const sides = lying ? [LYING[at.dir], LYING[at.dir]] : SIDES[at.dir] ?? SIDES[SOUTH];
    guest.last = [at.x, at.y];
    if (moved < 40) guest.walked += moved;
    // The movement under way: walking, what they do, or standing with now and then a small one of their own.
    const doing = at.walking ? 'walk' : guest.doing && guest.doing !== 'lie' ? guest.doing : null, move = doing && this.art.move(doing), dancing = doing?.startsWith('dance:');
    const now = `${doing} ${lying ? 1 : 0} ${at.walking ? '' : guest.since}`;
    if (guest.was !== now) { guest.was = now; guest.changed = clock; for (const track of guest.tracks) track.from = track.pose; }
    if (!dancing && !lying && !guest.act && clock > guest.idle) {
      const small = ['breathe', 'breathe', 'look round', ...(doing ? [] : ['shift weight'])];
      guest.act = { name: small[Math.floor(Math.random() * small.length)], time: clock };
      guest.idle = clock + 50 + Math.random() * 90;
    }
    if (guest.act) {
      const act = this.art.move(guest.act.name);
      if (clock - guest.act.time > (act ? lengthOf(act) + BLEND : 20)) guest.act = null;
    }
    const faced = guest.tracks.map((track, i) => this.#pose(guest, track, sides[i], clock, doing, move, at.walking)), [one, two] = guest.tracks.map(track => track.pose);
    const quarter = isQuarter(...faced), swapped = quarter && Boolean(faced[0] & (EAST | WEST)); // a turn in a dance swaps the two
    const [front, side] = swapped ? [faced[1], faced[0]] : faced, [ahead, aside] = swapped ? [two, one] : [one, two], facing = quarter ? side : front;
    // Steps over the floor, which goes away from us less far than across.
    const steps = way => quarter ? ((ahead[way] ?? 0) + (aside[way] ?? 0)) * LEAN : ahead[way] ?? 0, px = steps('x'), py = steps('y') * FLAT;
    const [high, along] = thing && guest.doing === 'sit' ? SEATS[thing.kind] ?? [5, 1] : [0, 0], settle = Math.min(1, (clock - guest.changed) / 3);
    guest.lift += (high - guest.lift) * Math.max(settle * 0.4, settle === 1);
    guest.ahead += (along / TILE - guest.ahead) * Math.max(settle * 0.4, settle === 1);
    const dir = at.dir, [sx, sy] = project(at.x + (DX[dir] ?? 0) * guest.ahead, at.y + (DY[dir] ?? 0) * guest.ahead, at.up);
    guest.stands = at;
    guest.seen = [sx, sy + guest.lift];
    if (!look || !alpha) return;
    let middle = [1, 0, sx + px, 0, 1, sy + FEET + guest.lift + py];
    if (lying) {
      // On their back along the bed, the head at its far end.
      const [hx, hy] = project(at.x - (DX[dir] ?? 0) * 0.62, at.y - (DY[dir] ?? 0) * 0.62, at.up), [fx, fy] = project(at.x, at.y, at.up), turn = Math.atan2(hx - fx, hy - fy), c = Math.cos(turn), s = Math.sin(turn);
      middle = [c, s, hx, -s, c, hy + 15];
      guest.seen = [hx, hy + 6];
    } else if (!thing) p.piece(p.soft, [0.42, 0, sx - 10 + px, 0, 0.24, sy - 6 + py], 0, 0, 0, (1 - Math.min(0.6, (ahead.hop ?? 0) / 20)) * alpha);
    const acting = guest.act && !['breathe', 'look round', 'shift weight'].includes(guest.act.name), held = look.held && !(move?.free && dancing) ? look.held : null;
    const over = held && !quarter && acting && (facing === NORTH || facing === WEST), sight = over ? (facing === NORTH ? SOUTH : EAST) : facing, hold = held?.holds[sight];
    const worn = { hem: look.hem, wide: look.wide, holds: hold ? { r: over ? [-hold[0], hold[1]] : hold } : {}, over: over ? 'r' : null, level: held ? 'r' : null, grip: move?.grip ?? 1, wrist: move?.wrist ?? null };
    const parts = quarter ? workTurned(ahead, front, aside, side, worn) : work(ahead, facing, worn), turned = quarter && this.art.turned(look, front, side);
    if (quarter && !turned) return;
    const whole = both(parts.body, middle), bright = this.chosen === guest.id ? 1.12 : 1;
    for (const [piece, shade] of LAYERS[facing]) {
      const inHand = piece === 'r_held', picture = piece.endsWith('held') ? (inHand ? held?.sprite : null) : look.pieces[piece];
      if (!picture) continue;
      const m = both(parts[piece], whole), half = picture.width / 2, lx = inHand ? held.x - 16 : -half, ly = inHand ? held.y - 16 : -picture.height / 2, tint = (quarter ? (1 + shade) / 2 : shade) * bright;
      p.piece(quarter && !inHand ? turned[piece].picture : picture.dirs[inHand ? sight : facing], [m[0], m[1], m[2] + m[0] * lx + m[1] * ly, m[3], m[4], m[5] + m[3] * lx + m[4] * ly], Math.min(1, tint * light[0]), Math.min(1, tint * light[1]), Math.min(1, tint * light[2]), alpha);
    }
  }

  /** How far from the viewer a guest is among the things of the room. */
  #deep(guest, at) {
    const on = guest.on && !at.walking && this.things.get(guest.on);
    // Whoever sits with their back to the viewer is behind the back of the chair. A stool has none.
    guest.depth = at.x + at.y + (on ? (guest.doing === 'sit' && !['bar_stool', 'bench', 'toilet'].includes(on.kind) && on.dir & (NORTH | EAST) ? 0.01 : -0.01) : -0.02);
  }

  /** Draws a room of several storeys. */
  #hall(p, now, clock) {
    const { hall } = this, spent = this.drew === undefined || now - this.drew > 1000 || hall !== this.drawn ? null : now - this.drew;
    Object.assign(this, { drew: now, drawn: hall });
    const guests = [...this.guests.values()].map(guest => { const at = guest.at(clock); this.#deep(guest, at); return { guest, at, depth: guest.depth }; });
    hall.look(this.viewer ?? guests[0]?.at ?? { x: 11, y: 2, z: 0 }, spent);
    const age = this.mark ? (now - this.mark.time) / 500 : 1;
    if (age >= 1) this.mark = null;
    const mark = this.mark && { ...this.mark, show: up => this.#flat(this.mark.x - 0.42 + age * 0.1, this.mark.y - 0.42 + age * 0.1, 0.84 - age * 0.2, 0.84 - age * 0.2, [1, 0.97, 0.88], 0.5 * (1 - age), up) };
    hall.draw(p, clock, spent, guests, { thing: (p, thing, alpha, tint, up) => this.#thing(p, thing, clock, tint, alpha, up), guest: (p, guest, alpha, tint) => this.#guest(p, guest, clock, tint, alpha) }, mark);
  }

  /** Draws the room as it is at this moment. */
  draw(now = performance.now()) {
    const p = this.painter, clock = this.clock(now), plan = this.plan;
    p.begin(this.hall ? [15, 15, 24] : [18, 30, 36], this.camera);
    if (this.hall) this.#hall(p, now, clock);
    else if (plan) {
      this.#shell(p, plan);
      if (this.mark) {
        const age = (now - this.mark.time) / 500;
        if (age < 1) this.#flat(this.mark.x - 0.42 + age * 0.1, this.mark.y - 0.42 + age * 0.1, 0.84 - age * 0.2, 0.84 - age * 0.2, [1, 0.97, 0.88], 0.5 * (1 - age));
        else this.mark = null;
      }
      const order = [];
      for (const thing of this.things.values()) {
        const [x, y] = project(thing.x, thing.y);
        if (!['bed'].includes(thing.kind)) p.piece(p.soft, [0.8, 0, x - 19, 0, 0.5, y - 12], 0, 0, 0, 0.8);
        if (thing !== this.ghost?.thing) order.push([thing.x + thing.y, () => this.#thing(p, thing, clock, thing.id === this.picked ? [1, 0.9, 0.6] : undefined)]);
      }
      for (const guest of this.guests.values()) {
        this.#deep(guest, guest.at(clock));
        order.push([guest.depth, () => this.#guest(p, guest, clock)]);
      }
      order.sort((a, b) => b[0] - a[0]);
      for (const [, show] of order) show();
      for (const thing of this.things.values()) if ((thing.on || thing.kind === 'fireplace') && GLOWS[thing.kind]) {
        const [x, y] = project(thing.x, thing.y, GLOWS[thing.kind]);
        p.piece(p.glow, [2.4, 0, x - 57, 0, 1.9, y - 45], 1, 0.76, 0.42, 0.2, true);
      }
      if (this.ghost) {
        const { thing, x, y, dir, fits } = this.ghost, color = fits ? [0.45, 0.85, 0.6] : [0.95, 0.4, 0.35];
        for (const [tx, ty] of this.tiles(thing, x, y, dir)) this.#flat(tx - 0.46, ty - 0.46, 0.92, 0.92, color, 0.45);
        this.#thing(p, { ...thing, x, y, dir }, clock, fits ? [0.85, 1, 0.88] : [1, 0.6, 0.55], 0.85);
      }
    }
    p.end();
  }
}
