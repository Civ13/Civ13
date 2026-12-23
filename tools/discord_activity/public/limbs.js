// Moving limbs as the page draws them (code/modules/agent_control/agent_discord_limbs.dm): somebody dressed is drawn into
// one picture, cut into pieces along the game's masks, and every piece goes where the game sends it. No drawing here.
const SIZE = 32, NORTH = 1, SOUTH = 2, EAST = 4, WEST = 8;
const FILL = 4, WIDE_ROW = 21; // /datum/limb_joints: how far trunk is moved in behind the near arm, and the row under the hands
/** The affine map `inner` then `outer`, each [a, b, c, d, e, f]: x' = ax + by + c, y' = dx + ey + f. */
export const chain = (i, o) => [o[0] * i[0] + o[1] * i[3], o[0] * i[1] + o[1] * i[4], o[0] * i[2] + o[1] * i[5] + o[2],
  o[3] * i[0] + o[4] * i[3], o[3] * i[1] + o[4] * i[4], o[3] * i[2] + o[4] * i[5] + o[5]];
const REST = [1, 0, 0, 0, 1, 0], HIGH = 3; // pixels off the ground from which somebody has a shadow
const EASES = { in: t => t * t, out: t => 1 - (1 - t) * (1 - t), line: t => t, loop: t => t };
const ease = (t, kind) => (EASES[kind] ?? (v => (1 - Math.cos(v * Math.PI)) / 2))(t);
const between = (a, b, t) => t >= 1 ? b : a.map((v, i) => v + (b[i] - v) * t);

/** One piece on its way: through the stretches of a track, or round the keys of a gait. */
class Piece {
  constructor() { this.to([[...REST]], 0, 0, 'line'); }
  /** track: [transform and its share of the time]. ms: how long all of it takes; at: when it began. */
  to(track, at, ms, kind, phase = 0) {
    const from = this.track ? this.at(at) : REST;
    Object.assign(this, { track, start: at, ms, kind, phase, from: ms && kind !== 'loop' ? from : track[0] });
  }
  at(now) {
    const { track, ms, kind } = this, gone = Math.max(0, now - this.start);
    if (kind === 'loop') {
      const key = gone / ms, i = Math.floor(key), n = track.length;
      return between(track[(this.phase + i) % n], track[(this.phase + i + 1) % n], key - i);
    }
    if (!ms || gone >= ms) return track.at(-1);
    let t = gone / ms, from = this.from;
    if (track.length === 1) return between(from, track[0], ease(t, kind));
    for (const stretch of track) {
      if (t < stretch[6]) return between(from, stretch, t / stretch[6]);
      t -= stretch[6];
      from = stretch;
    }
    return from;
  }
  moving(now) { return this.kind === 'loop' || now - this.start < this.ms; }
}

/** Somebody whose limbs move. */
export class Limbs {
  constructor() { Object.assign(this, { moves: new Map(), pieces: [], look: null, facing: SOUTH, spot: [0, 0, 0] }); }

  /** Takes what the land told of them; tracks: every movement it has sent. */
  apply(row, tracks, now) {
    this.layer = row.layer;
    this.spot = row.spot;
    for (const [part, ago, track, time, kind, phase] of row.moves) this.#move(part).to(tracks[track - 1], now - ago * 100, time * 100, kind, phase);
    if (!row.pieces) return;
    this.facing = row.facing;
    this.look = row.look ?? null;
    this.pieces = [...row.pieces].sort((a, b) => a[1] - b[1]);
  }

  #move(part) {
    if (!this.moves.has(part)) this.moves.set(part, new Piece());
    return this.moves.get(part);
  }

  /** Where a piece's own points go, from the bottom left of the body's tile. */
  affine(part, now) {
    // Both turn about the middle of the tile.
    const [a, b, c, d, e, f] = chain(this.#move(part).at(now), this.#move('body').at(now)), m = SIZE / 2;
    return [a, b, m + c - (a + b) * m + this.spot[0], d, e, m + f - (d + e) * m + this.spot[1]];
  }

  get high() { return this.spot[2] > HIGH; }
  moving(now) { for (const move of this.moves.values()) if (move.moving(now)) return true; return false; }
}

