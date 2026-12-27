import { useEffect, useState } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';
import { cardImageUrl } from './art';
import { CardTile } from './cards';
import { CardPages } from './collection';
import { type Ask, BASICS, CardDetails, ColorDots, ManaCost, several } from './parts';
import type { CardPageView, CardView, DeckDetailView, HomeView, OwnedCardView } from './types';

/** The fewest cards a deck is played with, and the most copies of one card. */
const DECK_SIZE = 40;
const MOST_COPIES = 4;

type Draft = { id: string; name: string; cards: Map<string, { card: OwnedCardView; copies: number }>; lands: Record<string, number> };

function draftOf(deck: DeckDetailView): Draft {
  const draft: Draft = { id: deck.id ?? '', name: deck.name ?? '', cards: new Map(), lands: {} };
  for (const card of deck.cards ?? []) {
    const color = Object.keys(BASICS).find(one => card.key === `basic:${BASICS[one]}`);
    if (color) draft.lands[color] = card.copies ?? 0;
    else if (card.key) draft.cards.set(card.key, { card, copies: card.copies ?? 0 });
  }
  return draft;
}

const landsIn = (draft: Draft) => Object.values(draft.lands).reduce((sum, count) => sum + count, 0);
const sizeOf = (draft: Draft) => [...draft.cards.values()].reduce((sum, one) => sum + one.copies, landsIn(draft));

/** Fills a deck up to its size with lands, shared out by the mana symbols of its cards. */
export function fillWithLands(draft: Draft): Draft {
  const missing = DECK_SIZE - sizeOf(draft) + landsIn(draft);
  const symbols: Record<string, number> = {};
  for (const { card, copies } of draft.cards.values()) {
    for (const color of card.manaCost?.match(/[WUBRG]/g) ?? []) symbols[color] = (symbols[color] ?? 0) + copies;
  }
  const colors = Object.keys(symbols).sort((a, b) => symbols[b] - symbols[a]);
  const total = colors.reduce((sum, color) => sum + symbols[color], 0);
  if (!colors.length || missing <= 0) return draft;
  const lands: Record<string, number> = {};
  for (const color of colors.slice(1)) lands[color] = Math.min(missing, Math.max(1, Math.round(missing * symbols[color] / total)));
  lands[colors[0]] = Math.max(0, missing - Object.values(lands).reduce((sum, count) => sum + count, 0));
  return { ...draft, lands };
}

function DeckEditor({ start, home, page, ask, assetBaseUrl, disabled, onClose }: {
  start: DeckDetailView;
  home: HomeView;
  page: CardPageView | null;
  ask: Ask;
  assetBaseUrl?: string | null;
  disabled: boolean;
  onClose: () => void;
}) {
  const [draft, setDraft] = useState(() => draftOf(start));
  const [hovered, setHovered] = useState<OwnedCardView | null>(null);
  const change = (card: OwnedCardView, by: number) => {
    const key = card.key;
    if (!key) return;
    setDraft(now => {
      const copies = (now.cards.get(key)?.copies ?? 0) + by;
      if (copies > Math.min(MOST_COPIES, card.count ?? 0) && by > 0) return now;
      const cards = new Map(now.cards);
      if (copies > 0) cards.set(key, { card, copies });
      else cards.delete(key);
      return { ...now, cards };
    });
  };
  const size = sizeOf(draft);
  const rows = [...draft.cards.values()].sort((a, b) => (a.card.manaValue ?? 0) - (b.card.manaValue ?? 0) || (a.card.name ?? '').localeCompare(b.card.name ?? ''));
  const save = () => ask({
    do: 'save_deck', deck: draft.id, name: draft.name.trim(),
    cards: Object.fromEntries([
      ...[...draft.cards].map(([key, one]) => [key, one.copies]),
      ...Object.entries(draft.lands).filter(([, count]) => count > 0).map(([color, count]) => [`basic:${BASICS[color]}`, count]),
    ]),
  });
  return (
    <div className="mtg-editor">
      <CardPages home={home} page={page} ask={ask} assetBaseUrl={assetBaseUrl} size={24} onHover={setHovered} onClick={card => change(card, 1)}
        badge={card => `${draft.cards.get(card.key ?? '')?.copies ?? 0} of ${Math.min(MOST_COPIES, card.count ?? 0)}`} />
      <section className="mtg-panel mtg-decklist" aria-label="Deck">
        <label>Name: <input value={draft.name} maxLength={50} onChange={event => setDraft({ ...draft, name: event.target.value })} /></label>
        <div className={size < DECK_SIZE ? 'mtg-short' : ''}>{several(size, 'card')}{size < DECK_SIZE ? `, ${DECK_SIZE - size} to go` : ''}, {several(landsIn(draft), 'free land')}</div>
        <div className="mtg-deck-rows">
          {rows.map(({ card, copies }) => (
            <div key={card.key} className="mtg-deck-row" onMouseEnter={() => setHovered(card)}>
              <span>{copies}x {card.name}</span>
              <ManaCost cost={card.manaCost} />
              <Button aria-label={`One ${card.name} less`} onClick={() => change(card, -1)}>-</Button>
              <Button aria-label={`One ${card.name} more`} disabled={copies >= Math.min(MOST_COPIES, card.count ?? 0)} onClick={() => change(card, 1)}>+</Button>
            </div>
          ))}
          {rows.length === 0 && <p>Click your cards to put them into the deck.</p>}
        </div>
        {Object.entries(BASICS).map(([color, land]) => {
          const count = draft.lands[color] ?? 0;
          const set = (next: number) => setDraft({ ...draft, lands: { ...draft.lands, [color]: next } });
          return (
            <div key={color} className="mtg-deck-row">
              <span>{count}x {land}</span>
              <ColorDots colors={[color]} />
              <Button aria-label={`One ${land} less`} disabled={count === 0} onClick={() => set(count - 1)}>-</Button>
              <Button aria-label={`One ${land} more`} onClick={() => set(count + 1)}>+</Button>
            </div>
          );
        })}
        <div className="mtg-controls">
          <Button tooltip="Sets the free lands so that the deck has 40 cards, in the colors of its cards." disabled={rows.length === 0} onClick={() => setDraft(fillWithLands(draft))}>Fill up with lands</Button>
          <Button color="good" disabled={disabled || !draft.name.trim() || size === 0} onClick={save}>Save the deck</Button>
          <Button onClick={onClose}>Close without saving</Button>
        </div>
      </section>
      <CardDetails card={hovered} src={hovered && cardImageUrl(assetBaseUrl, hovered.scryfallId, 'normal')} />
    </div>
  );
}

