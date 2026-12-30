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

/**
 * Puts identical tokens together (same name, stats, tapped state, marks, keywords,
 * and interaction state), keeping attached, holding, attacking, or blocking tokens apart.
 */
export function pileTokens(
  cards: BattlefieldCardView[],
  holds: Set<number>,
  looks: (card: BattlefieldCardView) => { picked: boolean; usable: boolean; attacking?: boolean; blocking?: boolean },
): Piled[] {
  const result: Piled[] = [];
  const tokenGroups = new Map<string, { cards: BattlefieldCardView[]; rank: number }>();

  const flushTokens = () => {
    for (const { cards: group } of [...tokenGroups.values()].sort((a, b) => a.rank - b.rank)) {
      group.forEach((card, at) => result.push({ card, at, of: group.length }));
    }
    tokenGroups.clear();
  };

  for (const card of cards) {
    const { picked, usable, attacking, blocking } = looks(card);
    const canPile = Boolean(card.token)
      && Boolean(card.name)
      && !card.attachedTo
      && !holds.has(card.id ?? -1)
      && !attacking
      && !blocking;
    if (!canPile) {
      result.push({ card, at: 0, of: 1 });
      continue;
    }
    const key = JSON.stringify([
      card.name,
      card.power ?? null,
      card.toughness ?? null,
      card.damage ?? 0,
      card.loyalty ?? null,
      card.defense ?? null,
      Boolean(card.tapped),
      cardNotes(card).map(({ label }) => label),
      [...(card.keywords ?? [])].map(k => k.toLowerCase()).sort(),
      Boolean(card.transformed),
      Boolean(card.faceDown),
      usable,
      picked,
    ]);
    const group = tokenGroups.get(key) ?? { cards: [], rank: (card.tapped ? 2 : 0) + (picked ? 1 : 0) };
    tokenGroups.set(key, group);
    group.cards.push(card);
  }
  flushTokens();
  return result;
}

/**
 * Separates attachments (Auras/Equipment) whose host is in `cards` so they can be
 * tucked behind their host while keeping orphaned attachments standalone.
 */
export function groupAttachments(cards: BattlefieldCardView[]): {
  standalone: BattlefieldCardView[];
  attachedByHost: Map<number, BattlefieldCardView[]>;
} {
  const hostIds = new Set(cards.map(card => card.id).filter((id): id is number => typeof id === 'number'));
  const standalone: BattlefieldCardView[] = [];
  const attachedByHost = new Map<number, BattlefieldCardView[]>();
  for (const card of cards) {
    if (typeof card.attachedTo === 'number' && hostIds.has(card.attachedTo)) {
      const list = attachedByHost.get(card.attachedTo) ?? [];
      list.push(card);
      attachedByHost.set(card.attachedTo, list);
    } else {
      standalone.push(card);
    }
  }
  return { standalone, attachedByHost };
}
