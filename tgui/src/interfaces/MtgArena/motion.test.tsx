import { act as settle, cleanup, fireEvent, screen, within } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { screens } from '../../fixtures.mjs';
import { render } from '../../testing';
import { backImage } from './backs';
import { MtgArena } from './index';
import { cardMarks } from './marks';
import { LONGEST, ends, plan } from './motion';
import type { BattlefieldCardView, GameView, MtgArenaData, RecentEvent } from './types';

afterEach(cleanup);

const fixture = (name: string) => structuredClone(screens.find(one => one.name === name)!.data) as MtgArenaData;

/** The next view of the same game, after the given events. */
function next(data: MtgArenaData, events: Omit<RecentEvent, 'seq'>[], change: (view: GameView) => void = () => {}): MtgArenaData {
  const after = structuredClone(data);
  const view = after.view!;
  const seq = view.seq ?? 0;
  view.recentEvents = [...view.recentEvents ?? [], ...events.map((event, nr) => ({ ...event, seq: seq + nr + 1 }))];
  view.seq = seq + events.length;
  change(view);
  return after;
}
const kinds = (before: MtgArenaData, after: MtgArenaData) => plan(before.view, after.view).map(beat => beat.kind);
const without = (view: GameView, id: number) => {
  view.battlefield = view.battlefield!.filter(card => card.id !== id);
};
const token: BattlefieldCardView = { id: 95, name: 'Goblin', types: ['Creature'], controller: 0, power: 1, toughness: 1, token: 1 };

/** A back as an element's style says it. */
const backOf = (id: string) => Object.assign(document.createElement('i').style, { backgroundImage: backImage(id) }).backgroundImage;

describe('what the table plays', () => {
  const data = fixture('mtg-arena');

  it('plays a spell, what it hits and what dies of it one after another', () => {
    const after = next(data, [
      { type: 'cast', id: 70, seat: 1, card: { id: 70, name: 'Shock' }, targets: ['o:17'] },
      { type: 'move', id: 70, seat: 1, from: 'hand', to: 'stack' },
      { type: 'damage', id: 70, target: 'o:17', amount: 2 },
      { type: 'move', id: 70, seat: 1, from: 'stack', to: 'graveyard' },
      { type: 'move', id: 17, seat: 0, from: 'battlefield', to: 'graveyard' },
    ]);
    const beats = plan(data.view, after.view);
    expect(beats.map(beat => beat.kind)).toEqual(['cast', 'strike', 'leave']);
    expect(beats[0].at).toBe(0);
    expect(beats[1].at).toBeGreaterThan(0);
    expect(beats[2].at).toBeGreaterThan(beats[1].at);
  });

  it('plays only what is new, and nothing for another game or the first view', () => {
    const after = next(data, [{ type: 'life', seat: 0, amount: -3 }]);
    expect(kinds(data, after)).toEqual(['strike']);
    expect(kinds(after, after)).toEqual([]);
    expect(kinds(after, next(after, [{ type: 'move', id: 5, seat: 1, from: 'library', to: 'hand' }]))).toEqual(['deal']);
    expect(plan(null, after.view)).toEqual([]);
    expect(plan({ ...data.view, matchId: 'another' }, after.view)).toEqual([]);
  });

  it('puts all combat damage in one part, and a second strike in the next', () => {
    const blow = (id: number, target: string): Omit<RecentEvent, 'seq'> => ({ type: 'damage', id, target, amount: 1, combat: 1 });
    expect(kinds(data, next(data, [blow(17, 'p:1'), blow(19, 'p:1'), { type: 'life', seat: 1, amount: -2 }]))).toEqual(['strike']);
    expect(kinds(data, next(data, [blow(17, 'p:1'), blow(17, 'p:1')]))).toEqual(['strike', 'strike']);
  });

  it('lets a permanent of the player go straight from the hand to the table', () => {
    const cast = (seat: number) => next(data, [
      { type: 'cast', id: 23, seat, card: { id: 23, name: 'Craw Wurm' } },
      { type: 'move', id: 23, seat, from: 'stack', to: 'battlefield' },
    ]);
    expect(kinds(data, cast(0))).toEqual(['arrive']);
    expect(kinds(data, cast(1))).toEqual(['cast', 'arrive']);
  });

  it('never takes long, however much happened', () => {
    const many = Array.from({ length: 40 }, (_, nr) => [
      { type: 'cast' as const, id: 100 + nr, seat: 1, card: { id: 100 + nr, name: 'Shock' } },
      { type: 'life' as const, seat: 0, amount: -1 },
    ]).flat();
    const beats = plan(data.view, next(data, many).view);
    expect(ends(beats)).toBeLessThan(LONGEST * 1.1);
    // The end of it is what is shown.
    expect(beats.at(-1)!.events[0].seq).toBe(18 + many.length);
  });
});

