// Live interactive WebGL character preview mirror for Hotel Delphine's Check-In card and Wardrobe Studio.
// Uses the game's real server-cut limb sprites (Painter + limbs.js + quarter.js) across all 8 angles, poses, and lighting moods.
import { Painter } from './paint.js';
import { isQuarter, turnedPieces, workTurned } from './quarter.js';
import { between, both, EAST, gaitAt, LAYERS, lengthOf, moveAt, NORTH, SOUTH, WEST, work } from './limbs.js';

const FEET = 14, FLAT = 0.625, LEAN = Math.SQRT1_2, BLEND = 2.5;

export const ANGLES = [
  { label: 'Front', sides: [SOUTH, SOUTH] },
  { label: '3/4 Right', sides: [SOUTH, EAST] },
  { label: 'Right', sides: [EAST, EAST] },
  { label: 'Back-Right', sides: [NORTH, EAST] },
  { label: 'Back', sides: [NORTH, NORTH] },
  { label: 'Back-Left', sides: [NORTH, WEST] },
  { label: 'Left', sides: [WEST, WEST] },
  { label: '3/4 Left', sides: [SOUTH, WEST] },
];

const BACKDROPS = {
  lobby: { bg: [22, 36, 42], rug: [0.55, 0.23, 0.19], rim: [0.78, 0.6, 0.29], glow: [1.0, 0.82, 0.48], glowAlpha: 0.22 },
  rooftop: { bg: [14, 21, 36], rug: [0.18, 0.27, 0.38], rim: [0.54, 0.72, 0.88], glow: [0.62, 0.8, 1.0], glowAlpha: 0.2 },
  neon: { bg: [26, 17, 36], rug: [0.32, 0.16, 0.38], rim: [0.9, 0.44, 0.62], glow: [0.95, 0.45, 0.72], glowAlpha: 0.25 },
};

export class PreviewStage {
  #painter = null; #looks = new Map(); #moves = new Map();
  angleIndex = 0; autoSpin = false; framing = 'full'; zoom = 1;
  motion = 'idle'; backdrop = 'lobby';
  lookId = null; loading = false;
  #tracks = [{ pose: {}, from: {} }, { pose: {}, from: {} }];
  #was = null; #changed = -100; #since = 0; #walked = 0; #lastClock = null;
  #act = null; #idleNext = 30; #spinNext = 0;

  constructor(canvas, fetchLook, fetchMove, onAngleChange = null) {
    this.canvas = canvas;
    this.fetchLook = fetchLook;
    this.fetchMove = fetchMove;
    this.onAngleChange = onAngleChange;
    if (!canvas) return;
    try {
      this.#painter = new Painter(canvas);
    } catch {
      this.#painter = null;
    }
    this.#bindInput();
  }

