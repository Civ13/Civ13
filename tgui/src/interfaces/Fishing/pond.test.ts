import { describe, expect, it } from 'vitest';
import { type FishInfo, type Happening, Pond, type Stand } from './pond';

const fish = (more: Partial<FishInfo> = {}): FishInfo => ({
  id: '1',
  kind: 'fish',
  name: 'fish',
  size: 0.35,
  depth: 0.35,
  strength: 0.3,
  wary: 0.15,
  fight: 1.8,
  ...more,
});

/** The same chances every time. */
const dice = (seed: number) => () => {
  seed = (seed * 16807) % 2147483647;
  return seed / 2147483647;
};

const cast = (pond: Pond, back = 0.7) => {
  pond.press();
  pond.step(back / 3);
  pond.step(back / 3);
  pond.step(back / 3);
  pond.release();
};

/** Somebody who twitches the hook, strikes in time and gives line when the fish runs. */
const play = (pond: Pond, seconds: number, careful = true) => {
  const news: { at: number; one: Happening }[] = [];
  let sinking = 0;
  for (let i = 0; i < seconds * 20; i++) {
    const biting = pond.fish.some((one) => one.mood === 'bites');
    if (pond.phase === 'ready') {
      cast(pond, 0.45 + (i % 5) * 0.1);
      sinking = 0;
    } else if (pond.phase === 'sinks') {
      sinking += 0.05;
      if (sinking > 9 && !biting) {
        // Nothing here: in with it, and cast again.
        pond.press();
      } else if (pond.held) {
        pond.release();
      } else if (biting || i % 16 === 0) {
        pond.press();
      }
    } else if (pond.phase === 'fights') {
      if (careful && (pond.running || pond.strain > 0.7)) {
        pond.release();
      } else {
        pond.press();
      }
    }
    pond.step(0.05);
    news.push(...pond.news().map((one) => ({ at: pond.time, one })));
    if (news.some(({ one }) => one.what === 'land')) {
      break;
    }
  }
  return news;
};

describe('the water under the fisher', () => {
  it('casts farther the farther the rod is drawn back', () => {
    const reach = [0.2, 0.85].map((back) => {
      const pond = new Pond(0);
      cast(pond, back);
      while (pond.phase === 'flies') {
        pond.step(0.05);
      }
      return pond.hook.x;
    });
    expect(reach[1]).toBeLessThan(reach[0] - 40);
    expect(reach[1]).toBeGreaterThan(10);
  });

  it.each([
    ['a plain fish', 'bank', fish()],
    ['a cod from a deck', 'deck', fish({ size: 0.6, depth: 0.75, strength: 0.55, fight: 2.3 })],
    ['a trout through the ice', 'ice', fish({ depth: 0.5, strength: 0.55, wary: 0.5, fight: 2.3 })],
    ['a trout', 'bank', fish({ depth: 0.5, strength: 0.55, wary: 0.5, fight: 2.3 })],
    [
      'a great catfish',
      'bank',
      fish({ size: 1, depth: 0.92, strength: 0.95, wary: 0.3, fight: 3.1 }),
    ],
  ] as [string, Stand, FishInfo][])('lets a careful beginner land %s, never too soon', (_, stand, info) => {
    let landed = 0;
    for (let seed = 1; seed <= 8; seed++) {
      const pond = new Pond(0, stand, 1, dice(seed));
      pond.stock([info]);
      const news = play(pond, 180);
      const land = news.find(({ one }) => one.what === 'land');
      if (!land) {
        continue;
      }
      landed++;
      const hook = news.filter(({ one }) => one.what === 'hook').pop();
      expect(land.at - (hook?.at || 0)).toBeGreaterThan(info.fight + 0.3);
    }
    expect(landed).toBeGreaterThanOrEqual(6);
  });

  it('keeps the fish apart, also when they look at the hook', () => {
    let crowded = 0;
    let looked = 0;
    let checks = 0;
    for (let seed = 1; seed <= 6; seed++) {
      const pond = new Pond(0.3, 'bank', 1, dice(seed));
      pond.stock(
        [
          fish(),
          fish({ id: '2', depth: 0.5, size: 0.5, wary: 0.5 }),
          fish({ id: '3', depth: 0.92, size: 0.93 }),
          fish({ id: '4', size: 0.4 }),
          fish({ id: '5', size: 0.3 }),
        ],
      );
      for (let i = 0; i < 1200; i++) {
        if (pond.phase === 'ready') {
          cast(pond);
        } else if (pond.phase === 'sinks' && i % 16 === 0) {
          pond.press();
        } else {
          pond.release();
        }
        pond.step(0.05);
        const looking = pond.fish.filter(({ mood }) => mood === 'looks');
        looked = Math.max(looked, looking.length);
        for (const one of pond.fish) {
          checks++;
          crowded += pond.fish.some(
            (other) =>
              other !== one &&
              Math.abs(other.x - one.x) < 18 &&
              Math.abs(other.y - one.y) < 7,
          )
            ? 1
            : 0;
        }
      }
    }
    expect(looked).toBeLessThanOrEqual(2);
    expect(crowded / checks).toBeLessThan(0.05);
  });

  it('snaps the line of somebody who only reels', () => {
    const pond = new Pond(0, 'bank', 1, dice(3));
    pond.stock([fish({ strength: 0.85, fight: 2.9 })]);
    const what = play(pond, 120, false).map(({ one }) => one.what);
    expect(what).toContain('snapped');
    expect(what).not.toContain('land');
  });

  it('gives a skilled fisher more time and a stronger hand', () => {
    expect(new Pond(1).biteTime).toBeGreaterThan(new Pond(0).biteTime);
  });

  it('does not bring back a fish that was just landed', () => {
    const pond = new Pond(0.5, 'bank', 1, dice(2));
    pond.stock([fish()]);
    play(pond, 180);
    pond.stock([fish()]);
    expect(pond.fish).toHaveLength(0);
  });
});
