import { useEffect, useState } from 'react';
import { Button } from 'tgui-core/components';
import { backImage, cardImageUrl, useCardArt } from './art';
import { type Ask, BASICS, CardDetails, several } from './parts';
import type { HomeView, LookView, LooksView, OwnedCardView, UnlockedView } from './types';

type Kind = 'back' | 'lands';

const keyOf = (look: LookView | undefined) => look && `${look.kind}:${look.id}`;

/** Backs and lands in a row of words: "the card back Compass and the lands Quiet Country". */
export function looksNamed(looks: UnlockedView[]): string {
  const names = looks.map(({ kind, name }) => `${kind === 'back' ? 'the card back' : 'the lands'} ${name}`);
  const last = names.pop();
  return `${names.length ? `${names.join(', ')} and ` : ''}${last}`;
}

/** What was just unlocked, in a sentence; empty when that is nothing. */
export const unlockedText = (unlocked?: UnlockedView[]): string =>
  unlocked?.length ? `You unlocked ${looksNamed(unlocked)}. Choose what you play with under Backs and lands.` : '';

/** One land of a set, small. Its name stands in for a picture that is not there. */
function LandPicture({ card, assetBaseUrl }: { card: OwnedCardView; assetBaseUrl?: string | null }) {
  const art = useCardArt<HTMLSpanElement>(cardImageUrl(assetBaseUrl, card.scryfallId, 'small'));
  return (
    <span ref={art.ref} className={`mtg-look-land ${art.shown ? 'mtg-card-pictured' : ''}`}>
      {art.src && <img ref={art.imgRef} key={art.imgKey} className="mtg-card-art" src={art.src} alt="" decoding="async" draggable={false} onLoad={art.onLoad} onError={art.onError} />}
      {!art.shown && card.name}
    </span>
  );
}

