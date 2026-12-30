import type { CSSProperties, KeyboardEventHandler, MouseEventHandler, PointerEventHandler } from 'react';
import { Button } from 'tgui-core/components';
import { backImage, cardImageUrl, useCardArt } from './art';
import type { CombatOutcome, MinBlockerStatus } from './combat';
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
  minBlockers,
  blockOrder,
  outcome,
  dimmed,
  dropTarget,
  dragging,
  linked,
  onTable,
  tracked,
  pile,
  back,
  className = '',
  style,
  onClick,
  onHover,
  onLeave,
  onPointerDown,
  onContextMenu,
  onAuxClick,
  onKeyDown,
}: {
  card: BattlefieldCardView;
  assetBaseUrl?: string | null;
  usable?: boolean;
  attacking?: boolean;
  blocking?: boolean;
  selected?: boolean;
  badge?: string;
  minBlockers?: MinBlockerStatus | null;
  blockOrder?: string;
  outcome?: CombatOutcome | null;
  dimmed?: boolean;
  dropTarget?: boolean;
  dragging?: boolean;
  linked?: boolean;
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
  onLeave?: () => void;
  onPointerDown?: PointerEventHandler<HTMLButtonElement>;
  onContextMenu?: MouseEventHandler<HTMLButtonElement>;
  onAuxClick?: MouseEventHandler<HTMLButtonElement>;
  onKeyDown?: KeyboardEventHandler<HTMLButtonElement>;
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
    dimmed ? 'mtg-card-dimmed' : '',
    dropTarget ? 'mtg-card-drop-target' : '',
    dragging ? 'mtg-card-dragging' : '',
    linked ? 'mtg-card-linked' : '',
    className,
  ].filter(Boolean).join(' ');

  return (
    <button
      ref={art.ref}
      type="button"
      className={classes}
      style={hidden ? { ...style, backgroundImage: backImage(assetBaseUrl, back) } : style}
      onClick={onClick}
      onPointerDown={onPointerDown}
      onContextMenu={onContextMenu}
      onAuxClick={onAuxClick}
      onKeyDown={onKeyDown}
      onMouseEnter={() => onHover(card)}
      onMouseLeave={onLeave}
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
      <CardMarks card={card} badge={badge} pile={pile} minBlockers={minBlockers} blockOrder={blockOrder} outcome={outcome} onTable={onTable} />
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
  dropTarget,
  onGraveyard,
  exileCount,
  onExile,
  commandCount = 0,
  onCommand,
  onRevealHand,
  playableInGraveyard = 0,
  playableInExile = 0,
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
  dropTarget?: boolean;
  onGraveyard: () => void;
  exileCount?: number;
  onExile?: () => void;
  commandCount?: number;
  onCommand?: () => void;
  onRevealHand?: () => void;
  playableInGraveyard?: number;
  playableInExile?: number;
}) {
  const life = player.life ?? 0;
  const counts = player.counts ?? {};
  const shownExileCount = exileCount ?? counts.exile ?? 0;
  const changes = useChanges(life);
  const spot = (name: string) => `${name}:${player.seat}`;
  const cmdrEntries = Object.entries(player.commanderDamage ?? {}).filter(([, dmg]) => dmg > 0);
  const maxCmdr = cmdrEntries.reduce((best, [, dmg]) => Math.max(best, dmg), 0);
  const restrictedMana = (player.manaPool?.restricted ?? []).filter(entry => entry.amount > 0);
  const handRevealed = !own && Boolean(player.hand?.length);
  return (
    <div
      className={`mtg-hud ${isActive ? 'mtg-hud-active' : ''} ${dropTarget ? 'mtg-hud-drop-target' : ''}`}
      data-drop-seat={player.seat}
    >
      <div className="mtg-hud-identity">
        <span key={changes} data-spot={spot('life')} className={`mtg-life ${life <= 5 ? 'mtg-life-low' : ''} ${changes ? 'mtg-changed' : ''}`} title="Life">{life}</span>
        <strong>{player.name || 'Player'}</strong>
        {isActive && <span className="mtg-badge">{own ? 'Your turn' : 'Their turn'}</span>}
        {hasPriority && <span className="mtg-badge">Deciding</span>}
        {own && isActive && typeof player.landsPlayed === 'number' && player.landsPlayed === 0 && (
          <span className="mtg-badge mtg-badge-land-ready" title="You have not played a land yet this turn.">Land drop</span>
        )}
        {player.lost ? <span className="mtg-badge">Out of the game</span> : null}
        {onPick && <Button selected={picked} onClick={onPick}>Choose {player.name || 'this player'}</Button>}
      </div>
      <div className="mtg-counters">
        {(player.poison ?? 0) > 0 && <span className="mtg-badge">Poison: {player.poison}</span>}
        {(player.energy ?? 0) > 0 && <span className="mtg-badge">Energy: {player.energy}</span>}
        {(player.speed ?? 0) > 0 && <span className="mtg-badge">Speed: {player.speed}</span>}
        {(player.ring ?? 0) > 0 && <span className="mtg-badge mtg-badge-status" title={`The Ring has tempted this player ${player.ring} time(s).`}>Ring {player.ring}</span>}
        {player.blessed ? <span className="mtg-badge mtg-badge-status" title="This player has the city's blessing.">City's Blessing</span> : null}
        {player.storied ? <span className="mtg-badge mtg-badge-status" title="This player is storied.">Storied</span> : null}
        {cmdrEntries.length > 0 && (
          <span
            className={`mtg-badge ${maxCmdr >= 15 ? 'mtg-badge-danger' : 'mtg-badge-status'}`}
            title={cmdrEntries.map(([id, dmg]) => `Commander #${id}: ${dmg} combat damage`).join(', ')}
          >
            Cmdr: {maxCmdr}
          </span>
        )}
        {MANA_KEYS.map(symbol => player.manaPool?.[symbol]
          ? <span key={symbol} className={`mtg-mana-pip mtg-mana-${symbol}`} title="Unspent mana">{symbol}: {player.manaPool[symbol]}</span>
          : null)}
        {restrictedMana.map((entry, idx) => {
          const onlyText = Array.isArray(entry.only) ? entry.only.join(', ') : (entry.only || 'restricted');
          const tip = `Restricted mana: ${entry.amount} ${entry.type} (${onlyText}${entry.stays ? ', does not empty' : ''})`;
          return (
            <span key={`r-${idx}`} className={`mtg-mana-pip mtg-mana-${entry.type} mtg-mana-restricted`} title={tip}>
              {entry.type}*: {entry.amount}
            </span>
          );
        })}
      </div>
      <div className="mtg-zone-counts">
        <span className="mtg-badge mtg-badge-backs" data-spot={spot('library')}><Backs count={counts.library ?? 0} back={player.back} assetBaseUrl={assetBaseUrl} />Library: {counts.library ?? 0}</span>
        {handRevealed && onRevealHand ? (
          <span data-spot={spot('hand')}>
            <Button onClick={onRevealHand} tooltip="View revealed hand">Hand: {counts.hand ?? player.hand?.length ?? 0} (revealed)</Button>
          </span>
        ) : (
          <span className="mtg-badge mtg-badge-backs" data-spot={spot('hand')}>{!own && <Backs count={counts.hand ?? 0} back={player.back} assetBaseUrl={assetBaseUrl} fanned />}Hand: {counts.hand ?? 0}</span>
        )}
        <span data-spot={spot('graveyard')}>
          <Button disabled={!(player.graveyard?.length)} className={playableInGraveyard > 0 ? 'mtg-zone-playable' : undefined} onClick={onGraveyard}>
            Graveyard: {counts.graveyard ?? 0}{playableInGraveyard > 0 ? ` (${playableInGraveyard} playable)` : ''}
          </Button>
        </span>
        <span data-spot={spot('exile')}>
          {onExile && shownExileCount > 0 ? (
            <Button className={playableInExile > 0 ? 'mtg-zone-playable' : undefined} onClick={onExile}>
              Exile: {shownExileCount}{playableInExile > 0 ? ` (${playableInExile} playable)` : ''}
            </Button>
          ) : (
            <span className="mtg-badge">Exile: {shownExileCount}</span>
          )}
        </span>
        {commandCount > 0 && onCommand && (
          <span data-spot={spot('command')}>
            <Button onClick={onCommand}>Command: {commandCount}</Button>
          </span>
        )}
      </div>
    </div>
  );
}
