// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { FishingData } from '../../data';
import { screens } from '../../fixtures.mts';
import type { ScreenProps } from '../../types';
import { Fishing } from '.';

afterEach(cleanup);
const sample = screens.find(fixture => fixture.name === 'fishing')!.data as FishingData;
const open = (data: FishingData = sample) => {
  const ui: ScreenProps<FishingData> = { template: 'fishing.tmpl', interactive: true, act: vi.fn(), data };
  render(<Fishing {...ui} />);
  return ui;
};

describe('the fishing window', () => {
  it('tells what the water holds, the bait left and the last catch', () => {
    open();
    for (const text of ['The water is alive with fish.', 'The salmon are running.', 'Bait for 3 more casts', 'You land a trout.']) {
      expect(screen.getByText(text)).toBeTruthy();
    }
  });

  it('lets the fisher sit and wait instead', () => {
    const ui = open();
    fireEvent.click(screen.getByText('Sit and wait'));
    expect(ui.act).toHaveBeenLastCalledWith('wait', { value: 1 });
  });

  it('has nothing to press where no fish are', () => {
    const ui = open({ ...sample, fish: [], bait: 0 });
    fireEvent.click(screen.getByText('Sit and wait'));
    expect(ui.act).not.toHaveBeenCalled();
    expect(screen.getByText('No fish are here now.')).toBeTruthy();
    expect(screen.getByText('No bait')).toBeTruthy();
  });
});
