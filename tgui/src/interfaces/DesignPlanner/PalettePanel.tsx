import { useMemo, useState } from 'react';
import { Button } from 'tgui-core/components';
import { list, str } from '../common';
import { Pill } from '../kit';
import {
  dirLabel,
  partGlyph,
  partHelpFor,
  safeSpriteName,
  type DesignMarkDef,
  type DesignPlannerCatalog,
  type PalettePart,
} from './types';

export type PalettePanelProps = {
  catalog?: DesignPlannerCatalog;
  selectedPart: string;
  hoveredPart: string;
  direction: number;
  selectedSkin: string;
  interactive: boolean;
  onSelectPart: (key: string) => void;
  onHoverPart: (key: string) => void;
  onRotate: () => void;
  onSelectSkin: (skinId: string) => void;
};

/** Small accessible SVG marker matching code/modules/craft/design_marks.dm. */
export function DesignMarkBadge({ markId, label }: { markId: string; label: string }) {
  const isBlocks = markId === 'blocks';
  return (
    <span className="dp-mark-badge" title={label} aria-label={label}>
      <svg width={14} height={14} viewBox="0 0 14 14" aria-hidden="true">
        <circle cx={7} cy={7} r={6.5} fill="#fff6dc" />
        <circle cx={7} cy={7} r={5.4} fill={isBlocks ? '#b3261e' : '#3a3020'} />
        {isBlocks ? (
          <rect x={3.2} y={5.8} width={7.6} height={2.4} rx={0.6} fill="#fff6dc" />
        ) : (
          <circle cx={7} cy={7} r={1.8} fill="#fff6dc" />
        )}
      </svg>
    </span>
  );
}

function PartThumb({ part }: { part: PalettePart }) {
  const src = safeSpriteName(part.sprite);
  if (src) {
    return <img className="dp-part-sprite" src={src} width={24} height={24} alt="" draggable={false} />;
  }
  const color = typeof part.color === 'string' && /^#[0-9a-f]{3,8}$/i.test(part.color) ? part.color : '#4a3a2a';
  return (
    <span className="dp-part-swatch" style={{ backgroundColor: color }} aria-hidden="true">
      {partGlyph(part)}
    </span>
  );
}

