/*
 * What happens in the water: the cast, the hook, the fish that look at it, and the fight. It knows nothing of drawing or
 * of the game, so it can be tested by itself. One button does everything: hold it to draw the rod back and let go to
 * cast, tap it to make the hook twitch, press it when a fish bites, and hold it to reel in.
 *
 * Places are in the pixels of the picture (scene.ts), times in seconds.
 */

export const WIDTH = 320;
export const HEIGHT = 180;
/** The top of the water, and its bed far from the bank. */
export const SURFACE = 58;
export const BED = 166;
/** The tip of the rod, and where a fish is close enough to be lifted out. */
export const TIP = { x: 228, y: 27 };
export const SHORE = 252;
const LANDING = 226;
/** Where the hole is that an ice fisher sits at, and half its width. */
export const HOLE = { x: 228, half: 9 };

/** Where the fisher sits: on the bank, on a deck or pier over open water, or at a hole in the ice. */
export type Stand = 'bank' | 'deck' | 'ice';

/** A fish as the game tells of it (code/modules/1713/fishing_window.dm). */
export type FishInfo = {
  id: string;
  kind: string;
  name: string;
  /** From 0 to 1: how large it is, how deep it keeps, how hard it pulls, how easily it is scared. */
  size: number;
  depth: number;
  strength: number;
  wary: number;
  /** The shortest time in which the game lets it be landed. */
  fight: number;
};

export type Swimmer = {
  info: FishInfo;
  x: number;
  y: number;
  /** 1 swims to the right, -1 to the left. */
  way: number;
  speed: number;
  /** How far it is into its strokes, for the picture. */
  stroke: number;
  mood: 'roams' | 'looks' | 'bites' | 'flees' | 'fights';
  /** How keen it is on the hook, from 0 to 1. */
  keen: number;
  /** When it changes its mind next. */
  until: number;
  /** The height it keeps to when nothing happens. */
  home: number;
};

export type Phase = 'ready' | 'draws' | 'flies' | 'sinks' | 'fights';

export type Happening =
  | { what: 'cast' }
  | { what: 'bite'; fish: FishInfo }
  | { what: 'hook'; fish: FishInfo }
  | { what: 'land'; fish: FishInfo }
  | { what: 'missed'; fish: FishInfo }
  | { what: 'snapped'; fish: FishInfo }
  | { what: 'slipped'; fish: FishInfo }
  | { what: 'scared'; fish: FishInfo }
  | { what: 'line_in' };

/** How long the rod takes from resting to drawn all the way back. */
const DRAW_TIME = 0.9;
const GRAVITY = 150;
/** How fast the hook sinks and how fast it comes in. */
const SINK = 15;
const REEL = 52;
/** How long the hook still looks alive after a twitch. */
const LIVELY = 1.1;
/** How far a fish sees the hook. */
const SIGHT = 88;
/** How many fish come to look at the hook at a time; the others keep away. */
const LOOKERS = 2;
/** The water a fish keeps between itself and the next one. */
const ROOM = 8;

const clamp = (n: number, low: number, high: number) =>
  Math.min(Math.max(n, low), high);

/** How long a fish is in the picture. */
export const lengthOf = (info: FishInfo) =>
  Math.round((info.kind === 'squid' ? 16 : 12) + info.size * 36);

export class Pond {
  phase: Phase = 'ready';
  fish: Swimmer[] = [];
  hook = { x: TIP.x, y: TIP.y + 6, vx: 0, vy: 0 };
  /** How far the rod is drawn back, from 0 to 1. */
  power = 0;
  /** How near the line is to snapping, from 0 to 1. */
  strain = 0;
  /** The fish on the hook runs now, so that reeling strains the line. */
  running = false;
  time = 0;
  held = false;
  caught: Swimmer | null = null;
  private first: Swimmer | null = null;
  private lively = 0;
  private reeled = 0;
  private drawing = 0;
  private fought = 0;
  private slack = 0;
  private turn = 0;
  private happenings: Happening[] = [];
  /** What left the water just now, and until when the game may not have heard of it. */
  private gone = new Map<string, number>();

