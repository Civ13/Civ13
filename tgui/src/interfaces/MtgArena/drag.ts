import type { ArrowKind, PreviewArrow } from './arrows';

/** Minimum pointer travel in pixels before a press becomes a drag (preserves click/tap-to-read). */
export const DRAG_THRESHOLD = 7;

export type DragKind = 'block' | 'attack' | 'hand' | 'target';

export type DragState = {
  kind: DragKind;
  sourceId: number;
  sourcePrefix: 'o' | 's';
  pointerId: number;
  startX: number;
  startY: number;
  x: number;
  y: number;
  active: boolean;
  /** For `hand` drags: horizontal reorder within hand vs. vertical drag onto battlefield to play. */
  handMode: 'reorder' | 'play';
  canPlay: boolean;
  /** Valid drop targets (`o:<id>`, `p:<seat>`) for block/attack/target drags. */
  validTargets: Set<string>;
  /** Currently hovered target (`o:<id>`, `p:<seat>`, `board:far`, `board:play`, or `null`). */
  hoverTarget: string | null;
};

export type HitResult = {
  cardId: number | null;
  seat: number | null;
  inFarBoard: boolean;
  inOwnBoard: boolean;
  inBattlefield: boolean;
  inHand: boolean;
};

function pointInBox(box: DOMRect, x: number, y: number): boolean {
  return box.width > 0 && box.height > 0 && x >= box.left && x <= box.right && y >= box.top && y <= box.bottom;
}

/**
 * Resolves what board zone, card, or player HUD lies under `(x, y)`.
 * Uses `document.elementsFromPoint` when available (browsers), and falls back
 * to bounding-box hit-testing inside `root` (for jsdom tests).
 */
export function hitTestArena(root: Element | null, x: number, y: number): HitResult {
  const result: HitResult = {
    cardId: null,
    seat: null,
    inFarBoard: false,
    inOwnBoard: false,
    inBattlefield: false,
    inHand: false,
  };
  if (!root) return result;

  if (typeof document.elementsFromPoint === 'function') {
    const elements = document.elementsFromPoint(x, y);
    for (const el of elements) {
      if (result.cardId === null) {
        const cardEl = el.closest?.('[data-card]');
        if (cardEl && root.contains(cardEl)) {
          const id = Number(cardEl.getAttribute('data-card'));
          if (Number.isFinite(id)) result.cardId = id;
        }
      }
      if (result.seat === null) {
        const seatEl = el.closest?.('[data-drop-seat]');
        if (seatEl && root.contains(seatEl)) {
          const seat = Number(seatEl.getAttribute('data-drop-seat'));
          if (Number.isFinite(seat)) result.seat = seat;
        }
      }
      if (el.closest?.('.mtg-board-far')) result.inFarBoard = true;
      if (el.closest?.('.mtg-board-half:not(.mtg-board-far)')) result.inOwnBoard = true;
      if (el.closest?.('.mtg-battlefield')) result.inBattlefield = true;
      if (el.closest?.('.mtg-hand')) result.inHand = true;
    }
    return result;
  }

  // Fallback for jsdom: check bounding rects directly.
  const cards = root.querySelectorAll<HTMLElement>('[data-card]');
  for (let i = cards.length - 1; i >= 0; i -= 1) {
    const el = cards[i];
    if (pointInBox(el.getBoundingClientRect(), x, y)) {
      const id = Number(el.dataset.card);
      if (Number.isFinite(id)) {
        result.cardId = id;
        break;
      }
    }
  }
  const huds = root.querySelectorAll<HTMLElement>('[data-drop-seat]');
  for (const el of huds) {
    if (pointInBox(el.getBoundingClientRect(), x, y)) {
      const seat = Number(el.dataset.dropSeat);
      if (Number.isFinite(seat)) {
        result.seat = seat;
        break;
      }
    }
  }
  const far = root.querySelector('.mtg-board-far');
  if (far && pointInBox(far.getBoundingClientRect(), x, y)) result.inFarBoard = true;
  const own = root.querySelector('.mtg-board-half:not(.mtg-board-far)');
  if (own && pointInBox(own.getBoundingClientRect(), x, y)) result.inOwnBoard = true;
  const bf = root.querySelector('.mtg-battlefield');
  if (bf && pointInBox(bf.getBoundingClientRect(), x, y)) result.inBattlefield = true;
  const hand = root.querySelector('.mtg-hand');
  if (hand && pointInBox(hand.getBoundingClientRect(), x, y)) result.inHand = true;
  return result;
}

/** Computes the target hand slot index for horizontal drag-reordering inside `.mtg-hand`. */
export function handDropIndex(handEl: Element | null, x: number, count: number): number {
  if (!handEl || count <= 1) return 0;
  const cards = [...handEl.querySelectorAll<HTMLElement>('.mtg-hand-card')];
  if (!cards.length) return 0;
  for (let i = 0; i < cards.length; i += 1) {
    const box = cards[i].getBoundingClientRect();
    if (x < box.left + box.width / 2) return i;
  }
  return cards.length - 1;
}

/** Converts an active drag state into a live SVG preview arrow for `<Arrows />`. */
export function previewArrowOf(drag: DragState | null): PreviewArrow | null {
  if (!drag || !drag.active || drag.kind === 'hand') return null;
  const kind: ArrowKind = drag.kind === 'block' ? 'block' : drag.kind === 'attack' ? 'attack' : 'aim';
  const from = `${drag.sourcePrefix}:${drag.sourceId}`;
  if (drag.hoverTarget && (drag.hoverTarget.startsWith('o:') || drag.hoverTarget.startsWith('p:'))) {
    return { from, to: drag.hoverTarget, kind };
  }
  return { from, point: [drag.x, drag.y], kind };
}
