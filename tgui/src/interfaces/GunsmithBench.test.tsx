import { describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { GunsmithBench } from './GunsmithBench';

describe('GunsmithBench', () => {
  it('switches across all 4 tabs and dispatches actions', () => {
    const act = vi.fn();
    render(
      <GunsmithBench
        template="gunsmith_bench.tmpl"
        interactive={true}
        act={act}
        data={{
          name: 'Gunsmithing Bench',
          steel: 12,
          wood: 6,
          springs: 2,
          archetypes: [{ id: 'bolt_rifle', name: 'Bolt-Action Rifle' }],
          patterns: [{ id: 'kar98k', name: 'Kar98k', allowed: 1 }],
          blueprints: [{ ref: 'bp1', name: 'Field Carbine Blueprint' }],
          bench_items: [{ ref: 'g1', name: 'Worn Rifle' }],
        }}
      />,
    );
    expect(screen.getByText('Bolt-Action Rifle')).toBeTruthy();
    fireEvent.click(screen.getByRole('tab', { name: 'Patterns & Blueprints' }));
    expect(screen.getByText('Kar98k')).toBeTruthy();
    fireEvent.click(screen.getByRole('tab', { name: 'Assemble From Blueprint' }));
    expect(screen.getByText('Field Carbine Blueprint')).toBeTruthy();
    fireEvent.click(screen.getByRole('tab', { name: 'Service & Salvage' }));
    fireEvent.click(screen.getByText('Salvage'));
    expect(act).toHaveBeenCalledWith('salvage_item', { ref: 'g1' });
  });
});