  constructor(
    /** The fisher's skill, from 0 to 1. */
    public skill: number,
    public readonly stand: Stand = 'bank',
    /** How readily the fish here take a hook, 1 for ordinary water. */
    public hunger = 1,
    private random: () => number = Math.random,
  ) {}

  /** The height of the bed at a place: flat, and at a bank in steps up to it. */
  bedAt(x: number) {
    if (this.stand !== 'bank' || x < 196) {
      return BED;
    }
    return x < 216 ? BED - 16 : x < 236 ? BED - 38 : BED - 66;
  }

  /** Where the line pulls to: the tip of the rod, or the hole in the ice. */
  private get aim() {
    return this.stand === 'ice' ? { x: HOLE.x, y: SURFACE - 6 } : TIP;
  }

  /** How far to the right a fish swims. */
  private farRight(info: FishInfo) {
    const half = lengthOf(info) / 2;
    if (this.stand === 'ice') {
      return WIDTH - 6 - half;
    }
    if (this.stand === 'deck') {
      return 240 - half;
    }
    return (info.depth > 0.7 ? 190 : 216) - half;
  }

  /** What happened since the last time this was asked. */
  news() {
    const news = this.happenings;
    this.happenings = [];
    return news;
  }

  /** How long there is to strike after a bite. */
  get biteTime() {
    return 0.75 + this.skill * 0.6;
  }

  /** Takes over which fish there are. New ones swim in from the far side, but the first are there already. */
  stock(infos: FishInfo[]) {
    const first = !this.fish.length && this.time === 0;
    this.fish = this.fish.filter(
      (one) =>
        one === this.caught || infos.some((info) => info.id === one.info.id),
    );
    for (const info of infos) {
      if (
        this.fish.some((one) => one.info.id === info.id) ||
        (this.gone.get(info.id) || 0) > this.time
      ) {
        continue;
      }
      const home = this.homeOf(info);
      this.fish.push({
        info,
        home,
        // The first are spread over the whole pond.
        x: first
          ? 30 + ((infos.indexOf(info) + this.random()) / infos.length) *
              (this.farRight(info) - 30)
          : -30 - this.random() * 40,
        y: home,
        way: first && this.random() < 0.5 ? -1 : 1,
        speed: 0,
        stroke: this.random() * 6,
        mood: 'roams',
        keen: 0,
        until: this.time + 1 + this.random() * 4,
      });
    }
  }

  private homeOf(info: FishInfo) {
    const half = lengthOf(info) / 5;
    return clamp(
      SURFACE +
        12 +
        info.depth * (BED - SURFACE - 16) +
        (this.random() - 0.5) * 36,
      SURFACE + 10 + half,
      BED - 3 - half,
    );
  }

  private tell(happening: Happening) {
    this.happenings.push(happening);
  }

  press() {
    if (this.held) {
      return;
    }
    this.held = true;
    this.reeled = 0;
    if (this.phase === 'ready') {
      this.phase = 'draws';
      this.drawing = 0;
      return;
    }
    if (this.phase !== 'sinks') {
      return;
    }
    const biting = this.fish.find((one) => one.mood === 'bites');
    if (biting) {
      this.phase = 'fights';
      this.caught = biting;
      biting.mood = 'fights';
      this.strain = 0.15;
      this.clear(biting);
      this.fought = 0;
      this.slack = 0;
      this.running = true;
      this.turn = this.time + 0.5 + biting.info.strength * 0.8;
      this.tell({ what: 'hook', fish: biting.info });
    }
  }

  release() {
    if (!this.held) {
      return;
    }
    this.held = false;
    if (this.phase === 'draws') {
      const far = 0.25 + this.power * 0.75;
      this.hook =
        this.stand === 'ice'
          ? { x: TIP.x, y: TIP.y, vx: 0, vy: 0 }
          : { x: TIP.x, y: TIP.y, vx: -150 * far - 10, vy: -34 };
      this.phase = 'flies';
      this.power = 0;
      this.tell({ what: 'cast' });
    }
  }

