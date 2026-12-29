import type { CSSProperties } from 'react';
import { Button } from 'tgui-core/components';
import { backImage, cardImageUrl, useCardArt } from './art';
import { CardMarks, cardNotes, useChanges } from './marks';
import type { BattlefieldCardView, CardView, PlayerView } from './types';

const MANA_KEYS = ['W', 'U', 'B', 'R', 'G', 'C', 'S'] as const;

export function isLand(card: CardView): boolean {
  return Boolean(card.types?.some(type => type.toLowerCase() === 'land'));
}

export function cardName(card: CardView): string {
  return card.name || (card.faceDown ? 'Face-down card' : 'Unknown card');
}

export function CardTile({
  card,
  assetBaseUrl,
  usable,
  attacking,
  blocking,
  selected,
  badge,
  onTable,
  tracked,
  pile,
  back,
  className = '',
  style,
  onClick,
  onHover,
}: {
  card: BattlefieldCardView;
  assetBaseUrl?: string | null;
  usable?: boolean;
  attacking?: boolean;
  blocking?: boolean;
  selected?: boolean;
  badge?: string;
  onTable?: boolean;
  /** Whether it is one of the cards of the game, whose way over the table is shown. */
  tracked?: boolean;
  /** How many cards lie in the pile it is on top of. */
  pile?: number;
  /** The back of its owner's cards, for one that lies face down. */
  back?: string | null;
  className?: string;
  style?: CSSProperties;
  onClick?: () => void;
  onHover: (card: CardView) => void;
}) {
  const land = isLand(card) && typeof card.power !== 'number';
  // A land on the table is too low for a whole card, so it shows its painting; the panel at the side shows the card.
  const size = land && onTable ? 'art_crop' : 'small';
  const art = useCardArt<HTMLButtonElement>(cardImageUrl(assetBaseUrl, card.scryfallId, size, card.transformed ? 'back' : 'front'));
  // A land is turned only a little, since it is wide and low already.
  const turned = Boolean(card.tapped && onTable && !land);
  const hidden = Boolean(card.faceDown && !art.shown);
  const over = useChanges(`${card.name} ${card.transformed} ${card.faceDown}`);
  const classes = [
    'mtg-card',
    card.tapped ? 'mtg-card-tapped' : '',
    turned ? 'mtg-card-turned' : '',
    card.counters?.stun ? 'mtg-card-stunned' : '',
    card.frozen ? 'mtg-card-frozen' : '',
    card.keywords?.some(keyword => keyword.toLowerCase() === 'flying') && onTable ? 'mtg-card-flying' : '',
    over ? `mtg-card-over-${over % 2}` : '',
    land ? 'mtg-card-land' : '',
    art.shown ? 'mtg-card-pictured' : '',
    hidden ? 'mtg-card-facedown' : '',
    usable ? 'mtg-card-playable' : '',
    attacking ? 'mtg-card-attacking' : '',
    blocking ? 'mtg-card-blocking' : '',
    selected ? 'mtg-card-selected' : '',
    className,
  ].filter(Boolean).join(' ');

  return (
    <button
      ref={art.ref}
      type="button"
      className={classes}
      style={hidden ? { ...style, backgroundImage: backImage(assetBaseUrl, back) } : style}
      onClick={onClick}
      onMouseEnter={() => onHover(card)}
      onFocus={() => onHover(card)}
      aria-label={cardName(card)}
      aria-description={[...cardNotes(card).map(({ label }) => label), ...(pile ? [`${pile} in this pile`] : [])].join(', ') || undefined}
      data-card={tracked ? card.id : undefined}
      aria-pressed={selected || undefined}
    >
      {art.src && <img ref={art.imgRef} key={art.imgKey} className="mtg-card-art" src={art.src} alt="" decoding="async" draggable={false} onLoad={art.onLoad} onError={art.onError} />}
      {(!art.shown || size === 'art_crop') && (
        <div className="mtg-card-fallback">
          <div className="mtg-card-name">{cardName(card)}</div>
          <div className="mtg-card-cost">{card.manaCost || ''}</div>
          <div className="mtg-card-type">{card.typeLine || (card.types ?? []).join(' ')}</div>
          <div className="mtg-card-text">{card.text || ''}</div>
        </div>
      )}
      <CardMarks card={card} badge={badge} pile={pile} />
    </button>
  );
}

