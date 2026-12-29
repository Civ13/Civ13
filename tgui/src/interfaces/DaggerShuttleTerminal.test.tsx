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

import { DaggerShuttleTerminal } from './DaggerShuttleTerminal';
import type { ScreenProps } from '../types';

afterEach(cleanup);

const makeUi = (overrides: Record<string, any> = {}): ScreenProps => ({
  template: 'dagger_shuttle_terminal.tmpl',
  data: {
    active_tab: 'helm',
    shuttle_name: 'West Dagger Shuttle',
    captain: 'Pilot Alpha',
    state: 'docked',
    status_text: 'Docked beside the Hauler.',
    fuel: 6,
    fuel_max: 20,
    clearance: 'crew coaches',
    remaining_text: '55:00',
    has_jumpkit: true,
    tactical_mode: 'grapple',
    boost_charges: 2,
    market_items: [{ id: 'fuel_cell', name: 'Shuttle Fuel Cell (+2 fuel)', price: 1, desc: 'Refuels the Dagger helm.' }],
    range_targets: [{ name: 'Range target', meters: 20, hits: 4, total_damage: 120, last_damage: 30 }],
    mission: { contract_id: 'sabotage', title: 'Sabotage Power Conduits', primary_done: 0, primary_target: 2 },
    mission_contracts: [{ id: 'titan_hunt', name: 'Apex Titan Hunt', desc: 'Destroy the Apex Boss Auto-Titan.' }],
    squad_roster: [{ callsign: 'Anvil', role: 'breacher', rank: 'Rookie', xp: 0 }],
    ...overrides,
  },
  interactive: true,
  act: vi.fn(),
});

describe('DaggerShuttleTerminal', () => {
  it('renders helm controls and departs when docked', () => {
    const ui = makeUi();
    render(<DaggerShuttleTerminal {...ui} />);
    expect(screen.getByText('West Dagger Shuttle')).toBeTruthy();
    fireEvent.click(screen.getByText('Depart Now'));
    expect(ui.act).toHaveBeenCalledWith('depart_now', { value: 1 });
  });

  it('switches to armory and selects Pilot tactical rig', () => {
    const ui = makeUi();
    render(<DaggerShuttleTerminal {...ui} />);
    fireEvent.click(screen.getByText('Armory'));
    fireEvent.click(screen.getByText('Select Stim'));
    expect(ui.act).toHaveBeenCalledWith('set_tactical', { tactical: 'stim' });
  });

  it('requests Frontier Black Market items and resets Firing Range', () => {
    const ui = makeUi();
    render(<DaggerShuttleTerminal {...ui} />);
    fireEvent.click(screen.getByText('Black Market'));
    fireEvent.click(screen.getByText('Request'));
    expect(ui.act).toHaveBeenCalledWith('buy_market', { item_id: 'fuel_cell' });
    fireEvent.click(screen.getByText('Firing Range'));
    fireEvent.click(screen.getByText('Reset Targets'));
    expect(ui.act).toHaveBeenCalledWith('reset_range', { value: 1 });
  });

  it('selects mission contracts and deploys Commando squad', () => {
    const ui = makeUi();
    render(<DaggerShuttleTerminal {...ui} />);
    fireEvent.click(screen.getByText('Missions'));
    fireEvent.click(screen.getByText('Select'));
    expect(ui.act).toHaveBeenCalledWith('select_mission', { contract_id: 'titan_hunt' });
    fireEvent.click(screen.getByText('Squad'));
    expect(screen.getByText('Anvil')).toBeTruthy();
    fireEvent.click(screen.getByText('Deploy Squad'));
    expect(ui.act).toHaveBeenCalledWith('deploy_squad', { value: 1 });
  });
});
