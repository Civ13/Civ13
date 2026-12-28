// The moving limbs of the game (core/core/modules/limbs/limb_rig.dm, docs/limbs.md), worked out in the page: a pose is
// a list of numbers, and work() turns it into where every piece of a body goes. tests/hotel/limbs.test.mjs holds this
// against the game's own answers. Angles are in degrees, clockwise; a transform is [a, b, c, d, e, f] as in the
// game: x' = ax + by + c, y' = dx + ey + f, with y going up.
export const NORTH = 1, SOUTH = 2, EAST = 4, WEST = 8;

// The joints of the 32 by 32 human, in pixels from the middle of the picture (/datum/limb_joints).
export const CROWN = 14, NECK = 6.5, SHOULDER = 3.5, ELBOW = -0.5, WAIST = -4, HIP = -5, HAND = -7, FIST = -4, KNEE = -10, FOOT = -16;
const MIDDLE = -0.5, SHOULDER_OUT = 6, ELBOW_OUT = 6.5, HIP_OUT = 2.5, SHOULDER_BACK = 3, HIP_BACK = 0.5, LONG_HEM = 27;

/** Where the joints of a body at rest are across the picture for a way of facing: {mid, hip, shoulder, elbow}. */
export function jointsOf(facing) {
  const side = facing & (EAST | WEST), m = facing === NORTH || facing === WEST ? -1 : 1, mid = side ? 0 : MIDDLE;
  const both = (out, back) => side ? { r: -back * m, l: -back * m } : { r: mid - out * m, l: mid + out * m };
  return { mid, hip: both(HIP_OUT, HIP_BACK), shoulder: both(SHOULDER_OUT, SHOULDER_BACK), elbow: both(ELBOW_OUT, SHOULDER_BACK) };
}

/** The pieces from the back to the front for each way a body faces, as in face(). */
const ORDER = {
  [NORTH]: ['r_held', 'l_held', 'r_fore', 'l_fore', 'r_upper', 'l_upper', 'r_thigh', 'l_thigh', 'r_shin', 'l_shin', 'fill', 'torso', 'l_skirt', 'r_skirt', 'head', 'gear'],
  [EAST]: ['l_thigh', 'l_shin', 'l_held', 'l_upper', 'l_fore', 'r_thigh', 'r_shin', 'fill', 'torso', 'l_skirt', 'r_skirt', 'head', 'gear', 'r_upper', 'r_fore', 'r_held'],
  [WEST]: ['r_thigh', 'r_shin', 'r_held', 'r_upper', 'r_fore', 'l_thigh', 'l_shin', 'fill', 'torso', 'r_skirt', 'l_skirt', 'head', 'gear', 'l_upper', 'l_fore', 'l_held'],
  [SOUTH]: ['r_thigh', 'l_thigh', 'r_shin', 'l_shin', 'fill', 'torso', 'l_skirt', 'r_skirt', 'head', 'gear', 'r_upper', 'l_upper', 'r_fore', 'l_fore', 'r_held', 'l_held'],
};
/** Side on, the far arm and leg are a little darker, and so is the far half of a skirt: [piece, how bright]. */
export const LAYERS = Object.fromEntries(Object.entries(ORDER).map(([way, pieces]) => [way, pieces.map((piece, i) => {
  const side = Number(way) & (EAST | WEST);
  if (side && i < 5 && !piece.endsWith('held')) return [piece, 0xc4 / 255];
  return [piece, piece === (Number(way) === EAST ? 'l_skirt' : Number(way) === WEST ? 'r_skirt' : '') ? 0xdc / 255 : 1];
})]));
/** The numbers of a pose that the upper half of the body goes by (half_pose()). */
const UPPER = new Set(['lean', 'head', 'nod', 'tip', 'twist', 'r_arm', 'r_elbow', 'l_arm', 'l_elbow', 'r_ashort', 'l_ashort', 'r_aim', 'l_aim', 'r_angle', 'l_angle', 'r_slide', 'l_slide', 'r_ahead', 'l_ahead', 'r_bend', 'l_bend']);

