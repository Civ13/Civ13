import { useEffect, useState } from 'react';
import { Button } from 'tgui-core/components';
import { cardImageUrl } from './art';
import { backImage } from './backs';
import { CardTile } from './cards';
import { type Ask, COLORS, CardDetails, ColorPicker, DoneList, timeLeft, useKeys } from './parts';
import type { HomeView, OwnedCardView, PackView } from './types';

/** A pack that was just opened, whose cards are turned over one by one. */
export function OpenedPack({ pack, back, assetBaseUrl, onClose, again }: { pack: PackView; back?: string | null; assetBaseUrl?: string | null; onClose: () => void; again?: () => void }) {
  const cards = pack.cards ?? [];
  const [turned, setTurned] = useState<number[]>([]);
  const [shown, setShown] = useState<OwnedCardView | null>(null);
  useEffect(() => { setTurned([]); setShown(null); }, [pack]);
  const all = turned.length === cards.length;
  const turn = (at: number) => {
    setTurned(before => before.includes(at) ? before : [...before, at]);
    setShown(cards[at]);
  };
  const next = () => {
    const at = cards.findIndex((_, index) => !turned.includes(index));
    if (at < 0) onClose();
    else turn(at);
  };
  useKeys({ ' ': next, Enter: next, Escape: () => all ? onClose() : setTurned(cards.map((_, at) => at)) });
  return (
    <div className="mtg-split">
      <section aria-label="Opened pack">
        <div className="mtg-title-row">
          <h2>{pack.set}: {COLORS[pack.color ?? ''] ?? 'a'} pack</h2>
          {all && <DoneList done={pack.done} />}
        </div>
        <div className="mtg-pack">
          {cards.map((card, at) => turned.includes(at) ? (
            <CardTile key={at} card={card} assetBaseUrl={assetBaseUrl} className={`mtg-card-large mtg-rarity-${card.rarity}`} badge={card.isNew ? 'New' : undefined} onHover={setShown} onClick={() => setShown(card)} />
          ) : (
            <button key={at} type="button" className="mtg-card mtg-card-large mtg-card-back" style={{ backgroundImage: backImage(back) }} aria-label={`Turn over card ${at + 1}`} onClick={() => turn(at)} />
          ))}
        </div>
        <div className="mtg-controls">
          {all ? (
            <>
              <Button color="good" onClick={onClose}>Done</Button>
              {again && <Button onClick={again}>Open another</Button>}
            </>
          ) : (
            <>
              <Button color="good" onClick={next}>Turn over the next (Space)</Button>
              <Button onClick={() => setTurned(cards.map((_, at) => at))}>Turn over all (Esc)</Button>
            </>
          )}
        </div>
      </section>
      <CardDetails card={shown} src={shown && cardImageUrl(assetBaseUrl, shown.scryfallId, 'normal')} />
    </div>
  );
}

/** Where packs are opened: the free one of the day, won ones, and those bought with points. */
export function Packs({ home, ask, disabled }: { home: HomeView; ask: Ask; disabled: boolean }) {
  const sets = home.sets ?? [];
  const [code, setCode] = useState('');
  const [color, setColor] = useState('');
  const set = sets.find(one => one.code === code) ?? sets[0];
  if (!set) return <p>There are no packs right now.</p>;
  const open = (how: string) => ask({ do: 'open_pack', with: how, set: set.code, color });
  const free = (home.freePackIn ?? 0) <= 0;
  const price = set.price ?? 0;
  return (
    <section aria-label="Packs">
      <h2>Open a pack</h2>
      {sets.length > 1 && (
        <label>Set: <select value={set.code} onChange={event => { setCode(event.target.value); setColor(''); }}>
          {sets.map(one => <option key={one.code} value={one.code}>{one.name}</option>)}
        </select></label>
      )}
      <p>{sets.length > 1 ? '' : `${set.name}. `}All cards of a pack have the same color. Pick the one your deck needs.</p>
      <ColorPicker colors={set.colors ?? []} picked={color} onPick={setColor} all="Surprise me" />
      <div className="mtg-offers">
        <div className="mtg-panel mtg-offer">
          <h3>Free pack</h3>
          <p>{free ? 'Today\'s pack is ready.' : `The next one is ready in ${timeLeft(home.freePackIn ?? 0)}.`}</p>
          <Button color="good" disabled={disabled || !free} onClick={() => open('free')}>Open it</Button>
        </div>
        <div className="mtg-panel mtg-offer">
          <h3>Packs you won</h3>
          <p>{home.packs ? `You have ${home.packs} to open.` : 'Win solo battles and reach goals to get more.'}</p>
          <Button color="good" disabled={disabled || !home.packs} onClick={() => open('won')}>Open one</Button>
        </div>
        <div className="mtg-panel mtg-offer">
          <h3>Buy a pack</h3>
          <p>It costs {price} points. You have {home.points ?? 0}.</p>
          <Button disabled={disabled || (home.points ?? 0) < price} onClick={() => open('points')}>Buy and open</Button>
        </div>
      </div>
    </section>
  );
}
