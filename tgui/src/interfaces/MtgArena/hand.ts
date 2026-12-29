import type { CardView } from './types';

export type HandSortMode = 'mana' | 'lands';

/** Parses a mana cost string like `{2}{U}{R}`, `{X}{G}`, or `{2/W}` into its numeric mana value. */
export function manaValueOf(manaCost?: string | null): number {
  if (!manaCost) return 0;
  let total = 0;
  const symbols = manaCost.match(/\{([^}]+)\}/g);
  if (!symbols) return 0;
  for (const raw of symbols) {
    const sym = raw.slice(1, -1).toUpperCase();
    if (/^\d+$/.test(sym)) {
      total += Number(sym);
    } else if (sym === 'X' || sym === 'Y' || sym === 'Z') {
      // Variable costs contribute 0 to mana value outside the stack.
    } else if (sym.includes('/')) {
      const parts = sym.split('/');
      const numeric = parts.find(part => /^\d+$/.test(part));
      total += numeric ? Number(numeric) : 1;
    } else {
      total += 1;
    }
  }
  return total;
}

/** Keeps existing card order, prunes cards that left the hand, and appends newly drawn cards. */
export function syncHandOrder(order: number[], hand: CardView[]): number[] {
  const ids = hand.map(card => card.id).filter((id): id is number => typeof id === 'number');
  const present = new Set(ids);
  const kept = order.filter(id => present.has(id));
  const seen = new Set(kept);
  for (const id of ids) {
    if (!seen.has(id)) {
      kept.push(id);
      seen.add(id);
    }
  }
  return kept;
}

/** Returns hand cards ordered according to `order`, appending any untracked cards at the end. */
export function orderedHand(hand: CardView[], order: number[]): CardView[] {
  if (!order.length) return hand;
  const rank = new Map<number, number>();
  order.forEach((id, index) => rank.set(id, index));
  return [...hand].sort((a, b) => {
    const ra = typeof a.id === 'number' && rank.has(a.id) ? rank.get(a.id)! : Number.MAX_SAFE_INTEGER;
    const rb = typeof b.id === 'number' && rank.has(b.id) ? rank.get(b.id)! : Number.MAX_SAFE_INTEGER;
    return ra - rb;
  });
}

/** Moves `cardId` to `toIndex` within `order`, clamping to valid bounds. */
export function moveInOrder(order: number[], cardId: number, toIndex: number): number[] {
  const fromIndex = order.indexOf(cardId);
  if (fromIndex < 0) return order;
  const clamped = Math.max(0, Math.min(order.length - 1, toIndex));
  if (fromIndex === clamped) return order;
  const next = [...order];
  const [moved] = next.splice(fromIndex, 1);
  next.splice(clamped, 0, moved);
  return next;
}

function isLandCard(card: CardView): boolean {
  return Boolean(card.types?.some(type => type.toLowerCase() === 'land'));
}

function isCreatureCard(card: CardView): boolean {
  return Boolean(card.types?.some(type => type.toLowerCase() === 'creature'));
}

/** Produces a sorted hand order by mana value or lands-first. */
export function sortHand(hand: CardView[], mode: HandSortMode): number[] {
  const sorted = [...hand].sort((a, b) => {
    const aLand = isLandCard(a) ? 0 : 1;
    const bLand = isLandCard(b) ? 0 : 1;
    if (mode === 'lands') {
      if (aLand !== bLand) return aLand - bLand;
      const aGroup = isCreatureCard(a) ? 1 : 2;
      const bGroup = isCreatureCard(b) ? 1 : 2;
      if (aLand === 1 && aGroup !== bGroup) return aGroup - bGroup;
    } else {
      if (aLand !== bLand) return aLand - bLand;
    }
    const mvDiff = manaValueOf(a.manaCost) - manaValueOf(b.manaCost);
    if (mvDiff !== 0) return mvDiff;
    return (a.name ?? '').localeCompare(b.name ?? '');
  });
  return sorted.map(card => card.id).filter((id): id is number => typeof id === 'number');
}
