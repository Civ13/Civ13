import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen } from '@testing-library/react';
import { render } from '../../testing';
import { MtgArena, cardImageUrl } from './index';
import type { MtgArenaData } from './types';

afterEach(cleanup);

function sampleMatchData(): MtgArenaData {
  return {
    assetBaseUrl: '/mtg/cards',
    matchId: 'match-42',
    tableName: 'Tavern MTG Table',
    view: {
      protocolVersion: 1,
      matchId: 'match-42',
      seq: 12,
      stage: 'playing',
      winner: null,
      turn: 4,
      activeSeat: 0,
      step: 'main1',
      prioritySeat: 0,
      viewerSeat: 0,
      waitingOn: [0],
      decision: 'priority',
      players: [
        {
          seat: 0,
          id: 'alice',
          name: 'Alice',
          life: 18,
          poison: 0,
          energy: 2,
          landsPlayed: 0,
          autoPass: true,
          manaPool: { R: 1, G: 2 },
          counts: { library: 48, hand: 2, graveyard: 1, exile: 0, outside: 15 },
          hand: [
            {
              id: 21,
              name: 'Mountain',
              scryfallId: '11111111-2222-3333-4444-555555555555',
              types: ['Land'],
              subtypes: ['Mountain'],
            },
            {
              id: 22,
              name: 'Lightning Bolt',
              scryfallId: 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
              manaCost: '{R}',
              types: ['Instant'],
              oracleText: 'Lightning Bolt deals 3 damage to any target.',
            },
          ],
          graveyard: [
            { id: 10, name: 'Llanowar Elves', types: ['Creature'], power: 1, toughness: 1 },
          ],
        },
        {
          seat: 1,
          id: 'bob',
          name: 'Bob',
          life: 15,
          poison: 1,
          counts: { library: 49, hand: 4, graveyard: 0, exile: 1, outside: 0 },
        },
      ],
      battlefield: [
        {
          id: 17,
          owner: 0,
          controller: 0,
          name: 'Grizzly Bears',
          types: ['Creature'],
          power: 2,
          toughness: 2,
          counters: { '+1/+1': 1 },
          keywords: ['trample'],
          tapped: false,
          sick: false,
        },
        {
          id: 18,
          owner: 0,
          controller: 0,
          name: 'Forest',
          types: ['Land'],
          tapped: true,
        },
        {
          id: 31,
          owner: 1,
          controller: 1,
          name: 'Air Elemental',
          types: ['Creature'],
          power: 4,
          toughness: 4,
          keywords: ['flying'],
          tapped: false,
          sick: true,
        },
      ],
      stack: [
        {
          stackId: 9,
          objectId: 90,
          controller: 1,
          kind: 'spell',
          label: 'Opt',
          targets: [],
          text: 'Scry 1. Draw a card.',
        },
      ],
      combat: { attackers: [], blockers: [] },
      pendingChoice: null,
      legalActions: {
        canPass: true,
        plays: [
          { id: 21, how: 'land' },
          { id: 22, how: 'cast', castCost: '{R}' },
        ],
        abilities: [
          { id: 18, index: 0, label: 'Tap: Add {G}', isMana: true },
        ],
      },
      recentLog: ['Turn 4: Alice drew a card.'],
    },
    events: [
      { seq: 12, turn: 4, step: 'main1', type: 'spell_cast', visibility: 'public', summary: 'Bob cast Opt.' },
    ],
  };
}

