import { useState } from 'react';
import { Button } from 'tgui-core/components';
import type { GunsmithBenchData } from '../data';
import type { ScreenProps } from '../types';
import { list, str } from './common';
import { Pill } from './kit';

const TABS = [
  { id: 'configure', label: 'Build/Configure' },
  { id: 'patterns', label: 'Patterns & Blueprints' },
  { id: 'assemble', label: 'Assemble From Blueprint' },
  { id: 'service', label: 'Service & Salvage' },
] as const;

// Unified 4-tab gunsmith bench window merging custom design, blueprint assembly, and repair/salvage.
export function GunsmithBench(ui: ScreenProps<GunsmithBenchData>) {
  const { data, act, interactive } = ui;
  const readonly = !interactive;
  const [tab, setTab] = useState<(typeof TABS)[number]['id']>('configure');
  const busy = !!data.busy;
  const archetypes = list(data.archetypes);
  const patterns = list(data.patterns);
  const blueprints = list(data.blueprints);
  const benchItems = list(data.bench_items);

  return (
    <div className="winsp-root" role="region" aria-label={str(data.name) || 'Gunsmithing Bench'}>
      <header className="winsp-bar">
        <h1>{str(data.name) || 'Gunsmithing Bench'}</h1>
        <Pill tone="muted">Steel: {Number(data.steel || 0)}</Pill>
        <Pill tone="muted">Wood: {Number(data.wood || 0)}</Pill>
        <Pill tone="muted">Springs: {Number(data.springs || 0)}</Pill>
        {busy ? <Pill tone="progress">Work in progress</Pill> : null}
      </header>

      <nav role="tablist" aria-label="Gunsmith bench sections">
        {TABS.map(entry => (
          <button
            key={entry.id}
            type="button"
            role="tab"
            aria-selected={tab === entry.id}
            className={tab === entry.id ? 'Button Button--selected Button--color--default' : 'Button Button--color--default'}
            onClick={() => setTab(entry.id)}
          >
            {entry.label}
          </button>
        ))}
      </nav>

      {tab === 'configure' && (
        <section aria-label="Build and Configure">
          <h2>Firearm Archetypes</h2>
          <ul>
            {archetypes.map((arch, i) => (
              <li key={str(arch.id) || i}>
                <span>{str(arch.name || arch.id)}</span>
                {readonly ? null : (
                  <Button
                    disabled={busy}
                    onClick={() => act('select_archetype', { id: str(arch.id) })}
                  >
                    Select
                  </Button>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}

      {tab === 'patterns' && (
        <section aria-label="Patterns and Blueprints">
          <h2>Historical Patterns</h2>
          <ul>
            {patterns.map((pat, i) => (
              <li key={str(pat.id) || i}>
                <span>{str(pat.name || pat.id)}</span>
                {readonly ? null : (
                  <Button
                    disabled={busy || !pat.allowed}
                    onClick={() => act('apply_pattern', { id: str(pat.id) })}
                  >
                    Stamp
                  </Button>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}

      {tab === 'assemble' && (
        <section aria-label="Assemble From Blueprint">
          <h2>Blueprints</h2>
          <ul>
            {blueprints.map((bp, i) => (
              <li key={str(bp.ref) || i}>
                <span>{str(bp.name)}</span>
                {readonly ? null : (
                  <Button
                    disabled={busy}
                    onClick={() => act('assemble_blueprint', { ref: str(bp.ref) })}
                  >
                    Assemble
                  </Button>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}

      {tab === 'service' && (
        <section aria-label="Service and Salvage">
          <h2>Bench Service</h2>
          <ul>
            {benchItems.map((item, i) => (
              <li key={str(item.ref) || i}>
                <span>{str(item.name)}</span>
                {readonly ? null : (
                  <>
                    <Button
                      disabled={busy}
                      onClick={() => act('service_item', { ref: str(item.ref) })}
                    >
                      Service
                    </Button>
                    <Button
                      disabled={busy}
                      onClick={() => act('salvage_item', { ref: str(item.ref) })}
                    >
                      Salvage
                    </Button>
                  </>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}
    </div>
  );
}
