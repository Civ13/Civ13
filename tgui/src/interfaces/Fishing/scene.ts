/*
 * The picture of the water from the side: the fisher on the bank, a deck or the ice, the water, its bed and all that swims there. It is
 * drawn in pixels of its own and shown twice as large. Everything in it moves softly; nothing flashes.
 */

import {
  BED,
  HEIGHT,
  HOLE,
  lengthOf,
  type Pond,
  SHORE,
  type Stand,
  SURFACE,
  type Swimmer,
  TIP,
  WIDTH,
} from './pond';

type Ctx = CanvasRenderingContext2D;

/** The same number from 0 to 1 every time for the same place. */
const grain = (x: number, y = 0) => {
  const n = Math.sin(x * 127.1 + y * 311.7) * 43758.5453;
  return n - Math.floor(n);
};

const dot = (ctx: Ctx, colour: string, x: number, y: number, w = 1, h = 1) => {
  ctx.fillStyle = colour;
  ctx.fillRect(Math.round(x), Math.round(y), w, h);
};

/** A straight line of whole pixels. */
const line = (
  ctx: Ctx,
  colour: string,
  x0: number,
  y0: number,
  x1: number,
  y1: number,
  thick = 1,
) => {
  const steps = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0), 1);
  for (let i = 0; i <= steps; i++) {
    const part = i / steps;
    dot(
      ctx,
      colour,
      x0 + (x1 - x0) * part,
      y0 + (y1 - y0) * part,
      thick,
      thick,
    );
  }
};

const canvas = () => {
  const made = document.createElement('canvas');
  made.width = WIDTH;
  made.height = HEIGHT;
  return made;
};

const fade = (ctx: Ctx, from: number, to: number, colours: string[]) => {
  const made = ctx.createLinearGradient(0, from, 0, to);
  colours.forEach((colour, i) => {
    made.addColorStop(i / (colours.length - 1), colour);
  });
  ctx.fillStyle = made;
  ctx.fillRect(0, from, WIDTH, to - from);
};

/** What kind of water it is (fishing_window.dm). */
export type Water = 'river' | 'sea' | 'jungle' | 'swamp' | 'cave';
export type Place = {
  water: Water;
  stand: Stand;
  night: boolean;
  /** The fisher's hair and skin, and whether the rod has a reel. */
  hair: string;
  skin: string;
  reel: boolean;
};

type Look = {
  sky: string[];
  water: string[];
  /** Two rows of hills, trees or rock behind the water. */
  far: string;
  near: string;
  stone: string[];
  bank: string[];
  weed: string[];
};

const LOOKS: Record<Water, Look> = {
  river: {
    sky: ['#93bcc4', '#c9d9c8'],
    water: ['#3f7f8c', '#2f6678', '#214c60', '#183a4c'],
    far: '#7fa38c',
    near: '#5c8763',
    stone: ['#2b3f45', '#4a646a', '#688288', '#87a09f'],
    bank: ['#3d2f22', '#5c4630', '#76603f', '#5f8a4a', '#7ba85c'],
    weed: ['#3f7a55', '#5a9467'],
  },
  sea: {
    sky: ['#8fb3c9', '#cfdcdc'],
    water: ['#3a7893', '#2a5c7b', '#1d4362', '#14304b'],
    far: '#9db7c0',
    near: '#86a3ad',
    stone: ['#394650', '#5a6a70', '#7b8a8a', '#9aa69f'],
    bank: ['#6b5a40', '#a58d62', '#bfa878', '#c9b485', '#d8c698'],
    weed: ['#5d6b3a', '#7b8a4b'],
  },
  jungle: {
    sky: ['#a9c3a8', '#d2d9ae'],
    water: ['#5f7f5c', '#4a6a50', '#365142', '#273d35'],
    far: '#5f8a5a',
    near: '#3d6b42',
    stone: ['#3a3528', '#5d5540', '#7a7054', '#968b6b'],
    bank: ['#3a2a1c', '#5a402a', '#73563a', '#3f7a3c', '#5e9a4c'],
    weed: ['#3f7040', '#5f9050'],
  },
  swamp: {
    sky: ['#9aa695', '#bfc3a4'],
    water: ['#5d6a4a', '#48573f', '#364334', '#28332a'],
    far: '#7c8a70',
    near: '#5c6c50',
    stone: ['#2e2c22', '#4a4635', '#635d48', '#7c755d'],
    bank: ['#2f271c', '#463a29', '#5a4c35', '#5a6e3a', '#76874a'],
    weed: ['#54683a', '#71824c'],
  },
  cave: {
    sky: ['#15131a', '#262230'],
    water: ['#2c5566', '#22455a', '#1a3448', '#132636'],
    far: '#2b2735',
    near: '#363041',
    stone: ['#1c222c', '#333c49', '#4a5564', '#64707e'],
    bank: ['#25222b', '#38333f', '#4b4552', '#4f6b62', '#6a8a7c'],
    weed: ['#5a6d8c', '#7f93ad'],
  },
};

