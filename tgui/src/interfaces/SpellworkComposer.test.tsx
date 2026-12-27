import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen } from '@testing-library/react';
import { render } from '../testing';

vi.mock('tgui-core/components', () => ({
  Section: ({ children, title }: any) => <section><h2>{title}</h2>{children}</section>,
  NoticeBox: ({ children }: any) => <aside>{children}</aside>,
  Button: ({ children, onClick, disabled }: any) => <button type="button" disabled={disabled} onClick={onClick}>{children}</button>,
}));

import { SpellworkComposer } from './SpellworkComposer';

afterEach(cleanup);

describe('SpellworkComposer', () => {
  it('renders 4-lane DAG with shared GraphPortWire connectors and dispatches actions', () => {
    const act = vi.fn();
    render(
      <SpellworkComposer
        template="spellwork_composer.tmpl"
        interactive
        act={act}
        data={{
          title: 'Threshold Chime',
          trigger: 'door_opened',
          filters: ['has_talisman'],
          selector: 'local_object',
          effect: 'chime',
          era_mult: 1.15,
          estimated_cost: 5,
          stain_risk: 0,
          code: 'C13SPELL/1/{"v":1}',
        }}
      />
    );
    expect(screen.getByText(/DAG 4\/5 nodes/)).toBeTruthy();
    expect(screen.getByRole('img', { name: 'Trigger to Filter' })).toBeTruthy();
    expect(screen.getByRole('img', { name: 'Filter to Selector' })).toBeTruthy();
    expect(screen.getByRole('img', { name: 'Selector to Effect' })).toBeTruthy();
    expect(screen.getByText('C13SPELL/1/{"v":1}')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Bind to Repository' }));
    expect(act).toHaveBeenCalledWith('bind');
  });
});