const RAD = Math.PI / 180, cos = d => Math.cos(d * RAD), sin = d => Math.sin(d * RAD), clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const turned = (x, y, d) => [x * cos(d) + y * sin(d), y * cos(d) - x * sin(d)];
/** Takes the joint at x, y to a point, made larger by sx, sy and turned. */
function joint(x, y, at, d, sx = 1, sy = 1) {
  const c = cos(d), s = sin(d), a = sx * c, b = sy * s, g = -sx * s, e = sy * c;
  return [a, b, at[0] - a * x - b * y, g, e, at[1] - g * x - e * y];
}
/** First one transform, then another. */
export function both(m, n) {
  return [n[0] * m[0] + n[1] * m[3], n[0] * m[1] + n[1] * m[4], n[0] * m[2] + n[1] * m[5] + n[2],
    n[3] * m[0] + n[4] * m[3], n[3] * m[1] + n[4] * m[4], n[3] * m[2] + n[4] * m[5] + n[5]];
}

/** How an arm raised ahead or bent forwards looks from the front or from behind: [how far the upper arm and the forearm show from the body, how long each is drawn] (limb_arm_seen()). */
function armSeen(out, bent, ahead, bend, front) {
  const down = front ? -0.35 : 0.35, along = cos(ahead) - down * sin(ahead), across = -0.42 * sin(bend);
  const ux = sin(out), uy = -cos(out) * along;
  const fx = across * cos(out + bent) + cos(bend) * sin(out + bent);
  const fy = (across * sin(out + bent) - cos(bend) * cos(out + bent)) * along + 0.91 * sin(bend) * (sin(ahead) + down * cos(ahead));
  return [Math.atan2(ux, -uy) / RAD, Math.atan2(fx, -fy) / RAD, Math.max(0.45, Math.hypot(ux, uy)), Math.max(0.6, Math.hypot(fx, fy))];
}

