import { useMemo, useState } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';
import type { ScreenProps } from '../../types';
import { useMtgTransport } from './transport';
import type {
  BattlefieldCardView,
  CardView,
  GameEvent,
  GameView,
  LegalAbilityAction,
  LegalPlayAction,
  MtgArenaData,
  PlayerView,
} from './types';
import './MtgArena.scss';

const PHASES = [
  { key: 'untap', label: 'Untap' },
  { key: 'upkeep', label: 'Upkeep' },
  { key: 'draw', label: 'Draw' },
  { key: 'main1', label: 'Main 1' },
  { key: 'combat_begin', label: 'Combat' },
  { key: 'declare_attackers', label: 'Attack' },
  { key: 'declare_blockers', label: 'Block' },
  { key: 'combat_damage', label: 'Damage' },
  { key: 'main2', label: 'Main 2' },
  { key: 'end', label: 'End' },
] as const;

const MANA_KEYS = ['W', 'U', 'B', 'R', 'G', 'C', 'S'] as const;
const SAFE_SCRYFALL_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function cardImageUrl(assetBaseUrl: string, scryfallId: string | undefined, size: 'small' | 'normal' = 'small', face: 'front' | 'back' = 'front'): string | null {
  if (!scryfallId || !SAFE_SCRYFALL_ID.test(scryfallId)) return null;
  const base = (assetBaseUrl || '/mtg/cards').replace(/\/+$/, '');
  return `${base}/${size}/${face}/${scryfallId.toLowerCase()}.webp`;
}

function isLand(card: CardView): boolean {
  return Boolean(card.types?.some(t => t.toLowerCase() === 'land'));
}

function formatCounters(counters: Record<string, number> | undefined): [string, number][] {
  if (!counters) return [];
  return Object.entries(counters).filter(([, count]) => typeof count === 'number' && count !== 0);
}

