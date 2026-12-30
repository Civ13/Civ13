import { useLayoutEffect, useRef, useState } from 'react';
import type { Draft } from './prompt';
import type { GameView } from './types';

export type ArrowKind = 'attack' | 'block' | 'aim';
/** From one thing to another: `o:<id>` on the table, `p:<seat>` or, only at its start, `s:<id>` on the stack, as the server names them. */
export type Arrow = { from: string; to: string; kind: ArrowKind };
/** A live drag-preview arrow from a card or stack item to either a snapped target or the current pointer position (viewport coordinates). */
export type PreviewArrow = { from: string; to?: string; point?: [number, number]; kind: ArrowKind };

type Box = { x: number; y: number; width: number; height: number };
type Point = [number, number];

/** Cards move on their own for a while, so the arrows look again this often. */
const LOOK_AGAIN = 250;
const HEAD = 13;
/** An arrow ends a little before what it points at, so that nothing on a card is covered. */
const GAP = 3;

/** Who attacks and blocks whom, also while the player still chooses, and what the spells on the stack are aimed at. */
export function arrowsOf(view: GameView, draft: Draft): Arrow[] {
  const arrows: Arrow[] = [];
  const add = (from: string, to: string | undefined, kind: ArrowKind) => {
    if (to && to !== from && !arrows.some(arrow => arrow.from === from && arrow.to === to)) arrows.push({ from, to, kind });
  };
  const stopped = new Set(Object.values(draft.blocks).flat());
  for (const { id, target, blocked } of view.combat?.attackers ?? []) if (!blocked && !stopped.has(id ?? -1)) add(`o:${id}`, target, 'attack');
  for (const { blockerId, attackerIds } of view.combat?.blockers ?? []) for (const id of attackerIds ?? []) add(`o:${blockerId}`, `o:${id}`, 'block');
  for (const [id, target] of Object.entries(draft.attacks)) add(`o:${id}`, target, 'attack');
  for (const [id, attackers] of Object.entries(draft.blocks)) for (const attacker of attackers) add(`o:${id}`, `o:${attacker}`, 'block');
  for (const item of view.stack ?? []) for (const target of item.targets ?? []) if (!target.startsWith('s:')) add(`s:${item.stackId}`, target, 'aim');
  return arrows;
}

/** Where a line from the middle of a box to a point leaves the box. */
function edge(box: Box, [x, y]: Point): Point {
  const [dx, dy] = [x - box.x, y - box.y];
  const far = Math.hypot(dx, dy) || 1;
  const out = Math.min(box.width / 2 / (Math.abs(dx) || 1e-6), box.height / 2 / (Math.abs(dy) || 1e-6), 1);
  return [box.x + dx * out + (dx / far) * GAP, box.y + dy * out + (dy / far) * GAP];
}

/** A line that bends a little, so that several to one place can be told apart, and its head. */
export function shape(from: Box, to: Box): { line: string; head: string } | null {
  const [dx, dy] = [to.x - from.x, to.y - from.y];
  const far = Math.hypot(dx, dy);
  if (far < HEAD * 2) return null;
  const bend = Math.min(34, far * 0.12);
  const turn: Point = [(from.x + to.x) / 2 - (dy / far) * bend, (from.y + to.y) / 2 + (dx / far) * bend];
  const [start, tip] = [edge(from, turn), edge(to, turn)];
  const way = Math.hypot(tip[0] - turn[0], tip[1] - turn[1]) || 1;
  const [ux, uy] = [(tip[0] - turn[0]) / way, (tip[1] - turn[1]) / way];
  const neck: Point = [tip[0] - ux * HEAD, tip[1] - uy * HEAD];
  const at = ([x, y]: Point) => `${Math.round(x)} ${Math.round(y)}`;
  const side = HEAD * 0.55;
  return {
    line: `M${at(start)}Q${at(turn)} ${at(neck)}`,
    head: `M${at(tip)}L${at([neck[0] - uy * side, neck[1] + ux * side])}L${at([neck[0] + uy * side, neck[1] - ux * side])}Z`,
  };
}

const SELECTOR: Record<string, (id: string) => string> = {
  o: id => `.mtg-board-row [data-card="${id}"]`,
  p: id => `.mtg-hud:has([data-spot="life:${id}"])`,
  s: id => `[data-stack-item="${id}"]`,
};

/** Where something is, kept inside the part of the window that scrolls it. */
function boxOf(root: Element, what: string): Box | null {
  const [kind, id] = what.split(':');
  if (!/^\d+$/.test(id ?? '')) return null;
  const node = root.querySelector(SELECTOR[kind]?.(id) ?? 'none');
  const box = node?.getBoundingClientRect();
  if (!node || !box?.width) return null;
  if (kind === 's') {
    // In a narrow window the stack is below the table, where an arrow would cross all of it.
    const main = root.querySelector('.mtg-arena-main')?.getBoundingClientRect();
    if (main && box.left < main.right) return null;
  }
  const origin = root.getBoundingClientRect();
  const frame = node.closest('.mtg-battlefield, .mtg-stack-list')?.getBoundingClientRect();
  const y = box.top + box.height / 2;
  return {
    x: box.left + box.width / 2 - origin.left,
    y: (frame ? Math.min(Math.max(y, frame.top), frame.bottom) : y) - origin.top,
    width: box.width,
    height: box.height,
  };
}