/** Snow over the hills and the water, where the fisher sits at a hole. */
const SNOW = { far: '#c3d0d6', near: '#aebfc7', ice: '#cfdee3', edge: '#8fb0bd', deep: '#7499a8', hole: '#2f6678' };

/** How high the land behind the water stands: hills, a low far coast, or the crowns of trees. */
const horizon = ({ water, stand }: Place, x: number) => {
  if (water === 'sea') {
    // On the open sea there is nothing but the horizon.
    return stand === 'deck'
      ? [SURFACE, SURFACE]
      : [51 + Math.sin(x / 37) * 3, 55 + Math.sin(x / 19 + 2) * 1.5];
  }
  if (water === 'jungle' || water === 'swamp') {
    const low = water === 'swamp' ? 9 : 0;
    const crown = (wide: number, seed: number) => {
      const part = ((x + seed) % wide) / wide;
      return (
        Math.sqrt(1 - (part * 2 - 1) ** 2) *
        (7 + grain(Math.floor((x + seed) / wide), seed) * 9)
      );
    };
    return [31 + low - crown(27, 5), 47 + low * 0.4 - crown(21, 13)];
  }
  return [
    25 + Math.sin(x / 31) * 8 + Math.sin(x / 13 + 1) * 2,
    41 + Math.sin(x / 21 + 2) * 5 + Math.sin(x / 7) * 1.4,
  ];
};

const drawBack = (ctx: Ctx, look: Look, place: Place) => {
  const cave = place.water === 'cave';
  const snow = place.stand === 'ice';
  fade(ctx, 0, SURFACE, look.sky);
  for (let x = 0; x < WIDTH; x++) {
    if (cave) {
      // The rock overhead hangs down in teeth, and the far wall rises from the water.
      const tooth = Math.max(0, 1 - Math.abs(((x + 9) % 46) - 23) / 9);
      dot(
        ctx,
        look.far,
        x,
        0,
        1,
        8 +
          Math.sin(x / 19) * 3 +
          tooth * (8 + grain(Math.floor((x + 9) / 46)) * 14),
      );
      const wall = 34 + Math.sin(x / 23) * 5 + Math.sin(x / 9 + 2) * 2;
      dot(ctx, look.near, x, wall, 1, SURFACE - wall);
    } else {
      const [far, near] = horizon(place, x);
      dot(ctx, snow ? SNOW.far : look.far, x, far, 1, Math.max(SURFACE - far, 0));
      dot(ctx, snow ? SNOW.near : look.near, x, near, 1, Math.max(SURFACE - near, 0));
    }
  }
  if (cave) {
    // Mushrooms that give a little light.
    for (const [x, y] of [
      [34, 50],
      [40, 47],
      [118, 51],
      [171, 48],
      [178, 52],
    ]) {
      dot(ctx, '#6f8a97', x, y, 1, 5);
      dot(ctx, '#8fc0c4', x - 2, y - 2, 5, 2);
      dot(ctx, '#b2d8d6', x - 1, y - 3, 3, 1);
    }
  }
  fade(ctx, SURFACE, HEIGHT, look.water);
};