/** Where every piece goes for a pose, and the whole body ("body"). worn: {hem, wide, holds, over, grip, wrist, level}. */
export function work(pose, facing, worn = {}) {
  const P = k => pose[k] ?? 0, side = facing & (EAST | WEST), mirror = facing === NORTH || facing === WEST ? -1 : 1, mid = side ? 0 : MIDDLE;
  const sign = side ? { r: -mirror, l: -mirror } : { r: mirror, l: -mirror }, out = {}, legs = {}, spin = P('spin'), spins = Boolean(spin % 360), ends = spins ? [] : null, { hem = 0, wide = false, holds = {}, grip = 1, wrist = null } = worn;
  const sway = P('hip'), swayTurn = Math.asin(clamp(sway / (HIP - FOOT), -0.9, 0.9)) / RAD;
  let low = 1000;
  for (const s of ['r', 'l']) {
    const hip = side ? -HIP_BACK * mirror : mid + (s === 'r' ? -HIP_OUT : HIP_OUT) * mirror;
    const thigh = sign[s] * P(`${s}_leg`) + swayTurn, shin = thigh + sign[s] * P(`${s}_knee`);
    let length = 1 - P(`${s}_short`) / (HIP - FOOT);
    if (P('steady') === 1) length *= Math.min(1.12, 1 / Math.max(0.8, cos(thigh)));
    const upper = side ? length : length + P(`${s}_lift`) / (KNEE - HIP);
    const knee = turned(0, (KNEE - HIP) * upper, thigh);
    knee[0] += hip + sway;
    knee[1] += HIP;
    const foot = turned(0, (FOOT - KNEE) * length, shin);
    low = Math.min(low, knee[1] + foot[1]);
    legs[s] = { hip, thigh, shin, knee, foot: [knee[0] + foot[0], knee[1] + foot[1]], length, upper: Math.max(0.2, upper) };
  }
  const drop = P('steady') ? 0 : (FOOT - low) * (1 - P('float'));
  for (const s of ['r', 'l']) {
    const L = legs[s];
    if (spins) ends.push([L.foot[0], L.foot[1] + drop], [L.knee[0], L.knee[1] + drop]);
    out[`${s}_thigh`] = joint(L.hip, HIP, [L.hip + sway, HIP + drop], L.thigh, 1, L.upper);
    out[`${s}_shin`] = joint(L.hip, KNEE, [L.knee[0], L.knee[1] + drop], L.shin, P(`${s}_lift`) && !side ? Math.max(1, L.length) : 1, L.length);
  }
  const waist = [mid + sway, WAIST + drop], lean = P('lean');
  out.fill = out.torso = joint(mid, WAIST, waist, lean);
  for (const s of ['r', 'l']) {
    const L = legs[s], wider = 1 + P('flare') * 0.35;
    let hang = Math.tan((lean * 0.3 + P('swish')) * RAD);
    if (hem) {
      let slope = (L.hip + sway - L.knee[0]) / Math.max(2, HIP - L.knee[1]);
      if (hem > LONG_HEM) slope = (slope + (L.hip + sway - L.foot[0]) / Math.max(4, HIP - L.foot[1])) / 2;
      hang += clamp(slope, -0.8, 0.8) * (wide ? 0.3 : 0.9);
    }
    out[`${s}_skirt`] = [wider, hang, waist[0] - wider * mid - hang * WAIST, 0, 1, waist[1] - WAIST];
  }
  const neck = turned(0, NECK - WAIST, lean);
  if (spins) {
    const crown = turned(0, CROWN - NECK, lean + P('head'));
    ends.push([neck[0] + waist[0] + crown[0], neck[1] + waist[1] + crown[1]]);
  }
  out.head = out.gear = joint(mid, NECK, [neck[0] + waist[0], neck[1] + waist[1] - P('nod')], lean + P('head'));
  // Shoulders turned against the hips: side on one goes forward and the other back, from the front they come nearer to each other.
  const twist = P('twist'), shoulderAhead = side ? SHOULDER_OUT * sin(twist) * mirror : 0, shoulderWide = side ? 1 : cos(twist);
  for (const s of ['r', 'l']) {
    const at = side ? -SHOULDER_BACK * mirror : mid + (s === 'r' ? -SHOULDER_OUT : SHOULDER_OUT) * mirror;
    const below = side ? -SHOULDER_BACK * mirror : MIDDLE + (s === 'r' ? -ELBOW_OUT : ELBOW_OUT) * mirror;
    let length = 1 - P(`${s}_ashort`) / (SHOULDER - HAND), reach = length, upper = lean + sign[s] * P(`${s}_arm`), fore = upper + sign[s] * P(`${s}_elbow`);
    const raised = side ? 0 : Math.abs(P(`${s}_ahead`)) + Math.abs(P(`${s}_bend`));
    if (raised) {
      let seen = armSeen(P(`${s}_arm`), P(`${s}_elbow`), P(`${s}_ahead`), P(`${s}_bend`), facing === SOUTH);
      if (facing === NORTH && cos(seen[1]) < 0 && P(`${s}_elbow`) < 20 && !P('r_aim') && !P('l_aim') && !P('x') && !P('y')) {
        // From behind a hand held before the chest would show as a scrap over the shoulder. It is drawn level with the elbow, unless it is on a handle or a thing.
        const upperArm = (ELBOW - SHOULDER) * seen[2], hand = ((FIST + HAND) / 2 - ELBOW) * seen[3], up = upperArm * cos(seen[0]) + hand * cos(seen[1]);
        if (up > -2.2 && up < 1.5 && -upperArm * sin(seen[0]) - hand * sin(seen[1]) < 2.5) {
          const ahead = Math.min(P(`${s}_ahead`), 45);
          seen = armSeen(P(`${s}_arm`), P(`${s}_elbow`), ahead, Math.min(P(`${s}_bend`), 72 - ahead), false);
        }
      }
      upper = lean + sign[s] * seen[0];
      fore = lean + sign[s] * seen[1];
      length *= seen[2];
      reach *= seen[3];
    }
    const shoulder = turned((at - mid) * shoulderWide + (s === 'l' ? shoulderAhead : -shoulderAhead), SHOULDER - WAIST, lean);
    shoulder[0] += waist[0];
    shoulder[1] += waist[1];
    out[`${s}_upper`] = joint(at, SHOULDER, shoulder, upper, 1, length);
    const elbow = turned(below - at, (ELBOW - SHOULDER) * length, upper);
    elbow[0] += shoulder[0];
    elbow[1] += shoulder[1];
    out[`${s}_fore`] = joint(below, ELBOW, elbow, fore, 1, reach);
    const fist = turned(0, (FIST - ELBOW) * reach, fore);
    fist[0] += elbow[0];
    fist[1] += elbow[1];
    if (spins) {
      const hand = turned(0, (HAND - ELBOW) * reach, fore);
      ends.push(shoulder, [hand[0] + elbow[0], hand[1] + elbow[1]]);
    }
    const hold = holds[s] ?? [below, FIST], apart = Math.max(0, 1 - (Math.abs(P(`${s}_arm`)) + Math.abs(P(`${s}_elbow`)) + raised) / 40);
    let turn = fore * grip;
    if (worn.level === s) turn = P('tip') * (side ? (facing === WEST ? 1 : -1) : -sign[s]);
    else if (!side && wrist !== null) turn = -wrist * sign[s] * Math.max(0, sign[s] * fore);
    const held = joint(hold[0], hold[1], [fist[0] + (hold[0] - below) * apart, fist[1] + (hold[1] - FIST) * apart], turn);
    out[`${s}_held`] = worn.over === s ? both([-1, 0, 0, 0, 1, 0], held) : held;
  }
  let ground = FOOT;
  if (spins) {
    ground = 1000;
    for (const [x, y] of ends) ground = Math.min(ground, turned(x - waist[0], y - waist[1], spin)[1] + waist[1]);
  }
  ground += (FOOT - ground) * P('float');
  const whole = joint(waist[0], waist[1], [waist[0], waist[1] - ground], spin), wider = 1 + P('squash') * 0.6, lower = 1 - P('squash');
  out.body = [whole[0] * wider, whole[1] * wider, whole[2] * wider, whole[3] * lower, whole[4] * lower, whole[5] * lower + FOOT + P('hop')];
  return out;
}

