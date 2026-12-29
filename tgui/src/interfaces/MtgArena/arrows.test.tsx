import { cleanup, render } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { Arrows, arrowsOf, shape } from './arrows';
import { newDraft } from './prompt';
import type { GameView } from './types';

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

const view: GameView = {
  matchId: 'm', seq: 1,
  combat: { attackers: [{ id: 1, target: 'p:0' }, { id: 2, target: 'p:0', blocked: true }], blockers: [{ blockerId: 5, attackerIds: [2] }] },
  stack: [{ stackId: 7, objectId: 9, targets: ['o:1', 'p:1', 's:6'] }],
};

describe('arrows', () => {
  it('follow attacks, blocks, targets and what is being chosen', () => {
    const draft = { ...newDraft(view), attacks: { 3: 'p:1' }, blocks: { 6: [1] } };
    expect(arrowsOf(view, draft).map(({ from, to, kind }) => `${kind} ${from} ${to}`)).toEqual([
      'block o:5 o:2', 'attack o:3 p:1', 'block o:6 o:1', 'aim s:7 o:1', 'aim s:7 p:1',
    ]);
    expect(arrowsOf(view, newDraft(view))[0]).toEqual({ from: 'o:1', to: 'p:0', kind: 'attack' });
  });

  it('go from the edge of one card to that of the other, and not between cards that touch', () => {
    const drawn = shape({ x: 100, y: 300, width: 60, height: 80 }, { x: 100, y: 100, width: 60, height: 80 });
    expect(drawn?.line).toMatch(/^M\d+ 25\dQ/);
    expect(drawn?.head).toMatch(/^M\d+ 14\dL/);
    expect(shape({ x: 0, y: 0, width: 60, height: 80 }, { x: 10, y: 0, width: 60, height: 80 })).toBeNull();
  });

  it('are left out when what they point at is not on the table', () => {
    vi.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(function box(this: Element) {
      const at = Number(this.getAttribute('data-card') ?? 0) * 200;
      return { left: at, top: 0, right: at + 60, bottom: 80, width: 60, height: 80 } as DOMRect;
    });
    const { container } = render(
      <div className="mtg-arena">
        <Arrows arrows={[{ from: 'o:1', to: 'o:2', kind: 'block' }, { from: 'o:1', to: 'o:3', kind: 'block' }, { from: 'o:1', to: 'x"]:4', kind: 'aim' }]} />
        <div className="mtg-board-row"><i data-card="1" /><i data-card="2" /></div>
      </div>,
    );
    expect([...container.querySelectorAll('[data-arrow]')].map(node => node.getAttribute('data-arrow'))).toEqual(['o:1-o:2']);
  });
});