  /** The line comes in with nothing on it. */
  private lineIn() {
    this.phase = 'ready';
    this.hook = { x: TIP.x, y: TIP.y + 6, vx: 0, vy: 0 };
    this.strain = 0;
    this.running = false;
    this.caught = null;
    this.held = false;
    for (const one of this.fish) {
      if (one.mood !== 'flees') {
        one.mood = 'roams';
      }
      one.keen = 0;
    }
  }

  step(passed: number) {
    // Small steps, so that a slow computer plays the same game.
    for (let left = Math.min(passed, 0.25); left > 0; left -= 0.02) {
      this.tick(Math.min(left, 0.02));
    }
  }

  private tick(dt: number) {
    this.time += dt;
    switch (this.phase) {
      case 'draws':
        this.drawing += dt / DRAW_TIME;
        // To and fro, so that the reach is a matter of letting go in time.
        this.power = 1 - Math.abs((this.drawing % 2) - 1);
        break;
      case 'flies':
        this.hook.vy += GRAVITY * dt;
        this.hook.x = Math.max(this.hook.x + this.hook.vx * dt, 14);
        this.hook.y += this.hook.vy * dt;
        if (this.hook.y >= SURFACE + 1) {
          this.hook.y = SURFACE + 1;
          this.phase = 'sinks';
          this.lively = this.time + LIVELY;
          this.splash();
        }
        break;
      case 'sinks':
        this.sink(dt);
        break;
      case 'fights':
        this.fight(dt);
        break;
      default:
    }
    for (const one of this.fish) {
      this.swim(one, dt);
    }
  }

  /** The hook falls in: those right under it take fright, those further off look up. */
  private splash() {
    for (const one of this.fish) {
      const far = Math.hypot(one.x - this.hook.x, one.y - this.hook.y);
      if (far < 16 + one.info.wary * 26) {
        this.scare(one);
      }
    }
  }

  /** The others give way to one that is hooked. */
  private clear(hooked: Swimmer) {
    for (const one of this.fish) {
      if (one !== hooked && one.mood === 'looks') {
        one.mood = 'roams';
        one.way = one.x < hooked.x ? -1 : 1;
        one.until = this.time + 3;
      }
    }
  }

  /** Fish don't swim through each other: one that comes too near another moves up or down, and turns away from it. */
  private keepRoom(one: Swimmer, dt: number) {
    for (const other of this.fish) {
      if (other === one) {
        continue;
      }
      const dx = one.x - other.x;
      const dy = one.y - other.y;
      const wide = (lengthOf(one.info) + lengthOf(other.info)) / 2 + ROOM;
      const tall = (lengthOf(one.info) + lengthOf(other.info)) / 5 + ROOM;
      if (Math.abs(dx) >= wide || Math.abs(dy) >= tall) {
        continue;
      }
      const first = this.fish.indexOf(one) < this.fish.indexOf(other);
      const up = dy < 0 || (dy === 0 && first);
      const near = Math.sqrt(1 - Math.abs(dy) / tall);
      const push = other.mood === 'fights' ? 50 : 40;
      one.y += (up ? -1 : 1) * push * near * dt;
      one.x +=
        (dx < 0 || (dx === 0 && first) ? -1 : 1) * push * 0.6 * near * dt;
      if (one.mood === 'roams' && dx * one.way < 0) {
        one.way = -one.way;
        one.until = this.time + 1.5 + this.random() * 2;
      }
    }
  }

  private scare(one: Swimmer) {
    one.mood = 'flees';
    one.keen = 0;
    one.way = one.x < this.hook.x ? -1 : 1;
    one.until = this.time + 1.4 + one.info.wary;
    this.tell({ what: 'scared', fish: one.info });
  }

