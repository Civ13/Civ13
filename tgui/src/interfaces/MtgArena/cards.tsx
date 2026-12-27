import type { CSSProperties } from 'react';
import { Button } from 'tgui-core/components';
import { cardImageUrl, useCardArt } from './art';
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
  className?: string;
  style?: CSSProperties;
  onClick?: () => void;
  onHover: (card: CardView) => void;
}) {
  const land = isLand(card) && typeof card.power !== 'number';
  // A land on the table is too low for a whole card, so it shows its painting; the panel at the side shows the card.
  const size = land && onTable ? 'art_crop' : 'small';
  const art = useCardArt<HTMLButtonElement>(cardImageUrl(assetBaseUrl, card.scryfallId, size, card.transformed ? 'back' : 'front'));
  const counters = Object.entries(card.counters ?? {}).filter(([kind, count]) => count && kind !== 'loyalty');
  const classes = [
    'mtg-card',
    card.tapped ? 'mtg-card-tapped' : '',
    land ? 'mtg-card-land' : '',
    art.shown ? 'mtg-card-pictured' : '',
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
      style={style}
      onClick={onClick}
      onMouseEnter={() => onHover(card)}
      onFocus={() => onHover(card)}
      aria-label={cardName(card)}
      aria-pressed={selected || undefined}
    >
      {art.src && <img key={art.src} className="mtg-card-art" src={art.src} alt="" decoding="async" draggable={false} onLoad={art.onLoad} onError={art.onError} />}
      {(!art.shown || size === 'art_crop') && (
        <div className="mtg-card-fallback">
          <div className="mtg-card-name">{cardName(card)}</div>
          <div className="mtg-card-cost">{card.manaCost || ''}</div>
          <div className="mtg-card-type">{card.typeLine || (card.types ?? []).join(' ')}</div>
          <div className="mtg-card-text">{card.text || ''}</div>
        </div>
      )}
      <div className="mtg-card-chips">
        {badge && <span className="mtg-chip mtg-chip-badge">{badge}</span>}
        {card.tapped ? <span className="mtg-chip">Tapped</span> : null}
        {card.sick && typeof card.power === 'number' ? <span className="mtg-chip mtg-chip-sick" title="It came under its player's control this turn, so it cannot attack yet.">New</span> : null}
        {counters.slice(0, 2).map(([kind, count]) => (
          <span key={kind} className="mtg-chip mtg-chip-counter">{count}x {kind}</span>
        ))}
      </div>
      {typeof card.power === 'number' && typeof card.toughness === 'number' ? (
        <span className={`mtg-card-pt ${(card.damage ?? 0) > 0 ? 'mtg-card-pt-damaged' : ''}`}>
          {card.power}/{card.toughness}{(card.damage ?? 0) > 0 ? ` (-${card.damage})` : ''}
        </span>
      ) : typeof card.loyalty === 'number' ? <span className="mtg-card-pt" title="Loyalty">{card.loyalty}</span> : null}
    </button>
  );
}

export function PlayerHud({
  player,
  isActive,
  own,
  hasPriority,
  onPick,
  picked,
  onGraveyard,
}: {
  player: PlayerView;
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
  return (
    <div className={`mtg-hud ${isActive ? 'mtg-hud-active' : ''}`}>
      <div className="mtg-hud-identity">
        <span className={`mtg-life ${life <= 5 ? 'mtg-life-low' : ''}`} title="Life">{life}</span>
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
        <span className="mtg-badge">Library: {counts.library ?? 0}</span>
        <span className="mtg-badge">Hand: {counts.hand ?? 0}</span>
        <Button disabled={!(player.graveyard?.length)} onClick={onGraveyard}>Graveyard: {counts.graveyard ?? 0}</Button>
        <span className="mtg-badge">Exile: {counts.exile ?? 0}</span>
      </div>
    </div>
  );
}