const drawBed = (ctx: Ctx, look: Look, pond: Pond) => {
  const bank = pond.stand === 'bank';
  const end = bank ? SHORE : WIDTH;
  for (let x = 0; x < end; x++) {
    const top = pond.bedAt(x);
    dot(ctx, look.stone[0], x, top, 1, HEIGHT - top);
  }
  // Round stones along the bed and on each step to the bank.
  for (let i = -1; i < (bank ? 18 : 22); i++) {
    const wide = 15 + Math.floor(grain(i, 5) * 5);
    const left = i * 16 + Math.floor(grain(i, 2) * 4);
    const top = pond.bedAt(Math.min(left + wide / 2, end - 1)) - 1;
    if (left > end) {
      continue;
    }
    for (let x = 0; x < wide; x++) {
      const part = (x + 0.5) / wide;
      const high = Math.round(Math.sqrt(1 - (part * 2 - 1) ** 2) * 6);
      dot(ctx, look.stone[1], left + x, top + 6 - high, 1, high + 7);
      dot(
        ctx,
        look.stone[2],
        left + x,
        top + 6 - high,
        1,
        Math.max(high - 2, 0),
      );
      if (part > 0.2 && part < 0.6) {
        dot(ctx, look.stone[3], left + x, top + 7 - high, 1, 1);
      }
    }
  }
  if (!bank) {
    return;
  }
  // The rock under the bank, in rough courses.
  for (let y = SURFACE - 6; y < HEIGHT; y++) {
    for (let x = SHORE; x < WIDTH; x++) {
      const course = Math.floor((y + Math.sin(x / 11) * 2) / 11);
      const seam = Math.floor(y + Math.sin(x / 11) * 2) % 11 === 0;
      const tone = seam
        ? 0
        : grain(Math.floor((x + course * 9) / 21), course) > 0.5
          ? 1
          : 2;
      dot(ctx, look.stone[tone], x, y);
    }
  }
};

/** The planks of a deck or pier on its posts. */
const drawDeck = (ctx: Ctx) => {
  for (const x of [262, 303]) {
    dot(ctx, '#241a12', x - 1, 52, 8, BED - 50);
    dot(ctx, '#5b4431', x, 52, 6, BED - 51);
    dot(ctx, '#6f5640', x + 1, 52, 2, BED - 51);
  }
  dot(ctx, '#241a12', SHORE - 4, 45, WIDTH, 9);
  dot(ctx, '#7a5e42', SHORE - 3, 46, WIDTH, 4);
  dot(ctx, '#5b4431', SHORE - 3, 50, WIDTH, 3);
  for (let x = SHORE + 9; x < WIDTH; x += 17) {
    dot(ctx, '#5b4431', x, 46, 1, 4);
  }
};

/** The ice over the water, with the hole the line goes down and the block the fisher sits on. */
const drawIce = (ctx: Ctx) => {
  dot(ctx, SNOW.hole, HOLE.x - HOLE.half, SURFACE - 3, HOLE.half * 2, 5);
  for (const [from, to] of [
    [0, HOLE.x - HOLE.half],
    [HOLE.x + HOLE.half, WIDTH],
  ]) {
    dot(ctx, SNOW.ice, from, SURFACE - 6, to - from, 3);
    dot(ctx, SNOW.edge, from, SURFACE - 3, to - from, 4);
    dot(ctx, SNOW.deep, from, SURFACE + 1, to - from, 2);
  }
  dot(ctx, '#2a211c', 258, 45, 15, 8);
  dot(ctx, '#7a5e42', 259, 46, 13, 6);
  dot(ctx, '#5b4431', 259, 49, 13, 1);
};

