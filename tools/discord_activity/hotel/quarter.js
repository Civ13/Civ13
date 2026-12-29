// People in a room seen from its corner mostly face halfway between two of the four ways the game's pictures show. That
// view is made here from the two next to it: every part of a body gets the outline of something round, and the joints go
// where the two views together put them in space. No new sprites are needed for any clothes.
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

/** How far the middle of a trunk or a head moves, as a share of where something round would have it. */
const SLIDE = 0.62;
/** Columns of the side picture left out before the strip a turned head shows of it: the back of the head, and the brow, eye and nose. */
const NAPE = 1, BROW = 3;
/** A row of a trunk or a head with fewer columns than this grows no wider. On the back of a head it hangs, as a ponytail does. */
const HANGING = 5;

const middleOf = (row, width) => (row[0] + row[1] + 1 - width) / 2, rounded = v => Math.sign(v) * Math.round(Math.abs(v));

/**
 * One part of a body between two views: ahead is its picture from the front or back, aside the one from the side. The two
 * together give the outline, but the colours are those of ahead alone, since each is shaded for itself: half a leg of the one
 * beside half a leg of the other looks like two legs. On a trunk and a head what is in the middle moves to the side the body is
 * turned to, and a head shows a strip of its side there. As the game does it (core/core/modules/limbs/limb_between_cuts.dm).
 */
export function turnedPicture(ahead, aside, width, height, front, side, piece) {
  const out = new Uint8Array(ahead.length), mid = jointsOf(front).mid, k = (front === SOUTH) === (side === EAST) ? 1 : -1;
  const head = piece === 'head' || piece === 'gear', round = head || piece === 'torso' || piece === 'fill', behind = head && front === NORTH;
  const rows = Array.from({ length: height }, (_, y) => [span(ahead, width, y), span(aside, width, y)]), both = rows.filter(([A, B]) => A && B);
  // The same for every row, or a face would come apart.
  const slide = round && both.length ? k * Math.round(HALF * both.reduce((sum, [, B]) => sum + B[1] - B[0] + 1, 0) / both.length / 2 * SLIDE) : 0;
  const moved = behind && both.length ? rounded(both.reduce((sum, [A, B]) => sum + HALF * (middleOf(A, width) - mid + middleOf(B, width)) - middleOf(A, width), 0) / both.length) : 0;
  rows.forEach(([A, B], y) => {
    if (!A && (!B || round)) return; // what hangs in front of a head is not seen from behind it
    const row = A ?? B, picture = A ? ahead : aside, last = row[1] - row[0], narrow = round && last + 1 < HANGING, hanging = behind && narrow;
    let from, upto;
    if (behind) { // the brow and the nose of the side picture would stick out beside the hair, so this keeps the outline of the back
      from = row[0] + moved + (hanging ? slide : 0);
      upto = from + last;
    } else {
      // A row that shows in one view only is as deep as it is wide.
      const deep = B ?? A, a = (last + 1) / 2, b = (deep[1] - deep[0] + 1) / 2, at = width / 2 + HALF * ((A ? middleOf(A, width) - mid : 0) + (B ? middleOf(B, width) : 0)), R = narrow ? a : HALF * Math.hypot(a, b);
      from = -Math.round(R - at + 0.01);
      upto = Math.max(Math.round(at + R), Math.round(at) + 1) - 1;
    }
    const wide = upto - from, plain = !round || hanging || wide < 2 || last < 2, spare = (wide - last) / 2, stripWide = B ? B[1] - B[0] + 1 : 0;
    const strip = head && slide && !plain && B && !narrow && Math.abs(stripWide - last - 1) <= 2 ? (behind ? BROW : NAPE) : 0;
    for (let x = Math.max(0, from); x <= Math.min(width - 1, upto); x++) {
      const column = x - from;
      let of = picture, px;
      if (plain) px = row[0] + Math.min(last, Math.floor((column + 0.5) * (last + 1) / (wide + 1)));
      else {
        const slid = slide >= 0 ? Math.floor(column - slide - spare + 0.5) : -Math.floor(0.5 - (column - slide - spare)), off = strip + (slide > 0 ? column : wide - column);
        if (strip && off < stripWide && (slide > 0 ? slid < 1 : slid >= last)) { of = aside; px = slide > 0 ? B[0] + off : B[1] - off; }
        if (of !== aside || !of[(y * width + px) * 4 + 3]) {
          of = picture;
          px = row[0] + (behind ? Math.max(0, Math.min(last, slid)) : !column ? 0 : column === wide ? last : Math.max(1, Math.min(last - 1, slid))); // the edges keep their shade
        }
      }
      const pixel = (y * width + px) * 4;
      out.set(of.subarray(pixel, pixel + 4), (y * width + x) * 4);
    }
  });
  return out;
}

/** Every piece of a look between two views. kept(piece, way): its picture as [red, green, blue, alpha, ...]. */
export function turnedPieces(pieces, kept, front, side) {
  const out = {}, skirts = ['l_skirt', 'r_skirt'].filter(name => pieces[name]);
  for (const [name, { width, height }] of Object.entries(pieces)) {
    const both = way => skirts.includes(name) ? laid(skirts.map(skirt => kept(skirt, way))) : kept(name, way); // a skirt's halves are each a whole one from the side
    out[name] = { rgba: turnedPicture(both(front), both(side), width, height, front, side, name), width, height };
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