const blank = () => new Uint8Array(SIZE * SIZE * 4);
/** Lays one colour over the pixel at i. */
function over(to, i, r, g, b, a) {
  if (!a) return;
  const under = to[i + 3] * (255 - a) / 255, all = a + under;
  to[i] = (r * a + to[i] * under) / all;
  to[i + 1] = (g * a + to[i + 1] * under) / all;
  to[i + 2] = (b * a + to[i + 2] * under) / all;
  to[i + 3] = all;
}

/** Draws pictures of an appearance (Scene.tree) that need no turn into one tile, the lowest layer first. first(sprite, dir) gives the pixels. */
export function flat(draws, first) {
  const out = blank();
  for (const { sprite, dir, affine, matrix, width, height } of [...draws].sort((p, q) => p.layer - q.layer)) {
    const from = sprite && first(sprite, dir);
    if (!from) continue;
    const left = Math.round(affine[2]), low = Math.round(affine[5]);
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      const tx = x + left, ty = SIZE - low - height + y, k = (y * width + x) * 4;
      if (!from[k + 3] || tx < 0 || ty < 0 || tx >= SIZE || ty >= SIZE) continue;
      let c = [from[k], from[k + 1], from[k + 2], from[k + 3]];
      if (matrix) c = [0, 1, 2, 3].map(i => Math.max(0, Math.min(255, c[0] * matrix[i] + c[1] * matrix[4 + i] + c[2] * matrix[8 + i] + c[3] * matrix[12 + i] + 255 * matrix[16 + i])));
      over(out, (ty * SIZE + tx) * 4, ...c);
    }
  }
  return out;
}

/**
 * The pieces of a body drawn into one picture, as /datum/limb_outfit cuts them: {part: pixels}. bare: the same without
 * what covers the hands, or null; hem: the first row under a skirt, 0 for none; masks(part) gives the pixels of a mask.
 */
export function cut(whole, bare, hem, facing, masks) {
  const out = {}, side = facing === EAST ? 1 : facing === WEST ? -1 : 0;
  const keep = (from, mask, rows = () => true, shift = 0) => {
    const to = blank();
    for (let y = 0; y < SIZE; y++) for (let x = 0; x < SIZE; x++) {
      const at = (y * SIZE + x) * 4, sx = x + shift, k = (y * SIZE + sx) * 4;
      if (!mask[at + 3] || !rows(y) || sx < 0 || sx >= SIZE) continue;
      for (let i = 0; i < 3; i++) to[at + i] = from[k + i];
      to[at + 3] = from[k + 3] * mask[at + 3] / 255;
    }
    return to;
  };
  const legs = hem ? y => y >= hem : undefined, trunk = bare ? y => y < WIDE_ROW : undefined;
  for (const part of ['head', 'r_upper', 'l_upper']) out[part] = keep(whole, masks(part));
  for (const part of ['r_fore', 'l_fore']) out[part] = keep(bare ?? whole, masks(part));
  for (const part of ['r_thigh', 'r_shin', 'l_thigh', 'l_shin']) out[part] = keep(whole, masks(part), legs);
  out.torso = keep(whole, masks('torso'), trunk);
  if (hem) out.r_skirt = out.l_skirt = keep(whole, masks(bare ? 'lower_wide' : 'lower'), y => y < hem);
  out.fill = keep(whole, masks('fill'), undefined, side * FILL);
  if (side) {
    // At the near arm's own edge what hangs on the back stays there: a pack or a cloak.
    const near = side > 0 ? 'r' : 'l', arms = [masks(`${near}_upper`), masks(`${near}_fore`)], filled = blank();
    for (let y = 0; y < SIZE; y++) for (let x = 0; x < SIZE; x++) {
      const at = (y * SIZE + x) * 4, bx = x - side, k = (y * SIZE + bx) * 4;
      if (bx >= 0 && bx < SIZE && (arms[0][at + 3] || arms[1][at + 3])) over(filled, at, out.torso[k], out.torso[k + 1], out.torso[k + 2], out.torso[k + 3]);
      over(filled, at, out.fill[at], out.fill[at + 1], out.fill[at + 2], out.fill[at + 3]);
    }
    out.fill = filled;
  }
  return out;
}
export { NORTH, SOUTH, EAST, WEST };
