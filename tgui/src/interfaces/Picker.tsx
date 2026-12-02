import { useEffect, useState } from 'react';
import type { PickerData } from '../data';
import type { ScreenProps } from '../types';
import { list, str } from './common';

// The icon picker that replaces a plain list of choices: one row per option
// with its picture, description and detail chips. The answer is the option's
// 1-based id; 0 is Cancel. The server drops anything out of range or disabled.
const SEARCH_FROM = 8;

function Sprite({ image }: { image: unknown }) {
  const src = typeof image === 'string' && /^pick_[0-9a-f]{32}\.png$/.test(image) ? image : '';
  return <span className="pick-pic">{src ? <img src={src} width={48} height={48} alt="" /> : null}</span>;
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
        return <li key={str(option.id)}>
          <button type="button" className={'pick-row' + (why ? ' pick-row-off' : '') + (Number(data.usual) === Number(option.id) ? ' pick-row-usual' : '')}
            disabled={!interactive || !!why} onClick={() => act('answer', { value: Number(option.id) })}>
            <Sprite image={option.image} />
            <span className="pick-text">
              <strong>{str(option.name)}</strong>
              {str(option.desc) && <span className="pick-desc">{str(option.desc)}</span>}
              {(details.length > 0 || why) && <span className="pick-details">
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