describe('marks on cards', () => {
  it('says what is true of a card, on it and at the side', () => {
    const data = fixture('mtg-arena-marks');
    render(<MtgArena template="mtg_arena.tmpl" data={data} act={vi.fn()} interactive />);
    const card = (name: string) => within(screen.getByLabelText('Battlefield')).getByRole('button', { name });
    const stunned = card('Air Elemental');
    expect(within(stunned).getByText('Stunned 2')).toBeTruthy();
    expect(within(stunned).getByTitle('Tapped')).toBeTruthy();
    expect(stunned.className).toContain('mtg-card-turned');
    expect(stunned.querySelector('.mtg-card-pt')!.textContent).toBe('4/4 (-1)');
    expect(within(card('Hill Giant')).getByText('Frozen')).toBeTruthy();
    expect(card('Hill Giant').querySelector('.mtg-card-pt')!.textContent).toBe('▼2/2');
    expect(card('Grizzly Bears').querySelector('.mtg-card-pt')!.textContent).toBe('▲3/3');
    expect(within(card('Grizzly Bears')).getByTitle('1 +1/+1 counter')).toBeTruthy();
    expect(within(card('Goblin')).getByText('Token')).toBeTruthy();
    expect(within(card('Goblin')).getByText('New')).toBeTruthy();
    // A tapped land leans, since it is too wide to be turned.
    expect(card('Forest').className).not.toContain('mtg-card-turned');
    expect(within(card('Forest')).getByTitle('Tapped')).toBeTruthy();

    fireEvent.mouseEnter(stunned);
    expect(screen.getByText(/It has 2 stun counters\./)).toBeTruthy();
  });

  it('shows two marks and how many more there are when there are many', () => {
    const card = fixture('mtg-arena-marks').view!.battlefield!.find(one => one.id === 34)!;
    expect(cardMarks(card).map(mark => mark.label)).toEqual(['Shield', 'Regenerates', 'Goaded', 'Suspected', '2 charge']);
    render(<MtgArena template="mtg_arena.tmpl" data={fixture('mtg-arena-marks')} act={vi.fn()} interactive />);
    expect(screen.getByText('+3').title).toBe('Goaded, Suspected, 2 charge');
  });

  it('does not call a creature with haste, or a card that is no creature, new', () => {
    const labels = (card: BattlefieldCardView) => cardMarks(card).map(mark => mark.label);
    expect(labels({ name: 'Bear', sick: 1, power: 2 })).toEqual(['New']);
    expect(labels({ name: 'Raider', sick: 1, power: 2, keywords: ['Haste'] })).toEqual([]);
    expect(labels({ name: 'Relic', sick: 1 })).toEqual([]);
  });
});

