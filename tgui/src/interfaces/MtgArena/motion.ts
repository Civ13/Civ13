import { useState } from 'react';
import type { GameView, RecentEvent } from './types';

/**
 * What the table shows in turn, worked out from what the game server says
 * happened. A game against the computer often brings a whole turn at once, so
 * the parts of it are played one after another: a spell is shown, then what it
 * hits, then what dies of it.
 *
 * Everything moves softly and once. Nothing flashes.
 */
export type BeatKind =
  /** A spell is shown large in the middle. */
  | 'cast'
  /** Abilities are used: a slow glow on what has them. */
  | 'ability'
  /** Cards come onto the table, or into the player's hand from somewhere in sight. */
  | 'arrive'
  /** Cards leave the table or a hand. */
  | 'leave'
  /** Cards nobody else sees are moved, such as drawn ones. */
  | 'deal'
  /** Damage is dealt and life changes. */
  | 'strike';

export type Beat = {
  kind: BeatKind;
  /** When it starts and how long it takes, in milliseconds. */
  at: number;
  time: number;
  events: RecentEvent[];
};

const TIME: Record<BeatKind, number> = { cast: 1200, ability: 700, arrive: 460, leave: 520, deal: 380, strike: 760 };
/** A player knows the spell they cast themselves, so it is shown for less time. */
const OWN_CAST = 700;
/** The next part starts a little before the last one ends. */
const OVERLAP = 0.85;
/** The longest that a player is shown what happened, and how much faster it may get for that. */
export const LONGEST = 7000;
const FASTEST = 0.5;

const PILES = ['library', 'graveyard', 'exile'];

/** Which part of the show an event belongs to, or null when it is not shown. */
function beatOf(event: RecentEvent): BeatKind | null {
  switch (event.type) {
    case 'cast':
    case 'ability':
      return event.type;
    case 'damage':
    case 'life':
      return 'strike';
    case 'move': {
      const { from = '', to = '' } = event;
      // Going to and from the stack is part of a spell that is cast.
      if (to === 'stack' || (from === 'stack' && to !== 'battlefield' && to !== 'hand')) return null;
      if (from === 'library' && to !== 'battlefield') return to === 'library' ? null : 'deal';
      if (to === 'battlefield') return 'arrive';
      if (from === 'battlefield') return 'leave';
      if (to === 'hand') return 'arrive';
      return from === 'hand' ? (PILES.includes(to) ? 'leave' : null) : null;
    }
    default:
      return null;
  }
}

/** Whether this blow has to be shown after the ones before it, as the same creature strikes the same target again. */
function strikesAgain(events: RecentEvent[], next: RecentEvent): boolean {
  return next.type === 'damage' && events.some(event => event.type === 'damage' && event.id === next.id && event.target === next.target);
}

/**
 * The parts in which a new view is shown after an older one, first to last.
 * Empty when there is nothing to show, or no older view of the same game.
 */
export function plan(before: GameView | null | undefined, now: GameView | null | undefined): Beat[] {
  if (!before || !now || before.matchId !== now.matchId || before.stage === 'waiting') return [];
  const since = before.seq ?? 0;
  const beats: Beat[] = [];
  // A permanent its own player casts goes straight from the hand to the table.
  const arrived = new Set((now.recentEvents ?? []).filter(event => event.type === 'move' && event.to === 'battlefield' && event.seq > since).map(event => event.id));
  for (const event of now.recentEvents ?? []) {
    if (event.seq <= since) continue;
    const kind = beatOf(event);
    if (!kind) continue;
    const own = event.type === 'cast' && event.seat === now.viewerSeat;
    if (own && arrived.has(event.id)) continue;
    const last = beats[beats.length - 1];
    if (last?.kind === kind && kind !== 'cast' && !strikesAgain(last.events, event)) last.events.push(event);
    else beats.push({ kind, at: 0, time: own ? OWN_CAST : TIME[kind], events: [event] });
  }
  return timed(beats);
}

/** Sets the parts after one another. A long show goes faster, and leaves out its beginning if that is not enough. */
function timed(beats: Beat[]): Beat[] {
  const length = (some: Beat[]) => some.reduce((sum, beat) => sum + beat.time * OVERLAP, 0);
  let shown = beats;
  while (shown.length > 1 && length(shown) * FASTEST > LONGEST) shown = shown.slice(1);
  const pace = Math.min(1, LONGEST / (length(shown) || 1));
  let at = 0;
  return shown.map(beat => {
    const time = Math.round(beat.time * pace);
    const set = { ...beat, at: Math.round(at), time };
    at += time * OVERLAP;
    return set;
  });
}

/** When the last part is over. */
export function ends(beats: Beat[]): number {
  return beats.reduce((end, beat) => Math.max(end, beat.at + beat.time), 0);
}

const REMEMBERED = 'mtg-motion';

/** Whether cards move, remembered in this browser. Off at first for players whose system asks for less motion. */
export function useMotion(): [boolean, (on: boolean) => void] {
  const [on, setOn] = useState(() => {
    try {
      const kept = window.localStorage.getItem(REMEMBERED);
      if (kept) return kept === 'on';
    } catch {
      // A window that may not store anything still plays.
    }
    return !(window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false);
  });
  return [on, next => {
    setOn(next);
    try {
      window.localStorage.setItem(REMEMBERED, next ? 'on' : 'off');
    } catch {
      // It then holds until the window is closed.
    }
  }];
}