  get available() { return Boolean(this.#painter); }
  get angleLabel() { return ANGLES[this.angleIndex]?.label ?? 'Front'; }

  turn(delta) {
    this.angleIndex = (this.angleIndex + delta + ANGLES.length) % ANGLES.length;
    this.onAngleChange?.(this.angleLabel, this.angleIndex);
  }

  setMotion(motion) {
    if (this.motion === motion) {
      if (motion.startsWith('gesture:')) {
        this.#act = { name: motion.slice(8), time: this.#clock() };
      }
      return;
    }
    this.motion = motion;
    const clock = this.#clock();
    this.#since = clock;
    if (motion.startsWith('gesture:')) {
      this.#act = { name: motion.slice(8), time: clock };
    } else {
      this.#act = null;
    }
  }

  setFraming(mode) {
    this.framing = mode === 'face' ? 'face' : 'full';
    this.zoom = 1;
  }

  /** Requests and caches a look id into this preview painter's texture sheet, keeping the previous look visible while loading. */
  showLook(id) {
    if (!id || !this.#painter) return;
    const key = String(id);
    this.targetId = key;
    if (this.#looks.get(key)) {
      this.lookId = key;
      this.loading = false;
      return;
    }
    this.loading = true;
    if (this.#looks.has(key)) return;
    this.#looks.set(key, null);
    this.fetchLook(key).then(raw => {
      if (!raw || raw.error || !raw.pieces) {
        this.#looks.delete(key);
        if (this.targetId === key) this.loading = false;
        return;
      }
      try {
        if (this.#looks.size > 90) this.#resetSheet();
        const uploaded = {
          hem: raw.hem,
          wide: raw.wide,
          pieces: Object.fromEntries(Object.entries(raw.pieces).map(([name, s]) => [name, this.#take(s)])),
          held: raw.held ? { ...raw.held, sprite: this.#take(raw.held.sprite) } : null,
        };
        this.#looks.set(key, uploaded);
      } catch {
        this.#resetSheet();
        const uploaded = {
          hem: raw.hem,
          wide: raw.wide,
          pieces: Object.fromEntries(Object.entries(raw.pieces).map(([name, s]) => [name, this.#take(s)])),
          held: raw.held ? { ...raw.held, sprite: this.#take(raw.held.sprite) } : null,
        };
        this.#looks.set(key, uploaded);
      }
      if (this.targetId === key) {
        this.lookId = key;
        this.loading = false;
      }
    }, () => {
      this.#looks.delete(key);
      if (this.targetId === key) this.loading = false;
    });
  }

  #resetSheet() {
    this.#painter.clear();
    const keepKey = this.lookId;
    const prev = keepKey ? this.#looks.get(keepKey) : null;
    this.#looks.clear();
    if (prev) {
      // Re-upload active look so there is no blank frame
      try {
        const reup = {
          hem: prev.hem,
          wide: prev.wide,
          pieces: Object.fromEntries(Object.entries(prev.pieces).map(([n, p]) => [n, this.#reupload(p)])),
          held: prev.held ? { ...prev.held, sprite: this.#reupload(prev.held.sprite) } : null,
        };
        this.#looks.set(keepKey, reup);
      } catch { /* sheet cleared */ }
    }
  }

  #reupload(pic) {
    const drawn = pic.kept.map(rgba => this.#painter.add(rgba, pic.width, pic.height));
    return { width: pic.width, height: pic.height, dirs: Object.fromEntries(Object.entries(pic.first).map(([d, idx]) => [d, drawn[idx]])), kept: pic.kept, first: pic.first };
  }

  #take(sprite) {
    const kept = sprite.pictures.map(text => Uint8Array.from(atob(text), c => c.charCodeAt(0)));
    const drawn = kept.map(rgba => this.#painter.add(rgba, sprite.width, sprite.height));
    if (drawn.includes(undefined)) throw new Error('preview sheet full');
    const first = Object.fromEntries(Object.entries(sprite.dirs).map(([dir, [idx]]) => [dir, idx]));
    const dirs = Object.fromEntries(Object.entries(first).map(([dir, idx]) => [dir, drawn[idx]]));
    return { width: sprite.width, height: sprite.height, dirs, kept, first };
  }

  #turned(look, front, side) {
    const key = `${front} ${side}`;
    look.turned ??= {};
    if (!look.turned[key]) {
      const pieces = turnedPieces(look.pieces, (name, way) => {
        const s = look.pieces[name];
        return s.kept[s.first[way]];
      }, front, side);
      const built = Object.fromEntries(Object.entries(pieces).map(([name, { rgba, width, height }]) => [name, { width, height, picture: this.#painter.add(rgba, width, height) }]));
      if (Object.values(built).some(p => p.picture === undefined)) {
        this.#resetSheet();
        return null;
      }
      look.turned[key] = built;
    }
    return look.turned[key];
  }

  #move(name) {
    if (!this.#moves.has(name)) {
      this.#moves.set(name, null);
      this.fetchMove(name).then(m => {
        if (!m || m.error) setTimeout(() => this.#moves.delete(name), 2000);
        else this.#moves.set(name, m);
      }, () => this.#moves.delete(name));
    }
    return this.#moves.get(name);
  }

  #clock(now = performance.now()) { return now / 100; }

  #bindInput() {
    let dragX = null;
    this.canvas.addEventListener('pointerdown', e => {
      this.canvas.setPointerCapture(e.pointerId);
      dragX = e.clientX;
    });
    this.canvas.addEventListener('pointermove', e => {
      if (dragX === null) return;
      const dx = e.clientX - dragX;
      if (Math.abs(dx) >= 26) {
        const steps = Math.trunc(dx / 26);
        this.autoSpin = false;
        this.turn(steps > 0 ? 1 : -1);
        dragX += steps * 26;
      }
    });
    const endDrag = () => { dragX = null; };
    this.canvas.addEventListener('pointerup', endDrag);
    this.canvas.addEventListener('pointercancel', endDrag);
    this.canvas.addEventListener('wheel', e => {
      e.preventDefault();
      this.zoom = Math.max(0.75, Math.min(1.85, this.zoom * Math.exp(-e.deltaY / 500)));
    }, { passive: false });
  }

  #pose(track, side, clock, doing, move, walking) {
    let pose = {}, facing = side;
    if (move && walking) pose = gaitAt(move, side, this.#walked);
    else if (move) ({ pose, facing } = moveAt(move, side, doing?.startsWith('dance:') ? clock - this.#since : Math.max(0, clock - this.#changed), track.from) ?? { pose: {}, facing: side });
    const act = this.#act && this.#move(this.#act.name);
    if (act) {
      const length = lengthOf(act), age = clock - this.#act.time;
      if (age <= length + BLEND) {
        pose = between(pose, moveAt(act, facing, Math.min(age, length - 0.001), pose).pose, age > length ? 1 - (age - length) / BLEND : 1, Boolean(doing));
      }
    }
    const fresh = Math.min(1, (clock - this.#changed) / BLEND);
    if (fresh < 1) pose = between(track.from, pose, fresh * fresh * (3 - 2 * fresh));
    track.pose = pose;
    return facing;
  }

  draw(now = performance.now()) {
    const p = this.#painter;
    if (!p || !this.canvas.isConnected) return;
    const rect = this.canvas.getBoundingClientRect();
    if (rect.width < 4 || rect.height < 4) return;
    const dpr = Math.min(devicePixelRatio || 1, 3);
    const width = Math.round(rect.width * dpr), height = Math.round(rect.height * dpr);
    if (this.canvas.width !== width || this.canvas.height !== height) {
      this.canvas.width = width;
      this.canvas.height = height;
    }

    const clock = this.#clock(now);
    const dt = this.#lastClock === null ? 0 : Math.min(2, Math.max(0, clock - this.#lastClock));
    this.#lastClock = clock;

    if (this.autoSpin && now > this.#spinNext) {
      this.#spinNext = now + 950;
      this.turn(1);
    }

    const theme = BACKDROPS[this.backdrop] ?? BACKDROPS.lobby;
    const baseSpan = this.framing === 'face' ? 23 : 46;
    const scale = Math.min(width / baseSpan, height / baseSpan) * this.zoom;
    const camY = this.framing === 'face' ? 22.5 : 14.5;
    p.begin(theme.bg, { x: 0, y: camY, scale });

    // Ambient spotlight & Art Deco floor medallion
    p.piece(p.glow, [1.8, 0, -43, 0, 1.5, -18], ...theme.glow, theme.glowAlpha, true);
    p.piece(p.soft, [0.78, 0, -18.7, 0, 0.3, -9.2], ...theme.rim, 0.55);
    p.piece(p.soft, [0.68, 0, -16.3, 0, 0.25, -8.0], ...theme.rug, 0.85);

    const look = this.lookId ? this.#looks.get(this.lookId) : null;
    if (!look) {
      p.end();
      return;
    }

    const walking = this.motion === 'walk';
    if (walking) this.#walked += dt * 2.4;
    const isGesture = this.motion.startsWith('gesture:');
    const doing = walking ? 'walk' : (this.motion === 'idle' || isGesture) ? null : this.motion;
    const move = doing ? this.#move(doing) : null;
    const dancing = Boolean(doing?.startsWith('dance:'));

    const stateKey = `${doing ?? 'stand'} ${this.angleIndex}`;
    if (this.#was !== stateKey) {
      this.#was = stateKey;
      this.#changed = clock;
      for (const t of this.#tracks) t.from = t.pose;
    }

    if (isGesture) {
      const gName = this.motion.slice(8);
      const actMove = this.#move(gName);
      const dur = actMove ? lengthOf(actMove) + BLEND + 6 : 24;
      if (!this.#act || this.#act.name !== gName || clock - this.#act.time > dur) {
        this.#act = { name: gName, time: clock };
      }
    } else if (!dancing && !walking && !this.#act && clock > this.#idleNext) {
      const small = ['breathe', 'breathe', 'look round', ...(doing ? [] : ['shift weight'])];
      this.#act = { name: small[Math.floor(Math.random() * small.length)], time: clock };
      this.#idleNext = clock + 45 + Math.random() * 70;
    } else if (this.#act) {
      const actMove = this.#move(this.#act.name);
      if (clock - this.#act.time > (actMove ? lengthOf(actMove) + BLEND : 20)) this.#act = null;
    }

    const sides = ANGLES[this.angleIndex]?.sides ?? [SOUTH, SOUTH];
    const faced = this.#tracks.map((track, i) => this.#pose(track, sides[i], clock, doing, move, walking));
    const [one, two] = this.#tracks.map(t => t.pose);
    const quarter = isQuarter(...faced), swapped = quarter && Boolean(faced[0] & (EAST | WEST));
    const [front, side] = swapped ? [faced[1], faced[0]] : faced;
    const [ahead, aside] = swapped ? [two, one] : [one, two];
    const facing = quarter ? side : front;

    const steps = way => quarter ? ((ahead[way] ?? 0) + (aside[way] ?? 0)) * LEAN : (ahead[way] ?? 0);
    const px = steps('x'), py = steps('y') * FLAT;
    const lift = doing === 'sit' ? 4 : 0;

    p.piece(p.soft, [0.44, 0, -10.5 + px, 0, 0.24, -6 + py], 0, 0, 0, 1 - Math.min(0.6, (ahead.hop ?? 0) / 20));

    const middle = [1, 0, px, 0, 1, FEET + lift + py];
    const acting = this.#act && !['breathe', 'look round', 'shift weight'].includes(this.#act.name);
    const held = look.held && !(move?.free && dancing) ? look.held : null;
    const over = held && !quarter && acting && (facing === NORTH || facing === WEST);
    const sight = over ? (facing === NORTH ? SOUTH : EAST) : facing;
    const hold = held?.holds?.[sight];
    const worn = {
      hem: look.hem,
      wide: look.wide,
      holds: hold ? { r: over ? [-hold[0], hold[1]] : hold } : {},
      over: over ? 'r' : null,
      level: held ? 'r' : null,
      grip: move?.grip ?? 1,
      wrist: move?.wrist ?? null,
    };
    const parts = quarter ? workTurned(ahead, front, aside, side, worn) : work(ahead, facing, worn);
    const turned = quarter && this.#turned(look, front, side);
    if (quarter && !turned) {
      p.end();
      return;
    }
    const whole = both(parts.body, middle);
    for (const [piece, shade] of LAYERS[facing]) {
      const inHand = piece === 'r_held';
      const picture = piece.endsWith('held') ? (inHand ? held?.sprite : null) : look.pieces[piece];
      if (!picture) continue;
      const m = both(parts[piece], whole), half = picture.width / 2;
      const lx = inHand ? held.x - 16 : -half, ly = inHand ? held.y - 16 : -picture.height / 2;
      const tint = Math.min(1, quarter ? (1 + shade) / 2 : shade);
      p.piece(
        quarter && !inHand ? turned[piece].picture : picture.dirs[inHand ? sight : facing],
        [m[0], m[1], m[2] + m[0] * lx + m[1] * ly, m[3], m[4], m[5] + m[3] * lx + m[4] * ly],
        tint, tint, tint,
      );
    }
    p.end();
  }
}