/** The earth the fisher sits on, with grass over it. */
const drawBank = (ctx: Ctx, look: Look) => {
  const { bank } = look;
  dot(ctx, bank[0], SHORE - 4, 50, WIDTH, 10);
  dot(ctx, bank[1], SHORE - 3, 47, WIDTH, 10);
  dot(ctx, bank[2], SHORE - 2, 46, WIDTH, 4);
  for (let x = SHORE - 3; x < WIDTH; x++) {
    const tall =
      2 +
      Math.floor(grain(x, 9) * 3) +
      (x > 294 ? Math.floor(grain(x, 4) * 5) : 0);
    dot(ctx, bank[3], x, 46 - tall + 2, 1, tall + 1);
    if (grain(x, 1) > 0.6) {
      dot(ctx, bank[4], x, 46 - tall + 2, 1, 2);
    }
  }
};

/** Weeds that sway in the water. */
const drawWeeds = (ctx: Ctx, look: Look, pond: Pond) => {
  const { time } = pond;
  for (const [x, tall] of [
    [24, 30],
    [31, 21],
    [92, 17],
    [150, 25],
    [158, 15],
    [205, 20],
  ]) {
    const foot = pond.bedAt(x);
    for (let up = 0; up < tall; up++) {
      const sway = Math.sin(time * 0.9 + x + up / 9) * (up / tall) * 3;
      dot(ctx, look.weed[up % 6 < 3 ? 0 : 1], x + sway, foot - up, 2, 1);
      if (up % 6 === 4 && up < tall - 2) {
        const side = up % 12 === 4 ? 2 : -3;
        dot(ctx, look.weed[1], x + sway + side, foot - up - 1, 3, 1);
      }
    }
  }
};

type Coat = {
  back: string;
  side: string;
  belly: string;
  line: string;
  fin: string;
};

const COATS: Record<string, Coat> = {
  fish: {
    back: '#5f6a2c',
    side: '#a3a24c',
    belly: '#ddd3a0',
    line: '#23270f',
    fin: '#b56b3a',
  },
  trout: {
    back: '#4c6248',
    side: '#8fa184',
    belly: '#dcd5c0',
    line: '#1c2620',
    fin: '#7d7a5c',
  },
  salmon: {
    back: '#50606c',
    side: '#a9b3b4',
    belly: '#e2d6cc',
    line: '#1d262c',
    fin: '#8c7f7c',
  },
  catfish: {
    back: '#3f3d3c',
    side: '#64605a',
    belly: '#b3a893',
    line: '#171617',
    fin: '#4c4946',
  },
  cod: {
    back: '#6a6240',
    side: '#a0946a',
    belly: '#ded6bd',
    line: '#29261a',
    fin: '#7e7452',
  },
  herring: {
    back: '#3f6274',
    side: '#a9bcc4',
    belly: '#dfe6e4',
    line: '#1b2a33',
    fin: '#7f949c',
  },
  tuna: {
    back: '#26394f',
    side: '#6d8395',
    belly: '#cfd6d6',
    line: '#121b26',
    fin: '#c2a24c',
  },
  squid: {
    back: '#b9767a',
    side: '#dba3a0',
    belly: '#efcfc6',
    line: '#5b2f38',
    fin: '#c98788',
  },
  cave_fish: {
    back: '#c8a6a8',
    side: '#e4cfcd',
    belly: '#f3e7e3',
    line: '#6b4c54',
    fin: '#d6b3b4',
  },
};

/** How high each kind is for its length. */
const BUILD: Record<string, number> = {
  fish: 0.44,
  herring: 0.28,
  salmon: 0.32,
  tuna: 0.38,
};

/** How thick a fish is along its length, from the mouth at 0 to the root of the tail at 1. */
const girth = (kind: string, part: number) => {
  const front = kind === 'catfish' ? 0.62 : 0.4;
  return (
    Math.min(1, front + Math.sqrt(part) * 1.1) *
    (1 - Math.max(0, part - 0.35) ** 1.3 * 1.25)
  );
};