  private sink(dt: number) {
    const { hook } = this;
    if (this.held) {
      this.reeled += dt;
      this.lively = this.time + LIVELY;
      const { aim } = this;
      const far = Math.hypot(aim.x - hook.x, aim.y - hook.y) || 1;
      hook.x += ((aim.x - hook.x) / far) * REEL * dt;
      hook.y += ((aim.y - hook.y) / far) * REEL * dt;
      // A hook that rushes past frightens the wary.
      if (this.reeled > 0.55) {
        for (const one of this.fish) {
          if (
            one.mood === 'looks' &&
            this.random() < one.info.wary * 1.6 * dt
          ) {
            this.scare(one);
          }
        }
      }
    } else {
      this.reeled = 0;
      hook.y += SINK * dt;
    }
    const bed = this.bedAt(hook.x) - 2;
    if (hook.y > bed) {
      hook.y = bed;
    }
    if ((this.stand !== 'ice' && hook.x > LANDING) || hook.y < SURFACE) {
      this.lineIn();
      this.tell({ what: 'line_in' });
    }
  }

  private fight(dt: number) {
    const one = this.caught;
    if (!one) {
      this.lineIn();
      return;
    }
    const { info } = one;
    this.fought += dt;
    if (this.time >= this.turn) {
      this.running = !this.running;
      // It tires with the time, a strong one later.
      const tired = Math.min(this.fought / (6 + info.strength * 12), 0.7);
      this.turn =
        this.time +
        (this.running
          ? (0.6 + info.strength * 1.3) * (1 - tired) + this.random() * 0.4
          : 0.9 + (1 - info.strength) * 0.6 + tired + this.random() * 0.5);
    }
    const hand = 1 - this.skill * 0.45;
    const { aim } = this;
    const far = Math.hypot(aim.x - one.x, aim.y - one.y) || 1;
    let reel = 0;
    if (this.held) {
      this.slack = 0;
      reel = this.running
        ? 9
        : REEL * (0.9 - info.strength * 0.25) * (1 + this.skill * 0.3);
      this.strain +=
        (this.running ? 0.45 + info.strength * 0.75 : 0.1) * hand * dt;
    } else {
      this.strain -= 0.75 * dt;
      // A hook that nothing pulls on works loose.
      this.slack = this.running ? 0 : this.slack + dt;
    }
    this.strain = clamp(this.strain, 0, 1);
    one.x += ((aim.x - one.x) / far) * reel * dt;
    one.y += ((aim.y - one.y) / far) * reel * dt;
    if (this.running && !this.held) {
      one.x -= (14 + info.strength * 16) * dt;
      one.y += (info.strength * 10 + 4) * dt;
    }
    one.x = clamp(one.x, 16, WIDTH);
    one.y = clamp(one.y, SURFACE + 3, this.bedAt(one.x) - 3);
    one.way = this.running ? -1 : 1;
    this.hook.x = one.x + (one.way * lengthOf(info)) / 2;
    this.hook.y = one.y;
    const ice = this.stand === 'ice';
    if (ice ? far < 14 : one.x > LANDING - 6) {
      if (this.fought < info.fight + 0.4) {
        // Not yet: it sees the fisher and makes another dash.
        if (ice) {
          one.y += 12;
        } else {
          one.x = LANDING - 6;
        }
        this.running = true;
        this.turn = this.time + 0.5;
        one.x -= 8 * dt;
        return;
      }
      this.fish = this.fish.filter((other) => other !== one);
      this.gone.set(info.id, this.time + 3);
      this.lineIn();
      this.tell({ what: 'land', fish: info });
      return;
    }
    if (this.strain >= 1 || this.slack > 2.6) {
      const what = this.strain >= 1 ? 'snapped' : 'slipped';
      this.lineIn();
      this.scare(one);
      this.happenings.pop(); // its fright goes without saying
      this.tell({ what, fish: info });
    }
  }

  /** How far the mouth of a fish is from the hook. */
  private farOf(one: Swimmer) {
    return Math.hypot(
      this.hook.x - one.x - (one.way * lengthOf(one.info)) / 2,
      this.hook.y - one.y,
    );
  }