/** The player's decks, and the place to build them. */
export function Decks({ home, page, deck, ask, assetBaseUrl, disabled, onHover }: {
  home: HomeView;
  page: CardPageView | null;
  /** A deck the server just answered with. */
  deck: DeckDetailView | null;
  ask: Ask;
  assetBaseUrl?: string | null;
  disabled: boolean;
  onHover: (card: CardView) => void;
}) {
  const [editing, setEditing] = useState<DeckDetailView | null>(null);
  const [colors, setColors] = useState<string[]>([]);
  const [deleting, setDeleting] = useState<string | null>(null);
  const [waiting, setWaiting] = useState(false);
  const [saved, setSaved] = useState<DeckDetailView | null>(null);
  useEffect(() => {
    if (!deck) return;
    if (waiting) {
      setWaiting(false);
      setEditing(deck);
    } else if (editing) {
      setEditing(null);
      setSaved(deck);
    }
  }, [deck]);
  const edit = (request: Record<string, unknown>) => { setSaved(null); setWaiting(true); ask(request); };
  if (editing) return <DeckEditor start={editing} home={home} page={page} ask={ask} assetBaseUrl={assetBaseUrl} disabled={disabled} onClose={() => setEditing(null)} />;
  const decks = home.decks ?? [];
  return (
    <section aria-label="Your decks">
      <h2>Your decks</h2>
      {saved && <NoticeBox>{saved.name} is saved.{saved.problem ? ` It can't be played yet. ${saved.problem}` : ''}</NoticeBox>}
      <div className="mtg-stages">
        {decks.map(one => (
          <div key={one.id} className={`mtg-stage ${one.active ? 'mtg-stage-next' : ''}`}>
            {one.card && <CardTile card={one.card} assetBaseUrl={assetBaseUrl} className="mtg-card-large" onHover={onHover} />}
            <strong>{one.name}</strong>
            <span>{several(one.size ?? 0, 'card')} <ColorDots colors={one.colors} /></span>
            {one.problem ? <span className="mtg-stage-text mtg-short">{one.problem}</span> : null}
            {one.active ? <span className="mtg-badge">You play with this</span> : <Button color="good" disabled={disabled || Boolean(one.problem)} onClick={() => ask({ do: 'use_deck', deck: one.id })}>Play with it</Button>}
            {deleting === one.id ? (
              <div className="mtg-controls">
                <Button color="bad" disabled={disabled} onClick={() => { setDeleting(null); ask({ do: 'delete_deck', deck: one.id }); }}>Yes, delete</Button>
                <Button onClick={() => setDeleting(null)}>Keep</Button>
              </div>
            ) : (
              <div className="mtg-controls">
                <Button disabled={disabled} onClick={() => edit({ do: 'deck', deck: one.id })}>Change</Button>
                <Button onClick={() => setDeleting(one.id ?? null)}>Delete</Button>
              </div>
            )}
          </div>
        ))}
      </div>
      <h3>New deck</h3>
      <p>The game can build one from the best cards you own. Pick up to two colors for it, or none to leave that to the game too.</p>
      <div className="mtg-controls">
        {Object.keys(BASICS).map(color => {
          const picked = colors.includes(color);
          return (
            <button key={color} type="button" aria-label={BASICS[color]} aria-pressed={picked} className={`mtg-color mtg-mana-${color} ${picked ? 'mtg-color-picked' : ''}`}
              onClick={() => setColors(picked ? colors.filter(one => one !== color) : [...colors, color].slice(-2))}>{color}</button>
          );
        })}
        <Button color="good" disabled={disabled} onClick={() => edit({ do: 'auto_deck', colors })}>Build one for me</Button>
        <Button disabled={disabled} onClick={() => { setSaved(null); setEditing({ id: '', name: `Deck ${decks.length + 1}`, cards: [] }); }}>Start with an empty deck</Button>
      </div>
    </section>
  );
}
