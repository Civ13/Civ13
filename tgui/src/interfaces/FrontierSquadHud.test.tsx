import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen } from '@testing-library/react';
import { render } from '../testing';

vi.mock('tgui-core/components', () => ({
  Button: ({ children, onClick, disabled }: any) => <button type="button" disabled={disabled} onClick={onClick}>{children}</button>,
  NoticeBox: ({ children }: any) => <aside>{children}</aside>,
  ProgressBar: ({ value, maxValue }: any) => <div data-testid="hp-bar">{value}/{maxValue}</div>,
  Section: ({ children, title, buttons }: any) => <section><h2>{title}</h2>{buttons}{children}</section>,
}));

import { FrontierSquadHud } from './FrontierSquadHud';
import type { ScreenProps } from '../types';

afterEach(cleanup);

const makeUi = (overrides: Record<string, any> = {}): ScreenProps => ({
  template: 'frontier_squad_hud.tmpl',
  data: {
    current_order: 'form_up',
    titan_meter: 100,
    members: [
      { callsign: 'Vanguard', role: 'leader', rank: 'Lead', hp: 100, max_hp: 100, cover: 'Full', overwatch: true, suppressed: false, downed: false, order: 'form_up' },
      { callsign: 'Anvil', role: 'breacher', rank: 'Corporal', hp: 85, max_hp: 130, cover: 'Half', overwatch: false, suppressed: true, downed: false, order: 'hold_overwatch' },
    ],
    mission: {
      contract_id: 'sabotage',
      title: 'Sabotage Power Conduits',
      description: 'Destroy 2 IMC power conduits.',
      primary_done: 1,
      primary_target: 2,
      primary_complete: false,
      evac_unlocked: false,
      secondary: [{ label: 'Hack a Spectre with Data Knife', done: true }],
    },
    ...overrides,
  },
  interactive: true,
  act: vi.fn(),
});

describe('FrontierSquadHud', () => {
  it('renders squad members, statuses, and mission objectives', () => {
    const ui = makeUi();
    render(<FrontierSquadHud {...ui} />);
    expect(screen.getByText('Vanguard')).toBeTruthy();
    expect(screen.getByText('Anvil')).toBeTruthy();
    expect(screen.getByText('OVERWATCH')).toBeTruthy();
    expect(screen.getByText('SUPPRESSED')).toBeTruthy();
    expect(screen.getByText('Mission: Sabotage Power Conduits')).toBeTruthy();
  });

  it('dispatches Republic Commando tactical orders and Titanfall call-in', () => {
    const ui = makeUi();
    render(<FrontierSquadHud {...ui} />);
    fireEvent.click(screen.getByText('Hold / Overwatch'));
    expect(ui.act).toHaveBeenCalledWith('order_hold_overwatch', { value: 1 });
    fireEvent.click(screen.getByText('Search & Destroy'));
    expect(ui.act).toHaveBeenCalledWith('order_search_destroy', { value: 1 });
    fireEvent.click(screen.getByText('Revive'));
    expect(ui.act).toHaveBeenCalledWith('order_revive', { value: 1 });
    fireEvent.click(screen.getByText('Call Titanfall (100%)'));
    expect(ui.act).toHaveBeenCalledWith('call_titanfall', { value: 1 });
  });
});
