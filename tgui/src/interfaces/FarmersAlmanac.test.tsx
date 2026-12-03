import { cleanup, fireEvent, render, screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { FarmersAlmanacData } from '../data';
import { FarmersAlmanac } from './FarmersAlmanac';

const temperate: FarmersAlmanacData = {
  region: 'Gaia', climate: 'Temperate', season_id: 'WINTER',
  seasons: [{ id: 'WINTER', label: 'Winter' }, { id: 'SUMMER', label: 'Summer' }, { id: 'Dry Season', label: 'Dry Season' }],
  crops: [
    { id: 'turnip', name: 'turnip seeds', outdoors: 'suitable', seasons: ['WINTER', 'SUMMER'], hardy: true,
      harvest: { kind: 'food', product: 'turnip', serving: 'turnip', points: 60 } },
    { id: 'wheat', name: 'wheat seeds', outdoors: 'suitable', seasons: ['SUMMER'],
      harvest: { kind: 'food', product: 'wheat', serving: 'wheat', points: 30 } },
    { id: 'rice', name: 'rice seeds', outdoors: 'unsuitable', seasons: ['WINTER', 'SUMMER'] },
    { id: 'flax', name: 'flax seeds', outdoors: 'suitable', seasons: ['Dry Season'],
      harvest: { kind: 'material', product: 'Flax', uses: ['Ret fibre for linen'] } },
  ],
};

function open(data: FarmersAlmanacData) {
  const act = vi.fn();
  render(<FarmersAlmanac data={data} act={act} template="farmers_almanac.tmpl" interactive={false} />);
  return act;
}
const season = () => screen.getByRole('combobox', { name: 'In season' });
const outdoors = () => screen.getByRole('combobox', { name: 'Outdoor suitability' });
const crop = (name: string) => screen.getByRole('row', { name: new RegExp(`^${name} seeds`, 'i') });
const outdoorsCell = (name: string) => within(crop(name)).getAllByRole('cell')[1];
afterEach(cleanup);

describe("Farmer's Almanac", () => {
  it('uses the local season by default and filters it independently of outdoor compatibility', () => {
    const act = open(temperate);
    expect(screen.getByRole('option', { name: 'Current season (Winter)' })).toHaveProperty('selected', true);
    expect(within(crop('rice')).getByText('Yes')).toBeTruthy();
    expect(outdoorsCell('rice').textContent).toBe('No');
    expect(screen.queryByRole('rowheader', { name: 'wheat seeds' })).toBeNull();
    fireEvent.change(outdoors(), { target: { value: 'suitable' } });
    expect(screen.queryByRole('rowheader', { name: 'rice seeds' })).toBeNull();
    fireEvent.change(season(), { target: { value: 'SUMMER' } });
    expect(outdoorsCell('wheat').textContent).toBe('Yes');
    expect(screen.queryByRole('rowheader', { name: 'rice seeds' })).toBeNull();
    fireEvent.change(outdoors(), { target: { value: 'any' } });
    expect(crop('rice')).toBeTruthy();
    expect(act).not.toHaveBeenCalled();
  });

  it('shows crops outside the current calendar in All crops and names servings and material uses', () => {
    open(temperate);
    fireEvent.change(season(), { target: { value: 'all' } });
    expect(within(crop('wheat')).getByText('No')).toBeTruthy();
    expect(outdoorsCell('wheat').textContent).toBe('Yes');
    expect(within(crop('turnip')).getByText('60 nutrition points per turnip')).toBeTruthy();
    expect(within(crop('flax')).getByText('Non-food harvest')).toBeTruthy();
    expect(within(crop('flax')).getByText('Ret fibre for linen')).toBeTruthy();
    fireEvent.change(season(), { target: { value: 'Dry Season' } });
    expect(crop('flax')).toBeTruthy();
    expect(screen.queryByRole('rowheader', { name: 'turnip seeds' })).toBeNull();
  });

  it('keeps an unavailable current season and unknown climate visible', () => {
    open({ ...temperate, region: 'Uncharted', climate: null, season_id: null, crops: [
      { id: 'turnip', name: 'turnip seeds', outdoors: 'unknown', seasons: ['WINTER'] },
    ] });
    expect(screen.getByRole('option', { name: 'All crops' })).toHaveProperty('selected', true);
    expect(screen.getByRole('option', { name: 'Current season unavailable' })).toHaveProperty('disabled', true);
    expect(screen.getByRole('columnheader', { name: 'Grows outdoors' })).toBeTruthy();
    expect(screen.getByText(/Outdoor climate in Uncharted/)).toBeTruthy();
    expect(within(crop('turnip')).getByText('Unknown')).toBeTruthy();
    expect(within(crop('turnip')).getByText('Nutrition unavailable')).toBeTruthy();
    fireEvent.change(outdoors(), { target: { value: 'suitable' } });
    expect(screen.getByText('No crops match these filters.')).toBeTruthy();
  });
});