  /** This one goes to the hook first: the nearest of those that look at it, until it loses interest. */
  private leads(one: Swimmer) {
    const { first } = this;
    if (!first || (first.mood !== 'looks' && first.mood !== 'bites')) {
      this.first = this.fish
        .filter(({ mood }) => mood === 'looks')
        .reduce<Swimmer | null>(
          (near, other) =>
            near && this.farOf(near) <= this.farOf(other) ? near : other,
          null,
        );
    }
    return this.first === one;
  }

  private swim(one: Swimmer, dt: number) {
    const { info } = one;
    const { hook } = this;
    const { home } = one;
    let speed = 9 + info.strength * 7;
    if (one.mood === 'fights') {
      one.stroke += dt * (this.running ? 16 : 7);
      return;
    }
    const wet = this.phase === 'sinks';
    const mouth = one.x + (one.way * lengthOf(info)) / 2;
    const dx = hook.x - mouth;
    const dy = hook.y - one.y;
    const far = Math.hypot(dx, dy);
    if (one.mood === 'flees') {
      speed = 62;
      if (this.time > one.until) {
        one.mood = 'roams';
        one.until = this.time + 2;
      }
    } else if (one.mood === 'bites') {
      speed = 0;
      hook.x = mouth;
      hook.y = one.y;
      if (this.time > one.until) {
        this.tell({ what: 'missed', fish: info });
        this.scare(one);
        this.happenings.pop();
      }
    } else if (one.mood === 'looks') {
      if (!wet || far > SIGHT * 1.3) {
        one.mood = 'roams';
      } else {
        // It comes up slowly, and quicker the keener it is. A hook that lies still bores it.
        one.keen = clamp(
          one.keen +
            (this.time < this.lively ? 0.75 * this.hunger : -0.22) * dt,
          0,
          1,
        );
        if (one.keen <= 0) {
          one.mood = 'roams';
          one.until = this.time + 3;
        }
        one.way = Math.abs(dx) > 3 ? Math.sign(hook.x - one.x) || 1 : one.way;
        speed = far < 5 ? 0 : 10 + one.keen * 26;
        one.y += clamp(dy, -1, 1) * (8 + one.keen * 14) * dt;
        const taken = this.fish.some(({ mood }) => mood === 'bites');
        if (far < 6 && !taken && one.keen > 0.45 + info.wary * 0.35) {
          one.mood = 'bites';
          one.until = this.time + this.biteTime;
          this.tell({ what: 'bite', fish: info });
        }
      }
    } else {
      one.y +=
        clamp(
          home + Math.sin(this.time * 0.5 + info.size * 40) * 5 - one.y,
          -1,
          1,
        ) *
        7 *
        dt;
      if (this.time > one.until) {
        one.until = this.time + 2.5 + this.random() * 5;
        one.way = -one.way;
      }
      const ahead = (hook.x - one.x) * one.way > -6;
      if (
        wet &&
        ahead &&
        far < SIGHT &&
        this.time < this.lively &&
        this.fish.filter(({ mood }) => mood === 'looks' || mood === 'bites')
          .length < LOOKERS
      ) {
        one.mood = 'looks';
        one.keen = 0.25;
      }
    }
    // The one that is first at the hook has the right of way.
    if (one.mood === 'roams' || (one.mood === 'looks' && !this.leads(one))) {
      this.keepRoom(one, dt);
    }
    // Slowly up to speed and down again.
    one.speed += clamp(speed - one.speed, -90 * dt, 60 * dt);
    one.x += one.speed * one.way * dt;
    one.stroke += dt * (2.5 + one.speed * 0.17);
    const half = lengthOf(info) / 2;
    const right = this.farRight(info);
    if (one.x > right) {
      one.x = Math.max(right, one.x - 40 * dt);
      one.way = -1;
    } else if (one.x < half + 4 && one.way < 0 && one.mood !== 'flees') {
      one.way = 1;
    }
    one.x = Math.max(one.x, -60);
    if (one.x < half && one.mood === 'roams') {
      one.way = 1;
    }
    one.y = clamp(one.y, SURFACE + 6, this.bedAt(one.x) - 3);
  }
}