describe('moving cards', () => {
  /** What was animated, and its end when the test says so. */
  let moves: { node: HTMLElement; animation: { onfinish?: () => void; oncancel?: () => void } }[];

  beforeEach(() => {
    vi.useFakeTimers();
    window.localStorage.clear();
    moves = [];
    Element.prototype.animate = function animate(this: HTMLElement) {
      const animation: { onfinish?: () => void; oncancel?: () => void; cancel: () => void } = { cancel: () => animation.oncancel?.() };
      moves.push({ node: this, animation });
      return animation as unknown as Animation;
    };
  });

  afterEach(() => {
    cleanup();
    vi.unstubAllGlobals();
    vi.useRealTimers();
    delete (Element.prototype as Partial<Element>).animate;
  });

  function table(data: MtgArenaData) {
    const element = (now: MtgArenaData) => <MtgArena template="mtg_arena.tmpl" data={now} act={vi.fn()} interactive />;
    const { rerender } = render(element(data));
    return (now: MtgArenaData) => settle(() => rerender(element(now)));
  }
  const layer = () => document.querySelector('.mtg-layer')!;
  const moved = (name: string) => moves.filter(({ node }) => node.classList.contains(name));
  function finish() {
    settle(() => { vi.advanceTimersByTime(LONGEST * 2); });
    settle(() => moves.forEach(({ animation }) => animation.onfinish?.()));
  }

  it('shows the spell of another player, what it hits and what dies, and then clears the table', () => {
    const data = fixture('mtg-arena');
    const update = table(data);
    update(next(data, [
      { type: 'cast', id: 70, seat: 1, card: { id: 70, name: 'Shock' }, targets: ['o:17'] },
      { type: 'damage', id: 70, target: 'o:17', amount: 2 },
      { type: 'move', id: 17, seat: 0, from: 'battlefield', to: 'graveyard' },
    ], view => without(view, 17)));
    expect(within(layer() as HTMLElement).getByText('Shock')).toBeTruthy();
    expect(moved('mtg-ring-aim')).toHaveLength(1);
    expect(moved('mtg-ring-hurt')).toHaveLength(1);
    expect(within(layer() as HTMLElement).getByText('-2')).toBeTruthy();
    expect(layer().querySelector('.mtg-flyer')!.textContent).toContain('Grizzly Bears');
    // The table itself is up to date at once.
    expect(within(screen.getByLabelText('Battlefield')).queryByRole('button', { name: 'Grizzly Bears' })).toBeNull();
    finish();
    expect(layer().children).toHaveLength(0);
  });

  it('shows a new token where it is made, and only the back of a card that is drawn', () => {
    const data = fixture('mtg-arena');
    const update = table(data);
    update(next(data, [
      { type: 'move', id: 95, seat: 0, to: 'battlefield', token: 1 },
      { type: 'move', id: 71, seat: 1, from: 'library', to: 'hand' },
    ], view => view.battlefield!.push(token)));
    expect(moved('mtg-ring-made')).toHaveLength(1);
    settle(() => { vi.advanceTimersByTime(1000); });
    const back = layer().querySelector<HTMLElement>('.mtg-card-back')!;
    expect(back.textContent).toBe('');
    expect(back.style.backgroundImage).toBe(backOf('tide')); // Bram drew it
    finish();
    expect(layer().children).toHaveLength(0);
  });

  it('counts damage and lost life of a player once', () => {
    const data = fixture('mtg-arena');
    const update = table(data);
    update(next(data, [
      { type: 'damage', id: 31, target: 'p:0', amount: 4, combat: 1 },
      { type: 'life', seat: 0, amount: -4 },
      { type: 'life', seat: 1, amount: 2 },
    ]));
    expect([...layer().querySelectorAll('.mtg-float')].map(node => node.textContent)).toEqual(['-4', '+2']);
  });

  it('ends what plays when the player acts, and does nothing once it is switched off', () => {
    const data = fixture('mtg-arena');
    const update = table(data);
    const first = next(data, [{ type: 'cast', id: 70, seat: 1, card: { id: 70, name: 'Shock' }, targets: ['p:0'] }]);
    update(first);
    expect(within(layer() as HTMLElement).getByText('Shock')).toBeTruthy();
    const second = next(first, [{ type: 'move', id: 21, seat: 0, from: 'hand', to: 'battlefield' }], view => {
      const hand = view.players![0].hand!;
      view.battlefield!.push({ ...hand.find(card => card.id === 21)!, controller: 0 });
      view.players![0].hand = hand.filter(card => card.id !== 21);
    });
    update(second);
    expect(within(layer() as HTMLElement).queryByText('Shock')).toBeNull();

    fireEvent.click(screen.getByText('Moving cards: on'));
    expect(layer().children).toHaveLength(0);
    expect(document.querySelector('.mtg-moving')).toBeNull();
    expect(window.localStorage.getItem('mtg-motion')).toBe('off');
    moves = [];
    update(next(second, [{ type: 'life', seat: 0, amount: -1 }]));
    expect(moves).toEqual([]);
  });

  it('is off at first for a player whose system asks for less motion', () => {
    vi.stubGlobal('matchMedia', () => ({ matches: true }));
    table(fixture('mtg-arena'));
    expect(screen.getByText('Moving cards: off')).toBeTruthy();
  });
});
