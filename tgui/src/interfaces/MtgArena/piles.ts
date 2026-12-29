import { cardNotes } from './marks';
import type { BattlefieldCardView } from './types';

/** A card in a row of the table, and its place in the pile it lies in; the last one lies on top. */
export type Piled = { card: BattlefieldCardView; at: number; of: number };

/** How far each card of a pile shows below the next one, and how wide all of that may get, in pixels. */
const STEP = 14;
const SPREAD = 70;

/** How far the cards of a pile lie apart. */
export function pileStep(of: number): number {
  return of > 1 ? Math.min(STEP, SPREAD / (of - 1)) : 0;
}

/**
 * Puts lands of the same name together as long as nothing tells them apart:
 * whether they are tapped, their marks, what lies on them, and what the player
 * may do with them or has picked. Those of one name stay side by side, untapped
 * ones first and picked ones last, so that a second click on a pile takes the
 * next land from it.
 */
export function pileLands(lands: BattlefieldCardView[], holds: Set<number>, looks: (card: BattlefieldCardView) => { picked: boolean; usable: boolean }): Piled[] {
  const names = new Map<string, Map<string, { cards: BattlefieldCardView[]; rank: number }>>();
  for (const card of lands) {
    const { picked, usable } = looks(card);
    const alone = !card.name || typeof card.power === 'number' || card.attachedTo || holds.has(card.id ?? -1);
    const key = alone ? `${card.id}` : JSON.stringify([cardNotes(card).map(({ label }) => label), Boolean(card.transformed), Boolean(card.faceDown), usable, picked]);
    const piles = names.get(card.name ?? '') ?? new Map();
    names.set(card.name ?? '', piles);
    const pile = piles.get(key) ?? { cards: [], rank: (card.tapped ? 2 : 0) + (picked ? 1 : 0) };
    piles.set(key, pile);
    pile.cards.push(card);
  }
  return [...names.values()].flatMap(piles => [...piles.values()].sort((one, other) => one.rank - other.rank))
    .flatMap(({ cards }) => cards.map((card, at) => ({ card, at, of: cards.length })));
}