/** How far along a movement is, 0 to 1. */
export function ease(t, kind) {
  if (kind === 'in' || kind === 'whip') return t * t;
  if (kind === 'out' || kind === 'follow') return 1 - (1 - t) * (1 - t);
  return kind === 'line' ? t : (1 - Math.cos(t * Math.PI)) / 2;
}

/** The pose part of the way from one to another, or only the numbers of the upper body. */
export function between(from, to, t, upper = false) {
  const out = {};
  for (const k in from) if (!(k in to) || (upper && !UPPER.has(k))) out[k] = upper && !UPPER.has(k) ? from[k] : from[k] * (1 - t);
  for (const k in to) if (!upper || UPPER.has(k)) out[k] = k === 'steady' ? to[k] : (from[k] ?? 0) + (to[k] - (from[k] ?? 0)) * t;
  return out;
}

const upright = pose => Math.abs(pose.spin ?? 0) >= 360 ? { ...pose, spin: pose.spin % 360 } : pose;

/**
 * A movement of the game at a time (tenths of a second since it began) for a way of facing: {pose, facing}, or null
 * once it is over. from is the pose it begins in.
 */
export function moveAt(move, way, time, from = {}) {
  const steps = move?.steps?.[way];
  if (!steps?.length) return null;
  const length = steps.reduce((sum, step) => sum + step[0], 0);
  if (length <= 0 || (time >= length && !move.loop)) return null;
  const first = time < length;
  let left = Math.max(0, time) % length, i = 0;
  while (i < steps.length - 1 && left >= steps[i][0]) left -= steps[i++][0];
  const last = (key, at, wraps) => { for (let k = at; k > (wraps ? at - steps.length : -1); k--) { const step = steps[(k + steps.length) % steps.length]; if (step[key]) return step[key]; } return null; };
  const [ds, kind] = steps[i]; // a step without a pose holds the last one
  return { pose: between(upright(last(3, i - 1, !first) ?? from), last(3, i, !first) ?? from, ease(ds > 0 ? Math.min(1, left / ds) : 1, kind)), facing: last(2, i, !first) ?? way };
}

/** How long a movement takes, in tenths of a second. */
export const lengthOf = move => move.steps[SOUTH].reduce((sum, step) => sum + step[0], 0);

/** The pose of a gait after so many pixels of ground. */
export function gaitAt(move, way, pixels) {
  const steps = move.steps[way], n = steps.length, at = pixels / move.ground * n, i = Math.floor(at);
  const i0 = ((i % n) + n) % n;
  return between(steps[i0][3], steps[(i0 + 1) % n][3], at - i);
}