/** A squid, arms first, its mantle drawing in and out as it swims. */
const drawSquid = (ctx: Ctx, one: Swimmer) => {
  const coat = COATS.squid;
  const long = lengthOf(one.info);
  const nose = one.x + (one.way * long) / 2;
  const at = (along: number) => nose - one.way * along;
  const head = Math.round(long * 0.38);
  const wide = long * (0.15 + Math.sin(one.stroke) * 0.015);
  for (const arm of [-2, -1, 0, 1, 2]) {
    for (let along = 0; along < head; along++) {
      const free = 1 - along / head;
      const y =
        one.y + arm * 1.4 + Math.sin(one.stroke * 0.7 + arm + along / 4) * free * 2;
      dot(ctx, arm % 2 ? coat.side : coat.back, at(along), y);
    }
  }
  for (let along = head - 3; along < long; along++) {
    const part = (along - head + 3) / (long - head + 3);
    const tall = Math.max(0, Math.round(wide * Math.sqrt(1 - part ** 2.4)));
    const fin = part > 0.55 ? Math.round(Math.sin(((part - 0.55) / 0.45) * Math.PI) * wide * 0.9) : 0;
    dot(ctx, coat.line, at(along), one.y - tall - fin - 1, 1, (tall + fin) * 2 + 3);
    dot(ctx, coat.fin, at(along), one.y - tall - fin, 1, (tall + fin) * 2 + 1);
    dot(ctx, coat.side, at(along), one.y - tall, 1, tall * 2 + 1);
    dot(ctx, coat.back, at(along), one.y - tall, 1, Math.max(1, Math.round(tall * 0.6)));
    dot(ctx, coat.belly, at(along), one.y + Math.round(tall * 0.5), 1, Math.max(1, Math.round(tall * 0.4)));
  }
  dot(ctx, '#efe6c4', at(head), one.y - 1, 2, 2);
  dot(ctx, '#15130f', at(head), one.y - 1);
};

