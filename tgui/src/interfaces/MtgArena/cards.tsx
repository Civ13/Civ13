import { useState } from 'react';
import type { CSSProperties } from 'react';
import { Button } from 'tgui-core/components';
import type { BattlefieldCardView, CardView, PlayerView } from './types';

const MANA_KEYS = ['W', 'U', 'B', 'R', 'G', 'C', 'S'] as const;
const SAFE_SCRYFALL_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The address of a card's picture, or null when there is none to show. */
export function cardImageUrl(assetBaseUrl: string | null | undefined, scryfallId: string | null | undefined, size: 'small' | 'normal' = 'small', face: 'front' | 'back' = 'front'): string | null {
  if (!assetBaseUrl || !scryfallId || !SAFE_SCRYFALL_ID.test(scryfallId)) return null;
  return `${assetBaseUrl.replace(/\/+$/, '')}/${size}/${face}/${scryfallId.toLowerCase()}.webp`;
}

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
  className?: string;
  style?: CSSProperties;
  onClick?: () => void;
  onHover: (card: CardView) => void;
}) {
  const [failed, setFailed] = useState<string | null>(null);
  const url = cardImageUrl(assetBaseUrl, card.scryfallId, 'small', card.transformed ? 'back' : 'front');
  const src = url === failed ? null : url;
  const counters = Object.entries(card.counters ?? {}).filter(([kind, count]) => count && kind !== 'loyalty');
  const classes = [
    'mtg-card',
    card.tapped ? 'mtg-card-tapped' : '',
    isLand(card) && typeof card.power !== 'number' ? 'mtg-card-land' : '',
    usable ? 'mtg-card-playable' : '',
    attacking ? 'mtg-card-attacking' : '',
    blocking ? 'mtg-card-blocking' : '',
    selected ? 'mtg-card-selected' : '',
    className,
  ].filter(Boolean).join(' ');

  return (
    <button
      type="button"
      className={classes}
      style={style}
      onClick={onClick}
      onMouseEnter={() => onHover(card)}
      onFocus={() => onHover(card)}
      aria-label={cardName(card)}
      aria-pressed={selected || undefined}
    >
      {src ? (
        <img className="mtg-card-art" src={src} alt="" draggable={false} onError={() => setFailed(src)} />
      ) : (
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
