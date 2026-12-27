import React from 'react';
import { Button, NoticeBox, Section } from 'tgui-core/components';
import type { SpellworkComposerData } from '../data';
import type { ScreenProps } from '../types';
import { GraphPortWire } from './common/GraphPortWire';

export function SpellworkComposer({ data, act, interactive }: ScreenProps<SpellworkComposerData>) {
  const filters = Array.isArray(data.filters) ? data.filters : [];
  const trigger = data.trigger || 'door_opened';
  const selector = data.selector || 'local_object';
  const effect = data.effect || 'chime';
  const nodeCount = 3 + filters.length;
  return (
    <Section title={data.title || 'Spellwork Composer'}>
      <NoticeBox>
        {`DAG ${nodeCount}/5 nodes | Depth 4 max`}
        {typeof data.era_mult === 'number' ? ` | Era ${data.era_mult}x` : ''}
        {typeof data.estimated_cost === 'number' ? ` | Cost ${data.estimated_cost}` : ''}
        {typeof data.stain_risk === 'number' ? ` | Stain +${data.stain_risk}` : ''}
      </NoticeBox>
      <div
        aria-label="Spellwork 4-lane graph"
        style={{
          display: 'flex',
          alignItems: 'center',
          gap: '8px',
          padding: '12px',
          background: '#2a2118',
          border: '1px solid #b47b39',
          color: '#f2e3c6',
        }}>
        <div role="region" aria-label="Trigger lane">
          <strong>1. Trigger</strong>
          <div>{trigger}</div>
        </div>
        <GraphPortWire fromLabel="Trigger" toLabel="Filter" color="#d49446" />
        <div role="region" aria-label="Filter lane">
          <strong>2. Filters ({filters.length}/2)</strong>
          <div>{filters.length ? filters.join(', ') : 'none'}</div>
        </div>
        <GraphPortWire fromLabel="Filter" toLabel="Selector" color="#d49446" />
        <div role="region" aria-label="Selector lane">
          <strong>3. Selector</strong>
          <div>{selector}</div>
        </div>
        <GraphPortWire fromLabel="Selector" toLabel="Effect" color="#d49446" />
        <div role="region" aria-label="Effect lane">
          <strong>4. Effect</strong>
          <div>{effect}</div>
        </div>
      </div>
      {data.code && (
        <p aria-label="Blueprint code">
          <code>{data.code}</code>
        </p>
      )}
      <div>
        <Button disabled={!interactive} onClick={() => act('encode')}>Encode C13SPELL/1</Button>
        <Button disabled={!interactive} onClick={() => act('save_draft')}>Save Draft</Button>
        <Button disabled={!interactive} onClick={() => act('bind')}>Bind to Repository</Button>
      </div>
    </Section>
  );
}