export function PalettePanel(props: PalettePanelProps) {
  const {
    catalog,
    selectedPart,
    hoveredPart,
    direction,
    selectedSkin,
    interactive,
    onSelectPart,
    onHoverPart,
    onRotate,
    onSelectSkin,
  } = props;

  const [activeCategory, setActiveCategory] = useState('all');
  const [search, setSearch] = useState('');

  const parts = list(catalog?.parts);
  const categories = list(catalog?.categories);
  const marks = list(catalog?.marks);
  const skins = list(catalog?.skins);

  const markNameById = useMemo(() => {
    const out = new Map<string, string>();
    for (const mark of marks as DesignMarkDef[]) {
      const id = str(mark.id);
      if (id) out.set(id, str(mark.name) || id);
    }
    if (!out.has('blocks')) out.set('blocks', 'blocks the way');
    return out;
  }, [marks]);

  const effectiveCategories = useMemo(() => {
    if (categories.length) return categories;
    const seen = new Set<string>();
    const inferred: { id: string; label: string }[] = [];
    for (const part of parts) {
      const cat = str(part.category) || 'Parts';
      if (!seen.has(cat)) {
        seen.add(cat);
        inferred.push({ id: cat, label: cat });
      }
    }
    return inferred;
  }, [categories, parts]);

  const filteredParts = useMemo(() => {
    const q = search.trim().toLowerCase();
    return parts.filter(part => {
      const cat = str(part.category) || 'Parts';
      if (activeCategory !== 'all' && cat !== activeCategory) return false;
      if (!q) return true;
      return (
        str(part.name).toLowerCase().includes(q) ||
        str(part.key).toLowerCase().includes(q) ||
        cat.toLowerCase().includes(q)
      );
    });
  }, [parts, activeCategory, search]);

  const activeKey = hoveredPart || selectedPart;
  const activePart = parts.find(p => str(p.key) === activeKey);
  const activeHelp = partHelpFor(catalog, activeKey);
  const selectedObj = parts.find(p => str(p.key) === selectedPart);

  const costEntries = activePart?.cost ? Object.entries(activePart.cost).filter(([, n]) => Number(n) > 0) : [];

  return (
    <div className="dp-palette">
      <div className="dp-panel-head">
        <h2>Palette</h2>
        {selectedObj?.turns ? (
          <Button disabled={!interactive} onClick={onRotate}>
            Turn ({dirLabel(direction)})
          </Button>
        ) : null}
      </div>

      {parts.length > 8 && (
        <label className="dp-search">
          <span className="rs-sr">Filter parts</span>
          <input
            type="search"
            aria-label="Filter parts"
            placeholder="Filter parts..."
            value={search}
            onChange={event => setSearch(event.target.value)}
          />
        </label>
      )}

      {effectiveCategories.length > 1 && (
        <div className="dp-cat-tabs" role="tablist" aria-label="Part categories">
          <button
            type="button"
            role="tab"
            aria-selected={activeCategory === 'all'}
            className={`dp-cat-tab${activeCategory === 'all' ? ' dp-cat-tab-on' : ''}`}
            onClick={() => setActiveCategory('all')}
          >
            All
          </button>
          {effectiveCategories.map(cat => {
            const id = str(cat.id);
            const active = activeCategory === id;
            return (
              <button
                key={id}
                type="button"
                role="tab"
                aria-selected={active}
                className={`dp-cat-tab${active ? ' dp-cat-tab-on' : ''}`}
                onClick={() => setActiveCategory(id)}
              >
                {str(cat.label) || id}
              </button>
            );
          })}
        </div>
      )}

      <ul className="dp-part-list" aria-label="Available parts">
        {filteredParts.map(part => {
          const key = str(part.key);
          const isSelected = key === selectedPart;
          const partMarks = list(part.marks).map(str).filter(Boolean);
          const markLabels = partMarks.map(id => markNameById.get(id) ?? id);
          const tooltip = [str(part.name) || key, ...markLabels].join(' - ');
          return (
            <li key={key}>
              <button
                type="button"
                className={`dp-part-btn${isSelected ? ' dp-part-btn-on' : ''}`}
                aria-pressed={isSelected}
                title={tooltip}
                disabled={!interactive}
                onMouseEnter={() => onHoverPart(key)}
                onMouseLeave={() => onHoverPart('')}
                onFocus={() => onHoverPart(key)}
                onBlur={() => onHoverPart('')}
                onClick={() => onSelectPart(key)}
              >
                <PartThumb part={part} />
                <span className="dp-part-label">{str(part.name) || key}</span>
                {partMarks.length > 0 && (
                  <span className="dp-part-marks">
                    {partMarks.map(markId => (
                      <DesignMarkBadge key={markId} markId={markId} label={markNameById.get(markId) ?? markId} />
                    ))}
                  </span>
                )}
              </button>
            </li>
          );
        })}
        {!filteredParts.length && <li className="dp-empty">No matching parts.</li>}
      </ul>

      {skins.length > 0 && (
        <div className="dp-skins" role="group" aria-label="Skin swatches">
          <h3>Finish / Skin</h3>
          <div className="dp-skin-row">
            {skins.map(skin => {
              const id = str(skin.id);
              const color = typeof skin.color === 'string' && /^#[0-9a-f]{3,8}$/i.test(skin.color) ? skin.color : '#8c7657';
              const active = selectedSkin === id;
              return (
                <button
                  key={id}
                  type="button"
                  className={`dp-skin-btn${active ? ' dp-skin-btn-on' : ''}`}
                  aria-pressed={active}
                  disabled={!interactive}
                  title={str(skin.name) || id}
                  onClick={() => onSelectSkin(id)}
                >
                  <span className="dp-skin-chip" style={{ backgroundColor: color }} aria-hidden="true" />
                  <span>{str(skin.name) || id}</span>
                </button>
              );
            })}
          </div>
        </div>
      )}

      {marks.length > 0 && (
        <div className="dp-marks-key" aria-label="Part marker key">
          {marks.map(mark => {
            const id = str(mark.id);
            const label = str(mark.name) || id;
            return (
              <span key={id} className="dp-marks-item">
                <DesignMarkBadge markId={id} label={label} />
                <span>{label}</span>
              </span>
            );
          })}
        </div>
      )}

      <section className="dp-part-help" aria-label="Part help">
        <h3>{activePart ? str(activePart.name) || activeKey : 'Part help'}</h3>
        {activePart && (costEntries.length > 0 || activePart.node || activePart.age) ? (
          <div className="dp-part-meta">
            {costEntries.map(([mat, qty]) => (
              <Pill key={mat} tone="plain">
                {qty} {mat}
              </Pill>
            ))}
            {activePart.node ? <Pill tone="info">Research: {str(activePart.node)}</Pill> : null}
            {activePart.age ? <Pill tone="muted">Age {str(activePart.age)}+</Pill> : null}
          </div>
        ) : null}
        {activeHelp ? (
          <dl className="dp-help-dl">
            {activeHelp.what ? (
              <>
                <dt>What</dt>
                <dd>{str(activeHelp.what)}</dd>
              </>
            ) : null}
            {activeHelp.use ? (
              <>
                <dt>Use</dt>
                <dd>{str(activeHelp.use)}</dd>
              </>
            ) : null}
            {activeHelp.how ? (
              <>
                <dt>How</dt>
                <dd>{str(activeHelp.how)}</dd>
              </>
            ) : null}
          </dl>
        ) : (
          <p className="dp-hint">Select or point at a part to read what it does and how to fit it.</p>
        )}
      </section>
    </div>
  );
}
