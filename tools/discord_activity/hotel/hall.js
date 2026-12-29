// A hall of several storeys (the Rave Hall, code/modules/hotel/hotel_hall.dm): which part of the building shows to somebody
// inside it, its floors, walls, doors, galleries and stairs, its lights, and what lies at a point of the picture.
//
// Somebody sees their own storey and those below it. Of the storeys above only the galleries across the hall show, never
// one that would hide them. Walls stand up behind the room they are in and are cut low in front of it.
// The lights are meant to be calm: nothing flashes, and no colour or beam changes faster than a slow breath.
import { EAST, NORTH, SOUTH, WEST } from './limbs.js';
import { DX, DY, FLAT, hex, LEAN, project, TILE, unproject } from './view.js';

export const STOREY = 64; // how high one is, in pixels
const STUB = 14, DECK = 10, RAIL = 14, FASCIA = 11, PARAPET = 18, STEPS = 8;
const PER_TILE = 2 * TILE * LEAN * FLAT; // pixels the ground goes up the picture for one tile further both ways
const AIR = 0, WALL = 1, FLOOR = 2, DOOR = 3, HOLE = 4, LOW = 5; // LOW: a parapet
const NEAR = 0, NORTHERN = 1, EASTERN = 2, BEHIND = 3; // parts of a storey: the galleries across the hall, and what lies behind its north wall
const EASE = 130, SLOW = 1100; // milliseconds that walls and storeys, and the colours of the light, take for most of a change

const part = v => v.map(c => c / 255);
const HALL_LIGHT = [0.68, 0.66, 0.8], NIGHT = [0.66, 0.7, 0.86], INDOORS = [1, 0.97, 0.94];
const DARK = part([33, 30, 41]), ROOF = part([50, 52, 60]), OUTSIDE = part([66, 58, 74]), RAILING = part([86, 84, 104]), GLASS = part([150, 176, 204]);
/** Walls by the floor of the room in front of them. */
const PLASTER = { a: [90, 102, 134], b: [130, 112, 100], c: [120, 124, 132], k: [104, 104, 118], p: [104, 88, 128], r: [128, 86, 94], t: [84, 118, 122] };
const HALL_WALL = part([74, 54, 92]), WOOD = part([104, 76, 62]), NIGHT_PANE = part([40, 54, 86]), LIT_PANE = part([196, 158, 110]);
const TREAD = part([98, 100, 116]), RISER = part([64, 64, 78]), SIDE = part([54, 54, 66]);
const AMBER = hex('#E0934A'), ROSE = hex('#C64B9A'), VIOLET = hex('#7A5CFF'), SEA = hex('#22A6C8'), INDIGO = hex('#4A62E0');
/** The looks of the light desk: the two colours a lamp goes between (its own, where null), and how strong the lamps are. */
const LOOKS = [{ two: null, power: 1 }, { two: [AMBER, ROSE], power: 1 }, { two: [SEA, INDIGO], power: 1 }, { two: [[232, 196, 150], AMBER], power: 0.55, more: 0.16 }];
/** Things that shine a little: how high, how wide and in which colour. */
const SHINE = {
  bottle_shelf: [30, 1.3, [224, 150, 84], 0.2], wine_shelf: [30, 1.3, [224, 150, 84], 0.2], minibar: [26, 1.1, [224, 150, 84], 0.16],
  drinks_machine: [26, 1.1, [220, 150, 150], 0.17], snack_machine: [26, 1.1, [140, 210, 214], 0.17], arcade: [26, 1, [120, 170, 230], 0.18], jukebox: [30, 1.5, [255, 194, 107], 0.2],
};
const smooth = t => { const c = Math.min(1, Math.max(0, t)); return c * c * (3 - 2 * c); };
const wave = (t, seconds, phase) => Math.sin(t / 10 / seconds * 2 * Math.PI + phase);

export class Hall {
  things = [[]]; lamps = [];
  /** plan: the room as the service tells of it. calm: whether the page was asked for less motion. */
  constructor(plan, calm = false) {
    const { width, depth, storeys, look, flights, paint, rig } = plan;
    Object.assign(this, { plan, width, depth, storeys, calm, W: width + 2, flights: flights.map(([x, y, z, dir]) => ({ x, y, z, dir })) });
    this.size = this.W * (depth + 2);
    this.letters = look.map(rows => rows.slice().reverse().join(''));
    this.kind = this.letters.map((text, z) => Uint8Array.from(text, ch => ch === ' ' ? AIR : '#=G'.includes(ch) ? WALL : ch === '+' ? DOOR : ch === '~' ? LOW : FLOOR));
    for (const { x, y, z } of this.flights) this.kind[z + 1][this.cell(x, y)] = HOLE;
    this.paint = Object.fromEntries(Object.entries(paint).map(([letter, color]) => [letter, part(hex(color))]));
    this.#rooms();
    this.#parts();
    this.fade = look.map((_, z) => z ? 0 : 1);
    this.far = [0, 0]; // how much of the northern and the eastern galleries above shows
    this.tall = this.kind.map(cells => new Float32Array(cells.length).fill(STUB));
    this.lamps = rig.filter(([what]) => what === 'mover').map(([, x, y, z, way, one, two], i) => ({ x, y, z, way, own: [hex(one), hex(two)], i, color: null }));
    this.rig = rig;
    this.lights = plan.lights ?? 0;
    this.#floors();
    this.#build();
  }

  cell(x, y) { return y * this.W + x; }
  /** What a tile is. Outside the building it is open air. */
  at(x, y, z) { return x < 0 || y < 0 || x >= this.W || y > this.depth + 1 ? AIR : this.kind[z]?.[y * this.W + x] ?? AIR; }
  #letter(x, y, z) { return this.letters[z][y * this.W + x]; }
  #deck(x, y, z) { return z === 0 && x > 0 && 'sv'.includes(this.#letter(x, y, 0) ?? ' '); }

