import { useMemo, useState } from 'react';
import { Section } from 'tgui-core/components';
import type { AlmanacCrop, FarmersAlmanacData } from '../data';
import type { ScreenProps } from '../types';
import { list, str } from './common';
import { cell, Pill, Row, Rows, SnapshotTable } from './kit';

function harvestFacts(crop: AlmanacCrop) {
  const harvest = crop.harvest;
  const product = str(harvest?.product);
  const serving = str(harvest?.serving) || product;
  const groups = list(harvest?.groups).map(str).join(', ');
  const points = harvest?.points;
  const uses = list(harvest?.uses).map(str);
  if (crop.hardy) uses.push('Tolerates blizzards');
  if (crop.indoors) uses.push('Can grow indoors and in caves');
  if (crop.tree) uses.push('Requires a suitable outdoor plot');
  return <>
    {product && <div>{product}</div>}
    {harvest?.kind === 'food' && typeof points === 'number' && serving
      ? <p>{points.toLocaleString()} nutrition points per {serving.toLowerCase()}{groups ? ` · ${groups}` : ''}</p>
      : <p>{harvest?.kind === 'material' ? 'Non-food harvest'
          : harvest?.kind === 'ingredient' ? 'Ingredient · serving varies'
          : harvest?.kind === 'no_nutrition' ? 'No food nutrition in the fresh harvest'
          : 'Nutrition unavailable'}</p>}
    {uses.length > 0 && <p>{uses.join(' · ')}</p>}
  </>;
}

export function FarmersAlmanac({ data }: ScreenProps<FarmersAlmanacData>) {
  const [filter, setFilter] = useState('current');
  const [outdoorFilter, setOutdoorFilter] = useState('any');
  const seasons = list(data.seasons);
  const current = seasons.find(option => option.id === data.season_id);
  const region = str(data.region) || 'this region';
  const selected = filter === 'current' ? current : seasons.find(option => option.id === filter);
  const seasonShown = selected ?? current;
  const table = useMemo(() => list(data.crops).slice().sort((a, b) => str(a.name).localeCompare(str(b.name))), [data.crops]);
  const outdoors = (crop: AlmanacCrop) => crop.outdoors === 'suitable' || crop.outdoors === 'unrestricted';
  const inSeason = (crop: AlmanacCrop) => seasonShown?.id && list(crop.seasons).includes(seasonShown.id);
  const shown = table.filter(crop => (!selected || inSeason(crop)) && (outdoorFilter === 'any' || outdoors(crop)));
  const seasonLabels = (crop: AlmanacCrop) => seasons
    .filter(option => option.id && list(crop.seasons).includes(option.id))
    .map(option => str(option.label)).join(', ');
  return <article className="farmers-almanac">
    <Section title="Local conditions">
      <Rows>
        <Row label="Region">{str(data.region) || 'Unknown'} · {str(data.climate) || 'Climate unknown'}</Row>
        <Row label="Current season">{str(current?.label) || 'Unavailable'}</Row>
        <Row label="Sky">{str(data.sky) || 'Unknown'}{typeof data.temperature === 'number' ? ` · ${data.temperature} °C` : ''}</Row>
        {data.outlook && <Row label="Outlook">{str(data.outlook)}</Row>}
      </Rows>
    </Section>
    <Section title="Find crops">
      <Rows>
        <Row label="In season">
          <select aria-label="In season" className="setup-field" value={!current && filter === 'current' ? 'all' : filter} onChange={event => setFilter(event.currentTarget.value)}>
            <option value="all">All crops</option>
            <option value="current" disabled={!current}>{current ? `Current season (${str(current.label)})` : 'Current season unavailable'}</option>
            {seasons.map(option => <option key={option.id} value={option.id}>{str(option.label)}</option>)}
          </select>
        </Row>
        <Row label="Outdoor suitability">
          <select aria-label="Outdoor suitability" className="setup-field" value={outdoorFilter} onChange={event => setOutdoorFilter(event.currentTarget.value)}>
            <option value="any">Any suitability</option>
            <option value="suitable">Grows outdoors here</option>
          </select>
        </Row>
      </Rows>
      <p className="kit-hint" role="status">{shown.length} of {table.length} crops</p>
    </Section>
    <SnapshotTable label="Crops" rows={shown} empty={table.length ? 'No crops match these filters.' : 'No crop information is available.'}
      hint={`${seasonShown ? str(seasonShown.label) : 'Usual seasons'} · Outdoor climate in ${region}`}
      columns={[
        { label: 'Crop', cell: cell('name') },
        { label: 'In season', cell: (row: AlmanacCrop) => seasonShown
          ? <Pill tone={inSeason(row) ? 'good' : row.seasons?.length ? 'muted' : 'warn'}>{inSeason(row) ? 'Yes' : row.seasons?.length ? 'No' : 'Unknown'}</Pill>
          : seasonLabels(row) || 'Unknown' },
        { label: 'Grows outdoors', cell: (row: AlmanacCrop) => <>
          <Pill tone={outdoors(row) ? 'good' : row.outdoors === 'unsuitable' ? 'muted' : 'warn'}>{
            outdoors(row) ? 'Yes' : row.outdoors === 'unsuitable' ? 'No' : 'Unknown'}
          </Pill>
          {!!row.year_round && <p>Year-round locally</p>}
        </> },
        { label: 'Harvest and uses', cell: harvestFacts },
      ]} />
    <Section title="Growing conditions">
      <p>Season and outdoor climate are checked separately. Field crops need ploughed soil and water. Roofs shelter crops from storms and keep rain off the plot.</p>
      <p>A glass roof can extend the season at half speed in a suitable climate. Powered climate control can help eligible sheltered crops, and most cave crops need a grow light.</p>
      <p className="kit-hint">Crop advice uses the planted crop’s growth rules. Nutrition is from a fresh serving, before cooking or other processing unless a serving is named separately.</p>
    </Section>
    <details className="kit-details">
      <summary>Weather through the year</summary>
      <SnapshotTable label="Weather through the year" rows={data.weather} empty="No weather tables for this climate."
        columns={[{ label: 'Season', cell: cell('label') }, { label: 'Typical', cell: row => `${str(row.temperature)} °C` },
          { label: 'Wet spells', cell: cell('wet') }, { label: 'Storms', cell: cell('storm') }]} />
    </details>
  </article>;
}
