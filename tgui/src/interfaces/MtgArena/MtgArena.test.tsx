import { act as settle, cleanup, fireEvent, screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { screens } from '../../fixtures.mjs';
import { render } from '../../testing';
import { ART_KEEP, ART_RETRY_DELAYS, CLASSIC_BACK, backImage, cardImageUrl } from './art';
import { mtgPocket } from './fixture.mts';
import { MtgArena } from './index';
import type { GameView, MtgArenaData, PocketView } from './types';

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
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
const SCRYFALL = 'https://cards.scryfall.io';
const NEW_YORK = '774519d7-8b63-46cd-98fc-7944b50d762c';
const ANNIVERSARY = '049a6229-ace9-4363-816a-60cb8773e95d';
/** A back as an element's style says it. */
const backOf = (id: string) => Object.assign(document.createElement('i').style, { backgroundImage: backImage(SCRYFALL, id) }).backgroundImage;
const press = (name: string | RegExp) => fireEvent.click(screen.getByRole('button', { name }));
const text = (label: string | RegExp) => fireEvent.click(screen.getByText(label));

describe('MtgArena', () => {
  it('shows a picture only for a real card id at a real address', () => {
    expect(cardImageUrl('/mtg/cards/', 'AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE', 'normal')).toBe('/mtg/cards/normal/front/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.webp');
    expect(cardImageUrl('/mtg/cards', '../../../etc/passwd')).toBeNull();
    expect(cardImageUrl('', 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee')).toBeNull();
    expect(cardImageUrl('https://cards.scryfall.io', 'AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE', 'small', 'back')).toBe('https://cards.scryfall.io/small/back/a/a/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.jpg');
  });

  it('fetches a picture when its card comes into sight and lets go of it some time after', () => {
    vi.useFakeTimers();
    const looks: ((seen: boolean) => void)[] = [];
    vi.stubGlobal('IntersectionObserver', class {
      constructor(tell: (entries: { isIntersecting: boolean }[]) => void) {
        looks.push(seen => tell([{ isIntersecting: seen }]));
      }
      observe() {}
      disconnect() {}
    });
    const data = fixture('mtg-arena');
    data.assetBaseUrl = 'https://cards.scryfall.io';
    for (const card of data.view?.battlefield ?? []) card.scryfallId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
    for (const player of data.view?.players ?? []) for (const card of player.hand ?? []) card.scryfallId = null;
    const { update } = show(data);
    const pictures = () => document.querySelectorAll('.mtg-card-art').length;
    expect(looks.length).toBe(data.view?.battlefield?.length);
    expect(pictures()).toBe(0);
    settle(() => looks[0](true));
    expect(pictures()).toBe(1);
    // Its text stays until the picture is there.
    expect(document.querySelectorAll('.mtg-card-pictured').length).toBe(0);
    fireEvent.load(document.querySelector('.mtg-card-art') as Element);
    expect(document.querySelectorAll('.mtg-card-pictured').length).toBe(1);

    // Its other side has to arrive first, and doesn't make it stay longer.
    const turned = structuredClone(data);
    for (const card of turned.view?.battlefield ?? []) card.transformed = !card.transformed;
    settle(() => { looks[0](false); vi.advanceTimersByTime(ART_KEEP / 2); });
    settle(() => update(turned));
    expect(document.querySelectorAll('.mtg-card-pictured').length).toBe(0);
    settle(() => { vi.advanceTimersByTime(ART_KEEP / 2); });
    expect(pictures()).toBe(0);

    settle(() => looks[0](true));
    settle(() => { looks[0](false); vi.advanceTimersByTime(ART_KEEP - 1); });
    expect(pictures()).toBe(1);
    settle(() => { looks[0](true); vi.advanceTimersByTime(ART_KEEP); });
    expect(pictures()).toBe(1);
    settle(() => { looks[0](false); vi.advanceTimersByTime(ART_KEEP); });
    expect(pictures()).toBe(0);
    vi.useRealTimers();
  });

  it('retries a card image after a transient load error', () => {
    vi.useFakeTimers();
    const looks: ((seen: boolean) => void)[] = [];
    vi.stubGlobal('IntersectionObserver', class {
      constructor(tell: (entries: { isIntersecting: boolean }[]) => void) {
        looks.push(seen => tell([{ isIntersecting: seen }]));
      }
      observe() {}
      disconnect() {}
    });
    const data = fixture('mtg-arena');
    data.assetBaseUrl = '/mtg/cards';
    for (const card of data.view?.battlefield ?? []) card.scryfallId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
    for (const player of data.view?.players ?? []) for (const card of player.hand ?? []) card.scryfallId = null;
    show(data);
    settle(() => looks[0](true));
    const img = document.querySelector('.mtg-card-art') as Element;
    expect(img).toBeTruthy();
    settle(() => fireEvent.error(img));
    expect(document.querySelectorAll('.mtg-card-art').length).toBe(0);
    settle(() => vi.advanceTimersByTime(ART_RETRY_DELAYS[0]));
    const retried = document.querySelector('.mtg-card-art') as Element;
    expect(retried).toBeTruthy();
    settle(() => fireEvent.load(retried));
    expect(document.querySelectorAll('.mtg-card-pictured').length).toBe(1);
    vi.useRealTimers();
  });

  it('picks a card at the first click and plays it at the second, asks which way when there are several, and passes', () => {
    const { sent } = show(fixture('mtg-arena'));
    press('Mountain');
    expect(sent()).toEqual([]);
    expect(screen.getByRole('button', { name: 'Mountain', pressed: true })).toBeTruthy();
    text('Play Mountain');
    expect(sent()).toHaveLength(1);
    press('Mountain');
    expect(sent().at(-1)).toEqual({ type: 'play', cardId: 21, how: '', expectedSeq: 18 });
    expect(sent()).toHaveLength(2);

    press('Lightning Bolt');
    expect(sent()).toHaveLength(2);
    text('Play Lightning Bolt, kicked for {4}{R}');
    expect(sent().at(-1)).toEqual({ type: 'play', cardId: 22, how: 'kicked', expectedSeq: 18 });

    press('Craw Wurm'); // cannot be paid
    expect(sent()).toHaveLength(3);
    text('Never mind');
    text('Pass and let the stack resolve');
    expect(sent().at(-1)).toEqual({ type: 'pass', expectedSeq: 18 });
  });

  it('passes until something happens, and stops when asked to', () => {
    const data = fixture('mtg-arena');
    const { sent, update } = show(data);
    expect(screen.queryByText('Pass until something happens')).toBeNull(); // an older game server
    data.view!.legalActions!.canPassUntil = true;
    update(structuredClone(data));
    text('Pass until something happens');
    data.view!.prompt = { id: 'wait', kind: 'wait', text: '' };
    data.view!.players!.find(player => player.seat === data.view!.viewerSeat)!.passing = true;
    update(structuredClone(data));
    text('Stop passing');
    expect(sent().map(({ type }) => type)).toEqual(['pass_until', 'stop_passing']);
  });

  it('shows a card at the first touch and chooses it at the second', () => {
    const { sent } = show(fixture('mtg-arena-targets'));
    const touch = (name: string) => {
      const card = screen.getByRole('button', { name });
      fireEvent.pointerDown(card, { pointerType: 'touch' });
      fireEvent.click(card);
    };
    touch('Air Elemental');
    expect(sent()).toEqual([]);
    expect(document.querySelector('.mtg-reading')?.textContent).toContain('Air Elemental');
    touch('Air Elemental');
    text(/^Choose Air Elemental/);
    expect(sent().map(({ values }) => values)).toEqual([['o:31'], ['o:31']]);
  });

  it('offers abilities on the board and of cards that are nowhere to be clicked', () => {
    const { sent } = show(fixture('mtg-arena'));
    text('Return Llanowar Elves to your hand');
    expect(sent().at(-1)).toEqual({ type: 'use', objectId: 10, index: 1, expectedSeq: 18 });
    press('Prodigal Pyromancer');
    text('{T}: 1 damage to any target');
    expect(sent().at(-1)).toEqual({ type: 'use', objectId: 19, index: 0, expectedSeq: 18 });
  });

  it('answers the opening hand', () => {
    const { sent } = show(fixture('mtg-arena-choice'));
    text('Keep this hand');
    expect(sent()).toEqual([{ type: 'answer', promptId: 'mulligan.0.0.0', values: ['#keep'], expectedSeq: 18 }]);
  });

  it('chooses a target on the board, from the list or by player, and can call it off', () => {
    const { sent } = show(fixture('mtg-arena-targets'));
    press('Air Elemental');
    text('Choose Bram');
    text('Cancel');
    expect(sent()).toEqual([
      { type: 'answer', promptId: 'priority.0.0.ab', values: ['o:31'], expectedSeq: 18 },
      { type: 'answer', promptId: 'priority.0.0.ab', values: ['p:1'], expectedSeq: 18 },
      { type: 'cancel', expectedSeq: 18 },
    ]);
  });

  it('collects several picks in order, and forgets them with the next question', () => {
    const data = fixture('mtg-arena-choice');
    data.view!.prompt = {
      id: 'discard.0.1.0', kind: 'choose', text: 'Choose 2 cards to discard.', min: 2, max: 2, ordered: 1,
      options: [{ value: '21', label: 'Mountain', objectId: 21 }, { value: '22', label: 'Lightning Bolt', objectId: 22 }, { value: '23', label: 'Craw Wurm', objectId: 23 }],
    };
    const { sent, update } = show(data);
    press('Craw Wurm');
    text(/^Confirm/);
    expect(sent()).toEqual([]);
    press('Mountain');
    press('Lightning Bolt'); // one too many
    text(/^Confirm/);
    expect(sent()).toEqual([{ type: 'answer', promptId: 'discard.0.1.0', values: ['23', '21'], expectedSeq: 18 }]);

    const next = structuredClone(data);
    next.view!.seq = 19;
    next.view!.prompt!.id = 'discard.0.2.0';
    update(next);
    expect(screen.getByText(/^Confirm \(0 of 2\)/)).toBeTruthy();
  });

  it('shows cards that are not in sight, and lets a name be typed', () => {
    const data = fixture('mtg-arena-choice');
    data.view!.prompt = { id: 'pick.0.1.0', kind: 'choose', min: 1, max: 1, options: [{ value: '70', label: 'Swamp', objectId: 70, card: { id: 70, name: 'Swamp', types: ['Land'] } }], freeText: 'Type another card name' };
    const { sent } = show(data);
    press('Swamp');
    fireEvent.change(screen.getByRole('textbox'), { target: { value: ' Opt ' } });
    text('Choose this');
    expect(sent().map(command => command.values)).toEqual([['70'], ['Opt']]);
  });

  it('attacks players and planeswalkers', () => {
    const data = fixture('mtg-arena');
    data.view!.battlefield!.push({ id: 40, controller: 1, name: 'Garruk', types: ['Planeswalker'], loyalty: 3 });
    data.view!.prompt = {
      id: 'attack.0.0.0', kind: 'attack', min: 0, max: 2, attackTargets: [{ value: 'p:1', label: 'Bram' }, { value: 'o:40', label: 'Garruk Wildspeaker' }],
      options: [{ value: '17', label: 'Grizzly Bears', objectId: 17 }, { value: '19', label: 'Prodigal Pyromancer', objectId: 19 }],
    };
    const { sent } = show(data);
    press('Grizzly Bears');
    press('Garruk');
    press('Prodigal Pyromancer');
    text('Attack with 2');
    expect(sent()).toEqual([{ type: 'declare_attackers', attackerIds: [17, 19], targets: { 17: 'p:1', 19: 'o:40' }, expectedSeq: 18 }]);
  });

  it('blocks, asking for the attacker only when there is a choice', () => {
    const { sent } = show(fixture('mtg-arena-block'));
    press('Prodigal Pyromancer');
    press('Grizzly Bears');
    press('Air Elemental');
    text('Block with 2');
    expect(sent()).toEqual([{ type: 'declare_blockers', blocks: { 19: [33], 17: [31] }, expectedSeq: 18 }]);
  });

  it('starts from damage that destroys the blockers and sends only a full share', () => {
    const { sent } = show(fixture('mtg-arena-combat-damage'));
    fireEvent.click(screen.getByLabelText('Less damage to Bram'));
    text('1 damage left to give');
    expect(sent()).toEqual([]);
    fireEvent.click(screen.getByLabelText('More damage to Air Elemental'));
    text('Deal the damage');
    expect(sent()).toEqual([{ type: 'answer', promptId: 'combat_damage.0.4.0', values: { 'o:31': 3, 'p:1': 1 }, expectedSeq: 18 }]);
  });

  it('says who is waited for, and switches between opponents', () => {
    show(fixture('mtg-arena-commander-4p'));
    expect(screen.getByText('Waiting for Cleo.')).toBeTruthy();
    expect(within(screen.getByLabelText('Opponents')).getAllByRole('button')).toHaveLength(3);
  });

  it('gives a spectator nothing to press', () => {
    const data = fixture('mtg-arena');
    data.view!.viewerSeat = null;
    data.view!.prompt = null;
    delete data.view!.players![0].hand;
    show(data);
    expect(screen.getByText('You are watching')).toBeTruthy();
    expect(screen.queryByText('Give up')).toBeNull();
    expect(screen.queryByText(/^Pass/)).toBeNull();
  });

  it('turns skipping on and off, and gives up only after a second press', () => {
    const { sent } = show(fixture('mtg-arena'));
    text('Skip steps with nothing to do: on');
    text('Give up');
    text('Yes, give up');
    expect(sent()).toEqual([{ type: 'set_auto_pass', autoPass: false, expectedSeq: 18 }, { type: 'concede', expectedSeq: 18 }]);
  });

  it('lists the tables and opens, joins, watches or returns to one', () => {
    const { act } = show(fixture('mtg-arena-tables'));
    text('Join');
    text('Watch');
    text('Return to your table');
    text('Start a practice game');
    text('Open a table for two');
    expect(act.mock.calls).toEqual([
      ['join_match', { value: 'open1' }], ['spectate', { value: 'busy1' }], ['join_match', { value: 'mine1' }],
      ['create_match', { value: 'practice' }], ['create_match', { value: 'table' }],
    ]);
  });

  it('shows why there is no game, and an open table that waits', () => {
    const { act, update, sent } = show(fixture('mtg-arena-offline'));
    text('Start a practice game');
    expect(act).not.toHaveBeenCalled();
    expect(screen.getByText('The card game is not available on this server right now.')).toBeTruthy();
    update({ view: { matchId: 'w1', seq: 0, stage: 'waiting', viewerSeat: 0 } });
    text('Close the table');
    expect(sent()).toEqual([{ type: 'concede', expectedSeq: 0 }]);
  });

  it('keeps the newest state, whichever way it came', () => {
    const sockets: { onmessage?: (event: { data: string }) => void; onopen?: () => void; readyState: number; sent: string[]; url: string }[] = [];
    vi.stubGlobal('WebSocket', class {
      static OPEN = 1;
      readyState = 1;
      sent: string[] = [];
      constructor(public url: string) { sockets.push(this as never); }
      send(data: string) { this.sent.push(data); }
      close() { this.readyState = 3; }
    });
    const data = { ...fixture('mtg-arena'), wsUrl: 'wss://play.example/ws/v1/matches/demo1' };
    const { act, update } = show(data);
    expect(sockets[0].url).toBe(data.wsUrl);
    const say = (change: Partial<GameView>) => settle(() => {
      sockets[0].onmessage?.({ data: JSON.stringify({ type: 'update', view: { ...data.view, ...change } }) });
    });
    say({ seq: 20, turn: 7 });
    expect(screen.getByText('Turn 7')).toBeTruthy();
    update({ ...data, statusMessage: 'Something else' }); // the older game again
    expect(screen.getByText('Turn 7')).toBeTruthy();
    expect(screen.getByText('Something else')).toBeTruthy();
    say({ seq: 20, turn: 7 }); // the game went on, so that message is old
    expect(screen.queryByText('Something else')).toBeNull();
    press('Mountain');
    press('Mountain');
    expect(JSON.parse(sockets[0].sent[0])).toEqual({ type: 'command', command: { type: 'play', cardId: 21, how: '', expectedSeq: 20 } });
    expect(act).not.toHaveBeenCalled();
    settle(() => { sockets[0].onmessage?.({ data: JSON.stringify({ type: 'error', error: 'You cannot play that card now.' }) }); });
    expect(screen.getByText('You cannot play that card now.')).toBeTruthy();
  });
});

describe('MtgArena between games', () => {
  const asked = (act: ReturnType<typeof vi.fn>) => act.mock.calls.filter(([action]) => action === 'pocket').map(([, params]) => JSON.parse(params.payload));
  let nr = 1;
  const answer = (data: MtgArenaData, extra: Partial<PocketView>): MtgArenaData => ({ ...data, pocket: { ...data.pocket, ...extra, nr: ++nr } });
  const tab = (name: string) => text(new RegExp(`^\\d\\. ${name}`));

  it('shows a guest only the tables', () => {
    show({ ...fixture('mtg-arena-home'), isGuest: 1 });
    expect(screen.queryByText('First Steps')).toBeNull();
    expect(screen.getByText('Start a practice game')).toBeTruthy();
  });

  it('shows the plain list of tables while the game server says nothing of cards', () => {
    show({ ...fixture('mtg-arena-home'), pocket: null });
    expect(screen.getByText('Start a practice game')).toBeTruthy();
    expect(screen.getByText('Bram waits for another player')).toBeTruthy();
  });

  it('teaches a new player, who then picks one starter deck', () => {
    const { act } = show(fixture('mtg-arena-new-player'));
    expect(screen.getByText('How to win')).toBeTruthy();
    for (let page = 0; page < 5; page++) fireEvent.keyDown(document, { key: 'Enter' });
    expect(screen.getByText('Pick your first deck')).toBeTruthy();
    fireEvent.keyDown(document, { key: '2' }); // nothing else yet
    fireEvent.click(screen.getAllByText('Take this deck')[2]);
    expect(asked(act).at(-1)).toEqual({ do: 'starter', starter: 'raid' });
  });

  it('starts the next solo battle and keeps the ones after it closed', () => {
    const { act } = show(fixture('mtg-arena-home'));
    expect(screen.getAllByText('Fight again')).toHaveLength(2);
    expect(screen.getByText(/ Win every battle here to unlock the card back New York 1996 and the lands Quiet Country\.$/)).toBeTruthy();
    text('Fight');
    expect(act.mock.calls.at(-1)).toEqual(['create_match', { value: 'battle:graves' }]);
    const calls = act.mock.calls.length;
    fireEvent.click(screen.getAllByText('Win the one before')[0]);
    expect(act.mock.calls).toHaveLength(calls);
  });

  it('opens a pack card by card, once', () => {
    const data = fixture('mtg-arena-home');
    const { act, update } = show(data);
    fireEvent.keyDown(document, { key: '2' });
    press('Green');
    text('Open one');
    expect(asked(act).at(-1)).toEqual({ do: 'open_pack', with: 'won', set: 'FDN', color: 'G' });
    const opened = answer(data, { pack: mtgPocket.pack });
    update(opened);
    expect(screen.getAllByRole('button', { name: /Turn over card/ })).toHaveLength(4);
    fireEvent.keyDown(document, { key: ' ' });
    expect(screen.getAllByRole('button', { name: /Turn over card/ })).toHaveLength(3);
    fireEvent.keyDown(document, { key: 'Escape' });
    text('Done');
    // The same answer again, with other news, is not another pack.
    update({ ...opened, tables: [], pocket: { ...opened.pocket } });
    expect(screen.getByText('Open a pack')).toBeTruthy();
  });

  it('shows the backs a player chose on packs, and those of both players at the table', () => {
    const data = { ...fixture('mtg-arena-home'), assetBaseUrl: SCRYFALL };
    const { update } = show(data);
    update(answer(data, { pack: mtgPocket.pack }));
    expect(screen.getByRole('button', { name: 'Turn over card 1' }).style.backgroundImage).toBe(backOf(NEW_YORK).replace('small', 'normal'));
    cleanup();
    show({ ...fixture('mtg-arena'), assetBaseUrl: SCRYFALL });
    const shown = (spot: string) => [...document.querySelectorAll<HTMLElement>(`[data-spot="${spot}"] .mtg-backs > span`)].map(node => node.style.backgroundImage);
    expect(shown('library:0')).toEqual([backOf(NEW_YORK), backOf(NEW_YORK)]);
    expect(shown('library:1')).toEqual([backOf(ANNIVERSARY), backOf(ANNIVERSARY)]);
    expect(new Set(shown('hand:1'))).toEqual(new Set([backOf(ANNIVERSARY)]));
    expect(shown('hand:0')).toEqual([]); // the player sees those cards themselves
  });

  it('shows the printed back of real cards, and a plain card without pictures', () => {
    const berlin = '0645a083-9e19-43db-9e76-4a424d53895d';
    expect(backImage(SCRYFALL, berlin)).toBe(`url("https://backs.scryfall.io/small/0/6/${berlin}.jpg")`);
    expect(backImage('/mtg/cards/', berlin.toUpperCase(), 'normal')).toBe(`url("/mtg/cards/normal/cardback/${berlin}.webp")`);
    for (const back of [null, undefined, '', 'one of tomorrow', '../x")']) expect(backImage(SCRYFALL, back)).toBe(backImage(SCRYFALL, CLASSIC_BACK));
    for (const base of [null, undefined, '']) expect(backImage(base, berlin)).toBeUndefined();
  });

  it('unlocks, buys and chooses backs and lands', () => {
    const data = fixture('mtg-arena-home');
    const { act, update } = show(data);
    text('6. Backs and lands (2)');
    expect(asked(act).at(-1)).toEqual({ do: 'looks' });
    const looks = structuredClone(mtgPocket.looks);
    update(answer(data, { looks }));
    expect(screen.getByRole('button', { name: 'New York 1996, In use' }).textContent).toContain('New');
    fireEvent.click(screen.getByRole('button', { name: 'Planechase, 12 of 30' }));
    expect(screen.getByText('Collect 30 different white cards.')).toBeTruthy();
    expect(screen.queryByText('Use this back')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Berlin 2003, 400 points' }));
    const before = act.mock.calls.length;
    text('Buy for 400 points'); // 340 are not enough
    expect(act.mock.calls).toHaveLength(before);
    update(answer(data, { looks, home: { ...data.pocket?.home, points: 400 } }));
    text('Buy for 400 points');
    expect(asked(act).at(-1)).toEqual({ do: 'buy_look', look: 'back:berlin' });
    fireEvent.click(screen.getByRole('button', { name: 'Classic, Unlocked' }));
    text('Use this back');
    expect(asked(act).at(-1)).toEqual({ do: 'use_back', back: 'classic' });

    text('Lands (1 new)');
    expect(screen.getByRole('button', { name: 'Foundations, In use for 4 lands' })).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Quiet Country, In use for 1 land' }));
    press('Swamp');
    text('Only for Swamp');
    expect(asked(act).at(-1)).toEqual({ do: 'use_lands', lands: 'country', land: 'Swamp' });
    text('Use for all lands');
    expect(asked(act).at(-1)).toEqual({ do: 'use_lands', lands: 'country' });
    // What was new stays marked, also when the next answer no longer calls it that.
    for (const look of looks.looks ?? []) look.isNew = false;
    looks.lands = Object.fromEntries(Object.keys(looks.lands ?? {}).map(name => [name, 'country']));
    update(answer(data, { looks }));
    expect(screen.getByRole('button', { name: 'Quiet Country, In use' }).textContent).toContain('New');
  });

  it('says what was unlocked, and shows no backs when the game server has none', () => {
    const data = fixture('mtg-arena-home');
    const { update } = show(data);
    update(answer(data, { unlocked: [{ kind: 'back', id: 'newyork', name: 'New York 1996' }, { kind: 'lands', id: 'country', name: 'Quiet Country' }] }));
    expect(screen.getByText('You unlocked the card back New York 1996 and the lands Quiet Country. Choose what you play with under Backs and lands.')).toBeTruthy();
    cleanup();
    show(fixture('mtg-arena-won'));
    expect(screen.getByText(/^You unlocked the lands Where the Owls Fly\./)).toBeTruthy();
    cleanup();
    const older = fixture('mtg-arena-home');
    delete older.pocket?.home?.newLooks;
    show(older);
    expect(screen.queryByText(/Backs and lands/)).toBeNull();
  });

  it('looks through the cards, and sells one with the page as it is afterwards', () => {
    vi.useFakeTimers();
    const data = fixture('mtg-arena-home');
    const { act, update } = show(data);
    tab('Cards');
    expect(asked(act).at(-1)).toMatchObject({ do: 'cards', page: 0, size: 40, all: false });
    fireEvent.change(screen.getByLabelText('Name of a card'), { target: { value: '3' } });
    settle(() => { vi.advanceTimersByTime(400); });
    expect(asked(act).at(-1)).toMatchObject({ name: '3' });
    const cards = structuredClone(mtgPocket.cards);
    Object.assign(cards.cards?.[0] ?? {}, { count: 3, used: 1 });
    update(answer(data, { cards }));
    press(cards.cards?.[0].name ?? '');
    text(/^Sell one for/);
    expect(asked(act).at(-1)).toMatchObject({ do: 'sell', card: cards.cards?.[0].key, show: { do: 'cards', name: '3' } });
    vi.useRealTimers();
  });

  it('changes a deck within what is owned, fills it with lands and saves it', () => {
    const data = fixture('mtg-arena-home');
    const { act, update } = show(data);
    tab('Decks');
    text('Change');
    expect(asked(act).at(-1)).toEqual({ do: 'deck', deck: mtgPocket.home.decks?.[0].id });
    update(answer(data, { deck: mtgPocket.deck, cards: mtgPocket.cards }));
    const hawk = mtgPocket.deck.cards?.find(card => card.name === "Healer's Hawk");
    fireEvent.click(screen.getByLabelText("One Healer's Hawk less"));
    expect(screen.getByText(/^39 cards, 1 to go/)).toBeTruthy();
    text('Fill up with lands');
    text('Save the deck');
    const saved = asked(act).at(-1);
    expect(saved.do).toBe('save_deck');
    expect(saved.cards[hawk?.key ?? '']).toBe((hawk?.copies ?? 0) - 1);
    expect(Object.values(saved.cards as Record<string, number>).reduce((sum, count) => sum + count, 0)).toBe(40);
    expect(Object.keys(saved.cards).filter(key => key.startsWith('basic:')).sort()).toEqual(['basic:Island', 'basic:Plains']);
    // A refusal leaves the deck as it was made.
    update({ ...data, statusMessage: 'You own 1 of that.' });
    expect(screen.getByText('Save the deck')).toBeTruthy();
    update(answer(data, { deck: mtgPocket.deck }));
    expect(screen.getByText('Clear Skies is saved.')).toBeTruthy();
  });

  it('builds a deck from the words of a player and opens it', () => {
    vi.useFakeTimers();
    const data = fixture('mtg-arena-home');
    const { act, update } = show(data);
    tab('Decks');
    fireEvent.change(screen.getByLabelText('What kind of deck do you want?'), { target: { value: 'lots of flyers' } });
    press('White');
    text('Build one for me');
    expect(asked(act).at(-1)).toEqual({ do: 'deck_help', words: 'lots of flyers, in white', cards: {} });
    update(answer(data, { help: { id: 'a1', waiting: 2 } }));
    expect(screen.getByText(/^Thinking about your cards/)).toBeTruthy();
    settle(() => { vi.advanceTimersByTime(2000); });
    expect(asked(act).at(-1)).toEqual({ do: 'deck_help', id: 'a1' });
    update(answer(data, { help: { id: 'a1', waiting: 2 } }));
    settle(() => { vi.advanceTimersByTime(2000); });
    expect(asked(act).filter(one => one.id === 'a1')).toHaveLength(2);
    update(answer(data, { help: { id: 'a1', task: 'build', lines: ['The strongest card in it is **Serra Angel**.'], changes: [], deck: { ...mtgPocket.deck, id: '', name: 'White flyers' } } }));
    expect(screen.getByDisplayValue('White flyers')).toBeTruthy();
    expect(within(screen.getByLabelText('Help with this deck')).getByText('Serra Angel').tagName).toBe('STRONG');
    expect(screen.queryByText('Use this deck')).toBeNull();
    text('Save the deck');
    expect(asked(act).at(-1)).toMatchObject({ do: 'save_deck', deck: '', name: 'White flyers' });
    vi.useRealTimers();
  });

  it('proposes changes to a deck, which the player can take back', () => {
    const data = fixture('mtg-arena-home');
    const { act, update } = show(data);
    tab('Decks');
    text('Change');
    update(answer(data, { deck: mtgPocket.deck, cards: mtgPocket.cards }));
    const field = screen.getByLabelText('Ask about this deck');
    fireEvent.change(field, { target: { value: 'fewer birds' } });
    fireEvent.keyDown(field, { key: 'Enter' });
    const sent = asked(act).at(-1);
    expect(sent).toMatchObject({ do: 'deck_help', words: 'fewer birds' });
    expect(Object.values(sent.cards as Record<string, number>).reduce((sum, count) => sum + count, 0)).toBe(40);
    const without = { ...mtgPocket.deck, id: '', name: '', cards: mtgPocket.deck.cards?.filter(card => card.name !== "Healer's Hawk") };
    update(answer(data, { help: { id: 'b2', task: 'improve', lines: ['I would change 2 cards.'], changes: [{ out: "Healer's Hawk", in: null, count: 2, why: 'it is weak' }], deck: without } }));
    expect(screen.getByLabelText("One Healer's Hawk less")).toBeTruthy();
    text('Make these changes');
    expect(screen.queryByLabelText("One Healer's Hawk less")).toBeNull();
    expect(screen.getByDisplayValue('Clear Skies')).toBeTruthy();
    text('Go back to my deck');
    expect(screen.getByLabelText("One Healer's Hawk less")).toBeTruthy();
    // A refusal ends the wait.
    fireEvent.keyDown(field, { key: 'Enter' });
    expect(screen.getByText(/^Thinking about your cards/)).toBeTruthy();
    update({ ...data, statusMessage: 'That was a while ago. Ask again.' });
    expect(screen.queryByText(/^Thinking about your cards/)).toBeNull();
  });

  it('has no field for words at a game server without deck help', () => {
    const data = fixture('mtg-arena-home');
    if (data.pocket?.home) data.pocket.home.deckHelp = undefined;
    const { act } = show(data);
    tab('Decks');
    expect(screen.queryByLabelText('What kind of deck do you want?')).toBeNull();
    text('Build one for me');
    expect(asked(act).at(-1)).toEqual({ do: 'auto_deck', colors: [] });
  });

  it('says what a won battle brought', () => {
    const { act } = show(fixture('mtg-arena-won'));
    expect(screen.getByText('You beat The Restless Graves for the first time and get 100 points and 1 pack.')).toBeTruthy();
    expect(screen.getByText('Win a game')).toBeTruthy();
    text('Play it again');
    expect(act.mock.calls.at(-1)).toEqual(['create_match', { value: 'battle:graves' }]);
  });
});