  /** Which tiles belong together: those of one room of the building, on one storey. */
  #rooms() {
    this.room = this.kind.map(cells => new Uint16Array(cells.length));
    this.open = new Set(); // the rooms that lie round the open hall
    let count = 0;
    this.kind.forEach((cells, z) => {
      for (let from = 0; from < cells.length; from++) {
        if (this.room[z][from] || (cells[from] !== FLOOR && cells[from] !== HOLE)) continue;
        const todo = [from], id = ++count;
        this.room[z][from] = id;
        while (todo.length) {
          const c = todo.pop();
          if (z === 0 ? this.letters[0][c] === 's' : z < this.storeys - 1 && [1, -1, this.W, -this.W].some(d => cells[c + d] === AIR)) this.open.add(id);
          for (const next of [c + 1, c - 1, c + this.W, c - this.W]) if (!this.room[z][next] && (cells[next] === FLOOR || cells[next] === HOLE)) { this.room[z][next] = id; todo.push(next); }
        }
      }
    });
  }

  /** Which part of its storey each tile is in. */
  #parts() {
    this.part = this.kind.map(cells => new Uint8Array(cells.length));
    let north = 0; // the hall's north wall
    for (let z = 1; z < this.storeys - 1; z++) {
      let east = 0, top = 0;
      for (let y = 1; y <= this.depth; y++) for (let x = 1; x <= this.width; x++) if (this.at(x, y, z) === AIR) { east = Math.max(east, x); top = Math.max(top, y); }
      for (let c = 0; c < this.size; c++) if (this.open.has(this.room[z][c])) {
        const x = c % this.W, y = Math.floor(c / this.W);
        this.part[z][c] = y > top ? NORTHERN : x > east ? EASTERN : NEAR;
        north = Math.max(north, y + 1);
      }
    }
    this.kind.forEach((cells, z) => {
      const own = this.part[z].slice();
      for (let c = 0; c < this.size; c++) {
        const x = c % this.W, y = Math.floor(c / this.W);
        if (y > north) this.part[z][c] = BEHIND;
        else if ([WALL, DOOR].includes(cells[c])) this.part[z][c] = Math.min(...[c - 1, c - this.W, c - this.W - 1].map(n => (x && y && own[n]) || 9)) % 9;
      }
    });
  }

  // ---- Where people walk ----

  /** Notes which tiles things stand on, and puts them in the picture. tiles(thing): the tiles it stands on. */
  furnish(things, tiles, wide) {
    this.taken = new Map();
    this.things = this.kind.map(() => []);
    for (const thing of things) {
      for (const [x, y] of tiles(thing)) this.taken.set(this.cell(x, y) + thing.z * this.size, thing);
      const [ox, oy] = wide(thing);
      this.things[thing.z].push({ depth: thing.x + thing.y + (ox + oy) / 2, x: thing.x, y: thing.y, thing });
    }
    for (const list of this.things) list.sort((a, b) => b.depth - a.depth);
    this.#merge();
  }

  /** Whether somebody can walk to a tile. */
  free(x, y, z = 0) {
    const kind = this.at(x, y, z), c = this.cell(x, y);
    return (kind === FLOOR || kind === DOOR) && !'lv'.includes(this.letters[z][c]) && !this.taken?.has(c + z * this.size) && !this.flights.some(f => f.x === x && f.y === y && f.z === z);
  }

  /** The two ends of a flight: [x, y, storey] below and above. */
  ends({ x, y, z, dir }) { return [[x - DX[dir], y - DY[dir], z], [x + DX[dir], y + DY[dir], z + 1]]; }

  /** Where a key leads somebody from where they are, or null. */
  step(at, dx, dy) {
    const x = Math.round(at.x), y = Math.round(at.y), on = at.z % 1 && this.flights.find(f => f.x === x && f.y === y && f.z === Math.floor(at.z));
    if (on) { const along = dx * DX[on.dir] + dy * DY[on.dir]; return along ? this.ends(on)[along > 0 ? 1 : 0] : null; }
    const z = Math.round(at.z);
    for (const [a, b] of [[dx, dy], [dx, 0], [0, dy]]) for (const flight of (a || b) ? this.flights : []) {
      const [low, high] = this.ends(flight), up = a === DX[flight.dir] && b === DY[flight.dir], down = a === -DX[flight.dir] && b === -DY[flight.dir];
      if (up && low[0] === x && low[1] === y && low[2] === z) return high;
      if (down && high[0] === x && high[1] === y && high[2] === z) return low;
    }
    for (const [a, b] of [[2 * dx, 2 * dy], [dx, dy], [dx, 0], [0, dy]]) if ((a || b) && this.free(x + a, y + b, z) && (Math.abs(a) < 2 && Math.abs(b) < 2 || this.free(x + a / 2, y + b / 2, z))) return [x + a, y + b, z];
    return null;
  }

  /** How high the floor of a tile lies. */
  level(x, y, z) { return z * STOREY + (this.#deck(x, y, z) ? DECK : 0); }

  /** How high somebody is on their way from one tile to the next. Half a storey up is the middle of a flight. */
  between([x, y, z], [tx, ty, tz], t) {
    if (z % 1) return t < 0.5 ? z * STOREY + (tz - z) * STOREY * 2 * t : this.level(tx, ty, tz);
    if (tz % 1) return t < 0.5 ? this.level(x, y, z) : z * STOREY + (tz - z) * STOREY * (2 * t - 1);
    const from = this.level(x, y, z);
    return from + (this.level(tx, ty, tz) - from) * smooth((t - 0.3) / 0.4);
  }

  // ---- What shows ----

  /** The storey somebody counts as being on. */
  storey(z) { return Math.min(this.storeys - 1, Math.floor(z + 0.5)); }

  /** Whether part of a storey above would hide somebody who stands there. */
  #hides(which, x, y, z) {
    for (let k = z + 1; k < this.storeys - 1; k++) {
      const far = (k - z) * STOREY / PER_TILE;
      for (let j = Math.floor(far / 2); j <= Math.ceil(far); j++) for (const [a, b] of [[j, j], [j + 1, j], [j, j + 1]]) if (this.at(x - a, y - b, k) !== AIR && this.part[k][this.cell(x - a, y - b)] === which) return true;
    }
    return false;
  }

  /** Turns the building towards somebody. me: {x, y, z}; spent: milliseconds since the last time, or null to be there at once. */
  look(me, spent) {
    const x = Math.round(me.x), y = Math.round(me.y), z = this.storey(me.z), c = this.cell(x, y), id = this.room[z][c];
    if (id) this.mine = id; // in a doorway they are still in the room they come from
    const inside = this.open.has(this.mine) && z < this.storeys - 2, ease = spent === null ? 1 : 1 - Math.exp(-spent / EASE);
    const go = (v, to) => Math.abs(to - v) < 0.01 ? to : v + (to - v) * ease;
    this.fade = this.fade.map((v, k) => go(v, k <= z ? 1 : 0));
    this.far = this.far.map((v, i) => go(v, inside && !this.#hides(i + 1, x, y, z) ? 1 : 0));
    this.here = z;
    for (let k = 0; k < this.storeys; k++) {
      const tall = this.tall[k], room = this.room[k];
      for (const w of this.walls[k]) {
        const up = k !== z || room[w - 1] === this.mine || room[w - this.W] === this.mine || room[w - this.W - 1] === this.mine, to = up ? STOREY : STUB;
        tall[w] = this.shows(w, k) ? go(tall[w], to) : to;
      }
    }
    // Once nothing moves any more, what is covered by a storey above needs no drawing.
    const still = [...this.fade, ...this.far].every(v => v === 0 || v === 1), key = still ? `${z} ${this.far}` : null;
    if (key !== this.key) { this.key = key; this.covered = key && this.#covered(); }
  }

  /** How much of a tile shows, 0 to 1. */
  shows(c, k) {
    const which = this.part[k][c], [north, east] = this.far;
    if (which === BEHIND) return this.fade[k] * (1 - north);
    return Math.max(this.fade[k], which === NORTHERN ? north : which === EASTERN ? east : 0);
  }

  /** Which tiles the storeys above hide altogether, the walls behind which they lie included. */
  #covered() {
    const out = this.kind.map(cells => new Uint8Array(cells.length)), roof = this.storeys - 1;
    for (let k = roof - 1; k >= 0; k--) {
      const solid = Uint8Array.from(this.kind[k + 1], (kind, c) => this.shows(c, k + 1) === 1 && (kind === HOLE ? out[k + 1][c] : kind !== AIR || k + 1 === roof));
      for (let c = 0; c < this.size; c++) {
        const x = c % this.W, y = Math.floor(c / this.W);
        // The outer walls to the west and the south are seen from outside.
        if (x && y) out[k][c] = [[0, 0], [1, 0], [0, 1], [1, 1], [2, 1], [1, 2], [2, 2], [3, 2], [2, 3], [3, 3]].every(([a, b]) => x < a || y < b || solid[c - a - b * this.W]);
      }
    }
    return out;
  }

  // ---- What it is made of ----

  /** The floors in long strips of one colour. */
  #floors() {
    this.strips = this.letters.map((text, z) => {
      const out = [];
      for (let y = 0; y <= this.depth + 1; y++) for (let x = 0; x < this.W;) {
        const c = this.cell(x, y), kind = this.kind[z][c], roof = z === this.storeys - 1 && kind === AIR;
        if (!roof && kind !== FLOOR && kind !== DOOR) { x++; continue; }
        const near = kind === DOOR ? [c - this.W, c - 1, c + 1, c + this.W].find(n => this.kind[z][n] === FLOOR) : c, letter = roof ? null : text[near] ?? 'b', same = n => this.kind[z][n] === kind && kind !== DOOR && text[n] === letter && this.part[z][n] === this.part[z][c] && this.room[z][n] === this.room[z][c];
        let to = x + 1;
        while (to < this.W && (roof ? this.kind[z][this.cell(to, y)] === AIR : same(this.cell(to, y)))) to++;
        const light = roof || z === this.storeys - 1 ? NIGHT : this.open.has(this.room[z][near]) ? HALL_LIGHT.map(v => Math.min(1, v + 0.2)) : INDOORS;
        out.push({ x, y, wide: to - x, c, color: (roof ? ROOF : this.paint[letter] ?? this.paint.b).map((v, i) => v * light[i]), up: this.#deck(x, y, z) ? DECK : 0 });
        x = to;
      }
      return out;
    });
  }

  #plaster(c, z) {
    if (z === this.storeys - 1) return ROOF.map((v, i) => v * 1.25 * NIGHT[i]);
    if (!this.room[z][c] && this.kind[z][c] !== DOOR) return OUTSIDE.map((v, i) => v * NIGHT[i]);
    if (this.open.has(this.room[z][c])) return HALL_WALL;
    return part(PLASTER[this.letters[z][c]] ?? PLASTER.b);
  }

  /** Walls, doors, rails and stairs, storey by storey. Each stands in the list by how far away it is. */
  #build() {
    this.walls = this.kind.map(cells => [...cells.keys()].filter(c => cells[c] === WALL || cells[c] === DOOR));
    this.fixed = this.kind.map(() => []);
    this.doors = [];
    const has = (x, y, z, ...kinds) => kinds.includes(this.at(x, y, z));
    this.kind.forEach((cells, z) => cells.forEach((kind, c) => {
      const x = c % this.W, y = Math.floor(c / this.W), add = (depth, show, more) => this.fixed[z].push({ depth, x, y, c, show, ...more });
      if (kind === WALL) {
        const south = this.#plaster(c - this.W, z), west = this.#plaster(c - 1, z).map(v => v * 0.8), window = this.letters[z][c] === '=', gate = this.letters[z][c] === 'G', out = !this.room[z][c - this.W];
        add(x + y, (p, alpha) => this.#wall(p, x, y, z, c, south, west, { window, gate, out }, alpha));
      } else if (kind === LOW) {
        add(x + y, (p, alpha) => { this.#box(p, x - 0.5, y - 0.5, x + 0.5, y + 0.5, z * STOREY, z * STOREY + PARAPET, part([96, 96, 110]), part([74, 74, 86]), part([60, 60, 72]), alpha, !has(x, y - 1, z, LOW), !has(x - 1, y, z, LOW)); });
      } else if (kind === DOOR) {
        const across = has(x - 1, y, z, WALL, DOOR) || has(x + 1, y, z, WALL, DOOR), last = across ? has(x - 1, y, z, DOOR) : has(x, y - 1, z, DOOR), door = { x, y, z, c, across, last, open: 0 };
        this.doors.push(door);
        add(x + y, (p, alpha) => this.#door(p, door, alpha));
      } else if (kind === FLOOR && z && z < this.storeys - 1) {
        for (const [a, b] of [[0, -1], [-1, 0], [0, 1], [1, 0]]) {
          const next = this.at(x + a, y + b, z), hole = next === HOLE && this.flights.find(f => f.x === x + a && f.y === y + b && f.z === z - 1);
          if (next !== AIR && !(hole && !(DX[hole.dir] === -a && DY[hole.dir] === -b))) continue;
          add(x + y + (a + b < 0 ? -0.52 : 0.52), (p, alpha) => this.#rail(p, x, y, z, a, b, !hole, alpha));
        }
      }
    }));
    for (const flight of this.flights) this.#stairs(flight);
    this.#stage();
    for (const list of this.fixed) list.sort((a, b) => b.depth - a.depth);
    this.#merge();
  }

  /** What stands still, furniture included, from far to near. */
  #merge() {
    this.still = this.fixed?.map((list, z) => [...list, ...this.things[z] ?? []].sort((a, b) => b.depth - a.depth));
  }

  /** The screen behind the band. */
  #stage() {
    const row = [...this.letters[0]].flatMap((ch, c) => ch === 'v' ? [c] : []);
    if (!row.length) return;
    const from = row[0] % this.W, to = row.at(-1) % this.W, y = Math.floor(row[0] / this.W);
    this.screen = { from, to, y };
    for (let x = from; x <= to; x++) this.fixed[0].push({ depth: x + y - 0.1, x, y, c: this.cell(x, y), show: (p, alpha, clock) => this.#screen(p, x, alpha, clock) });
  }

  #stairs(flight) {
    const { x, y, z, dir } = flight, dx = DX[dir], dy = DY[dir], c = this.cell(x, y), ground = z * STOREY, towards = dx + dy < 0;
    const spot = (t, side) => [x + dx * (t - 0.5) - dy * side, y + dy * (t - 0.5) + dx * side];
    const put = (k, depth, show) => this.fixed[k].push({ depth, x, y, c, show });
    for (let i = 0; i < STEPS; i++) {
      const [ax, ay] = spot(i / STEPS, -0.44), [bx, by] = spot((i + 1) / STEPS, 0.44), [mx, my] = spot((i + 0.5) / STEPS, 0), top = ground + (i + 1) * STOREY / STEPS - 2;
      const show = (p, alpha) => this.#box(p, Math.min(ax, bx), Math.min(ay, by), Math.max(ax, bx), Math.max(ay, by), ground, top, TREAD, dy ? RISER : SIDE, dy ? SIDE : RISER, alpha);
      put(z, mx + my, show);
      if (towards && i >= STEPS / 2) put(z + 1, mx + my, show); // they still hide the feet of whoever is in the upper half
    }
    for (const side of [-0.47, 0.47]) {
      const near = -dy * side + dx * side < 0;
      const show = (p, alpha, clock, from = 0.02) => {
        const [ax, ay] = spot(from, side), [bx, by] = spot(0.98, side);
        for (const t of [0.04, 0.5, 0.96]) if (t > from) { const [px, py] = spot(t, side); this.#post(p, px, py, ground + t * STOREY - 4, ground + t * STOREY + 21, alpha); }
        const [ox, oy] = project(ax, ay, ground + from * STOREY + 19), [ex, ey] = project(bx, by, ground + STOREY + 20), R = this.#plain(p);
        p.piece(R, [(ex - ox) / R.w, 0, ox, (ey - oy) / R.w, 3 / R.h, oy], ...RAILING, alpha);
      };
      put(z, x + y + (near ? -0.51 : 0.51), show);
      if (near) put(z + 1, x + y - 0.51, (p, alpha, clock) => show(p, alpha, clock, 0.7)); // what of it is above the floor upstairs
    }
    // The floor before the opening upstairs hides whoever is still below it.
    for (const [a, b] of [[-1, 0], [0, -1], [-1, -1]]) if (this.at(x + a, y + b, z + 1) === FLOOR) {
      const n = this.cell(x + a, y + b), strip = this.strips[z + 1].find(s => n >= s.c && n < s.c + s.wide);
      this.fixed[z + 1].push({ depth: x + y - 0.47, x: x + a, y: y + b, c: n, show: (p, alpha) => this.#flat(p, x + a - 0.5, y + b - 0.5, 1, 1, ground + STOREY, strip.color, alpha) });
    }
  }

  // ---- Drawing ----

  #plain(p) { return this.#white?.of === p ? this.#white : (this.#white = { ...p.white, x: 0, y: 0, of: p }); }
  #white = null;

  #flat(p, x, y, w, d, height, color, alpha = 1, added = false) {
    const R = this.#plain(p), [ox, oy] = project(x, y, height), a = w * TILE * LEAN, b = d * TILE * LEAN;
    p.piece(R, [a / R.w, -b / R.h, ox, a * FLAT / R.w, b * FLAT / R.h, oy], color[0], color[1], color[2], alpha, added);
  }

  /** An upright surface from one spot to another. */
  #face(p, x, y, tx, ty, low, high, color, alpha = 1, added = false) {
    const R = this.#plain(p), [ox, oy] = project(x, y, low), [ex, ey] = project(tx, ty, low);
    p.piece(R, [(ex - ox) / R.w, 0, ox, (ey - oy) / R.w, (high - low) / R.h, oy], color[0], color[1], color[2], alpha, added);
  }

  #post(p, x, y, low, high, alpha) {
    const R = this.#plain(p), [ox, oy] = project(x, y, low);
    p.piece(R, [2 / R.w, 0, ox - 1, 0, (high - low) / R.h, oy], ...RAILING, alpha);
  }

  #box(p, x, y, tx, ty, low, high, top, south, west, alpha = 1, front = true, side = true) {
    if (front) this.#face(p, x, y, tx, y, low, high, south, alpha);
    if (side) this.#face(p, x, ty, x, y, low, high, west, alpha);
    this.#flat(p, x, y, tx - x, ty - y, high, top, alpha);
  }

  #wall(p, x, y, z, c, south, west, { window, gate, out }, alpha) {
    const low = z * STOREY, tall = this.tall[z], h = tall[c], high = low + h, hides = n => this.kind[z][n] === WALL && tall[n] >= h && this.shows(n, z) >= alpha;
    const pane = out ? LIT_PANE : NIGHT_PANE;
    if (!y || !hides(c - this.W)) {
      this.#face(p, x - 0.5, y - 0.5, x + 0.5, y - 0.5, low, high, south, alpha);
      if (window && h > 54) this.#face(p, x - 0.36, y - 0.5, x + 0.36, y - 0.5, low + 20, low + 50, pane, alpha);
    }
    if (!x || !hides(c - 1)) {
      this.#face(p, x - 0.5, y + 0.5, x - 0.5, y - 0.5, low, high, west, alpha);
      if (window && h > 54) this.#face(p, x - 0.5, y + 0.36, x - 0.5, y - 0.36, low + 20, low + 50, pane, alpha);
      if (gate) this.#face(p, x - 0.5, y + 0.5, x - 0.5, y - 0.5, low, low + Math.min(h - 2, 50), part([108, 112, 124]), alpha);
    }
    this.#flat(p, x - 0.5, y - 0.5, 1, 1, high, DARK, alpha);
  }

  #door(p, door, alpha) {
    const { x, y, z, c, across, last } = door, low = z * STOREY, h = this.tall[z][c], high = Math.min(h - 4, 44), turn = smooth(door.open) * 1.45, wood = this.open.has(this.room[z][c - this.W]) || this.open.has(this.room[z][c - 1]) ? WOOD.map(v => v * 0.8) : WOOD;
    const hinge = across ? [x + (last ? 0.5 : -0.5), y] : [x, y + (last ? 0.5 : -0.5)], along = (last ? -1 : 1) * Math.cos(turn), aside = Math.sin(turn);
    const end = across ? [hinge[0] + along, hinge[1] + aside] : [hinge[0] + aside, hinge[1] + along], leaf = (a, b, from, to, color) => this.#face(p, hinge[0] + (end[0] - hinge[0]) * a, hinge[1] + (end[1] - hinge[1]) * a, hinge[0] + (end[0] - hinge[0]) * b, hinge[1] + (end[1] - hinge[1]) * b, low + from, low + to, color, alpha);
    if (high > 4) {
      leaf(0.03, 0.97, 0, high, wood);
      if (high > 36) leaf(0.2, 0.8, 22, 36, GLASS.map(v => v * 0.7));
    }
    if (h > 48) this.#box(p, x - 0.5, y - 0.5, x + 0.5, y + 0.5, low + 46, low + h, DARK, this.#plaster(c - this.W, z), this.#plaster(c - 1, z).map(v => v * 0.8), alpha, across, !across);
  }

  /** The edge of a floor towards the open hall or a stairway: a glass rail, and below it the front of the floor with its light. */
  #rail(p, x, y, z, a, b, strip, alpha) {
    const low = z * STOREY, ends = a ? [x + a / 2, y + 0.5, x + a / 2, y - 0.5] : [x - 0.5, y + b / 2, x + 0.5, y + b / 2];
    if (a + b < 0 && strip) {
      this.#face(p, ...ends, low - FASCIA, low, a ? [0.13, 0.11, 0.17] : [0.17, 0.14, 0.22], alpha);
      this.#face(p, ...ends, low - 5, low - 3, this.strip, 0.75 * alpha);
    }
    this.#face(p, ...ends, low, low + RAIL - 2, GLASS, 0.2 * alpha);
    this.#face(p, ...ends, low + RAIL - 2, low + RAIL, RAILING, alpha);
  }

  /** One tile of the screen: soft colours that drift into each other. */
  #screen(p, x, alpha, clock) {
    const { from, to, y } = this.screen, low = DECK + 4, high = 76, rows = 4, t = this.calm ? 0 : clock / 10, [one, two] = this.shades;
    const spot = (i, j) => {
      const u = (x - from + i) / (to - from + 1), v = j / rows, mix = 0.5 + 0.5 * Math.sin(u * 4.2 + Math.sin(t / 7.5 + v * 2) * 0.9 + v * 1.1 + t / 9), light = 0.5 + 0.16 * Math.sin(u * 3 - v * 2.4 + t / 8);
      return [...project(x - 0.5 + i, y - 0.1, low + (high - low) * v), ...one.map((c, k) => (c + (two[k] - c) * mix) * light)];
    };
    for (let j = 0; j < rows; j++) p.shade([spot(0, j), spot(1, j), spot(1, j + 1), spot(0, j + 1)], alpha);
    this.#face(p, x - 0.5, y - 0.1, x + 0.5, y - 0.1, high, high + 3, DARK, alpha);
    this.#flat(p, x - 0.5, y - 0.1, 1, 0.3, high + 3, RISER, alpha);
    if (x === from) this.#face(p, x - 0.5, y + 0.2, x - 0.5, y - 0.1, DECK, high + 3, SIDE, alpha);
  }

  /** A soft round light on the floor or in the air. */
  #spot(p, x, y, height, wide, color, alpha, flat = FLAT) {
    const [sx, sy] = project(x, y, height), r = p.glow, k = wide * TILE * 2 / 48;
    p.piece(r, [k, 0, sx - 24 * k, 0, k * flat, sy - 24 * k * flat], color[0] / 255, color[1] / 255, color[2] / 255, alpha, true);
  }

  /** Where the lamps point and how they are coloured at this moment. */
  #light(clock, spent) {
    const t = this.calm ? 0 : clock, look = LOOKS[this.lights % LOOKS.length], ease = spent === null ? 1 : 1 - Math.exp(-spent / SLOW), go = (v, to) => v + (to - v) * ease;
    this.power = go(this.power ?? look.power, look.power);
    this.more = go(this.more ?? 0, look.more ?? 0);
    for (const lamp of this.lamps) {
      const { way, i } = lamp, [one, two] = look.two ? (i % 2 ? look.two : [look.two[1], look.two[0]]) : lamp.own, mix = 0.5 + 0.5 * wave(t, 38, i * 1.3), to = one.map((v, k) => v + (two[k] - v) * mix);
      lamp.color = lamp.color ? lamp.color.map((v, k) => go(v, to[k])) : to;
      const sway = wave(t, 17 + i % 5, i * 2.1), bob = wave(t, 23 + i % 4, i * 1.7);
      if (way === NORTH) Object.assign(lamp, { tx: lamp.x + sway * 1.6, ty: 17.4 + bob * 1.2 });
      else if (way === SOUTH) Object.assign(lamp, { tx: lamp.x + sway * 2, ty: 10.6 + bob * 1.8 });
      else Object.assign(lamp, { tx: (way === EAST ? 10.5 : 21) + bob * 2, ty: lamp.y - 3 + sway * 1.4 });
      lamp.up = this.#deck(Math.round(lamp.tx), Math.round(lamp.ty), 0) ? DECK : 0;
    }
    const [a, b] = look.two ?? [VIOLET, SEA], s = 0.5 + 0.5 * wave(t, 41, 0);
    this.strip = (this.strip ?? part(a)).map((v, k) => go(v, (a[k] + (b[k] - a[k]) * s) / 255 * 0.9));
    const shades = look.two ?? [VIOLET, ROSE];
    this.shades = (this.shades ?? shades.map(part)).map((color, i) => color.map((v, k) => go(v, shades[i][k] / 255)));
  }

  /** The light on somebody or something: how much of each colour comes back from it. */
  tint(x, y, z) {
    if (z === this.storeys - 1) return NIGHT;
    if (!this.open.has(this.room[z][this.cell(Math.round(x), Math.round(y))]) && !(z === 0 && this.at(Math.round(x), Math.round(y), 0) !== DOOR && this.#deck(Math.round(x), Math.round(y), 0))) return INDOORS;
    const out = HALL_LIGHT.map(v => v + this.more);
    if (z === 0) for (const lamp of this.lamps) {
      const d = Math.hypot(lamp.tx - x, lamp.ty - y);
      if (d < 2.6) { const s = (1 - d / 2.6) ** 2 * 0.42 * this.power; for (let k = 0; k < 3; k++) out[k] += lamp.color[k] / 255 * s; }
    }
    return out.map(v => Math.min(1, v));
  }

  /** Draws the hall. show: {thing(p, thing, alpha, tint, height, half), guest(p, guest, alpha, tint)}; guests: [{guest, at, depth}]. */
  draw(p, clock, spent, guests, show, mark) {
    this.#light(clock, spent);
    for (const door of this.doors) {
      const near = guests.some(({ at }) => this.storey(at.z) === door.z && Math.hypot(at.x - door.x, at.y - door.y) < 1.2);
      door.open = spent === null ? Number(near) : Math.min(1, Math.max(0, door.open + (near ? spent : -spent) / 260));
    }
    const { x: cx, y: cy, scale } = p.camera, half = p.canvas.width / 2 / scale + 70, tallest = p.canvas.height / 2 / scale + 60, white = [1, 1, 1];
    const seen = (x, y, k) => { const [sx, sy] = project(x, y, k * STOREY); return Math.abs(sx - cx) < half && sy - cy < tallest && cy - sy < tallest + STOREY + 60; };
    const layers = this.kind.map(() => []);
    for (const one of guests) {
      let k = this.storey(one.at.z);
      const c = this.cell(Math.round(one.at.x), Math.round(one.at.y));
      let alpha = this.shows(c, k);
      if (k > one.at.z && alpha < 1) { const below = this.shows(c, k - 1) * (1 - (one.at.z % 1 - 0.5) * 2); if (below > alpha) { alpha = below; k--; } } // on their way out of sight
      one.guest.hidden = alpha < 0.5;
      layers[k].push({ ...one, alpha, c });
    }
    for (let k = 0; k < this.storeys; k++) {
      if (!this.fade[k] && !(this.far.some(Boolean) && k < this.storeys - 1)) { for (const { guest, at } of layers[k]) guest.seen = project(at.x, at.y, at.up); continue; }
      const ground = k * STOREY, hidden = this.covered?.[k];
      for (const { x, y, wide, c, color, up } of this.strips[k]) {
        const alpha = this.shows(c, k);
        if (!alpha) continue;
        this.#flat(p, x - 0.5, y - 0.505, wide, 1.01, ground + up, color, alpha);
        if (up) { // the front and the side of the stage
          if (this.#letter(x, y - 1, 0) === 'l' || this.#letter(x + wide - 1, y - 1, 0) === 'l') for (let i = 0; i < wide; i++) if (!this.#deck(x + i, y - 1, 0)) this.#lip(p, x + i - 0.5, y - 0.5, x + i + 0.5, y - 0.5, 0.2, alpha);
          if (!this.#deck(x - 1, y, 0)) this.#lip(p, x - 0.5, y + 0.5, x - 0.5, y - 0.5, 0.15, alpha);
        }
      }
      if (k === 0) this.#pools(p);
      // A little shade where walls meet the floor.
      for (const c of this.walls[k]) {
        const alpha = this.shows(c, k), x = c % this.W, y = Math.floor(c / this.W);
        if (!alpha || hidden?.[c] || this.tall[k][c] < 30 || !seen(x, y, k)) continue;
        if (this.at(x, y - 1, k) === FLOOR) this.#flat(p, x - 0.5, y - 0.72, 1, 0.22, ground, [0, 0, 0], 0.16 * alpha);
        if (this.at(x - 1, y, k) === FLOOR) this.#flat(p, x - 0.72, y - 0.5, 0.22, 1, ground, [0, 0, 0], 0.16 * alpha);
      }
      if (mark?.z === k) mark.show(this.level(mark.x, mark.y, k));
      const still = this.still[k], people = layers[k].sort((a, b) => b.depth - a.depth);
      for (const one of still) if (one.thing && !hidden?.[this.cell(one.x, one.y)]) {
        const alpha = this.shows(this.cell(one.x, one.y), k);
        if (alpha && seen(one.x, one.y, k)) { const [sx, sy] = project(one.x, one.y, this.level(one.x, one.y, k)); p.piece(p.soft, [0.8, 0, sx - 19, 0, 0.5, sy - 12], 0, 0, 0, 0.7 * alpha); }
      }
      let next = 0;
      const until = depth => { for (; next < people.length && people[next].depth > depth; next++) { const { guest, at, alpha } = people[next]; show.guest(p, guest, alpha, alpha ? this.tint(at.x, at.y, k) : white); } };
      for (const one of still) {
        until(one.depth);
        const c = one.thing ? this.cell(one.x, one.y) : one.c;
        if (hidden?.[c]) continue;
        const alpha = this.shows(c, k);
        if (!alpha || !seen(one.x, one.y, k)) continue;
        if (one.thing) show.thing(p, one.thing, alpha, this.tint(one.x, one.y, k), this.level(one.x, one.y, k));
        else one.show(p, alpha, clock);
      }
      until(-Infinity);
      for (const { x, y, thing } of this.things[k]) {
        const shine = SHINE[thing.kind], c = this.cell(x, y);
        if (shine && !hidden?.[c] && thing.dir & (SOUTH | WEST) && seen(x, y, k)) this.#spot(p, x + (DX[thing.dir] ?? 0) * 0.3, y + (DY[thing.dir] ?? 0) * 0.3, ground + shine[0], shine[1], shine[2], shine[3] * this.shows(c, k), 0.9);
      }
      this.#hung(p, k, show);
    }
  }

  #lip(p, x, y, tx, ty, shade, alpha) {
    this.#face(p, x, y, tx, ty, 0, DECK, [shade * 0.9, shade * 0.86, shade * 1.1], alpha);
    this.#face(p, x, y, tx, ty, DECK - 4, DECK - 2, this.strip, 0.85 * alpha);
  }

  /** The light that lies on the floor. */
  #pools(p) {
    if (this.fade[0] < 1) return;
    for (const lamp of this.lamps) this.#spot(p, lamp.tx, lamp.ty, lamp.up, 2.5, lamp.color, 0.3 * this.power);
    for (const [what, x, y, , color] of this.rig) if (what === 'wash') this.#spot(p, x, y + 0.8, DECK, 1.7, hex(color), 0.3 * this.power);
  }

  /** The trusses under the roof with their lamps, and the beams of those that show. */
  #hung(p, k, show) {
    const [north, east] = this.far, all = this.fade[k], hangs = (k + 1) * STOREY - 24;
    // The one over the crowd shows to everybody in the hall, those along the galleries with their gallery.
    const mostly = Math.max(all, Math.min(1, north + east)), over = (x, y, side) => k === 1 ? mostly : Math.max(all, side ? (x > this.width / 2 ? east : 0) : north);
    if (!mostly || this.here === this.storeys - 1) return;
    for (const [what, x, y, z, to] of this.rig) {
      if (z !== k) continue;
      if (what === 'truss') { const alpha = over(x, y, false); if (alpha) for (let i = to; i >= x; i--) show.thing(p, { kind: 'truss', x: i, y, dir: SOUTH }, alpha, HALL_LIGHT, hangs); }
      if (what === 'truss_side') { const alpha = over(x, y, true); if (alpha) for (let i = to; i >= y; i--) show.thing(p, { kind: 'truss', x, y: i, dir: EAST }, alpha, HALL_LIGHT, hangs); }
      if (what === 'ball') { const alpha = over(x, y, false); if (alpha) { show.thing(p, { kind: 'mirror_ball', x, y: y - 1.4, dir: SOUTH }, alpha, [1, 1, 1], hangs - 38); this.#spot(p, x, y - 1.4, hangs - 26, 1.3, [200, 206, 236], 0.22 * alpha, 0.9); } }
    }
    for (const lamp of this.lamps) if (lamp.z === k) {
      const alpha = over(lamp.x, lamp.y, lamp.way === EAST || lamp.way === WEST);
      if (!alpha) continue;
      show.thing(p, { kind: 'mover', x: lamp.x, y: lamp.y, dir: SOUTH }, alpha, [0.9, 0.9, 1], hangs - 14);
      this.#beam(p, project(lamp.x, lamp.y, hangs - 13), project(lamp.tx, lamp.ty, lamp.up), lamp.color, 0.17 * alpha * this.power);
      this.#spot(p, lamp.x, lamp.y, hangs - 11, 0.4, lamp.color, 0.55 * alpha * this.power, 1);
    }
  }

  /** A cone of light through the haze, from a lamp to where it falls. */
  #beam(p, [x, y], [tx, ty], color, alpha) {
    const r = this.cone(p), dx = tx - x, dy = ty - y, long = Math.hypot(dx, dy), wide = 46, ux = -dy / long * wide, uy = dx / long * wide;
    if (r) p.piece(r, [ux / r.width, -dx / r.height, x - ux / 2 + dx, uy / r.width, -dy / r.height, y - uy / 2 + dy], color[0] / 255, color[1] / 255, color[2] / 255, alpha, true);
  }

  /** The floor that shows at a point of the picture, from storey k down: [x, y, storey], with x 0 where there is none. */
  #ground(sx, sy, k) {
    for (; k >= 0; k--) {
      const [x, y] = unproject(sx, sy - k * STOREY).map(Math.round), [dx, dy] = unproject(sx, sy - DECK).map(Math.round);
      if (k === 0 && this.#deck(dx, dy, 0)) return [dx, dy, 0];
      if (![AIR, HOLE].includes(this.at(x, y, k)) && this.shows(this.cell(x, y), k) > 0.5) return [x, y, k];
    }
    return [0, 0, 0];
  }

  /** What lies at a point of the picture: {guest}, {flight} or {thing, tile}, or only {tile: [x, y, storey]}. */
  hit(sx, sy, guests, drawn) {
    for (let k = this.storeys - 1; k >= 0; k--) {
      const found = [];
      for (const guest of guests) if (guest.seen && !guest.hidden && this.storey(guest.stands?.z ?? 0) === k && Math.abs(sx - guest.seen[0]) < 9 && sy > guest.seen[1] - 2 && sy < guest.seen[1] + 32) found.push([guest.depth, { guest }]);
      for (const { x, y, thing } of this.things[k]) if (this.shows(this.cell(x, y), k) > 0.5 && drawn(thing, sx, sy, this.level(x, y, k))) found.push([x + y, { thing, tile: this.#ground(sx, sy, k) }]);
      for (const f of this.flights) if (f.z === k && this.shows(this.cell(f.x, f.y), k) > 0.5) {
        const [fx, fy] = project(f.x, f.y, k * STOREY);
        if (Math.abs(sx - fx) < 18 && sy > fy - 8 && sy < fy + 50) found.push([f.x + f.y, { flight: f }]);
      }
      const [gx, gy] = unproject(sx, sy - k * STOREY);
      for (let up = STOREY / PER_TILE; up >= 0; up -= 0.2) { // the first wall the look meets on its way down to the floor
        const x = Math.round(gx - up), y = Math.round(gy - up), kind = this.at(x, y, k), c = this.cell(x, y);
        if (kind === WALL && this.shows(c, k) > 0.5 && this.tall[k][c] > up * PER_TILE) { found.push([x + y, { tile: [0, 0, 0] }]); break; }
      }
      found.sort((a, b) => a[0] - b[0]);
      if (found.length) return found[0][1];
      const tile = this.#ground(sx, sy, k);
      if (tile[0] && tile[2] === k) return { tile };
    }
    return { tile: [0, 0, 0] };
  }

  #cone = null;
  /** The picture of a beam: narrow at the top, wide and faint at the bottom. The painter forgets it when its sheet starts again. */
  cone(p) {
    if (this.#cone?.turn !== p.turn || this.#cone.of !== p) {
      const width = 48, height = 96, rgba = new Uint8Array(width * height * 4);
      for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
        const down = (y + 0.5) / height, side = Math.abs(x - 23.5) / (3 + down * 20.5);
        rgba.set([255, 255, 255, side < 1 ? (1 - side * side) ** 2 * (1 - down) ** 0.8 * Math.min(1, down * 12) * 255 : 0], (y * width + x) * 4);
      }
      const picture = p.add(rgba, width, height);
      this.#cone = { of: p, turn: p.turn, picture: picture && { ...picture, width, height, smooth: true } };
    }
    return this.#cone.picture;
  }
}