/** The cards a player holds or draws from, face down: a few of them stand for all. */
function Backs({ count, back, assetBaseUrl, fanned }: { count: number; back?: string | null; assetBaseUrl?: string | null; fanned?: boolean }) {
  return (
    <span className={fanned ? 'mtg-backs mtg-backs-fanned' : 'mtg-backs'} aria-hidden="true">
      {Array.from({ length: Math.min(count, fanned ? 3 : 2) }, (_, at) => <span key={at} style={{ backgroundImage: backImage(assetBaseUrl, back) }} />)}
    </span>
  );
}

export function PlayerHud({
  player,
  assetBaseUrl,
  isActive,
  own,
  hasPriority,
  onPick,
  picked,
  onGraveyard,
}: {
  player: PlayerView;
  assetBaseUrl?: string | null;
  isActive: boolean;
  /** Whether this is the player who looks at the window. */
  own: boolean;
  hasPriority: boolean;
  /** Set while this player can be picked, for example as a target. */
  onPick?: () => void;
  picked?: boolean;
  onGraveyard: () => void;
}) {
  const life = player.life ?? 0;
  const counts = player.counts ?? {};
  const changes = useChanges(life);
  const spot = (name: string) => `${name}:${player.seat}`;
  return (
    <div className={`mtg-hud ${isActive ? 'mtg-hud-active' : ''}`}>
      <div className="mtg-hud-identity">
        <span key={changes} data-spot={spot('life')} className={`mtg-life ${life <= 5 ? 'mtg-life-low' : ''} ${changes ? 'mtg-changed' : ''}`} title="Life">{life}</span>
        <strong>{player.name || 'Player'}</strong>
        {isActive && <span className="mtg-badge">{own ? 'Your turn' : 'Their turn'}</span>}
        {hasPriority && <span className="mtg-badge">Deciding</span>}
        {player.lost ? <span className="mtg-badge">Out of the game</span> : null}
        {onPick && <Button selected={picked} onClick={onPick}>Choose {player.name || 'this player'}</Button>}
      </div>
      <div className="mtg-counters">
        {(player.poison ?? 0) > 0 && <span className="mtg-badge">Poison: {player.poison}</span>}
        {(player.energy ?? 0) > 0 && <span className="mtg-badge">Energy: {player.energy}</span>}
        {(player.speed ?? 0) > 0 && <span className="mtg-badge">Speed: {player.speed}</span>}
        {MANA_KEYS.map(symbol => player.manaPool?.[symbol]
          ? <span key={symbol} className={`mtg-mana-pip mtg-mana-${symbol}`} title="Unspent mana">{symbol}: {player.manaPool[symbol]}</span>
          : null)}
      </div>
      <div className="mtg-zone-counts">
        <span className="mtg-badge mtg-badge-backs" data-spot={spot('library')}><Backs count={counts.library ?? 0} back={player.back} assetBaseUrl={assetBaseUrl} />Library: {counts.library ?? 0}</span>
        <span className="mtg-badge mtg-badge-backs" data-spot={spot('hand')}>{!own && <Backs count={counts.hand ?? 0} back={player.back} assetBaseUrl={assetBaseUrl} fanned />}Hand: {counts.hand ?? 0}</span>
        <span data-spot={spot('graveyard')}><Button disabled={!(player.graveyard?.length)} onClick={onGraveyard}>Graveyard: {counts.graveyard ?? 0}</Button></span>
        <span className="mtg-badge" data-spot={spot('exile')}>Exile: {counts.exile ?? 0}</span>
      </div>
    </div>
  );
}
