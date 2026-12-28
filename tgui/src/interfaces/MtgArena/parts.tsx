import { useEffect, useRef } from 'react';
import { Button } from 'tgui-core/components';
import type { DoneView, OwnedCardView } from './types';

/** Asks the game server for something between games; see ArenaDesk in DiscordPHP-MTGPocket. */
export type Ask = (request: Record<string, unknown>) => void;

export const COLORS: Record<string, string> = { W: 'White', U: 'Blue', B: 'Black', R: 'Red', G: 'Green', M: 'Several colors', C: 'Colorless' };
export const RARITIES = ['common', 'uncommon', 'rare', 'mythic'];
/** The free lands, in the colors they make mana of. */
export const BASICS: Record<string, string> = { W: 'Plains', U: 'Island', B: 'Swamp', R: 'Mountain', G: 'Forest' };

export const several = (count: number, one: string, many = `${one}s`) => `${count} ${count === 1 ? one : many}`;

/** Points and packs in words, or an empty text. */
export function prize({ points, packs }: { points?: number; packs?: number }): string {
  return [points ? several(points, 'point') : '', packs ? several(packs, 'pack') : ''].filter(Boolean).join(' and ');
}

/** A time that is left, as the largest unit that says enough. */
export function timeLeft(seconds: number): string {
  if (seconds >= 172_800) return several(Math.round(seconds / 86_400), 'day');
  if (seconds >= 5_400) return several(Math.round(seconds / 3_600), 'hour');
  return several(Math.max(1, Math.round(seconds / 60)), 'minute');
}

/** Colored dots with the letter of each color. */
export function ColorDots({ colors }: { colors?: string[] }) {
  return (
    <span className="mtg-dots">
      {(colors ?? []).map(color => <span key={color} className={`mtg-mana-pip mtg-mana-${color}`} title={COLORS[color]}>{color}</span>)}
    </span>
  );
}

/** What a card costs, as the symbols printed on it. */
export function ManaCost({ cost }: { cost?: string | null }) {
  return (
    <span className="mtg-dots">
      {(cost?.match(/\{[^}]+\}/g) ?? []).map((symbol, at) => {
        const text = symbol.slice(1, -1);
        return <span key={at} className={`mtg-mana-pip mtg-mana-${/^[WUBRG]$/.test(text) ? text : 'C'}`}>{text}</span>;
      })}
    </span>
  );
}

/** Missions and goals that were just reached. */
export function DoneList({ done }: { done?: DoneView[] }) {
  if (!done?.length) return null;
  return (
    <ul className="mtg-done">
      {done.map((one, at) => <li key={at}><strong>{one.label}</strong>: {prize(one)}</li>)}
    </ul>
  );
}

/** Everything about one card, large enough to read, or something else in its place. */
export function CardDetails({ card, src, instead, children }: { card: OwnedCardView | null; src: string | null; instead?: React.ReactNode; children?: React.ReactNode }) {
  return (
    <aside className="mtg-panel mtg-details" aria-label="Card">
      {card ? (
        <>
          {src && <img key={src} className="mtg-preview-img" src={src} alt="" draggable={false} onError={event => { event.currentTarget.style.display = 'none'; }} />}
          <div className="mtg-preview-meta">
            <strong>{card.name}</strong> <ManaCost cost={card.manaCost} />
            <div>{card.typeLine}{typeof card.power === 'number' ? `, ${card.power}/${card.toughness}` : ''}</div>
            {card.rarity && <div>{card.rarity === 'mythic' ? 'Mythic rare' : card.rarity.replace(/^./, first => first.toUpperCase())}</div>}
            {card.text && <div className="mtg-preview-text">{card.text}</div>}
          </div>
          {children}
        </>
      ) : instead ? <>{instead}{children}</> : <div className="mtg-preview-meta">Point at a card to read it.</div>}
    </aside>
  );
}

/** A row of buttons to pick one color, or none for all of them. */
export function ColorPicker({ colors, picked, onPick, all }: { colors: string[]; picked: string; onPick: (color: string) => void; all: string }) {
  return (
    <div className="mtg-controls" role="group" aria-label="Color">
      <Button selected={!picked} onClick={() => onPick('')}>{all}</Button>
      {colors.map(color => (
        <button key={color} type="button" title={COLORS[color]} aria-label={COLORS[color]} aria-pressed={picked === color}
          className={`mtg-color mtg-mana-${color === 'M' ? 'S' : color} ${picked === color ? 'mtg-color-picked' : ''}`} onClick={() => onPick(picked === color ? '' : color)}>
          {color}
        </button>
      ))}
    </div>
  );
}

/** Keys that do something while this is shown, except while someone types. */
export function useKeys(keys: Record<string, (() => void) | undefined | false>) {
  const latest = useRef(keys);
  latest.current = keys;
  useEffect(() => {
    const press = (event: KeyboardEvent) => {
      const at = event.target as HTMLElement | null;
      if (event.ctrlKey || event.altKey || event.metaKey || at?.matches?.('input, select, textarea')) return;
      const does = latest.current[event.key];
      if (!does) return;
      event.preventDefault();
      event.stopPropagation();
      does();
    };
    document.addEventListener('keydown', press, true);
    return () => document.removeEventListener('keydown', press, true);
  }, []);
}
