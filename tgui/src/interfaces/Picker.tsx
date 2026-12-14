import { useEffect, useState } from 'react';
import type { PickerData, PickerDetail, PickerLayer, PickerOption } from '../data';
import type { ScreenProps } from '../types';
import { list, str } from './common';

// The icon picker that replaces a plain list of choices: one row per option
// with its picture, description and detail chips. The answer is the option's
// 1-based id; 0 is Cancel. The server drops anything out of range or disabled.
const SEARCH_FROM = 8;

const colour = (value: unknown) => typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value) ? value : '';
const sprite = (value: unknown) => typeof value === 'string' && /^pick_[0-9a-f]{32}\.png$/.test(value) ? value : '';
// A figure for the side pane: 32 pixel sprites stacked bottom first, each shifted
// by its own offset and tinted inside its own shape, drawn size pixels wide.
// A sprite can reach the browser after the data that names it, so one that
// fails to load is asked for again a few times.
const RETRIES = 8;
function Figure({ layers, size, label }: { layers?: PickerLayer[]; size: number; label?: string }) {
  const [attempt, setAttempt] = useState(0);
  const scale = size / 32;
  const stack = list(layers).map(layer => ({ src: sprite(layer.image), tint: colour(layer.tint), x: Number(layer.x) || 0, y: Number(layer.y) || 0 })).filter(layer => layer.src);
  const again = () => { if (attempt < RETRIES) window.setTimeout(() => setAttempt(attempt + 1), 250); };
  return <span className="pick-figure-stack" role={label ? 'img' : undefined} aria-label={label} style={{ width: size, height: size }}>
    {stack.map((layer, i) => {
      const src = attempt ? `${layer.src}?${attempt}` : layer.src;
      return <span key={`${i}-${attempt}`} className="pick-layer" style={{ transform: `translate(${layer.x * scale}px, ${-layer.y * scale}px)` }}>
        <img src={src} width={size} height={size} alt="" onError={again} />
        {layer.tint && layer.tint !== '#ffffff' && <span className="pick-tint" style={{ backgroundColor: layer.tint, maskImage: `url(${src})`, WebkitMaskImage: `url(${src})`, maskSize: `${size}px ${size}px`, WebkitMaskSize: `${size}px ${size}px` }} />}
      </span>;
    })}
  </span>;
}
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

// The side pane: the shown row from several sides, what it says, and what comes with it.
// The button that answers with it sits in the window's foot, always in view.
function Pane({ option, detail, waiting }: { option: PickerOption; detail: PickerDetail; waiting: boolean }) {
  const views = list(detail.views).map(view => ({ label: str(view.label), layers: list(view.layers) })).filter(view => view.layers.some(layer => sprite(layer.image)));
  const [side, setSide] = useState(0);
  const view = views[Math.min(side, views.length - 1)];
  const details = list(option.details).map(str).filter(Boolean);
  const notes = list(detail.notes).map(str).filter(Boolean);
  const chips = list(detail.chips).map(str).filter(Boolean);
  const groups = list(detail.groups).filter(group => list(group.items).length);
  return <section className={'pick-pane' + (waiting ? ' pick-pane-waiting' : '')} aria-label={str(option.name)} aria-busy={waiting}>
    <h2>{str(option.name)}</h2>
    {str(option.desc) && <p className="pick-desc">{str(option.desc)}</p>}
    {details.length > 0 && <p className="pick-details">{details.map((text, i) => <span key={i} className="kit-pill">{text}</span>)}</p>}
    {!waiting && (view || notes.length > 0 || chips.length > 0) && <div className="pick-figure">
      {view && <Figure layers={view.layers} size={128} label={`${str(option.name)}, ${view.label.toLowerCase()}`} />}
      {views.length > 1 && <div className="pick-sides" role="group" aria-label="Side shown">
        {views.map((each, i) => <button key={i} type="button" className={i === Math.min(side, views.length - 1) ? 'pick-side-on' : ''} aria-pressed={i === Math.min(side, views.length - 1)} onClick={() => setSide(i)}>
          <Figure layers={each.layers} size={48} /><span>{each.label}</span></button>)}
      </div>}
      {(notes.length > 0 || chips.length > 0) && <div className="pick-brief">
        {notes.map((note, i) => <p key={i} className="pick-note">{note}</p>)}
        {chips.length > 0 && <p className="pick-details">{chips.map((chip, i) => <span key={i} className="kit-pill">{chip}</span>)}</p>}
      </div>}
    </div>}
    {!waiting && groups.map((group, g) => <div key={g} className="pick-group">
      <h3>{str(group.title)}</h3>
      <ul>{list(group.items).map((item, i) => <li key={i}>
        <Sprite image={item.image} layers={item.layers} />
        <span>{str(item.name)}</span>
        {Number(item.count) > 1 && <span className="pick-count">x{Number(item.count)}</span>}
      </li>)}</ul>
    </div>)}
    {waiting && <p className="kit-hint">Loading...</p>}
  </section>;
}