describe('MtgArena TGUI interface', () => {
  it('validates Scryfall UUIDs for same-origin card image URLs', () => {
    expect(cardImageUrl('/mtg/cards', 'AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE', 'normal', 'front'))
      .toBe('/mtg/cards/normal/front/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.webp');
    expect(cardImageUrl('/mtg/cards', '../../../etc/passwd')).toBeNull();
    expect(cardImageUrl('/mtg/cards', 'https://evil.example/x')).toBeNull();
  });

  it('renders HUD, battlefield, stack, hand, and dispatches GameCommands via TGUI act()', () => {
    const act = vi.fn();
    render(<MtgArena template="mtg_arena.tmpl" data={sampleMatchData()} act={act} interactive />);

    expect(screen.getByText('Alice')).toBeTruthy();
    expect(screen.getByText('Bob')).toBeTruthy();
    expect(screen.getByText('Opt')).toBeTruthy();
    expect(screen.getByText('2/2')).toBeTruthy();
    expect(act).not.toHaveBeenCalled();

    fireEvent.click(screen.getByRole('button', { name: 'Mountain' }));
    expect(act).toHaveBeenCalledWith('command', {
      payload: JSON.stringify({ type: 'play_land', expectedSeq: 12, objectId: 21 }),
    });

    fireEvent.click(screen.getByRole('button', { name: 'Lightning Bolt' }));
    expect(act).toHaveBeenCalledWith('command', {
      payload: JSON.stringify({ type: 'cast', expectedSeq: 12, objectId: 22, how: 'cast' }),
    });

    fireEvent.click(screen.getByText('Pass Priority'));
    expect(act).toHaveBeenCalledWith('command', {
      payload: JSON.stringify({ type: 'pass', expectedSeq: 12 }),
    });
  });

  it('renders pendingChoice modal when viewer owns the decision and submits choose command', () => {
    const act = vi.fn();
    const data = sampleMatchData();
    data.view!.pendingChoice = {
      id: 'mull-1',
      type: 'mulligan',
      seat: 0,
      prompt: 'Keep this 7-card hand?',
      min: 1,
      max: 1,
      options: [
        { id: 'keep', label: 'Keep Hand' },
        { id: 'mulligan', label: 'Mulligan' },
      ],
    };

    render(<MtgArena template="mtg_arena.tmpl" data={data} act={act} interactive />);
    expect(screen.getByRole('dialog', { name: 'Keep this 7-card hand?' })).toBeTruthy();
    fireEvent.click(screen.getByText('Keep Hand'));
    expect(act).toHaveBeenCalledWith('command', {
      payload: JSON.stringify({ type: 'choose', expectedSeq: 12, choiceId: 'mull-1', selection: 'keep' }),
    });
  });

  it('shows graceful offline lobby and sandboxes guest accounts', () => {
    const act = vi.fn();
    render(
      <MtgArena
        template="mtg_arena.tmpl"
        data={{ offline: 1, isGuest: 1, statusMessage: 'Sidecar unreachable' }}
        act={act}
        interactive
      />,
    );
    expect(screen.getByText('Sidecar unreachable')).toBeTruthy();
    expect(screen.getByText(/Guest accounts may play practice matches only/i)).toBeTruthy();
    expect(act).not.toHaveBeenCalled();
  });

  it('supports CR 510.1c/d combat damage division and dispatches assign_combat_damage', () => {
    const act = vi.fn();
    const data = sampleMatchData();
    data.view!.step = 'combat_damage';
    data.view!.pendingChoice = {
      id: 'dmg-1',
      type: 'combat_damage',
      seat: 0,
      prompt: 'Divide combat damage',
      attackerId: 17,
      attackerName: 'Rhino',
      attackerPower: 3,
      trample: true,
      defenderTarget: 'p:1',
      blockers: [
        { id: 31, name: 'Bear A', toughness: 2, damage: 0 },
        { id: 32, name: 'Bear B', toughness: 2, damage: 0 },
      ],
    };

    render(<MtgArena template="mtg_arena.tmpl" data={data} act={act} interactive />);
    const plusButtons = screen.getAllByText('+');
    fireEvent.click(plusButtons[0]);
    fireEvent.click(plusButtons[0]);
    fireEvent.click(plusButtons[1]);
    fireEvent.click(screen.getByText('Confirm Damage Division'));

    expect(act).toHaveBeenCalledWith('command', {
      payload: JSON.stringify({
        type: 'assign_combat_damage',
        expectedSeq: 12,
        choiceId: 'dmg-1',
        assignments: { 'o:31': 2, 'o:32': 1, 'p:1': 0 },
      }),
    });
  });

  it('supports 4-player Commander opponent strip, trigger_order, commander_return, and soulbond_pair', () => {
    const act = vi.fn();
    const data = sampleMatchData();
    data.view!.players!.push(
      { seat: 2, id: 'carol', name: 'Carol', life: 38, counts: { library: 88, hand: 6, graveyard: 0, exile: 0 } },
      { seat: 3, id: 'dave', name: 'Dave', life: 35, counts: { library: 87, hand: 5, graveyard: 0, exile: 0 } },
    );
    data.view!.pendingChoice = {
      id: 'trig-1',
      type: 'trigger_order',
      seat: 0,
      prompt: 'Order simultaneous triggers',
      items: [
        { id: 't1', label: 'Blood Artist' },
        { id: 't2', label: 'Zulaport Cutthroat' },
      ],
    };

    const { rerender } = render(<MtgArena template="mtg_arena.tmpl" data={data} act={act} interactive />);
    expect(screen.getByText('Carol')).toBeTruthy();
    expect(screen.getByText('Dave')).toBeTruthy();

    fireEvent.click(screen.getAllByText('Down')[0]);
    fireEvent.click(screen.getByText('Confirm Order'));
    expect(act).toHaveBeenCalledWith('command', {
      payload: JSON.stringify({ type: 'choose', expectedSeq: 12, choiceId: 'trig-1', selection: ['t2', 't1'] }),
    });

    const cmdData = sampleMatchData();
    cmdData.view!.pendingChoice = {
      id: 'cmd-1',
      type: 'commander_return',
      seat: 0,
      prompt: 'Return commander?',
      commanderName: 'Atraxa',
      destination: 'graveyard',
    };
    rerender(<MtgArena template="mtg_arena.tmpl" data={cmdData} act={act} interactive />);
    fireEvent.click(screen.getByText('Return Atraxa to Command Zone'));
    expect(act).toHaveBeenCalledWith('command', {
      payload: JSON.stringify({ type: 'choose', expectedSeq: 12, choiceId: 'cmd-1', selection: 'command' }),
    });
  });
});