/** The end of something that is nearer to the stack or, for the stack, to the table: the shortest way between them. */
function sideOf(box: Box, side: -1 | 1): Box {
  return { x: box.x + side * box.width / 2, y: box.y, width: 0, height: 0 };
}

/** An attack on a player ends where their half of the table begins, so that it seems to be about none of their cards. */
function halfOf(root: Element, from: Box, player: Box): Box {
  const up = player.y < from.y;
  const half = root.querySelector(up ? '.mtg-board-far' : '.mtg-board-half:not(.mtg-board-far)')?.getBoundingClientRect();
  if (!half) return player;
  return { x: from.x, y: (up ? half.bottom : half.top) - root.getBoundingClientRect().top, width: 0, height: 0 };
}

/** Draws the arrows over the table. What they say is also there in words, so they are left out for screen readers. */
export function Arrows({
  arrows,
  preview,
  focus,
}: {
  arrows: Arrow[];
  preview?: PreviewArrow | null;
  focus?: string | null;
}) {
  const svg = useRef<SVGSVGElement>(null);
  const [drawn, setDrawn] = useState('[]');
  const wanted = JSON.stringify({ arrows, preview: preview ?? null });

  useLayoutEffect(() => {
    const look = () => {
      const root = svg.current?.closest('.mtg-arena');
      if (!root) return;
      const origin = root.getBoundingClientRect();
      const list = arrows.flatMap(({ from, to, kind }) => {
        const [start, end] = [boxOf(root, from), boxOf(root, to)];
        if (!start || !end) return [];
        const player = to.startsWith('p:');
        const path = kind === 'aim' ? shape(sideOf(start, -1), player ? sideOf(end, 1) : end) : shape(start, player ? halfOf(root, start, end) : end);
        return path ? [{ key: `${from}-${to}`, from, to, kind, isPreview: false, ...path }] : [];
      });
      if (preview) {
        const start = boxOf(root, preview.from);
        let end: Box | null = null;
        if (preview.to) {
          end = boxOf(root, preview.to);
        } else if (preview.point) {
          end = { x: preview.point[0] - origin.left, y: preview.point[1] - origin.top, width: 0, height: 0 };
        }
        if (start && end) {
          const isPlayer = Boolean(preview.to?.startsWith('p:'));
          const fromBox = preview.kind === 'aim' && preview.from.startsWith('s:') ? sideOf(start, -1) : start;
          const toBox = isPlayer && preview.kind === 'attack' ? halfOf(root, start, end) : (isPlayer && preview.kind === 'aim' ? sideOf(end, 1) : end);
          const path = shape(fromBox, toBox);
          if (path) {
            list.push({ key: `preview-${preview.from}-${preview.to ?? 'ptr'}`, from: preview.from, to: preview.to ?? '', kind: preview.kind, isPreview: true, ...path });
          }
        }
      }
      setDrawn(JSON.stringify(list));
    };
    look();
    if (!arrows.length && !preview) return;
    const timer = setInterval(look, LOOK_AGAIN);
    window.addEventListener('scroll', look, true);
    window.addEventListener('resize', look);
    return () => {
      clearInterval(timer);
      window.removeEventListener('scroll', look, true);
      window.removeEventListener('resize', look);
    };
  }, [wanted]);

  const rendered = JSON.parse(drawn) as { key: string; from: string; to: string; kind: ArrowKind; isPreview: boolean; line: string; head: string }[];
  const hasFocusMatch = Boolean(focus && rendered.some(item => !item.isPreview && (item.from === focus || item.to === focus)));

  return (
    <svg ref={svg} className="mtg-arrows" aria-hidden="true">
      {rendered.map(({ key, from, to, kind, isPreview, line, head }) => {
        const linked = !isPreview && hasFocusMatch && (from === focus || to === focus);
        const dimmed = !isPreview && hasFocusMatch && !linked;
        const cls = [
          'mtg-arrow',
          `mtg-arrow-${kind}`,
          isPreview ? 'mtg-arrow-preview' : '',
          linked ? 'mtg-arrow-focus' : '',
          dimmed ? 'mtg-arrow-dim' : '',
        ].filter(Boolean).join(' ');
        return (
          <g key={key} className={cls} data-arrow={key}>
            <path className="mtg-arrow-edge" d={line} />
            <path className="mtg-arrow-line" d={line} />
            <path className="mtg-arrow-head" d={head} />
          </g>
        );
      })}
    </svg>
  );
}