export function Picker({ data, act, interactive }: ScreenProps<PickerData>) {
  const options = list(data.options);
  const [query, setQuery] = useState('');
  // With a side pane a click shows the row there; the pane's button answers.
  const detail = data.detail || null;
  const [chosen, setChosen] = useState(0);
  const shownId = chosen || Number(detail?.id) || 0;
  const shownOption = detail ? options.find(option => Number(option.id) === shownId) : undefined;
  const pick = (id: number) => {
    if (!detail) return act('answer', { value: id });
    setChosen(id);
    if (id !== Number(detail.id)) act('detail', { value: id });
  };
  const waiting = !!detail && shownId !== Number(detail.id);
  const shownWhy = str(shownOption?.why);
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  const shown = words.length ? options.filter(option => {
    const hay = `${str(option.name)} ${str(option.desc)} ${list(option.details).map(str).join(' ')}`.toLowerCase();
    return words.every(word => hay.includes(word));
  }) : options;
  const open = shown.filter(option => !str(option.why));
  // More pictures are waiting on the server: ask for the next batch.
  useEffect(() => { if (data.more_images && interactive) act('images'); }, [data]);
  return <div className={'pick' + (detail ? ' pick-wide' : '')}>
    <p className="pick-message">{str(data.message)}</p>
    {options.length >= SEARCH_FROM && <label className="pick-search">
      <span>Search {options.length} choices</span>
      <input type="search" value={query} placeholder="Type a name or a word from its description"
        onChange={event => setQuery(event.target.value)}
        onKeyDown={event => { if (event.key === 'Enter' && open.length === 1 && interactive) pick(Number(open[0].id)); }} />
    </label>}
    <ul className="pick-list" aria-label={str(data.message)}>
      {shown.map(option => {
        const why = str(option.why);
        const details = list(option.details).map(str).filter(Boolean);
        const swatches = list(option.swatches).map(colour).filter(Boolean);
        const hasImage = !!str(option.image) || list(option.layers).length > 0;
        const chips = hasImage ? swatches : swatches.slice(1);
        return <li key={str(option.id)}>
          <button type="button" className={'pick-row' + (why ? ' pick-row-off' : '') + (!hasImage && !str(option.desc) ? ' pick-row-compact' : '') + (Number(data.usual) === Number(option.id) ? ' pick-row-usual' : '') + (detail && shownId === Number(option.id) ? ' pick-row-shown' : '')}
            aria-pressed={detail ? shownId === Number(option.id) : undefined}
            disabled={!interactive || (!!why && !detail)} onClick={() => pick(Number(option.id))}>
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
    {detail && shownOption && <Pane key={shownId} option={shownOption} detail={detail} waiting={waiting} />}
    <div className="pick-foot">
      {detail && shownOption && shownWhy && <span className="kit-pill kit-pill-warn">{shownWhy}</span>}
      {detail && shownOption && <button type="button" className="pick-go" disabled={!interactive || !!shownWhy || waiting}
        onClick={() => act('answer', { value: Number(shownOption.id) })}>{waiting ? 'Loading...' : str(detail.confirm) || 'Choose'}</button>}
      <button type="button" className="pick-cancel" disabled={!interactive} onClick={() => act('answer', { value: 0 })}>Cancel</button>
    </div>
  </div>;
}
