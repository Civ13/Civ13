import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen } from '@testing-library/react';
import { render } from '../testing';

vi.mock('tgui-core/components', () => {
  const Tabs = ({ children }: any) => <div role="tablist">{children}</div>;
  Tabs.Tab = ({ children, selected, onClick }: any) => (
    <button type="button" role="tab" aria-selected={!!selected} onClick={onClick}>{children}</button>
  );
  return {
    Section: ({ children, title }: any) => <section><h2>{title}</h2>{children}</section>,
    NoticeBox: ({ children }: any) => <aside>{children}</aside>,
    Button: ({ children, onClick, disabled }: any) => <button type="button" disabled={disabled} onClick={onClick}>{children}</button>,
    Tabs,
  };
});

import { GodConsole } from './GodConsole';

afterEach(cleanup);

describe('GodConsole', () => {
  it('renders 7 tabs, header metrics, rows, and dispatches tab/tool actions', () => {
    const act = vi.fn();
    render(
      <GodConsole
        template="god_console.tmpl"
        interactive
        act={act}
        data={{
          god_name: 'Sol',
          mode: 'hybrid',
          reserve: 450,
          reserve_cap: 1200,
          might: 1.25,
          tab: 'today',
          rows: [{ label: 'Sanctuaries', value: 2 }],
          actions: [{ label: 'Speak', action: 'tool', id: 'Speak to the faithful' }],
        }}
      />
    );
    expect(screen.getAllByRole('tab')).toHaveLength(7);
    expect(screen.getByText(/Reserve: 450 \/ 1200/)).toBeTruthy();
    expect(screen.getByText(/Sanctuaries/)).toBeTruthy();
    fireEvent.click(screen.getByRole('tab', { name: 'Pantheon' }));
    expect(act).toHaveBeenCalledWith('tab', { id: 'gods' });
    fireEvent.click(screen.getByRole('button', { name: 'Speak' }));
    expect(act).toHaveBeenCalledWith('tool', { id: 'Speak to the faithful' });
  });
});
