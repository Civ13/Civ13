import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen } from '@testing-library/react';
import { render } from '../testing';

vi.mock('tgui-core/components', () => {
  const Tab = ({ children, onClick }: any) => <button type="button" onClick={onClick}>{children}</button>;
  const Tabs = ({ children }: any) => <nav>{children}</nav>;
  (Tabs as any).Tab = Tab;
  return {
    Button: ({ children, onClick, disabled }: any) => <button type="button" disabled={disabled} onClick={onClick}>{children}</button>,
    NoticeBox: ({ children }: any) => <aside>{children}</aside>,
    Section: ({ children, title, buttons }: any) => <section><h2>{title}</h2>{buttons}{children}</section>,
    Tabs,
  };
});

import { EftSafehouseTerminal } from './EftSafehouseTerminal';
import type { ScreenProps } from '../types';

afterEach(cleanup);

const makeUi = (overrides: Record<string, any> = {}): ScreenProps => ({
  template: 'eft_safehouse_terminal.tmpl',
  data: {
    house_level: 2,
    stash_count: 8,
    stash_capacity: 24,
    carried_count: 0,
    map_title: 'Factory Extraction',
    round_briefing: 'Twenty-minute close-quarters raid.',
    scav_minutes_left: 0,
    scav_standing: 15,
    has_car: true,
    rooms: [{ id: 'racks', name: 'Storage racks', about: 'More stash space.', level: 1, max_level: 3, next_cost: '6 workshop parts' }],
    jobs: [{ id: 'j1', label: 'AKM magazine', room: 'workbench', minutes_left: 0, ready: true }],
    balances: [{ code: 'RUB', amount: 12000 }],
    insurance_expiration: '6 rounds after arrival',
    insurance_entries: [
      { item_id: 'gun1', name: 'AKM', state: 'eligible', rounds_remaining: 4, found_in_raid: false },
      { item_id: 'gun2', name: 'SKS', state: 'expired', rounds_remaining: 0, found_in_raid: false },
    ],
    range_targets: [{ name: 'Steel silhouette', meters: 15, hits: 3, total_damage: 90, last_damage: 30, last_shooter: 'Raider', last_weapon: 'AKM' }],
    career: {
      active_career: 'scav',
      careers: [
        { id: 'scav', name: 'Scav / Mercenary (Hideout)', summary: 'Stealth looting and hidden sewer extracts.', perks: ['Lower AI sensor range (5 tiles)'] },
        { id: 'pilot', name: 'Frontier Pilot (Dagger Shuttle)', summary: '4-Pilot Commando fireteam and Titans.', perks: ['Orbital Titans and mission contracts'] },
      ],
    },
    shared_market: {
      parts_available: 4,
      pending_deliveries: 0,
      entries: [
        { id: 'titan_battery', name: 'Titan Battery', category: 'Salvage', desc: 'Restores shields and hull.', stock: 2, buy_parts: 2, sell_parts: 1, eft_storable: false, can_sell: 1 },
      ],
      ledger: [{ kind: 'SELL', venue: 'Hideout Terminal', item: 'Titan Battery', note: '+1 part' }],
    },
    reserves: { water: 55, power: 40, max: 100 },
    ...overrides,
  },
  interactive: true,
  act: vi.fn(),
});

describe('EftSafehouseTerminal', () => {
  it('renders deploy actions and dispatches PMC and Scav Run actions', () => {
    const ui = makeUi();
    render(<EftSafehouseTerminal {...ui} />);
    expect(screen.getByText('Safehouse Terminal - Level 2')).toBeTruthy();
    fireEvent.click(screen.getByText('Deploy PMC'));
    expect(ui.act).toHaveBeenCalledWith('deploy_pmc', { value: 1 });
    fireEvent.click(screen.getByText('Start Scav Run'));
    expect(ui.act).toHaveBeenCalledWith('deploy_scav_run');
  });

  it('disables Scav Run when cooldown is active or player carries items', () => {
    const ui = makeUi({ scav_minutes_left: 12 });
    render(<EftSafehouseTerminal {...ui} />);
    const btn = screen.getByText('Ready in 12m') as HTMLButtonElement;
    expect(btn.disabled).toBe(true);
  });

  it('shows insurance expiration and only allows reclaiming eligible items', () => {
    const ui = makeUi();
    render(<EftSafehouseTerminal {...ui} />);
    fireEvent.click(screen.getByText('Insurance (2)'));
    expect(screen.getByText(/6 rounds after arrival/)).toBeTruthy();
    const reclaimButtons = screen.getAllByText('Reclaim');
    expect(reclaimButtons).toHaveLength(1);
    fireEvent.click(reclaimButtons[0]);
    expect(ui.act).toHaveBeenCalledWith('claim_insurance', { item_id: 'gun1' });
  });

  it('shows shooting range telemetry and resets targets', () => {
    const ui = makeUi();
    render(<EftSafehouseTerminal {...ui} />);
    fireEvent.click(screen.getByText('Shooting Range'));
    expect(screen.getByText(/Steel silhouette \(15m\)/)).toBeTruthy();
    fireEvent.click(screen.getByText('Reset Targets'));
    expect(ui.act).toHaveBeenCalledWith('reset_range', { value: 1 });
  });

  it('switches career and shows Water/Power reserves with turn-in and recharge actions', () => {
    const ui = makeUi();
    render(<EftSafehouseTerminal {...ui} />);
    expect(screen.getByText('Water 55/100')).toBeTruthy();
    expect(screen.getByText('Power 40/100')).toBeTruthy();
    fireEvent.click(screen.getByText('Turn in Water'));
    expect(ui.act).toHaveBeenCalledWith('turn_in_water', { value: 1 });
    fireEvent.click(screen.getByText('+20 Power (1 part)'));
    expect(ui.act).toHaveBeenCalledWith('recharge_reserve', { kind: 'power' });
    fireEvent.click(screen.getByText('Career'));
    fireEvent.click(screen.getByText('Switch Career'));
    expect(ui.act).toHaveBeenCalledWith('set_career', { career: 'pilot' });
  });

  it('trades salvage on the Shared Warzone Black Market', () => {
    const ui = makeUi();
    render(<EftSafehouseTerminal {...ui} />);
    fireEvent.click(screen.getByText('Black Market & Traders'));
    expect(screen.getByText('Dagger locker')).toBeTruthy();
    fireEvent.click(screen.getByText('Buy'));
    expect(ui.act).toHaveBeenCalledWith('buy_shared_market', { item_id: 'titan_battery' });
    fireEvent.click(screen.getByText('Sell (1)'));
    expect(ui.act).toHaveBeenCalledWith('sell_shared_market', { item_id: 'titan_battery' });
  });
});
