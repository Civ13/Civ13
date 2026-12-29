import { describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { EftPostRaid } from './EftPostRaid';

describe('EftPostRaid', () => {
  it('renders raid summary, Therapist heal, and Scav-to-Stash transfer controls', () => {
    const act = vi.fn();
    render(<EftPostRaid
      template="eft_post_raid.tmpl"
      title="Post-Raid Report"
      interactive={true}
      act={act}
      data={{
        outcome: 'Survived',
        alive: true,
        was_scav: true,
        map_title: 'Factory Extraction',
        raid_level: 7,
        total_xp: 280,
        xp_lines: [{ label: 'Scavenger killed, 2', xp: 40 }],
        skills_learned: ['Rifles +0.5'],
        scav_standing: 12,
        health: 65,
        max_health: 100,
        heal_cost_rub: 1575,
        free_heal: false,
        scav_loot: [{ ref: '0x1', name: 'AK-74M', sell_rub: 8500, found_in_raid: true }],
      }}
    />);

    expect(screen.getByText('Survived')).toBeTruthy();
    expect(screen.getByText('+280 XP')).toBeTruthy();
    fireEvent.click(screen.getByText('Heal (1575 RUB)'));
    expect(act).toHaveBeenCalledWith('therapist_heal');

    fireEvent.click(screen.getByText('Move All to Stash'));
    expect(act).toHaveBeenCalledWith('scav_transfer');

    fireEvent.click(screen.getByText('Sell All to Fence'));
    expect(act).toHaveBeenCalledWith('scav_sell_fence');
  });
});
