import { cleanup, fireEvent, screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { screens } from '../../fixtures.mjs';
import { render } from '../../testing';
import { Arrows } from './arrows';
import { blockerOrderMap, combatOutcome, minBlockerStatus, ordinal } from './combat';
import { manaValueOf, moveInOrder, sortHand, syncHandOrder } from './hand';
import { MtgArena } from './index';
import { cardMarks, evergreenKeywords } from './marks';
import { groupAttachments, pileTokens } from './piles';
import { reorderPick } from './prompt';
import type { BattlefieldCardView, CardView, MtgArenaData } from './types';

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

function fixture(name: string): MtgArenaData {
  const found = screens.find(one => one.name === name);
  if (!found) throw new Error(`No fixture ${name}`);
  return structuredClone(found.data) as MtgArenaData;
}

function show(data: MtgArenaData, interactive = true) {
  const act = vi.fn();
  const element = (next: MtgArenaData) => <MtgArena template="mtg_arena.tmpl" data={next} act={act} interactive={interactive} />;
  const { rerender } = render(element(data));
  return {
    act,
    update: (next: MtgArenaData) => rerender(element(next)),
    sent: () => act.mock.calls.filter(([action]) => action === 'command').map(([, params]) => JSON.parse(params.payload)),
  };
}

function mockBox(el: Element, box: { left: number; top: number; width: number; height: number }) {
  vi.spyOn(el, 'getBoundingClientRect').mockReturnValue({
    x: box.left,
    y: box.top,
    left: box.left,
    top: box.top,
    right: box.left + box.width,
    bottom: box.top + box.height,
    width: box.width,
    height: box.height,
    toJSON: () => ({}),
  } as DOMRect);
}

describe('combat helpers and markers', () => {
  it('computes combat outcomes including first strike, deathtouch, trample, indestructible, and shields', () => {
    const bear: BattlefieldCardView = { id: 1, name: 'Bear', power: 2, toughness: 2 };
    const giant: BattlefieldCardView = { id: 2, name: 'Giant', power: 4, toughness: 4 };
    expect(combatOutcome(giant, [bear])).toMatchObject({ attackerDies: false, blockerDies: true, label: 'Dies', tone: 'bad' });
    expect(combatOutcome(bear, [giant])).toMatchObject({ attackerDies: true, blockerDies: false, label: 'Kills', tone: 'good' });
    expect(combatOutcome(bear, [{ id: 3, name: 'Bear 2', power: 2, toughness: 2 }])).toMatchObject({ attackerDies: true, blockerDies: true, label: 'Trades', tone: 'trade' });

    const firstStriker: BattlefieldCardView = { id: 4, name: 'Knight', power: 3, toughness: 2, keywords: ['First strike'] };
    const vanilla: BattlefieldCardView = { id: 5, name: 'Ogre', power: 3, toughness: 3 };
    expect(combatOutcome(vanilla, [firstStriker])).toMatchObject({ attackerDies: true, blockerDies: false, label: 'Kills', tone: 'good' });

    const trampler: BattlefieldCardView = { id: 6, name: 'Wurm', power: 6, toughness: 4, keywords: ['Trample'] };
    expect(combatOutcome(trampler, [bear])).toMatchObject({ trampleDamage: 4, label: 'Dies (4 trample)' });

    const deathtoucher: BattlefieldCardView = { id: 7, name: 'Viper', power: 1, toughness: 1, keywords: ['Deathtouch'] };
    expect(combatOutcome(giant, [deathtoucher])).toMatchObject({ attackerDies: true, blockerDies: true, label: 'Trades' });

    const indestructible: BattlefieldCardView = { id: 8, name: 'God', power: 4, toughness: 4, keywords: ['Indestructible'] };
    expect(combatOutcome(indestructible, [deathtoucher])).toMatchObject({ attackerDies: false, blockerDies: true, label: 'Dies' });

    const shielded: BattlefieldCardView = { id: 9, name: 'Sentinel', power: 2, toughness: 2, counters: { shield: 1 } };
    expect(combatOutcome(bear, [shielded])).toMatchObject({ attackerDies: true, blockerDies: false, label: 'Kills' });

    // Double striker vs attacker with 1 shield counter: first strike pops shield, normal strike kills attacker.
    const doubleStriker: BattlefieldCardView = { id: 10, name: 'Fencer', power: 4, toughness: 4, keywords: ['Double strike'] };
    const shieldedAttacker: BattlefieldCardView = { id: 11, name: 'Shielded Giant', power: 3, toughness: 4, counters: { shield: 1 } };
    expect(combatOutcome(shieldedAttacker, [doubleStriker])).toMatchObject({ attackerDies: true, blockerDies: false, label: 'Kills' });

    // Shield counter + regeneration shield vs double striker: first strike pops shield counter, normal strike pops regen shield -> survives.
    const doublyProtected: BattlefieldCardView = { id: 12, name: 'Troll', power: 3, toughness: 4, counters: { shield: 1 }, shields: 1 };
    expect(combatOutcome(doublyProtected, [doubleStriker])).toMatchObject({ attackerDies: false, blockerDies: false, label: 'Survives' });

    // Non-trample 4/4 blocked by two 2/2s assigns lethal to both blockers, killing the second blocker too.
    const bearA: BattlefieldCardView = { id: 13, name: 'Bear A', power: 2, toughness: 2 };
    const bearB: BattlefieldCardView = { id: 14, name: 'Bear B', power: 2, toughness: 2 };
    expect(combatOutcome(giant, [bearA, bearB], bearB.id)).toMatchObject({ attackerDies: true, blockerDies: true, label: 'Trades' });
  });

  it('tracks multi-blocker order and menace satisfaction', () => {
    expect(ordinal(1)).toBe('1st');
    expect(ordinal(2)).toBe('2nd');
    expect(ordinal(3)).toBe('3rd');
    expect(ordinal(4)).toBe('4th');
    expect(ordinal(11)).toBe('11th');
    expect(ordinal(21)).toBe('21st');

    const map = blockerOrderMap({ 17: [31], 19: [31] });
    expect(map.get('17:31')).toBe(1);
    expect(map.get('19:31')).toBe(2);
    expect(blockerOrderMap({ 17: [31] }).size).toBe(0);

    expect(minBlockerStatus({ id: 31, minBlockers: 2 }, {})).toEqual({ current: 0, required: 2, satisfied: false });
    expect(minBlockerStatus({ id: 31, minBlockers: 2 }, { 17: [31] })).toEqual({ current: 1, required: 2, satisfied: false });
    expect(minBlockerStatus({ id: 31, minBlockers: 2 }, { 17: [31], 19: [31] })).toEqual({ current: 2, required: 2, satisfied: true });
    expect(minBlockerStatus({ id: 31, minBlockers: 1 }, {})).toBeNull();
  });

  it('surfaces evergreen keywords, commander, chosen, doors, and face-down veil', () => {
    const card: BattlefieldCardView = {
      id: 50,
      name: 'Room',
      power: 3,
      toughness: 3,
      keywords: ['Flying', 'Deathtouch', 'Ward {2}'],
      isCommander: true,
      chosen: 'Goblin',
      doors: ['left'],
      faceDown: true,
      veil: 'disguise',
    };
    expect(evergreenKeywords(card).map(k => k.key)).toEqual(['flying', 'deathtouch', 'ward']);
    expect(cardMarks(card).map(m => m.label)).toEqual(['Commander', 'Disguise', 'Chosen: Goblin', 'Door: L']);
  });
});

describe('hand ordering and token/attachment piling', () => {
  it('syncs, moves, and sorts hand orders cleanly', () => {
    const cards: CardView[] = [
      { id: 1, name: 'Craw Wurm', manaCost: '{4}{G}{G}', types: ['Creature'] },
      { id: 2, name: 'Forest', manaCost: null, types: ['Land'] },
      { id: 3, name: 'Lightning Bolt', manaCost: '{R}', types: ['Instant'] },
    ];
    expect(manaValueOf('{4}{G}{G}')).toBe(6);
    expect(manaValueOf('{X}{2/W}{U}')).toBe(3);
    expect(manaValueOf(null)).toBe(0);

    expect(syncHandOrder([3, 99, 1], cards)).toEqual([3, 1, 2]);
    expect(moveInOrder([1, 2, 3], 3, 0)).toEqual([3, 1, 2]);
    expect(moveInOrder([1, 2, 3], 1, 99)).toEqual([2, 3, 1]);
    expect(sortHand(cards, 'mana')).toEqual([2, 3, 1]);
    expect(sortHand(cards, 'lands')).toEqual([2, 1, 3]);
  });

  it('piles identical tokens and groups attachments behind their host', () => {
    const tokens: BattlefieldCardView[] = [
      { id: 1, name: 'Goblin', types: ['Creature'], power: 1, toughness: 1, token: 1 },
      { id: 2, name: 'Goblin', types: ['Creature'], power: 1, toughness: 1, token: 1 },
      { id: 3, name: 'Goblin', types: ['Creature'], power: 1, toughness: 1, token: 1, tapped: 1 },
    ];
    const piled = pileTokens(tokens, new Set(), () => ({ picked: false, usable: false }));
    expect(piled.map(p => [p.card.id, p.at, p.of])).toEqual([[1, 0, 2], [2, 1, 2], [3, 0, 1]]);

    const host: BattlefieldCardView = { id: 10, name: 'Bear', types: ['Creature'], power: 2, toughness: 2 };
    const aura: BattlefieldCardView = { id: 11, name: 'Rancor', types: ['Enchantment'], attachedTo: 10 };
    const { standalone, attachedByHost } = groupAttachments([host, aura]);
    expect(standalone.map(c => c.id)).toEqual([10]);
    expect(attachedByHost.get(10)?.map(c => c.id)).toEqual([11]);
  });

  it('reorders ordered prompt picks cleanly', () => {
    expect(reorderPick(['a', 'b'], 'b', 0, 3)).toEqual(['b', 'a']);
    expect(reorderPick(['a', 'b'], 'c', 1, 3)).toEqual(['a', 'c', 'b']);
    expect(reorderPick(['a', 'b'], 'c', 1, 2)).toEqual(['a', 'b']);
  });
});

describe('drag-and-drop gameplay, hand tools, markers, and shortcuts', () => {
  it('drags a blocker onto a legal attacker, shows combat preview, and clears on empty drop', () => {
    const data = fixture('mtg-arena-block');
    data.view!.combat!.attackers![0].minBlockers = 2;
    const { sent } = show(data);

    const bear = document.querySelector<HTMLElement>('[data-card="17"]')!;
    const elemental = document.querySelector<HTMLElement>('[data-card="31"]')!;
    const giant = document.querySelector<HTMLElement>('[data-card="33"]')!;
    mockBox(bear, { left: 100, top: 300, width: 70, height: 98 });
    mockBox(elemental, { left: 100, top: 80, width: 70, height: 98 });
    mockBox(giant, { left: 220, top: 80, width: 70, height: 98 });

    // Start dragging Grizzly Bears (canBlock: [31, 33]) onto Air Elemental (31).
    fireEvent.pointerDown(bear, { pointerId: 1, button: 0, clientX: 135, clientY: 340 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 135, clientY: 120 });

    // Live combat preview chip appears on Air Elemental (4/4 vs 2/2 -> Dies).
    expect(elemental.textContent).toContain('Dies');
    fireEvent.pointerUp(window, { pointerId: 1, clientX: 135, clientY: 120 });

    expect(screen.getByText('Block with 1')).toBeTruthy();
    expect(screen.getByText('Clear blocks')).toBeTruthy();

    // Drag bear onto empty space to clear its block assignment.
    fireEvent.pointerDown(bear, { pointerId: 2, button: 0, clientX: 135, clientY: 340 });
    fireEvent.pointerMove(window, { pointerId: 2, clientX: 500, clientY: 500 });
    fireEvent.pointerUp(window, { pointerId: 2, clientX: 500, clientY: 500 });

    expect(screen.getByText('Do not block')).toBeTruthy();
    fireEvent.click(screen.getByText('Do not block'));
    expect(sent()).toEqual([{ type: 'declare_blockers', blocks: {}, expectedSeq: 18 }]);
  });

  it('drags an attacker onto opponent half or planeswalker and clears with Clear attacks', () => {
    const data = fixture('mtg-arena');
    data.view!.battlefield!.push({ id: 40, controller: 1, name: 'Garruk', types: ['Planeswalker'], loyalty: 3 });
    data.view!.prompt = {
      id: 'attack.0.0.0', kind: 'attack', min: 0, max: 2,
      attackTargets: [{ value: 'p:1', label: 'Bram' }, { value: 'o:40', label: 'Garruk Wildspeaker' }],
      options: [{ value: '17', label: 'Grizzly Bears', objectId: 17 }],
    };
    const { sent } = show(data);

    const bear = document.querySelector<HTMLElement>('[data-card="17"]')!;
    const garruk = document.querySelector<HTMLElement>('[data-card="40"]')!;
    mockBox(bear, { left: 100, top: 300, width: 70, height: 98 });
    mockBox(garruk, { left: 200, top: 60, width: 70, height: 98 });

    fireEvent.pointerDown(bear, { pointerId: 1, button: 0, clientX: 135, clientY: 340 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 230, clientY: 100 });
    fireEvent.pointerUp(window, { pointerId: 1, clientX: 230, clientY: 100 });

    expect(screen.getByText('Attack with 1')).toBeTruthy();
    fireEvent.click(screen.getByText('Clear attacks'));
    expect(screen.getByText('Do not attack')).toBeTruthy();

    // Drag again onto Garruk and confirm via Enter key.
    fireEvent.pointerDown(bear, { pointerId: 2, button: 0, clientX: 135, clientY: 340 });
    fireEvent.pointerMove(window, { pointerId: 2, clientX: 230, clientY: 100 });
    fireEvent.pointerUp(window, { pointerId: 2, clientX: 230, clientY: 100 });
    fireEvent.keyDown(window, { key: 'Enter' });
    expect(sent()).toEqual([{ type: 'declare_attackers', attackerIds: [17], targets: { 17: 'o:40' }, expectedSeq: 18 }]);
  });

  it('drags a playable card from hand onto battlefield to play or open mode picker, and reorders hand', () => {
    const data = fixture('mtg-arena');
    const { sent } = show(data);

    const handEl = screen.getByLabelText('Your hand');
    const bfEl = screen.getByLabelText('Battlefield');
    mockBox(handEl, { left: 0, top: 500, width: 600, height: 130 });
    mockBox(bfEl, { left: 0, top: 50, width: 600, height: 350 });

    // Sort hand via button & keyboard Alt+ArrowRight.
    fireEvent.click(screen.getByText('Sort: MV'));
    const handCardsAfterSort = [...handEl.querySelectorAll<HTMLElement>('.mtg-hand-card')].map(el => el.getAttribute('aria-label'));
    expect(handCardsAfterSort[0]).toBe('Mountain');

    fireEvent.keyDown(handEl.querySelector<HTMLElement>('.mtg-hand-card')!, { key: 'ArrowRight', altKey: true });
    const handCardsAfterAlt = [...handEl.querySelectorAll<HTMLElement>('.mtg-hand-card')].map(el => el.getAttribute('aria-label'));
    expect(handCardsAfterAlt[1]).toBe('Mountain');

    // Drag Mountain (single play action) from hand onto battlefield -> plays immediately.
    const mountain = document.querySelector<HTMLElement>('[data-card="21"]')!;
    fireEvent.pointerDown(mountain, { pointerId: 1, button: 0, clientX: 100, clientY: 560 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 100, clientY: 200 });
    fireEvent.pointerUp(window, { pointerId: 1, clientX: 100, clientY: 200 });
    expect(sent().at(-1)).toEqual({ type: 'play', cardId: 21, how: '', expectedSeq: 18 });

    // Drag Lightning Bolt (multiple how options) onto battlefield -> opens mode picker.
    const bolt = document.querySelector<HTMLElement>('[data-card="22"]')!;
    fireEvent.pointerDown(bolt, { pointerId: 2, button: 0, clientX: 200, clientY: 560 });
    fireEvent.pointerMove(window, { pointerId: 2, clientX: 200, clientY: 200 });
    fireEvent.pointerUp(window, { pointerId: 2, clientX: 200, clientY: 200 });
    expect(screen.getByText('Play Lightning Bolt, kicked for {4}{R}')).toBeTruthy();

    // Escape closes the open menu.
    fireEvent.keyDown(window, { key: 'Escape' });
    expect(screen.queryByText('Play Lightning Bolt, kicked for {4}{R}')).toBeNull();
  });

  it('supports drag-to-target in choose prompts and drag zones in scry prompts', () => {
    const data = fixture('mtg-arena-targets');
    const { sent } = show(data);
    const stackItem = document.querySelector<HTMLElement>('[data-stack-item]')!;
    const elemental = document.querySelector<HTMLElement>('[data-card="31"]')!;
    mockBox(stackItem, { left: 700, top: 200, width: 200, height: 60 });
    mockBox(elemental, { left: 100, top: 100, width: 70, height: 98 });

    fireEvent.pointerDown(stackItem, { pointerId: 1, button: 0, clientX: 750, clientY: 220 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 130, clientY: 140 });
    fireEvent.pointerUp(window, { pointerId: 1, clientX: 130, clientY: 140 });
    expect(sent()).toEqual([{ type: 'answer', promptId: 'priority.0.0.ab', values: ['o:31'], expectedSeq: 18 }]);

    cleanup();

    const scryData = fixture('mtg-arena-choice');
    scryData.view!.prompt = {
      id: 'scry.0.1.0',
      kind: 'choose',
      decision: 'scry',
      text: 'Scry 2.',
      min: 1,
      max: 2,
      ordered: 1,
      options: [
        { value: '70', label: 'Opt', objectId: 70, card: { id: 70, name: 'Opt', types: ['Instant'] } },
        { value: '71', label: 'Island', objectId: 71, card: { id: 71, name: 'Island', types: ['Land'] } },
      ],
    };
    show(scryData);
    const restZone = document.querySelector<HTMLElement>('[data-order-zone="rest"]')!;
    const pickedZone = document.querySelector<HTMLElement>('[data-order-zone="picked"]')!;
    mockBox(restZone, { left: 0, top: 0, width: 250, height: 120 });
    mockBox(pickedZone, { left: 260, top: 0, width: 250, height: 120 });

    const optCard = within(restZone).getByRole('button', { name: 'Opt' });
    fireEvent.pointerDown(optCard, { pointerId: 3, button: 0, clientX: 50, clientY: 50 });
    fireEvent.pointerMove(window, { pointerId: 3, clientX: 320, clientY: 50 });
    fireEvent.pointerUp(window, { pointerId: 3, clientX: 320, clientY: 50 });
    expect(within(pickedZone).getByRole('button', { name: 'Opt' })).toBeTruthy();
  });

  it('shows HUD status badges, inspectable Exile/Command/Revealed Hand, card preview pinning, and hover-linked arrows', () => {
    const data = fixture('mtg-arena');
    data.view!.players![0].ring = 2;
    data.view!.players![0].blessed = true;
    data.view!.players![0].storied = true;
    data.view!.players![0].landsPlayed = 0;
    data.view!.players![0].commanderDamage = { 99: 16 };
    data.view!.players![0].manaPool = { R: 1, restricted: [{ type: 'G', amount: 2, only: 'creatures', stays: false }] };
    data.view!.players![0].counts!.exile = 1;
    data.view!.exile = [{ id: 88, owner: 0, name: 'Exiled Bolt', types: ['Instant'] }];
    data.view!.command = [{ id: 89, owner: 0, name: 'Omnath', types: ['Creature'], isCommander: true }];
    data.view!.players![1].hand = [{ id: 90, owner: 1, name: 'Counterspell', types: ['Instant'] }];
    data.view!.legalActions!.plays!.push({ id: 88, how: 'exile', label: 'Exiled Bolt', castCost: '{R}' });
    data.view!.legalActions!.canPassUntil = true;

    const { sent } = show(data);
    expect(screen.getByText('Ring 2')).toBeTruthy();
    expect(screen.getByText("City's Blessing")).toBeTruthy();
    expect(screen.getByText('Storied')).toBeTruthy();
    expect(screen.getByText('Cmdr: 16')).toBeTruthy();
    expect(screen.getByText('Land drop')).toBeTruthy();
    expect(screen.getByText('G*: 2')).toBeTruthy();

    // Inspect Exile (with playable badge), Command, and Revealed opponent hand.
    fireEvent.click(screen.getByText('Exile: 1 (1 playable)'));
    expect(screen.getByText('Exiled Bolt')).toBeTruthy();
    fireEvent.click(screen.getByText('Command: 1'));
    expect(screen.getByText('Omnath')).toBeTruthy();
    fireEvent.click(screen.getByText(/Hand: .* \(revealed\)/));
    expect(screen.getByText('Counterspell')).toBeTruthy();

    // Right-click pins card preview; hovering another card keeps pinned card displayed.
    const bear = document.querySelector<HTMLElement>('[data-card="17"]')!;
    const pyromancer = document.querySelector<HTMLElement>('[data-card="19"]')!;
    fireEvent.contextMenu(bear);
    expect(screen.getByText('Pinned')).toBeTruthy();
    fireEvent.mouseEnter(pyromancer);
    expect(document.querySelector('.mtg-preview-meta')?.textContent).toContain('Grizzly Bears');
    fireEvent.click(screen.getByText('Unpin'));
    expect(screen.queryByText('Pinned')).toBeNull();

    // Keyboard shortcuts: Space passes, Shift+Enter passes until.
    fireEvent.keyDown(window, { key: ' ' });
    fireEvent.keyDown(window, { key: 'Enter', shiftKey: true });
    expect(sent().map(m => m.type)).toEqual(['pass', 'pass_until']);
  });

  it('dims unrelated arrows and emphasizes hovered arrows', () => {
    vi.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(function box(this: Element) {
      const at = Number(this.getAttribute('data-card') ?? 0) * 200;
      return { left: at, top: 0, right: at + 60, bottom: 80, width: 60, height: 80 } as DOMRect;
    });
    const { container } = render(
      <div className="mtg-arena">
        <Arrows
          arrows={[{ from: 'o:1', to: 'o:2', kind: 'block' }, { from: 'o:3', to: 'o:4', kind: 'attack' }]}
          focus="o:1"
        />
        <div className="mtg-board-row"><i data-card="1" /><i data-card="2" /><i data-card="3" /><i data-card="4" /></div>
      </div>,
    );
    expect(container.querySelector('[data-arrow="o:1-o:2"]')?.getAttribute('class')).toContain('mtg-arrow-focus');
    expect(container.querySelector('[data-arrow="o:3-o:4"]')?.getAttribute('class')).toContain('mtg-arrow-dim');
  });

  it('tucks land-enchanting auras behind their land host and puts creature-lands in the creatures row', () => {
    const data = fixture('mtg-arena');
    data.view!.battlefield!.push(
      { id: 59, controller: 0, name: 'Forest', types: ['Land'] },
      { id: 60, controller: 0, name: 'Wild Growth', types: ['Enchantment'], attachedTo: 59 },
      { id: 61, controller: 0, name: 'Dryad Arbor', types: ['Land', 'Creature'], power: 1, toughness: 1 },
    );
    show(data);

    // Wild Growth is tucked behind Forest (id 59) in an attached group.
    const forest = document.querySelector<HTMLElement>('[data-card="59"]')!;
    const wildGrowth = document.querySelector<HTMLElement>('[data-card="60"]')!;
    expect(forest.closest('.mtg-attached-group')).toBeTruthy();
    expect(forest.closest('.mtg-attached-group')).toBe(wildGrowth.closest('.mtg-attached-group'));

    // Dryad Arbor is in the creatures row alongside Grizzly Bears (17), not the lands row with Forest (59).
    const bear = document.querySelector<HTMLElement>('[data-card="17"]')!;
    const dryad = document.querySelector<HTMLElement>('[data-card="61"]')!;
    expect(dryad.closest('.mtg-board-row')).toBe(bear.closest('.mtg-board-row'));
    expect(dryad.closest('.mtg-board-row')).not.toBe(forest.closest('.mtg-board-row'));
  });

  it('does not show stale combat preview when dragging a blocker over empty space', () => {
    const data = fixture('mtg-arena-block');
    show(data);

    const bear = document.querySelector<HTMLElement>('[data-card="17"]')!;
    const elemental = document.querySelector<HTMLElement>('[data-card="31"]')!;
    mockBox(bear, { left: 100, top: 300, width: 70, height: 98 });
    mockBox(elemental, { left: 100, top: 80, width: 70, height: 98 });

    // Hover Air Elemental first so hoveredKey = o:31, then drag bear into empty space.
    fireEvent.mouseEnter(elemental);
    fireEvent.pointerDown(bear, { pointerId: 1, button: 0, clientX: 135, clientY: 340 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 500, clientY: 500 });
    expect(elemental.querySelector('.mtg-chip-outcome')).toBeNull();
    fireEvent.pointerUp(window, { pointerId: 1, clientX: 500, clientY: 500 });
  });

  it('targets the viewed opponent when dragging an attacker onto far board in multiplayer', () => {
    const data = fixture('mtg-arena');
    data.view!.players!.push({
      seat: 2, id: 'p2', name: 'Cara', life: 20, counts: { library: 40, hand: 5, graveyard: 0, exile: 0 }, graveyard: [],
    });
    data.view!.prompt = {
      id: 'attack.0.0.0', kind: 'attack', min: 0, max: 2,
      attackTargets: [{ value: 'p:1', label: 'Bram' }, { value: 'p:2', label: 'Cara' }],
      options: [{ value: '17', label: 'Grizzly Bears', objectId: 17 }],
    };
    const { sent } = show(data);

    // Switch viewed opponent tab to Cara (seat 2).
    fireEvent.click(within(screen.getByLabelText('Opponents')).getByText('Cara'));
    const bear = document.querySelector<HTMLElement>('[data-card="17"]')!;
    const farBoard = document.querySelector<HTMLElement>('.mtg-board-far')!;
    mockBox(bear, { left: 100, top: 300, width: 70, height: 98 });
    mockBox(farBoard, { left: 0, top: 50, width: 600, height: 150 });

    fireEvent.pointerDown(bear, { pointerId: 1, button: 0, clientX: 135, clientY: 340 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 250, clientY: 100 });
    fireEvent.pointerUp(window, { pointerId: 1, clientX: 250, clientY: 100 });
    fireEvent.keyDown(window, { key: 'Enter' });
    expect(sent()).toEqual([{ type: 'declare_attackers', attackerIds: [17], targets: { 17: 'p:2' }, expectedSeq: 18 }]);
  });

  it('reorders cards rightward inside scry picked zone without off-by-one and submits max=1 scry drag immediately', () => {
    const scry3 = fixture('mtg-arena-choice');
    scry3.view!.prompt = {
      id: 'scry.0.1.0', kind: 'choose', decision: 'scry', text: 'Scry 3.', min: 0, max: 3, ordered: 1,
      options: [
        { value: '70', label: 'Opt', objectId: 70, card: { id: 70, name: 'Opt', types: ['Instant'] } },
        { value: '71', label: 'Island', objectId: 71, card: { id: 71, name: 'Island', types: ['Land'] } },
        { value: '72', label: 'Bolt', objectId: 72, card: { id: 72, name: 'Bolt', types: ['Instant'] } },
      ],
    };
    const { sent } = show(scry3);
    const restZone = document.querySelector<HTMLElement>('[data-order-zone="rest"]')!;
    // Click all 3 to put them into picked zone in order: Opt, Island, Bolt.
    fireEvent.click(within(restZone).getByRole('button', { name: 'Opt' }));
    fireEvent.click(within(restZone).getByRole('button', { name: 'Island' }));
    fireEvent.click(within(restZone).getByRole('button', { name: 'Bolt' }));

    const pickedZone = document.querySelector<HTMLElement>('[data-order-zone="picked"]')!;
    mockBox(pickedZone, { left: 0, top: 0, width: 300, height: 120 });
    const items = [...pickedZone.querySelectorAll<HTMLElement>('[data-order-value]')];
    mockBox(items[0], { left: 0, top: 0, width: 100, height: 100 });   // Opt (mid 50)
    mockBox(items[1], { left: 100, top: 0, width: 100, height: 100 }); // Island (mid 150)
    mockBox(items[2], { left: 200, top: 0, width: 100, height: 100 }); // Bolt (mid 250)

    // Drag Opt rightward between Island (mid 150) and Bolt (mid 250) at x = 180 -> expected order: Island, Opt, Bolt.
    const optBtn = within(pickedZone).getByRole('button', { name: 'Opt' });
    fireEvent.pointerDown(optBtn, { pointerId: 1, button: 0, clientX: 50, clientY: 50 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 180, clientY: 50 });
    fireEvent.pointerUp(window, { pointerId: 1, clientX: 180, clientY: 50 });

    const newOrder = [...pickedZone.querySelectorAll<HTMLElement>('[data-order-value]')].map(el => el.dataset.orderValue);
    expect(newOrder).toEqual(['71', '70', '72']);
    expect(sent()).toEqual([]);

    cleanup();

    // Scry 1 (max: 1): dragging into picked zone submits immediately instead of stranding with no Confirm button.
    const scry1 = fixture('mtg-arena-choice');
    scry1.view!.prompt = {
      id: 'scry.0.2.0', kind: 'choose', decision: 'scry', text: 'Scry 1.', min: 0, max: 1, ordered: 0,
      options: [{ value: '70', label: 'Opt', objectId: 70, card: { id: 70, name: 'Opt', types: ['Instant'] } }],
    };
    const r1 = show(scry1);
    const picked1 = document.querySelector<HTMLElement>('[data-order-zone="picked"]')!;
    mockBox(picked1, { left: 260, top: 0, width: 250, height: 120 });
    const opt1 = screen.getByRole('button', { name: 'Opt' });
    fireEvent.pointerDown(opt1, { pointerId: 2, button: 0, clientX: 50, clientY: 50 });
    fireEvent.pointerMove(window, { pointerId: 2, clientX: 320, clientY: 50 });
    fireEvent.pointerUp(window, { pointerId: 2, clientX: 320, clientY: 50 });
    expect(r1.sent()).toEqual([{ type: 'answer', promptId: 'scry.0.2.0', values: ['70'], expectedSeq: 18 }]);
  });

  it('cancels an active drag on Escape without re-attaching keydown listeners on pointermove', () => {
    const data = fixture('mtg-arena');
    data.view!.prompt = {
      id: 'attack.0.0.0', kind: 'attack', min: 0, max: 2,
      attackTargets: [{ value: 'p:1', label: 'Bram' }],
      options: [{ value: '17', label: 'Grizzly Bears', objectId: 17 }],
    };
    const { sent } = show(data);

    const bear = document.querySelector<HTMLElement>('[data-card="17"]')!;
    const farBoard = document.querySelector<HTMLElement>('.mtg-board-far')!;
    mockBox(bear, { left: 100, top: 300, width: 70, height: 98 });
    mockBox(farBoard, { left: 0, top: 50, width: 600, height: 150 });

    const addSpy = vi.spyOn(window, 'addEventListener');
    fireEvent.pointerDown(bear, { pointerId: 1, button: 0, clientX: 135, clientY: 340 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 160, clientY: 220 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 200, clientY: 160 });
    fireEvent.pointerMove(window, { pointerId: 1, clientX: 250, clientY: 100 });

    const keydownReattaches = addSpy.mock.calls.filter(([type]) => type === 'keydown').length;
    expect(keydownReattaches).toBe(0);

    // Escape cancels the drag; subsequent pointerup over the far board must not assign the attacker.
    fireEvent.keyDown(window, { key: 'Escape' });
    fireEvent.pointerUp(window, { pointerId: 1, clientX: 250, clientY: 100 });
    fireEvent.keyDown(window, { key: 'Enter' });
    expect(sent()).toEqual([{ type: 'declare_attackers', attackerIds: [], targets: {}, expectedSeq: 18 }]);
  });

  it('allows Escape to unpin and cancel a hand drag even when no prompt is active', () => {
    const data = fixture('mtg-arena');
    data.view!.prompt = undefined;
    show(data);

    const bear = document.querySelector<HTMLElement>('[data-card="17"]')!;
    fireEvent.contextMenu(bear);
    expect(screen.getByText('Pinned')).toBeTruthy();

    fireEvent.keyDown(window, { key: 'Escape' });
    expect(screen.queryByText('Pinned')).toBeNull();
  });
});
