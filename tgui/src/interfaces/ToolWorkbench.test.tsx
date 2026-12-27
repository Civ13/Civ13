import { describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { ToolWorkbench } from './ToolWorkbench';

describe('ToolWorkbench', () => {
  it('renders bench tray and recipes and triggers retrieve/assemble actions', () => {
    const act = vi.fn();
    render(
      <ToolWorkbench
        template="tool_workbench.tmpl"
        interactive={true}
        act={act}
        data={{
          name: 'Toolmaker Bench',
          domain: 'toolmaker',
          selected: 'pickaxe',
          tray: [{ ref: 't1', name: 'Iron pickaxe head' }],
          recipes: [{ id: 'pickaxe', name: 'Pickaxe', requirements: '1 head, 1 handle' }],
        }}
      />,
    );
    expect(screen.getByText('On Bench Tray')).toBeTruthy();
    expect(screen.getByText('Iron pickaxe head')).toBeTruthy();
    fireEvent.click(screen.getByText('Retrieve'));
    expect(act).toHaveBeenCalledWith('retrieve_item', { ref: 't1' });
    fireEvent.click(screen.getByText('Assemble'));
    expect(act).toHaveBeenCalledWith('assemble', { id: 'pickaxe' });
  });
});
