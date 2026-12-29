import { describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { TitanBayCustomizer } from './TitanBayCustomizer';

describe('TitanBayCustomizer', () => {
  it('allows selecting Titan chassis, drop kit, tacticals, and calling Titanfall at 100%', () => {
    const act = vi.fn();
    render(<TitanBayCustomizer
      template="titan_bay_customizer.tmpl"
      title="Titan Bay Customizer"
      interactive={true}
      act={act}
      data={{
        chassis: 'atlas',
        warpfall: false,
        titan_meter: 100,
        pilot_primary: 'r201',
        pilot_antititan: 'charge_rifle',
        pilot_ordnance: 'arc_grenade',
        pilot_tactical: 'grapple',
        has_active_titan: false,
        chassis_options: [
          { id: 'stryder', name: 'Stryder (Light)', hull: 350, shield: 150, dashes: 3, core: 'Sword Core' },
          { id: 'atlas', name: 'Atlas (Medium)', hull: 500, shield: 200, dashes: 2, core: 'Salvo Core' },
          { id: 'ogre', name: 'Ogre (Heavy)', hull: 700, shield: 250, dashes: 1, core: 'Flame Core' },
        ],
        tactical_options: ['grapple', 'stim', 'cloak', 'pulse_blade', 'phase_shift', 'a_wall', 'holo_pilot'],
        primary_options: ['r201', 'car_smg', 'kraber'],
        antititan_options: ['charge_rifle', 'archer', 'mgl', 'thunderbolt'],
        ordnance_options: ['arc_grenade', 'firestar', 'gravity_star'],
      }}
    />);

    fireEvent.click(screen.getAllByText('Select')[0]);
    expect(act).toHaveBeenCalledWith('set_chassis', { chassis: 'stryder' });

    fireEvent.click(screen.getByText('Warpfall (2s)'));
    expect(act).toHaveBeenCalledWith('set_drop_kit', { warpfall: true });

    fireEvent.click(screen.getByText('phase shift'));
    expect(act).toHaveBeenCalledWith('set_tactical', { tactical: 'phase_shift' });

    fireEvent.click(screen.getByText('Call Titanfall!'));
    expect(act).toHaveBeenCalledWith('call_titanfall');
  });
});
