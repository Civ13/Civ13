import { useEffect, useState } from 'react';
import type { PickerData } from '../data';
import type { ScreenProps } from '../types';
import { list, str } from './common';

// The icon picker that replaces a plain list of choices: one row per option
// with its picture, description and detail chips. The answer is the option's
// 1-based id; 0 is Cancel. The server drops anything out of range or disabled.
const SEARCH_FROM = 8;

const colour = (value: unknown) => typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value) ? value : '';
const sprite = (value: unknown) => typeof value === 'string' && /^pick_[0-9a-f]{32}\.png$/.test(value) ? value : '';
// A row with colours and no picture shows its first colour in the picture box.
// A layered picture is stacked here: each sprite, then its tint multiplied
// over it and cut to the sprite's own shape.
function Sprite({ image, layers, fill }: { image: unknown; layers?: { image?: string; tint?: string }[]; fill?: string }) {
  const src = sprite(image);
  const stack = list(layers).map(layer => ({ src: sprite(layer.image), tint: colour(layer.tint) })).filter(layer => layer.src);
  if (stack.length) return <span className="pick-pic"><span className="pick-stack">
    {stack.map((layer, i) => <span key={i} className="pick-layer" style={{ backgroundImage: `url(${layer.src})` }}>
      {layer.tint && layer.tint !== '#ffffff' && <span className="pick-tint" style={{ backgroundColor: layer.tint, maskImage: `url(${layer.src})`, WebkitMaskImage: `url(${layer.src})` }} />}
    </span>)}
  </span></span>;
  // An action row with neither a picture nor a colour has no box at all.
  if (!src && !fill) return null;
  return <span className={'pick-pic' + (!src && fill ? ' pick-pic-fill' : '')} style={!src && fill ? { background: fill } : undefined}>
    {src ? <img src={src} width={48} height={48} alt="" /> : null}</span>;
}

export function Picker({ data, act, interactive }: ScreenProps<PickerData>) {
  const options = list(data.options);
  const [query, setQuery] = useState('');
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  const shown = words.length ? options.filter(option => {
    const hay = `${str(option.name)} ${str(option.desc)} ${list(option.details).map(str).join(' ')}`.toLowerCase();
    return words.every(word => hay.includes(word));
  }) : options;
  const open = shown.filter(option => !str(option.why));
  // More pictures are waiting on the server: ask for the next batch.
  useEffect(() => { if (data.more_images && interactive) act('images'); }, [data]);
  return <div className="pick">
    <p className="pick-message">{str(data.message)}</p>
    {options.length >= SEARCH_FROM && <label className="pick-search">
      <span>Search {options.length} choices</span>
      <input type="search" value={query} placeholder="Type a name or a word from its description"
        onChange={event => setQuery(event.target.value)}
        onKeyDown={event => { if (event.key === 'Enter' && open.length === 1 && interactive) act('answer', { value: Number(open[0].id) }); }} />
    </label>}
    <ul className="pick-list" aria-label={str(data.message)}>
      {shown.map(option => {
        const why = str(option.why);
        const details = list(option.details).map(str).filter(Boolean);
        const swatches = list(option.swatches).map(colour).filter(Boolean);
        const hasImage = !!str(option.image) || list(option.layers).length > 0;
        const chips = hasImage ? swatches : swatches.slice(1);
        return <li key={str(option.id)}>
          <button type="button" className={'pick-row' + (why ? ' pick-row-off' : '') + (!hasImage && !str(option.desc) ? ' pick-row-compact' : '') + (Number(data.usual) === Number(option.id) ? ' pick-row-usual' : '')}
            disabled={!interactive || !!why} onClick={() => act('answer', { value: Number(option.id) })}>
            <Sprite image={option.image} layers={option.layers} fill={swatches[0]} />
            <span className="pick-text">
              <strong>{str(option.name)}</strong>
              {str(option.desc) && <span className="pick-desc">{str(option.desc)}</span>}
              {(details.length > 0 || why || chips.length > 0) && <span className="pick-details">
                {chips.map((swatch, i) => <span key={`s${i}`} className="pick-swatch" style={{ background: swatch }} title={swatch} />)}
                {details.map((detail, i) => <span key={i} className="kit-pill">{detail}</span>)}
                {why && <span className="kit-pill kit-pill-warn">{why}</span>}
              </span>}
            </span>
          </button>
        </li>;
      })}
    </ul>
    {!shown.length && <p className="kit-hint">{options.length ? 'Nothing matches that search.' : 'There is nothing to choose.'}</p>}
    <div className="pick-foot">
      <button type="button" className="pick-cancel" disabled={!interactive} onClick={() => act('answer', { value: 0 })}>Cancel</button>
    </div>
  </div>;
}