const drawFish = (ctx: Ctx, one: Swimmer, strain: number) => {
  const { kind } = one.info;
  if (kind === 'squid') {
    drawSquid(ctx, one);
    return;
  }
  const coat = COATS[kind] || COATS.trout;
  const long = lengthOf(one.info);
  const body = Math.round(long * 0.8);
  const half = (long * (BUILD[kind] || 0.36)) / 2;
  const lively = one.mood === 'fights' ? 1.6 : one.mood === 'flees' ? 1.4 : 1;
  const nose = one.x + (one.way * long) / 2;
  const at = (along: number) => nose - one.way * along;
  // The tail end swings more than the head.
  const bend = (along: number) =>
    Math.sin(one.stroke - along / (long / 4)) *
      (along / long) *
      (long / 16) *
      lively +
    (one.mood === 'fights' ? (along / long) * strain * 4 : 0);
  // The tail fin, open and closed with the stroke.
  const open = 0.8 + Math.sin(one.stroke) * 0.2;
  for (let along = body - 1; along < long; along++) {
    const part = (along - body + 1) / (long - body);
    const tall = Math.max(1, (0.25 + part * 0.8) * half * open);
    dot(
      ctx,
      coat.line,
      at(along),
      one.y + bend(along) - tall - 1,
      1,
      Math.round(tall * 2) + 3,
    );
    dot(
      ctx,
      coat.fin,
      at(along),
      one.y + bend(along) - tall,
      1,
      Math.round(tall * 2) + 1,
    );
  }
  // Fins above and below.
  {
    for (let along = Math.round(long * 0.3); along < long * 0.62; along++) {
      const part = (along / long - 0.3) / 0.32;
      const up = Math.round(Math.sin(part * Math.PI) * half * 0.6) + 1;
      const top = one.y + bend(along) - girth(kind, along / body) * half;
      dot(ctx, coat.line, at(along), top - up - 1, 1, up + 1);
      dot(ctx, coat.fin, at(along), top - up, 1, up + 1);
      if (part > 0.35 && part < 0.8) {
        const under = one.y + bend(along) + girth(kind, along / body) * half;
        dot(ctx, coat.fin, at(along), under, 1, Math.round(half * 0.5) + 1);
      }
    }
  }
  for (let along = 0; along < body; along++) {
    const part = along / body;
    const tall = Math.max(1, Math.round(girth(kind, part) * half));
    const y = Math.round(one.y + bend(along));
    dot(ctx, coat.line, at(along), y - tall - 1, 1, tall * 2 + 3);
    dot(ctx, coat.side, at(along), y - tall, 1, tall * 2 + 1);
    dot(
      ctx,
      coat.back,
      at(along),
      y - tall,
      1,
      Math.max(1, Math.round(tall * 0.7)),
    );
    dot(
      ctx,
      coat.belly,
      at(along),
      y + Math.round(tall * 0.45),
      1,
      Math.max(1, tall - Math.round(tall * 0.45) + 1),
    );
    if (kind === 'cod') {
      dot(ctx, coat.belly, at(along), y - Math.round(tall * 0.15));
    }
    if (kind === 'trout' || kind === 'salmon') {
      if (kind === 'trout') {
        dot(ctx, '#c98a86', at(along), y, 1, 1);
      }
      if (grain(along, 7) > 0.72) {
        dot(
          ctx,
          '#2c3a2e',
          at(along),
          y - Math.round(tall * (0.35 + grain(along, 3) * 0.4)),
        );
      }
    }
    if (kind === 'fish' && along > body * 0.25 && along % 5 === 0) {
      dot(ctx, coat.back, at(along), y - tall, 1, tall + 1);
    }
  }
  dot(ctx, coat.line, at(-1), one.y - 1, 1, 3);
  const eye = Math.round(long * 0.13);
  if (kind === 'cave_fish') {
    // Blind, as things in the dark are.
    dot(ctx, coat.back, at(eye), one.y - 1);
  } else {
    const big = long > 26 ? 2 : 1;
    dot(ctx, '#efe6c4', at(eye) - (big - 1), one.y - half * 0.35, big, big);
    dot(ctx, '#15130f', at(eye), one.y - half * 0.35);
  }
  if (kind === 'catfish') {
    // Its whiskers.
    line(ctx, coat.line, at(1), one.y + 2, at(5), one.y + 7);
    line(ctx, coat.line, at(-1), one.y + 1, at(-3), one.y + 6);
  }
};

/** The fisher on the bank, looking over the water. */
const drawFisher = (ctx: Ctx, pond: Pond, place: Place) => {
  const lean =
    pond.phase === 'draws'
      ? pond.power * 3
      : pond.phase === 'fights'
        ? 1 + pond.strain * 2
        : 0;
  const x = 262 + Math.round(lean);
  const breath = Math.round(Math.sin(pond.time * 1.4) * 0.5 + 0.5);
  // Legs over the edge and the boots.
  dot(ctx, '#2a211c', 255, 42, 14, 6);
  dot(ctx, '#5b4632', 256, 43, 12, 4);
  dot(ctx, '#2a211c', 252, 44, 6, 9);
  dot(ctx, '#6b5138', 253, 45, 4, 5);
  dot(ctx, '#3c2c22', 251, 49, 6, 4);
  // The body in a plain shirt and a belt.
  dot(ctx, '#3a342a', x - 6, 24 + breath, 14, 21 - breath);
  dot(ctx, '#b5a684', x - 5, 25 + breath, 12, 19 - breath);
  dot(ctx, '#cbbd9b', x + 2, 26 + breath, 4, 10);
  dot(ctx, '#5a4028', x - 5, 40, 12, 2);
  // The head, looking out over the water.
  const y = 11 + breath;
  dot(ctx, '#2a211c', x - 5, y, 11, 13);
  dot(ctx, place.skin, x - 4, y + 3, 8, 9);
  dot(ctx, place.skin, x - 6, y + 6, 2, 2);
  dot(ctx, '#1c1512', x - 3, y + 5, 1, 2);
  dot(ctx, '#2a211c', x - 4, y + 10, 3, 1);
  dot(ctx, place.hair, x - 4, y + 1, 9, 3);
  dot(ctx, place.hair, x + 1, y + 3, 4, 7);
  dot(ctx, place.skin, x, y + 6, 2, 2);
};

