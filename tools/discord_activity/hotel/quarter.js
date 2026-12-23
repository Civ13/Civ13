// People in a room seen from its corner mostly face halfway between two of the four ways the game's pictures show. That
// view is made here from the two next to it: the pictures are wrapped round each other as if every part of a body were
// round, and the joints go where the two views together put them in space. No new sprites are needed for any clothes.
import { CROWN, EAST, ELBOW, FIST, FOOT, HAND, HIP, jointsOf, KNEE, NECK, NORTH, SHOULDER, SOUTH, WAIST, WEST, work } from './limbs.js';

const HALF = Math.SQRT1_2;
const LIMBS = { thigh: ['hip', HIP, KNEE], shin: ['hip', KNEE, FOOT], upper: ['shoulder', SHOULDER, ELBOW], fore: ['elbow', ELBOW, HAND] };

/** The front or back and the side that lie next to each quarter view, by the way of the room somebody faces. */
export const QUARTERS = { [SOUTH]: [SOUTH, EAST], [WEST]: [SOUTH, WEST], [EAST]: [NORTH, EAST], [NORTH]: [NORTH, WEST] };
export const isQuarter = (a, b) => Boolean(a & (NORTH | SOUTH)) !== Boolean(b & (NORTH | SOUTH));

/** Lays pictures of the same size over each other. */
function laid(pictures) {
  const out = pictures[0].slice();
  for (const more of pictures.slice(1)) for (let i = 0; i < out.length; i += 4) if (more[i + 3] > out[i + 3]) out.set(more.subarray(i, i + 4), i);
  return out;
}

/** The first and last pixel that shows in a row, or null. */
function span(rgba, width, y) {
  let from = 0, to = width - 1;
  while (from < width && !rgba[(y * width + from) * 4 + 3]) from++;
  if (from === width) return null;
  while (!rgba[(y * width + to) * 4 + 3]) to--;
  return [from, to];
}

/** One part of a body between two views: ahead is its picture from the front or back, aside the one from the side. */
export function turnedPicture(ahead, aside, width, height, front, side) {
  const out = new Uint8Array(ahead.length), mid = jointsOf(front).mid, k = (front === SOUTH) === (side === EAST) ? 1 : -1;
  for (let y = 0; y < height; y++) {
    const A = span(ahead, width, y), B = span(aside, width, y);
    if (!A && !B) continue;
    // A row that shows in one view only is as deep as it is wide.
    const a = A ? (A[1] - A[0] + 1) / 2 : (B[1] - B[0] + 1) / 2, b = B ? (B[1] - B[0] + 1) / 2 : a, R = Math.hypot(a, b), lean = Math.atan2(b, a);
    const mid1 = A ? (A[0] + A[1] + 1 - width) / 2 : mid, mid2 = B ? (B[0] + B[1] + 1 - width) / 2 : 0, at = HALF * (mid1 - mid + mid2);
    for (let x = Math.max(0, Math.round(at - HALF * R + width / 2)); x < Math.min(width, Math.max(Math.round(at + HALF * R + width / 2), Math.round(at + width / 2) + 1)); x++) {
      const turn = Math.acos(Math.min(1, Math.max(-1, (x + 0.5 - width / 2 - at) / (HALF * R))));
      let best = null;
      for (const angle of [lean + turn, lean - turn]) { const x1 = a * Math.cos(angle), x2 = b * Math.sin(angle), near = k * (x2 - x1); if (!best || near > best[2]) best = [x1, x2, near]; }
      const [x1, x2] = best, fromAhead = A && (!B || k * x2 / (b * b) >= -k * x1 / (a * a));
      const [row, middle, off] = fromAhead ? [A, mid1, x1] : [B, mid2, x2], px = Math.min(row[1], Math.max(row[0], Math.floor(middle + off + width / 2))), from = (y * width + px) * 4;
      out.set((fromAhead ? ahead : aside).subarray(from, from + 4), (y * width + x) * 4);
    }
  }
  return out;
}

/** Every piece of a look between two views. kept(piece, way): its picture as [red, green, blue, alpha, ...]. */
export function turnedPieces(pieces, kept, front, side) {
  const out = {}, skirts = ['l_skirt', 'r_skirt'].filter(name => pieces[name]);
  for (const [name, { width, height }] of Object.entries(pieces)) {
    const both = way => skirts.includes(name) ? laid(skirts.map(skirt => kept(skirt, way))) : kept(name, way); // a skirt's halves are each a whole one from the side
    out[name] = { rgba: turnedPicture(both(front), both(side), width, height, front, side), width, height };
  }
  return out;
}

const put = (m, x, y) => [m[0] * x + m[1] * y + m[2], m[3] * x + m[4] * y + m[5]];

/** Where every piece goes, as work() says it, for a body between two views and its pose in each. */
export function workTurned(poseAhead, front, poseAside, side, worn = {}) {
  const A = work(poseAhead, front, worn), B = work(poseAside, side, worn), J = jointsOf(front), K = jointsOf(side), out = {};
  const place = (x1, x2) => HALF * (x1 - J.mid + x2);
  const moved = (piece, x1, x2, y) => { const p = put(A[piece], x1, y), q = put(B[piece], x2, y); return [place(p[0], q[0]), (p[1] + q[1]) / 2]; };
  /** Takes a part whose joint is at y and whose end is at y2 along. */
  const part = (piece, x1, x2, y, y2) => {
    const x = place(x1, x2), [fx, fy] = moved(piece, x1, x2, y), [tx, ty] = moved(piece, x1, x2, y2), up = Math.sign(y2 - y), dx = (tx - fx) * up, dy = (ty - fy) * up;
    const long = Math.hypot(dx, dy), size = Math.max(0.35, long / Math.abs(y2 - y)), c = long > 0.5 ? dy / long : 1, s = long > 0.5 ? dx / long : 0;
    return [c, s * size, fx - c * x - s * size * y, -s, c * size, fy + s * x - c * size * y];
  };
  for (const s of ['r', 'l']) for (const [name, [joint, y, y2]] of Object.entries(LIMBS)) out[`${s}_${name}`] = part(`${s}_${name}`, J[joint][s], K[joint][s], y, y2);
  out.fill = out.torso = part('torso', J.mid, K.mid, WAIST, NECK);
  out.head = out.gear = part('head', J.mid, K.mid, NECK, CROWN);
  const waist = moved('torso', J.mid, K.mid, WAIST);
  for (const s of ['r', 'l']) {
    const skirt = `${s}_skirt`, wider = (A[skirt][0] + B[skirt][0]) / 2, hang = HALF * (A[skirt][1] + B[skirt][1]);
    out[skirt] = [wider, hang, waist[0] - hang * WAIST, 0, 1, waist[1] - WAIST];
    const fist = moved(`${s}_fore`, J.elbow[s], K.elbow[s], FIST), was = put(B[`${s}_fore`], K.elbow[s], FIST), held = B[`${s}_held`];
    out[`${s}_held`] = [held[0], held[1], held[2] + fist[0] - was[0], held[3], held[4], held[5] + fist[1] - was[1]];
  }
  out.body = A.body;
  return out;
}
