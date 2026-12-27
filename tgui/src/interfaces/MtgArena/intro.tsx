import { useState } from 'react';
import { Button } from 'tgui-core/components';
import { CardTile } from './cards';
import { ColorDots, useKeys } from './parts';
import type { CardView, StarterView } from './types';

const PAGES: { title: string; lines: string[]; card?: boolean }[] = [
  { title: 'How to win', lines: [
    'You and your opponent start with 20 life each. Whoever has no life left loses the game.',
    'You bring a deck of at least 40 cards and start with seven of them in your hand. At the start of each of your turns you draw another one.',
  ] },
  { title: 'Lands and mana', card: true, lines: [
    'Lands pay for everything else. You can play one land in each of your turns.',
    'The symbols in the top corner of a card say what it costs. A 2 and a tree is one green mana and two more of any color, so three lands, one of them a Forest.',
    'Click a card with a green edge to play it. Your lands are tapped to pay for it, and are ready again in your next turn.',
  ] },
  { title: 'Creatures', card: true, lines: [
    'Creatures fight for you. The numbers in the bottom corner are the damage a creature deals and the damage it can take in one turn.',
    'A new creature has to wait until your next turn before it can attack. It can block at once.',
  ] },
  { title: 'Attacking and blocking', lines: [
    'In your turn, pick which creatures attack. In your opponent\'s turn, pick which of your creatures block, and whom.',
    'An attacker that nobody blocks takes life from the player. One that is blocked fights the blocker instead.',
    'A creature that attacked is tapped and cannot block until your next turn.',
  ] },
  { title: 'Winning cards', lines: [
    'Win solo battles to earn packs and points. There is a free pack every day too.',
    'Put your new cards into your deck, or let the game build one from the best cards you have.',
    'A tip under each question helps you in games against the computer.',
  ] },
];

/** What a beginner has to know, one page at a time. */
export function HowToPlay({ onDone, done, card, assetBaseUrl }: { onDone: () => void; done: string; card?: CardView | null; assetBaseUrl?: string | null }) {
  const [page, setPage] = useState(0);
  const last = page === PAGES.length - 1;
  const next = () => last ? onDone() : setPage(page + 1);
  useKeys({ Enter: next, ArrowRight: next, ArrowLeft: page > 0 && (() => setPage(page - 1)), Escape: onDone });
  return (
    <section className="mtg-intro" aria-label="How to play">
      <span className="mtg-dim">{page + 1} of {PAGES.length}</span>
      <h2>{PAGES[page].title}</h2>
      {PAGES[page].card && card && <CardTile card={card} assetBaseUrl={assetBaseUrl} className="mtg-card-large" onHover={() => {}} />}
      {PAGES[page].lines.map(line => <p key={line}>{line}</p>)}
      <div className="mtg-controls">
        <Button disabled={page === 0} onClick={() => setPage(page - 1)}>Back</Button>
        <Button color="good" onClick={next}>{last ? done : 'Next'}</Button>
        {!last && <Button onClick={onDone}>Skip</Button>}
      </div>
    </section>
  );
}

/** The five starter decks, of which a new player gets one. */
export function StarterPick({ starters, assetBaseUrl, disabled, onPick, onHover }: {
  starters: StarterView[];
  assetBaseUrl?: string | null;
  disabled: boolean;
  onPick: (starter: string) => void;
  onHover: (card: CardView) => void;
}) {
  return (
    <section aria-label="Starter decks">
      <h2>Pick your first deck</h2>
      <p>Its cards are yours to keep. You can win the cards of the others later.</p>
      <div className="mtg-stages">
        {starters.map(starter => (
          <div key={starter.id} className="mtg-stage">
            {starter.card && <CardTile card={starter.card} assetBaseUrl={assetBaseUrl} className="mtg-card-large" onHover={onHover} />}
            <strong>{starter.name}</strong>
            <ColorDots colors={starter.colors} />
            <span className="mtg-stage-text">{starter.text}</span>
            <Button color="good" disabled={disabled} onClick={() => starter.id && onPick(starter.id)}>Take this deck</Button>
          </div>
        ))}
      </div>
    </section>
  );
}