/** Where the tip of the rod is now. */
const tipOf = (pond: Pond) => {
  if (pond.phase === 'draws') {
    return { x: TIP.x + pond.power * 40, y: TIP.y - 14 - pond.power * 8 };
  }
  if (pond.phase === 'fights') {
    return { x: TIP.x + 2 - pond.strain * 5, y: TIP.y - 8 + pond.strain * 12 };
  }
  return {
    x: TIP.x,
    y: TIP.y + (pond.held && pond.phase === 'sinks' ? -6 : 0),
  };
};

const drawRod = (ctx: Ctx, pond: Pond, place: Place) => {
  const tip = tipOf(pond);
  const hand = { x: 256, y: 33 };
  // It bends under a fish.
  const bend = pond.phase === 'fights' ? 3 + pond.strain * 5 : 1;
  const middle = {
    x: (hand.x + tip.x) / 2 + 1,
    y: (hand.y + tip.y) / 2 - bend,
  };
  dot(ctx, '#3a342a', 255, 30, 9, 6);
  dot(ctx, '#b5a684', 257, 31, 7, 4);
  for (const [colour, down] of [
    ['#2a1c12', 1],
    ['#a07744', 0],
  ] as const) {
    let last = hand;
    for (let i = 1; i <= 10; i++) {
      const p = i / 10;
      const next = {
        x: hand.x * (1 - p) ** 2 + 2 * middle.x * p * (1 - p) + tip.x * p ** 2,
        y: hand.y * (1 - p) ** 2 + 2 * middle.y * p * (1 - p) + tip.y * p ** 2,
      };
      line(ctx, colour, last.x, last.y + down, next.x, next.y + down);
      last = next;
    }
  }
  dot(ctx, place.skin, 254, 32, 3, 3);
  if (place.reel) {
    dot(ctx, '#23262a', 249, 34, 5, 5);
    dot(ctx, '#8b939a', 250, 35, 3, 3);
  }
  if (pond.phase === 'draws') {
    return;
  }
  // The line: straight when something pulls, or it hangs.
  const { hook } = pond;
  const tight = pond.phase === 'fights' || pond.held || pond.phase === 'flies';
  const hang = tight ? 0 : Math.min(Math.abs(tip.x - hook.x) / 14, 9);
  let last = tip;
  for (let i = 1; i <= 16; i++) {
    const p = i / 16;
    const next = {
      x: tip.x + (hook.x - tip.x) * p,
      y: tip.y + (hook.y - tip.y) * p + Math.sin(p * Math.PI) * hang,
    };
    line(ctx, 'rgba(226, 226, 214, 0.75)', last.x, last.y, next.x, next.y);
    last = next;
  }
  if (pond.phase !== 'fights') {
    // The lure, a little wooden fish with a red belly.
    dot(ctx, '#2c1a16', hook.x - 2, hook.y - 1, 6, 4);
    dot(ctx, '#e8d9b8', hook.x - 1, hook.y - 1, 4, 2);
    dot(ctx, '#b8483a', hook.x - 1, hook.y + 1, 4, 1);
  }
};

type Bubble = { x: number; y: number; born: number };

export class Scene {
  private back: HTMLCanvasElement;
  private look: Look;
  private bubbles: Bubble[] = [];
  private nextBubble = 0;

