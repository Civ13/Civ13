import { useEffect, useState } from 'react';
import { Button } from 'tgui-core/components';
import { cardImageUrl } from './art';
import { CardTile } from './cards';
import { type Ask, CardDetails, ColorPicker, RARITIES, several, useKeys } from './parts';
import type { CardPageView, HomeView, OwnedCardView } from './types';

type Filters = { name: string; color: string; rarity: string; set: string; all: boolean };
const NO_FILTERS: Filters = { name: '', color: '', rarity: '', set: '', all: false };
/** How long to wait after a letter of a name before searching for it, in milliseconds. */
const TYPING = 350;

/** Filters and the page of cards they find, for the collection and for building decks. */
export function CardPages({ home, page, ask, assetBaseUrl, size, everything, selected, badge, onClick, onHover }: {
  home: HomeView;
  page: CardPageView | null;
  ask: Ask;
  assetBaseUrl?: string | null;
  size: number;
  /** Whether cards that are not owned can be shown as well. */
  everything?: boolean;
  selected?: OwnedCardView | null;
  badge: (card: OwnedCardView) => string | undefined;
  onClick: (card: OwnedCardView) => void;
  onHover: (card: OwnedCardView) => void;
}) {
  const [filters, setFilters] = useState(NO_FILTERS);
  const [typed, setTyped] = useState('');
  const fetch = (at: number) => ask({ do: 'cards', page: at, size, ...filters });
  useEffect(() => fetch(0), [filters]);
  useEffect(() => {
    if (typed === filters.name) return;
    const wait = setTimeout(() => setFilters(now => ({ ...now, name: typed })), TYPING);
    return () => clearTimeout(wait);
  }, [typed]);
  const at = page?.page ?? 0;
  const pages = page?.pages ?? 1;
  const back = at > 0 && (() => fetch(at - 1));
  const on = at < pages - 1 && (() => fetch(at + 1));
  useKeys({ ArrowLeft: back, ArrowRight: on });
  const sets = home.sets ?? [];
  return (
    <section className="mtg-pages" aria-label="Your cards">
      <div className="mtg-controls">
        <input aria-label="Name of a card" placeholder="Name of a card" value={typed} maxLength={60} onChange={event => setTyped(event.target.value)} />
        <ColorPicker colors={['W', 'U', 'B', 'R', 'G', 'M', 'C']} picked={filters.color} onPick={color => setFilters({ ...filters, color })} all="All colors" />
        <select aria-label="Rarity" value={filters.rarity} onChange={event => setFilters({ ...filters, rarity: event.target.value })}>
          <option value="">Every rarity</option>
          {RARITIES.map(rarity => <option key={rarity} value={rarity}>{rarity}</option>)}
        </select>
        {sets.length > 1 && (
          <select aria-label="Set" value={filters.set} onChange={event => setFilters({ ...filters, set: event.target.value })}>
            <option value="">{filters.all ? 'Newest set' : 'Every set'}</option>
            {sets.map(set => <option key={set.code} value={set.code}>{set.name}</option>)}
          </select>
        )}
        {everything && <Button selected={filters.all} onClick={() => setFilters({ ...filters, all: !filters.all })}>Show cards I don't have</Button>}
      </div>
      <div className="mtg-grid">
        {(page?.cards ?? []).map(card => (
          <CardTile key={card.key} card={card} assetBaseUrl={assetBaseUrl} className={`mtg-rarity-${card.rarity} ${card.count === 0 ? 'mtg-card-missing' : ''}`}
            selected={selected?.key === card.key} badge={badge(card)} onClick={() => onClick(card)} onHover={() => onHover(card)} />
        ))}
        {page && !page.found && <p>No cards found.</p>}
      </div>
      <div className="mtg-controls">
        <Button disabled={!back} onClick={() => back && back()}>Previous page (Left)</Button>
        <span>Page {at + 1} of {pages}</span>
        <Button disabled={!on} onClick={() => on && on()}>Next page (Right)</Button>
        {page && <span className="mtg-dim">{filters.all ? `You have ${page.have ?? 0} of these ${page.found ?? 0} cards.` : `${several(page.found ?? 0, 'different card')}.`}</span>}
      </div>
    </section>
  );
}

/** Every card the player owns, with what can be sold and bought. */
export function Collection({ home, page, ask, assetBaseUrl, disabled }: { home: HomeView; page: CardPageView | null; ask: Ask; assetBaseUrl?: string | null; disabled: boolean }) {
  const [hovered, setHovered] = useState<OwnedCardView | null>(null);
  const [picked, setPicked] = useState<OwnedCardView | null>(null);
  const [selling, setSelling] = useState(false);
  const last = picked ?? hovered;
  const card = page?.cards?.find(one => one.key === last?.key) ?? last;
  const spare = (card?.count ?? 0) - (card?.used ?? 0);
  return (
    <div className="mtg-split">
      <CardPages home={home} page={page} ask={ask} assetBaseUrl={assetBaseUrl} size={40} everything selected={picked}
        badge={one => one.count ? `${one.count}x` : undefined} onHover={setHovered} onClick={one => setPicked(picked?.key === one.key ? null : one)} />
      <CardDetails card={card} src={card && cardImageUrl(assetBaseUrl, card.scryfallId, 'normal')}>
        <div className="mtg-preview-meta">
          You have {card?.count ?? 0}{card?.used ? `, ${card.used} of them in decks` : ''}.
          {picked ? (
            <div className="mtg-controls">
              <Button disabled={disabled || (home.points ?? 0) < (card?.buy ?? 0)} onClick={() => ask({ do: 'buy', card: card?.key })}>Buy one for {card?.buy}</Button>
              <Button disabled={disabled || spare < 1} onClick={() => ask({ do: 'sell', card: card?.key })}>Sell one for {card?.sell}</Button>
            </div>
          ) : <div className="mtg-dim">Click it to buy or sell copies.</div>}
        </div>
        {home.extras ? (
          <div className="mtg-controls">
            {selling ? (
              <>
                <Button color="bad" disabled={disabled} onClick={() => { setSelling(false); ask({ do: 'sell_extras' }); }}>Yes, sell them</Button>
                <Button onClick={() => setSelling(false)}>Keep them</Button>
              </>
            ) : <Button disabled={disabled} tooltip="Sells the copies past the fourth of each card." onClick={() => setSelling(true)}>Sell all spare copies for {home.extras}</Button>}
          </div>
        ) : null}
      </CardDetails>
    </div>
  );
}
