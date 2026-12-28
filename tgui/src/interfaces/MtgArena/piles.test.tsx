import { act as settle, cleanup, fireEvent, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { screens } from '../../fixtures.mjs';
import { render } from '../../testing';
import { MtgArena } from './index';
import { pileLands, pileStep } from './piles';
import type { BattlefieldCardView, MtgArenaData } from './types';

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
  delete (Element.prototype as Partial<Element>).animate;
});

const land = (id: number, name: string, change: Partial<BattlefieldCardView> = {}): BattlefieldCardView =>
  ({ id, name, types: ['Land'], controller: 0, tapped: 0, power: null, toughness: null, attachedTo: null, ...change });

/** The piles as lists of ids, the land on top last. */
function piles(lands: BattlefieldCardView[], holds: number[] = [], picked: number[] = [], usable: number[] = []): number[][] {
  const found: number[][] = [];
  for (const { card, at, of } of pileLands(lands, new Set(holds), one => ({ picked: picked.includes(one.id!), usable: usable.includes(one.id!) }))) {
    if (!at) found.push([]);
    found.at(-1)!.push(card.id!);
    expect(at).toBe(found.at(-1)!.length - 1);
    expect(of).toBeGreaterThan(at);
  }
  return found;
}

function game(lands: BattlefieldCardView[]): MtgArenaData {
  const data = structuredClone(screens.find(one => one.name === 'mtg-arena')!.data) as MtgArenaData;
  data.view!.battlefield = lands;
  data.view!.legalActions = { canPass: 1 };
  return data;
}
function show(data: MtgArenaData) {
  const act = vi.fn();
  const element = (now: MtgArenaData) => <MtgArena template="mtg_arena.tmpl" data={now} act={act} interactive />;
  const { rerender } = render(element(data));
  return {
    update: (now: MtgArenaData) => settle(() => rerender(element(now))),
    sent: () => act.mock.calls.filter(([action]) => action === 'command').map(([, params]) => JSON.parse(params.payload)),
  };
}
const counts = () => [...document.querySelectorAll('.mtg-pile-count')].map(node => node.textContent);
const card = (id: number) => document.querySelector<HTMLElement>(`[data-card="${id}"]`)!;

describe('piles of lands', () => {
  it('puts lands of one name and one state together, the untapped ones of a name first', () => {
    expect(piles([
      land(1, 'Forest', { tapped: 1 }), land(2, 'Island'), land(3, 'Forest'), land(4, 'Forest', { tapped: 1 }), land(5, 'Forest', { scryfallId: 'another picture' }), land(6, 'Island'),
    ])).toEqual([[3, 5], [1, 4], [2, 6]]);
  });

  it('keeps a land apart that something tells from the others', () => {
    const forests = [1, 2, 3, 4, 5, 6].map(id => land(id, 'Forest'));
    forests[1] = land(2, 'Forest', { counters: { charge: 1 } });
    forests[2] = land(3, 'Forest', { power: 2, toughness: 2 });
    forests[3] = land(4, 'Forest', { frozen: 1 });
    expect(piles(forests, [5])).toEqual([[1, 6], [2], [3], [4], [5]]);
    expect(piles([land(1, ''), land(2, '')])).toEqual([[1], [2]]);
    expect(piles([land(1, 'Mishra'), land(2, 'Mishra')], [], [], [2])).toEqual([[1], [2]]);
  });

  it('keeps a large pile narrow', () => {
    expect(pileStep(1)).toBe(0);
    expect(pileStep(3)).toBe(14);
    expect(pileStep(30) * 29).toBeCloseTo(70);
  });

  it('counts a pile on the land on top, and leaves every land where it can be clicked', () => {
    show(game([land(1, 'Forest'), land(2, 'Forest'), land(3, 'Forest'), land(4, 'Forest', { tapped: 1 }), land(5, 'Forest', { controller: 1 })]));
    expect(counts()).toEqual(['x3']);
    expect(card(3).textContent).toContain('x3');
    expect(card(3).getAttribute('aria-description')).toBe('3 in this pile');
    expect(screen.getAllByRole('button', { name: 'Forest' })).toHaveLength(5);
    expect(card(4).className).not.toContain('mtg-card-piled');
  });

  it('takes one land after another from a pile that is clicked', () => {
    const data = game([land(1, 'Forest'), land(2, 'Forest'), land(3, 'Forest')]);
    data.view!.prompt = { id: 'sacrifice', kind: 'choose', text: 'Sacrifice two lands.', min: 2, max: 2, options: [1, 2, 3].map(id => ({ value: `o:${id}`, label: 'Forest', objectId: id })) };
    const { sent } = show(data);
    fireEvent.click(card(3));
    expect(counts()).toEqual(['x2']);
    expect(card(2).textContent).toContain('x2');
    fireEvent.click(card(2));
    expect(card(3).textContent).toContain('x2');
    expect(card(3).getAttribute('aria-pressed')).toBe('true');
    expect(card(1).getAttribute('aria-pressed')).toBeNull();
    fireEvent.click(screen.getByText(/^Confirm/));
    expect(sent()).toEqual([{ type: 'answer', promptId: 'sacrifice', values: ['o:3', 'o:2'], expectedSeq: 18 }]);
  });

  it('moves a land to the other pile when it is tapped, though nothing else happens', () => {
    const moved: string[] = [];
    Element.prototype.animate = function animate(this: HTMLElement) {
      moved.push(this.dataset.card ?? this.className);
      return { cancel() {} } as Animation;
    };
    // Each card of the table stands where it is in the row.
    vi.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(function box(this: Element) {
      return { left: this.parentElement ? [...this.parentElement.children].indexOf(this) * 20 : 0, top: 0, width: 0, height: 0 } as DOMRect;
    });
    const data = game([land(1, 'Forest'), land(2, 'Forest'), land(3, 'Forest')]);
    const { update } = show(data);
    const after = structuredClone(data);
    after.view!.seq = 19;
    after.view!.battlefield![0].tapped = 1;
    update(after);
    expect(moved.sort()).toEqual(['1', '2', '3']);

    // One that is destroyed goes as a single land, however it lay in the pile.
    const gone = structuredClone(after);
    gone.view!.seq = 20;
    gone.view!.battlefield!.pop();
    gone.view!.recentEvents = [{ seq: 20, type: 'move', id: 3, seat: 0, from: 'battlefield', to: 'graveyard' }];
    update(gone);
    const flyer = document.querySelector<HTMLElement>('.mtg-flyer .mtg-card')!;
    expect(flyer.textContent).toContain('Forest');
    expect(flyer.textContent).not.toContain('x2');
    expect(flyer.style.left).toBe('0px');

    fireEvent.click(screen.getByText('Moving cards: on'));
    moved.length = 0;
    update(structuredClone(data));
    expect(moved).toEqual([]);
  });
});