function CardTile({
  card,
  assetBaseUrl,
  playable,
  attacking,
  blocking,
  selected,
  className = '',
  style,
  onClick,
  onHover,
}: {
  card: BattlefieldCardView;
  assetBaseUrl: string;
  playable?: boolean;
  attacking?: boolean;
  blocking?: boolean;
  selected?: boolean;
  className?: string;
  style?: React.CSSProperties;
  onClick?: () => void;
  onHover?: (card: CardView) => void;
}) {
  const [imgFailed, setImgFailed] = useState(false);
  const src = imgFailed ? null : cardImageUrl(assetBaseUrl, card.scryfallId, 'small', card.transformed ? 'back' : 'front');
  const counters = formatCounters(card.counters);
  const hasPt = typeof card.power === 'number' && typeof card.toughness === 'number';
  const classes = [
    'mtg-card',
    card.tapped ? 'mtg-card-tapped' : '',
    playable ? 'mtg-card-playable' : '',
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
      onMouseEnter={() => onHover?.(card)}
      onFocus={() => onHover?.(card)}
      aria-label={card.name || 'Card'}
    >
      {src ? (
        <img
          className="mtg-card-art"
          src={src}
          alt={card.name || 'Card'}
          draggable={false}
          onError={() => setImgFailed(true)}
        />
      ) : (
        <div className="mtg-card-fallback">
          <div className="mtg-card-name">{card.faceDown ? 'Face-Down Card' : (card.name || 'Unknown Card')}</div>
          <div>{card.manaCost || ''}</div>
          <div>{(card.types ?? []).join(' ')}</div>
        </div>
      )}
      <div className="mtg-card-chips">
        {card.sick && <span className="mtg-chip mtg-chip-sick">Sick</span>}
        {card.attachedTo ? <span className="mtg-chip">Att #{card.attachedTo}</span> : null}
        {counters.slice(0, 2).map(([kind, count]) => (
          <span key={kind} className="mtg-chip mtg-chip-counter">{count} {kind}</span>
        ))}
        {(card.keywords ?? []).slice(0, 1).map(kw => (
          <span key={kw} className="mtg-chip">{kw}</span>
        ))}
      </div>
      {hasPt && (
        <span className={`mtg-card-pt ${(card.damage ?? 0) > 0 ? 'mtg-card-pt-damaged' : ''}`}>
          {card.power}/{card.toughness}{(card.damage ?? 0) > 0 ? ` (-${card.damage})` : ''}
        </span>
      )}
    </button>
  );
}

function PlayerHud({
  player,
  isActive,
  hasPriority,
  onInspectZone,
}: {
  player: PlayerView;
  isActive: boolean;
  hasPriority: boolean;
  onInspectZone: (zone: 'graveyard', player: PlayerView) => void;
}) {
  const life = player.life ?? 20;
  const mana = player.manaPool ?? {};
  const counts = player.counts ?? {};
  return (
    <div className={`mtg-hud ${isActive ? 'mtg-hud-active' : ''}`}>
      <div className="mtg-hud-identity">
        <span className={`mtg-life ${life <= 5 ? 'mtg-life-low' : ''}`} title="Life total">{life}</span>
        <div>
          <strong>{player.name || `Seat ${player.seat ?? 0}`}</strong>
          <div>
            {isActive && <span className="mtg-badge">Active Turn</span>}{' '}
            {hasPriority && <span className="mtg-badge">Priority</span>}
            {player.lost && <span className="mtg-badge">Eliminated</span>}
          </div>
        </div>
      </div>

      <div className="mtg-counters">
        {(player.poison ?? 0) > 0 && <span className="mtg-badge">Poison: {player.poison}</span>}
        {(player.energy ?? 0) > 0 && <span className="mtg-badge">Energy: {player.energy}</span>}
        {(player.speed ?? 0) > 0 && <span className="mtg-badge">Speed: {player.speed}</span>}
      </div>

      <div className="mtg-mana-pool" aria-label="Mana pool">
        {MANA_KEYS.map(symbol => {
          const amount = mana[symbol] ?? 0;
          if (!amount) return null;
          return <span key={symbol} className={`mtg-mana-pip mtg-mana-${symbol}`}>{symbol}:{amount}</span>;
        })}
      </div>

      <div className="mtg-zone-counts">
        <span className="mtg-badge">Lib: {counts.library ?? 0}</span>
        <span className="mtg-badge">Hand: {counts.hand ?? (player.hand?.length ?? 0)}</span>
        <Button onClick={() => onInspectZone('graveyard', player)}>
          GY: {counts.graveyard ?? (player.graveyard?.length ?? 0)}
        </Button>
        <span className="mtg-badge">Exile: {counts.exile ?? 0}</span>
      </div>
    </div>
  );
}

export function MtgArena({ data, act, interactive }: ScreenProps<MtgArenaData>) {
  const [liveView, setLiveView] = useState<GameView | null>(null);
  const [liveEvents, setLiveEvents] = useState<GameEvent[]>([]);
  const [transportError, setTransportError] = useState<string | null>(null);
  const [hovered, setHovered] = useState<CardView | null>(null);
  const [selectedAttackers, setSelectedAttackers] = useState<number[]>([]);
  const [selectedBlockers, setSelectedBlockers] = useState<Record<number, number>>({});
  const [activeBlockerId, setActiveBlockerId] = useState<number | null>(null);
  const [choicePicks, setChoicePicks] = useState<string[]>([]);
  const [focusedOppSeat, setFocusedOppSeat] = useState<number | null>(null);
  const [damageAlloc, setDamageAlloc] = useState<Record<string, number>>({});
  const [orderList, setOrderList] = useState<string[] | null>(null);
  const [confirmConcede, setConfirmConcede] = useState(false);
  const [graveyardViewer, setGraveyardViewer] = useState<PlayerView | null>(null);

  const view = liveView ?? data.view ?? null;
  const events = liveEvents.length ? liveEvents : (data.events ?? []);
  const assetBaseUrl = data.assetBaseUrl || '/mtg/cards';

  const transport = useMtgTransport(act, interactive, {
    wsUrl: data.wsUrl,
    matchId: data.matchId ?? view?.matchId ?? null,
    sessionTicket: data.sessionTicket,
    onView: nextView => {
      setLiveView(nextView);
      setTransportError(null);
    },
    onEvents: batch => {
      setLiveEvents(prev => [...prev, ...batch].slice(-40));
    },
    onError: msg => setTransportError(msg),
  });

  const players = view?.players ?? [];
  const viewerSeat = view?.viewerSeat ?? 0;
  const selfPlayer = players.find(p => p.seat === viewerSeat) ?? players[0] ?? null;
  const opponents = useMemo(
    () => players.filter(p => p.seat !== (selfPlayer?.seat ?? 0)),
    [players, selfPlayer?.seat],
  );
  const opponentPlayer = useMemo(() => {
    if (opponents.length === 0) return null;
    if (focusedOppSeat !== null) {
      const found = opponents.find(p => p.seat === focusedOppSeat);
      if (found) return found;
    }
    return opponents.find(p => p.seat === view?.activeSeat) ?? opponents[0];
  }, [opponents, focusedOppSeat, view?.activeSeat]);

  const battlefield = view?.battlefield ?? [];
  const opponentBoard = useMemo(
    () => battlefield.filter(c => c.controller === opponentPlayer?.seat),
    [battlefield, opponentPlayer?.seat],
  );
  const selfBoard = useMemo(
    () => battlefield.filter(c => c.controller === selfPlayer?.seat),
    [battlefield, selfPlayer?.seat],
  );

  const playableById = useMemo(() => {
    const map = new Map<number, LegalPlayAction>();
    for (const p of view?.legalActions?.plays ?? []) {
      if (typeof p.id === 'number') map.set(p.id, p);
    }
    return map;
  }, [view?.legalActions?.plays]);

  const abilitiesById = useMemo(() => {
    const map = new Map<number, LegalAbilityAction[]>();
    for (const ab of view?.legalActions?.abilities ?? []) {
      if (typeof ab.id !== 'number') continue;
      const arr = map.get(ab.id) ?? [];
      arr.push(ab);
      map.set(ab.id, arr);
    }
    return map;
  }, [view?.legalActions?.abilities]);

  if (data.offline || !view) {
    return (
      <div className="mtg-lobby">
        <h2>{data.tableName || 'MTGPocket Arena'}</h2>
        {data.offline ? (
          <NoticeBox>{data.statusMessage || 'MTGPocket sidecar is currently offline. Try again shortly.'}</NoticeBox>
        ) : (
          <NoticeBox>{data.statusMessage || 'No active match at this table yet.'}</NoticeBox>
        )}
        {data.isGuest ? (
          <NoticeBox>Guest accounts may play practice matches only. Verify your BYOND account for ranked and persistent collections.</NoticeBox>
        ) : null}
        <div className="mtg-controls">
          <Button disabled={!interactive || Boolean(data.offline)} onClick={() => transport.createMatch('practice')}>
            Start Practice Match
          </Button>
          <Button disabled={!interactive || Boolean(data.offline) || Boolean(data.isGuest)} onClick={() => transport.createMatch('table')}>
            Host Table Match
          </Button>
          <Button disabled={!interactive || Boolean(data.offline)} onClick={() => transport.joinMatch()}>
            Join Match
          </Button>
          <Button disabled={!interactive || Boolean(data.offline)} onClick={() => transport.spectateMatch()}>
            Spectate
          </Button>
          <Button disabled={!interactive} onClick={() => transport.refresh()}>
            Refresh
          </Button>
        </div>
      </div>
    );
  }

  const seq = view.seq ?? 0;
  const attackCandidates = new Set(view.legalActions?.attackCandidates ?? []);
  const blockCandidates = view.legalActions?.blockCandidates ?? {};
  const attackingIds = new Set((view.combat?.attackers ?? []).map(a => a.id).filter((id): id is number => typeof id === 'number'));
  const blockingIds = new Set((view.combat?.blockers ?? []).map(b => b.blockerId).filter((id): id is number => typeof id === 'number'));
  const pendingChoice = view.pendingChoice ?? null;
  const viewerOwnsChoice = Boolean(pendingChoice && pendingChoice.seat === view.viewerSeat);

  const handleHandClick = (card: CardView) => {
    if (!interactive || typeof card.id !== 'number') return;
    const play = playableById.get(card.id);
    if (!play) return;
    if (play.how === 'land' || isLand(card)) {
      transport.sendCommand({ type: 'play_land', expectedSeq: seq, objectId: card.id });
    } else {
      transport.sendCommand({ type: 'cast', expectedSeq: seq, objectId: card.id, how: play.how });
    }
  };

  const handleSelfPermanentClick = (card: BattlefieldCardView) => {
    if (!interactive || typeof card.id !== 'number') return;
    if (view.decision === 'attack' && attackCandidates.has(card.id)) {
      setSelectedAttackers(prev => prev.includes(card.id!) ? prev.filter(id => id !== card.id) : [...prev, card.id!]);
      return;
    }
    if (view.decision === 'block' && Object.prototype.hasOwnProperty.call(blockCandidates, String(card.id))) {
      setActiveBlockerId(prev => prev === card.id ? null : card.id!);
      return;
    }
    const abilities = abilitiesById.get(card.id);
    if (abilities && abilities.length > 0) {
      transport.sendCommand({
        type: 'activate',
        expectedSeq: seq,
        objectId: card.id,
        abilityIndex: abilities[0].index ?? 0,
      });
    }
  };

  const handleOpponentPermanentClick = (card: BattlefieldCardView) => {
    if (!interactive || typeof card.id !== 'number') return;
    if (view.decision === 'block' && activeBlockerId !== null) {
      const legalTargets = blockCandidates[String(activeBlockerId)] ?? [];
      if (legalTargets.includes(card.id)) {
        setSelectedBlockers(prev => ({ ...prev, [activeBlockerId]: card.id! }));
        setActiveBlockerId(null);
      }
    }
  };

  const handleConfirmAttackers = () => {
    const oppTarget = `p:${opponentPlayer?.seat ?? 1}`;
    transport.sendCommand({
      type: 'declare_attackers',
      expectedSeq: seq,
      attackers: selectedAttackers.map(id => ({ id, target: oppTarget })),
    });
    setSelectedAttackers([]);
  };

  const handleConfirmBlockers = () => {
    const blockers = Object.entries(selectedBlockers).map(([blockerId, attackerId]) => ({
      blockerId: Number(blockerId),
      attackerIds: [attackerId],
    }));
    transport.sendCommand({ type: 'declare_blockers', expectedSeq: seq, blockers });
    setSelectedBlockers({});
    setActiveBlockerId(null);
  };

  const handleSubmitChoice = (selection: string[] | string) => {
    transport.sendCommand({
      type: 'choose',
      expectedSeq: seq,
      choiceId: pendingChoice?.id,
      selection,
    });
    setChoicePicks([]);
  };

  const previewCard = hovered ?? selfPlayer?.hand?.[0] ?? selfBoard[0] ?? opponentBoard[0] ?? null;
  const previewSrc = previewCard ? cardImageUrl(assetBaseUrl, previewCard.scryfallId, 'normal', previewCard.transformed ? 'back' : 'front') : null;
  const selfHand = selfPlayer?.hand ?? [];

  return (
    <div className="mtg-arena" data-transport={transport.mode}>
      <div className="mtg-arena-main">
        {transportError && <NoticeBox>{transportError}</NoticeBox>}
        {view.stage === 'over' && (
          <NoticeBox>
            Match complete. Winner: {view.winner === selfPlayer?.seat ? (selfPlayer?.name || 'You') : (opponentPlayer?.name || `Seat ${view.winner}`)}.
          </NoticeBox>
        )}

        {opponents.length > 1 && (
          <div className="mtg-opponents-strip" aria-label="Commander opponents">
            {opponents.map(opp => {
              const isFocused = opp.seat === opponentPlayer?.seat;
              return (
                <button
                  key={opp.seat}
                  type="button"
                  className={`mtg-opponent-tab ${isFocused ? 'mtg-opponent-tab-active' : ''} ${opp.lost ? 'mtg-opponent-tab-lost' : ''}`}
                  onClick={() => setFocusedOppSeat(opp.seat ?? null)}
                >
                  <strong>{opp.name || `Seat ${opp.seat}`}</strong>
                  <span> · {opp.life ?? 40} HP</span>
                  {view.activeSeat === opp.seat && <span> ★</span>}
                  {opp.lost && <span> (Out)</span>}
                </button>
              );
            })}
          </div>
        )}

        {opponentPlayer && (
          <PlayerHud
            player={opponentPlayer}
            isActive={view.activeSeat === opponentPlayer.seat}
            hasPriority={view.prioritySeat === opponentPlayer.seat}
            onInspectZone={(_, p) => setGraveyardViewer(p)}
          />
        )}

        <div className="mtg-battlefield" aria-label="Battlefield">
          <div className="mtg-board-half" aria-label="Opponent battlefield">
            <div className="mtg-board-row">
              {opponentBoard.filter(isLand).map(card => (
                <CardTile key={card.id} card={card} assetBaseUrl={assetBaseUrl} onHover={setHovered} />
              ))}
            </div>
            <div className="mtg-board-row">
              {opponentBoard.filter(c => !isLand(c)).map(card => (
                <CardTile
                  key={card.id}
                  card={card}
                  assetBaseUrl={assetBaseUrl}
                  attacking={typeof card.id === 'number' && attackingIds.has(card.id)}
                  onClick={() => handleOpponentPermanentClick(card)}
                  onHover={setHovered}
                />
              ))}
            </div>
          </div>

          {((view.combat?.attackers?.length ?? 0) > 0 || (view.combat?.blockers?.length ?? 0) > 0) && (
            <div className="mtg-combat-strip" aria-label="Combat assignments">
              <svg className="mtg-combat-svg" viewBox="0 0 320 34" role="img" aria-label="Combat arrows">
                <defs>
                  <marker id="mtg-arrow-atk" markerWidth="6" markerHeight="6" refX="5" refY="3" orient="auto">
                    <path d="M0,0 L6,3 L0,6 Z" fill="#e06c75" />
                  </marker>
                  <marker id="mtg-arrow-blk" markerWidth="6" markerHeight="6" refX="5" refY="3" orient="auto">
                    <path d="M0,0 L6,3 L0,6 Z" fill="#61afef" />
                  </marker>
                </defs>
                {(view.combat?.attackers ?? []).slice(0, 6).map((atk, idx) => (
                  <line
                    key={`svg-atk-${atk.id ?? idx}`}
                    x1={20 + idx * 48}
                    y1="28"
                    x2={36 + idx * 48}
                    y2="6"
                    stroke="#e06c75"
                    strokeWidth="2"
                    markerEnd="url(#mtg-arrow-atk)"
                  />
                ))}
                {(view.combat?.blockers ?? []).slice(0, 6).map((blk, idx) => (
                  <line
                    key={`svg-blk-${blk.blockerId ?? idx}`}
                    x1={28 + idx * 48}
                    y1="6"
                    x2={20 + idx * 48}
                    y2="28"
                    stroke="#61afef"
                    strokeWidth="2"
                    strokeDasharray="3 2"
                    markerEnd="url(#mtg-arrow-blk)"
                  />
                ))}
              </svg>
              {(view.combat?.attackers ?? []).map(atk => (
                <span key={`atk-${atk.id}`}>
                  Attacker #{atk.id} -&gt; {atk.target}{atk.blocked ? ' (blocked)' : ''}
                </span>
              ))}
              {(view.combat?.blockers ?? []).map(blk => (
                <span key={`blk-${blk.blockerId}`}>
                  Blocker #{blk.blockerId} blocks {(blk.attackerIds ?? []).map(id => `#${id}`).join(', ')}
                </span>
              ))}
            </div>
          )}

          <hr className="mtg-board-divider" />

          <div className="mtg-board-half" aria-label="Your battlefield">
            <div className="mtg-board-row">
              {selfBoard.filter(c => !isLand(c)).map(card => {
                const id = card.id ?? -1;
                const isSelectableAtk = view.decision === 'attack' && attackCandidates.has(id);
                const isSelectableBlk = view.decision === 'block' && Object.prototype.hasOwnProperty.call(blockCandidates, String(id));
                const hasAbility = (abilitiesById.get(id)?.length ?? 0) > 0;
                return (
                  <CardTile
                    key={id}
                    card={card}
                    assetBaseUrl={assetBaseUrl}
                    playable={hasAbility || isSelectableAtk || isSelectableBlk}
                    attacking={attackingIds.has(id) || selectedAttackers.includes(id)}
                    blocking={blockingIds.has(id) || Boolean(selectedBlockers[id])}
                    selected={activeBlockerId === id || selectedAttackers.includes(id)}
                    onClick={() => handleSelfPermanentClick(card)}
                    onHover={setHovered}
                  />
                );
              })}
            </div>
            <div className="mtg-board-row">
              {selfBoard.filter(isLand).map(card => {
                const id = card.id ?? -1;
                const hasAbility = (abilitiesById.get(id)?.length ?? 0) > 0;
                return (
                  <CardTile
                    key={id}
                    card={card}
                    assetBaseUrl={assetBaseUrl}
                    playable={hasAbility}
                    onClick={() => handleSelfPermanentClick(card)}
                    onHover={setHovered}
                  />
                );
              })}
            </div>
          </div>
        </div>

        <div className="mtg-phase-bar">
          <div className="mtg-steps" aria-label="Turn steps">
            <span className="mtg-badge">Turn {view.turn ?? 1}</span>
            {PHASES.map(phase => (
              <span key={phase.key} className={`mtg-step ${view.step === phase.key ? 'mtg-step-active' : ''}`}>
                {phase.label}
              </span>
            ))}
          </div>

          <div className="mtg-controls">
            <Button
              disabled={!interactive}
              selected={selfPlayer?.autoPass === false}
              onClick={() => transport.sendCommand({ type: 'set_auto_pass', expectedSeq: seq, enabled: selfPlayer?.autoPass === false })}
            >
              {selfPlayer?.autoPass === false ? 'Full Control: ON' : 'Auto-Pass'}
            </Button>

            {view.decision === 'attack' && (
              <Button disabled={!interactive} onClick={handleConfirmAttackers}>
                Confirm Attackers ({selectedAttackers.length})
              </Button>
            )}

            {view.decision === 'block' && (
              <Button disabled={!interactive} onClick={handleConfirmBlockers}>
                Confirm Blockers ({Object.keys(selectedBlockers).length})
              </Button>
            )}

            <Button
              disabled={!interactive || !view.legalActions?.canPass}
              onClick={() => transport.sendCommand({ type: 'pass', expectedSeq: seq })}
            >
              Pass Priority
            </Button>

            <Button
              disabled={!interactive || !view.legalActions?.canPass}
              onClick={() => transport.sendCommand({ type: 'set_auto_pass', expectedSeq: seq, enabled: true })}
            >
              Pass Turn
            </Button>

            {!confirmConcede ? (
              <Button disabled={!interactive || view.stage === 'over'} onClick={() => setConfirmConcede(true)}>
                Concede
              </Button>
            ) : (
              <Button
                disabled={!interactive}
                onClick={() => {
                  setConfirmConcede(false);
                  transport.sendCommand({ type: 'concede', expectedSeq: seq });
                }}
              >
                Confirm Concede
              </Button>
            )}
          </div>
        </div>

        {selfPlayer && (
          <PlayerHud
            player={selfPlayer}
            isActive={view.activeSeat === selfPlayer.seat}
            hasPriority={view.prioritySeat === selfPlayer.seat}
            onInspectZone={(_, p) => setGraveyardViewer(p)}
          />
        )}

        <div className="mtg-hand" aria-label="Your hand">
          {selfHand.length === 0 ? (
            <span className="mtg-badge">Hand is empty</span>
          ) : (
            selfHand.map((card, index) => {
              const mid = (selfHand.length - 1) / 2;
              const angle = (index - mid) * 3.5;
              const lift = Math.abs(index - mid) * 3;
              const playable = typeof card.id === 'number' && playableById.has(card.id);
              return (
                <CardTile
                  key={card.id ?? index}
                  card={card}
                  assetBaseUrl={assetBaseUrl}
                  playable={playable}
                  className="mtg-hand-card"
                  style={{ transform: `rotate(${angle}deg) translateY(${lift}px)` }}
                  onClick={() => handleHandClick(card)}
                  onHover={setHovered}
                />
              );
            })
          )}
        </div>
      </div>

      <aside className="mtg-sidebar">
        <div className="mtg-panel">
          <h3>Card Preview</h3>
          {previewCard ? (
            <>
              {previewSrc && (
                <img className="mtg-preview-img" src={previewSrc} alt={previewCard.name || 'Card preview'} draggable={false} />
              )}
              <div className="mtg-preview-meta">
                <strong>{previewCard.faceDown ? 'Face-Down Card' : (previewCard.name || 'Unknown')}</strong>{' '}
                <span>{previewCard.manaCost || ''}</span>
                <div>{previewCard.typeLine || (previewCard.types ?? []).join(' ')}</div>
                {previewCard.oracleText && <div>{previewCard.oracleText}</div>}
              </div>
            </>
          ) : (
            <div className="mtg-preview-meta">Hover any card to inspect it.</div>
          )}
        </div>

        <div className="mtg-panel">
          <h3>Stack ({view.stack?.length ?? 0})</h3>
          <div className="mtg-stack-list">
            {(view.stack ?? []).length === 0 ? (
              <span className="mtg-badge">Stack is empty</span>
            ) : (
              [...(view.stack ?? [])].reverse().map(item => (
                <div key={item.stackId ?? item.objectId} className="mtg-stack-item">
                  <strong>{item.label || 'Ability'}</strong>
                  {item.kicked && <span className="mtg-badge">Kicked</span>}
                  {item.copy && <span className="mtg-badge">Copy</span>}
                  {item.targets?.length ? <div>Targets: {item.targets.join(', ')}</div> : null}
                  {item.text && <div>{item.text}</div>}
                </div>
              ))
            )}
          </div>
        </div>

        <div className="mtg-panel">
          <h3>Match Feed ({transport.mode === 'ws' ? 'Live WS' : 'TGUI'})</h3>
          <div className="mtg-log-list">
            {events.map((ev, i) => (
              <div key={`ev-${ev.seq ?? i}`} className="mtg-log-line">
                [{ev.type}] {ev.summary || ''}
              </div>
            ))}
            {(view.recentLog ?? []).map((line, i) => (
              <div key={`log-${i}`} className="mtg-log-line">{line}</div>
            ))}
          </div>
        </div>
      </aside>

      {pendingChoice && (
        viewerOwnsChoice ? (
          <div className="mtg-modal-backdrop" role="dialog" aria-modal="true" aria-label={pendingChoice.prompt || 'Decision required'}>
            <div className="mtg-modal">
              <h3>{pendingChoice.prompt || `Decision: ${pendingChoice.type}`}</h3>

              {pendingChoice.type === 'combat_damage' ? (() => {
                const totalPower = pendingChoice.attackerPower ?? 0;
                const blockers = pendingChoice.blockers ?? [];
                const targets = [
                  ...blockers.map(b => ({ key: `o:${b.id}`, label: `${b.name || `Blocker #${b.id}`} (${b.toughness ?? '?'} T, ${b.damage ?? 0} dmg)` })),
                  ...(pendingChoice.trample && pendingChoice.defenderTarget
                    ? [{ key: pendingChoice.defenderTarget, label: `Trample -> ${pendingChoice.defenderTarget}` }]
                    : []),
                ];
                const assignedSum = targets.reduce((sum, t) => sum + (damageAlloc[t.key] ?? 0), 0);
                const remaining = totalPower - assignedSum;
                return (
                  <div className="mtg-damage-allocator">
                    <div className="mtg-badge">
                      {pendingChoice.attackerName || `Attacker #${pendingChoice.attackerId}`}: assign {totalPower} damage ({remaining} remaining)
                    </div>
                    {targets.map(t => {
                      const val = damageAlloc[t.key] ?? 0;
                      return (
                        <div key={t.key} className="mtg-damage-row">
                          <span>{t.label}</span>
                          <div className="mtg-controls">
                            <Button disabled={!interactive || val <= 0} onClick={() => setDamageAlloc(prev => ({ ...prev, [t.key]: Math.max(0, (prev[t.key] ?? 0) - 1) }))}>-</Button>
                            <span className="mtg-badge">{val}</span>
                            <Button disabled={!interactive || remaining <= 0} onClick={() => setDamageAlloc(prev => ({ ...prev, [t.key]: (prev[t.key] ?? 0) + 1 }))}>+</Button>
                          </div>
                        </div>
                      );
                    })}
                    <Button
                      disabled={!interactive || remaining !== 0}
                      onClick={() => {
                        const assignments: Record<string, number> = {};
                        for (const t of targets) {
                          assignments[t.key] = damageAlloc[t.key] ?? 0;
                        }
                        transport.sendCommand({
                          type: 'assign_combat_damage',
                          expectedSeq: seq,
                          choiceId: pendingChoice.id,
                          assignments,
                        });
                        setDamageAlloc({});
                      }}
                    >
                      Confirm Damage Division
                    </Button>
                  </div>
                );
              })() : (pendingChoice.type === 'trigger_order' || pendingChoice.type === 'replacement_order') ? (() => {
                const rawItems = pendingChoice.items ?? pendingChoice.options ?? [];
                const defaultOrder = rawItems.map((it, idx) => it.id ?? String(idx));
                const currentOrder = orderList && orderList.length === defaultOrder.length ? orderList : defaultOrder;
                const byId = new Map(rawItems.map((it, idx) => [it.id ?? String(idx), it.label ?? it.id ?? String(idx)]));
                const move = (from: number, to: number) => {
                  if (to < 0 || to >= currentOrder.length) return;
                  const next = [...currentOrder];
                  const [moved] = next.splice(from, 1);
                  next.splice(to, 0, moved);
                  setOrderList(next);
                };
                return (
                  <div className="mtg-order-list">
                    {currentOrder.map((id, idx) => (
                      <div key={id} className="mtg-order-row">
                        <span>{idx + 1}. {byId.get(id) ?? id}</span>
                        <div className="mtg-controls">
                          <Button disabled={!interactive || idx === 0} onClick={() => move(idx, idx - 1)}>Up</Button>
                          <Button disabled={!interactive || idx === currentOrder.length - 1} onClick={() => move(idx, idx + 1)}>Down</Button>
                        </div>
                      </div>
                    ))}
                    <Button
                      disabled={!interactive}
                      onClick={() => {
                        handleSubmitChoice(currentOrder);
                        setOrderList(null);
                      }}
                    >
                      Confirm Order
                    </Button>
                  </div>
                );
              })() : pendingChoice.type === 'commander_return' ? (
                <div className="mtg-choice-options">
                  <Button disabled={!interactive} onClick={() => handleSubmitChoice('command')}>
                    Return {pendingChoice.commanderName || 'Commander'} to Command Zone
                  </Button>
                  <Button disabled={!interactive} onClick={() => handleSubmitChoice('stay')}>
                    Leave in {pendingChoice.destination || 'zone'}
                  </Button>
                </div>
              ) : pendingChoice.type === 'soulbond_pair' ? (
                <div className="mtg-choice-options">
                  {(pendingChoice.options ?? []).map((opt, idx) => (
                    <Button key={opt.id ?? idx} disabled={!interactive} onClick={() => handleSubmitChoice(opt.id ?? String(idx))}>
                      Pair with {opt.label || opt.id}
                    </Button>
                  ))}
                  <Button disabled={!interactive} onClick={() => handleSubmitChoice('decline')}>
                    Decline Soulbond
                  </Button>
                </div>
              ) : (
                <>
                  <div className="mtg-choice-options">
                    {(pendingChoice.options ?? []).map((opt, idx) => {
                      const id = opt.id ?? String(idx);
                      const picked = choicePicks.includes(id);
                      return (
                        <Button
                          key={id}
                          selected={picked}
                          disabled={!interactive}
                          onClick={() => {
                            if ((pendingChoice.max ?? 1) <= 1) {
                              handleSubmitChoice(id);
                              return;
                            }
                            setChoicePicks(prev => prev.includes(id) ? prev.filter(x => x !== id) : [...prev, id]);
                          }}
                        >
                          {opt.label || id}
                        </Button>
                      );
                    })}
                    {(pendingChoice.cards ?? []).map(card => {
                      const id = String(card.id ?? card.name ?? '');
                      const picked = choicePicks.includes(id);
                      return (
                        <CardTile
                          key={id}
                          card={card}
                          assetBaseUrl={assetBaseUrl}
                          selected={picked}
                          onHover={setHovered}
                          onClick={() => {
                            if ((pendingChoice.max ?? 1) <= 1) {
                              handleSubmitChoice(id);
                              return;
                            }
                            setChoicePicks(prev => prev.includes(id) ? prev.filter(x => x !== id) : [...prev, id]);
                          }}
                        />
                      );
                    })}
                  </div>
                  {(pendingChoice.max ?? 1) > 1 && (
                    <Button
                      disabled={!interactive || choicePicks.length < (pendingChoice.min ?? 0)}
                      onClick={() => handleSubmitChoice(choicePicks)}
                    >
                      Confirm Selection ({choicePicks.length})
                    </Button>
                  )}
                </>
              )}
            </div>
          </div>
        ) : (
          <div className="mtg-badge" style={{ position: 'absolute', top: 14, right: 290 }}>
            Waiting on opponent ({pendingChoice.type})...
          </div>
        )
      )}

      {graveyardViewer && (
        <div className="mtg-modal-backdrop" role="dialog" aria-modal="true" aria-label="Graveyard">
          <div className="mtg-modal">
            <h3>{graveyardViewer.name || `Seat ${graveyardViewer.seat}`} Graveyard</h3>
            <div className="mtg-choice-options">
              {(graveyardViewer.graveyard ?? []).length === 0 ? (
                <span className="mtg-badge">Graveyard is empty</span>
              ) : (
                (graveyardViewer.graveyard ?? []).map((card, i) => (
                  <CardTile key={card.id ?? i} card={card} assetBaseUrl={assetBaseUrl} onHover={setHovered} />
                ))
              )}
            </div>
            <Button onClick={() => setGraveyardViewer(null)}>Close</Button>
          </div>
        </div>
      )}
    </div>
  );
}