  constructor(
    private place: Place,
    pond: Pond,
  ) {
    this.look = LOOKS[place.water];
    this.back = canvas();
    const ctx = this.back.getContext('2d');
    if (ctx) {
      drawBack(ctx, this.look, place);
      drawBed(ctx, this.look, pond);
    }
  }

  draw(ctx: Ctx, pond: Pond) {
    const { time } = pond;
    const { stand, night } = this.place;
    const end = stand === 'bank' ? SHORE : WIDTH;
    ctx.drawImage(this.back, 0, 0);
    drawWeeds(ctx, this.look, pond);
    for (const one of [...pond.fish].sort(
      (a, b) => b.info.size - a.info.size,
    )) {
      drawFish(ctx, one, pond.strain);
    }
    this.drawBubbles(ctx, pond);
    // A light veil of water over all that swims, and the soft line of its top.
    ctx.fillStyle = 'rgba(60, 120, 135, 0.10)';
    ctx.fillRect(0, SURFACE, end, HEIGHT - SURFACE);
    if (stand !== 'ice') {
      for (let x = 0; x < end - (stand === 'bank' ? 3 : 0); x += 2) {
        const swell =
          Math.sin(x / 13 + time * 0.8) + Math.sin(x / 7 - time * 0.5) * 0.5;
        dot(ctx, 'rgba(214, 232, 226, 0.6)', x, SURFACE + swell * 0.7, 2, 1);
      }
    }
    if (stand === 'bank') {
      drawBank(ctx, this.look);
    } else if (stand === 'deck') {
      drawDeck(ctx);
    } else {
      drawIce(ctx);
    }
    drawFisher(ctx, pond, this.place);
    drawRod(ctx, pond, this.place);
    if (night) {
      ctx.fillStyle = 'rgba(14, 20, 44, 0.42)';
      ctx.fillRect(0, 0, WIDTH, HEIGHT);
    }
    this.drawGauge(ctx, pond);
  }

  private drawBubbles(ctx: Ctx, pond: Pond) {
    const { time, caught } = pond;
    const biting = pond.fish.find((one) => one.mood === 'bites');
    const from = caught || biting;
    if (from && time > this.nextBubble) {
      this.nextBubble = time + (caught ? 0.16 : 0.12);
      this.bubbles.push({
        x: pond.hook.x + (grain(time * 60) - 0.5) * 8,
        y: pond.hook.y - 2,
        born: time,
      });
    }
    this.bubbles = this.bubbles.filter(
      (one) =>
        time - one.born < 1.6 && one.y - (time - one.born) * 22 > SURFACE,
    );
    for (const one of this.bubbles) {
      const age = time - one.born;
      const x = one.x + Math.sin(age * 5 + one.x) * 1.5;
      dot(
        ctx,
        `rgba(220, 238, 236, ${0.7 - age * 0.35})`,
        x,
        one.y - age * 22,
        2,
        2,
      );
    }
    if (biting) {
      // A ring that opens around the hook as long as there is time to strike.
      const left = Math.max(0, (biting.until - time) / pond.biteTime);
      ctx.strokeStyle = `rgba(250, 238, 190, ${0.35 + left * 0.55})`;
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.arc(pond.hook.x, pond.hook.y, 7 + (1 - left) * 7, 0, Math.PI * 2);
      ctx.stroke();
    }
  }

  /** How far the rod is drawn back, or how near the line is to snapping. */
  private drawGauge(ctx: Ctx, pond: Pond) {
    const casting = pond.phase === 'draws';
    if (!casting && pond.phase !== 'fights') {
      return;
    }
    const part = casting ? pond.power : pond.strain;
    dot(ctx, '#1d1814', 264, 64, 48, 8);
    dot(ctx, '#4a3e32', 265, 65, 46, 6);
    const colour = casting
      ? '#c9a65a'
      : part > 0.7
        ? '#b9502f'
        : part > 0.45
          ? '#c98f3e'
          : '#6f9a5c';
    dot(ctx, colour, 265, 65, Math.round(46 * part), 6);
  }
}