/** Card backs and lands to choose from, and how to unlock the others. */
export function Looks({ home, looks, ask, assetBaseUrl, disabled }: { home: HomeView; looks: LooksView | null; ask: Ask; assetBaseUrl?: string | null; disabled: boolean }) {
  const [kind, setKind] = useState<Kind>('back');
  const [picked, setPicked] = useState<string | null>(null);
  const [land, setLand] = useState<string | null>(null);
  // What was new when this was opened stays marked until it is closed.
  const [fresh, setFresh] = useState<string[]>([]);
  useEffect(() => ask({ do: 'looks' }), []);
  useEffect(() => {
    const more = (looks?.looks ?? []).filter(look => look.isNew).map(look => keyOf(look)!);
    if (more.length) setFresh(before => [...new Set([...before, ...more])]);
  }, [looks]);
  if (!looks) return <p>One moment.</p>;

  const all = looks.looks ?? [];
  const list = all.filter(look => look.kind === kind);
  const lands = Object.values(looks.lands ?? {});
  /** How many lands have these pictures, or whether the cards have this back. */
  const inUse = (look: LookView) => look.kind === 'back' ? Number(looks.back === look.id) : lands.filter(one => one === look.id).length;
  const whole = (look: LookView) => inUse(look) >= (look.kind === 'back' ? 1 : lands.length);
  const look = list.find(one => keyOf(one) === picked) ?? list.find(whole) ?? list.find(inUse) ?? list[0];
  const card = look?.cards?.find(one => one.name === land) ?? look?.cards?.[0] ?? null;
  const status = (one: LookView) => {
    if (whole(one)) return 'In use';
    if (inUse(one)) return `In use for ${several(inUse(one), 'land')}`;
    if (one.owned) return 'Unlocked';
    return one.price ? `${one.price} points` : `${one.progress ?? 0} of ${one.goal ?? 0}`;
  };
  const freshOf = (of: Kind) => fresh.filter(one => one.startsWith(`${of}:`)).length;
  const kinds: [Kind, string][] = [['back', 'Card backs'], ['lands', 'Lands']];

  return (
    <div className="mtg-split">
      <section aria-label="Backs and lands">
        <div className="mtg-title-row">
          <div className="mtg-controls">
            {kinds.map(([one, label]) => <Button key={one} selected={kind === one} onClick={() => { setKind(one); setPicked(null); setLand(null); }}>{label}{freshOf(one) ? ` (${freshOf(one)} new)` : ''}</Button>)}
          </div>
          <span className="mtg-dim">You have {list.filter(one => one.owned).length} of {list.length}. Everyone at the table sees the ones you use.</span>
        </div>
        <div className={kind === 'back' ? 'mtg-looks' : 'mtg-looks mtg-looks-lands'}>
          {list.map(one => (
            <button key={one.id} type="button" className={`mtg-look ${one.owned ? '' : 'mtg-look-locked'} ${inUse(one) ? 'mtg-look-used' : ''}`} aria-pressed={one === look} aria-label={`${one.name}, ${status(one)}`}
              onClick={() => setPicked(keyOf(one)!)}>
              {kind === 'back'
                ? <span className="mtg-look-back" style={{ backgroundImage: backImage(assetBaseUrl, one.picture) }} />
                : <span className="mtg-look-lands">{one.cards?.map(each => <LandPicture key={each.name} card={each} assetBaseUrl={assetBaseUrl} />)}</span>}
              <strong>{one.name}</strong>
              <span className="mtg-dim">{status(one)}</span>
              {fresh.includes(keyOf(one)!) && <span className="mtg-badge mtg-look-new">New</span>}
            </button>
          ))}
        </div>
      </section>
      {look && (
        <CardDetails card={kind === 'lands' ? card : null} src={kind === 'lands' ? card && cardImageUrl(assetBaseUrl, card.scryfallId, 'normal') : null}
          instead={kind === 'back' ? <div className="mtg-look-large" style={{ backgroundImage: backImage(assetBaseUrl, look.picture, 'normal') }} /> : undefined}>
          {kind === 'lands' && (
            <div className="mtg-controls" role="group" aria-label="Look at">
              {Object.entries(BASICS).map(([color, name]) => <button key={name} type="button" title={name} aria-label={name} aria-pressed={card?.name === name} className={`mtg-color mtg-mana-${color} ${card?.name === name ? 'mtg-color-picked' : ''}`} onClick={() => setLand(name)}>{color}</button>)}
            </div>
          )}
          <div className="mtg-preview-meta">
            <strong>{look.name}</strong>
            <div>{look.owned ? status(look) : look.how}</div>
            {!look.owned && Boolean(look.goal) && (
              <>
                <div className="mtg-bar"><div style={{ width: `${100 * Math.min(1, (look.progress ?? 0) / look.goal!)}%` }} /></div>
                <span className="mtg-dim">{look.progress ?? 0} of {look.goal}</span>
              </>
            )}
            {!look.owned && Boolean(look.price) && <span className="mtg-dim">You have {home.points ?? 0}.</span>}
          </div>
          <div className="mtg-controls">
            {!look.owned ? (look.price ? <Button color="good" disabled={disabled || (home.points ?? 0) < look.price} onClick={() => ask({ do: 'buy_look', look: keyOf(look) })}>Buy for {look.price} points</Button> : null)
              : kind === 'back' ? <Button color="good" disabled={disabled || whole(look)} onClick={() => ask({ do: 'use_back', back: look.id })}>Use this back</Button>
                : (
                  <>
                    <Button color="good" disabled={disabled || whole(look)} onClick={() => ask({ do: 'use_lands', lands: look.id })}>Use for all lands</Button>
                    {card?.name && <Button disabled={disabled || looks.lands?.[card.name] === look.id} onClick={() => ask({ do: 'use_lands', lands: look.id, land: card.name })}>Only for {card.name}</Button>}
                  </>
                )}
          </div>
        </CardDetails>
      )}
    </div>
  );
}
