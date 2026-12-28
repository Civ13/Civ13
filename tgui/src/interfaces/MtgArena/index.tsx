import { type CSSProperties, useEffect, useRef, useState } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';
import type { ScreenProps } from '../../types';
import { Arrows, arrowsOf } from './arrows';
import { cardImageUrl } from './art';
import { CardTile, PlayerHud, cardName, isLand } from './cards';
import { MtgLobby } from './lobby';
import { type Draft, PromptBar, draftKey, newDraft, pick, toggleBlock } from './prompt';
import { cardNotes } from './marks';
import { useMotion } from './motion';
import { unlockedText } from './looks';
import { DoneList, prize } from './parts';
import { pileLands, pileStep } from './piles';
import { Stage } from './stage';
import { useMtgTransport } from './transport';
import type { BattlefieldCardView, CardView, GameMove, GameView, MtgArenaData, PromptOption } from './types';
import './MtgArena.scss';
import './motion.scss';

/** The steps of a turn, as the server names them. */
const STEPS: { label: string; steps: string[] }[] = [
  { label: 'Untap', steps: ['untap'] },
  { label: 'Upkeep', steps: ['upkeep'] },
  { label: 'Draw', steps: ['draw'] },
  { label: 'Main 1', steps: ['main1'] },
  { label: 'Combat', steps: ['combat'] },
  { label: 'Attack', steps: ['attackers'] },
  { label: 'Block', steps: ['blockers'] },
  { label: 'Damage', steps: ['first_strike', 'damage', 'end_combat'] },
  { label: 'Main 2', steps: ['main2'] },
  { label: 'End', steps: ['end', 'cleanup'] },
];

type CardAction = { id: number; label: string; move: GameMove };

/** Everything the player may do with a card now, by its id. */
function cardActions(view: GameView): Map<number, CardAction[]> {
  const actions = new Map<number, CardAction[]>();
  if (view.prompt?.kind !== 'priority') return actions;
  const add = (action: CardAction) => actions.set(action.id, [...(actions.get(action.id) ?? []), action]);
  for (const play of view.legalActions?.plays ?? []) {
    if (typeof play.id !== 'number') continue;
    const label = `Play ${play.label || 'this card'}${play.castCost ? ` for ${play.castCost}` : ''}`;
    add({ id: play.id, label, move: { type: 'play', cardId: play.id, how: play.how ?? '' } });
  }
  for (const ability of view.legalActions?.abilities ?? []) {
    if (typeof ability.objectId !== 'number' || typeof ability.index !== 'number') continue;
    add({ id: ability.objectId, label: ability.label || 'Use its ability', move: { type: 'use', objectId: ability.objectId, index: ability.index } });
  }
  return actions;
}

export function MtgArena({ data, act, interactive }: ScreenProps<MtgArenaData>) {
  const [view, setView] = useState<GameView | null>(data.view ?? null);
  const [error, setError] = useState<string | null>(null);
  const [hovered, setHovered] = useState<CardView | null>(null);
  const [draft, setDraft] = useState<Draft | null>(null);
  const [opponentSeat, setOpponentSeat] = useState<number | null>(null);
  const [conceding, setConceding] = useState(false);
  const [graveyardSeat, setGraveyardSeat] = useState<number | null>(null);
  // The snapshot whose message is out of date because the game went on over the WebSocket.
  const [outdated, setOutdated] = useState<MtgArenaData | null>(null);
  const [moving, setMoving] = useMotion();
  // A finger can't point at a card to read it, so its first touch does that and its second one acts.
  const touched = useRef(false);

  // A game reaches this window two ways. An older state never replaces a newer
  // one, and a snapshot that says the same as the last one changes nothing.
  const accept = (next: GameView) => {
    setError(null);
    setView(now => now && now.matchId === next.matchId && (now.seq ?? 0) > (next.seq ?? 0) && next.stage !== 'closed' ? now : next);
  };
  const received = useRef(JSON.stringify(data.view ?? null));
  useEffect(() => {
    const text = JSON.stringify(data.view ?? null);
    if (text === received.current) return;
    received.current = text;
    if (data.view) accept(data.view);
    else setView(null);
  }, [data.view]);

  const transport = useMtgTransport(act, interactive, {
    wsUrl: view ? data.wsUrl : null,
    onView: next => {
      setOutdated(data);
      accept(next);
    },
    onError: setError,
    onClosed: () => act('leave'),
  });

  if (!view || view.stage === 'closed') return <MtgLobby data={data} interactive={interactive} act={act} />;

  const send = (move: GameMove) => transport.sendCommand({ ...move, expectedSeq: view.seq ?? 0 });
  const message = error ?? (outdated === data ? null : data.statusMessage);

  if (view.stage === 'waiting') {
    return (
      <div className="mtg-lobby">
        <h2>{data.tableName || 'MTGPocket Arena'}</h2>
        {message ? <NoticeBox>{message}</NoticeBox> : null}
        <p>Your table is open. The game starts as soon as another player joins it from the list of tables.</p>
        <div className="mtg-controls">
          <Button disabled={!interactive} onClick={() => send({ type: 'concede' })}>Close the table</Button>
          <Button onClick={() => act('leave')}>Back to the tables</Button>
        </div>
      </div>
    );
  }

  const players = view.players ?? [];
  const watching = typeof view.viewerSeat !== 'number';
  const self = players.find(player => player.seat === view.viewerSeat) ?? players[0];
  const opponents = players.filter(player => player !== self);
  const opponent = opponents.find(player => player.seat === opponentSeat) ?? opponents.find(player => player.seat === view.activeSeat) ?? opponents[0];
  const battlefield = view.battlefield ?? [];
  const hand = self?.hand ?? [];
  const over = view.stage === 'over';
  const result = over ? view.result : null;
  const prompt = over ? null : view.prompt ?? null;
  const current = draft?.key === draftKey(view) ? draft : newDraft(view);
  const options = prompt?.options ?? [];
  const actions = cardActions(view);
  const optionOf = (id: number | undefined) => id === undefined ? undefined : options.find(option => option.objectId === id);
  const inSight = new Set([...battlefield, ...hand].map(card => card.id));
  const cardOf = (id: number | null | undefined) => [...battlefield, ...hand].find(card => card.id !== undefined && card.id === id);
  const nameOf = (id: number) => cardName(battlefield.find(card => card.id === id) ?? { name: optionOf(id)?.label ?? 'a creature' });
  const seatName = (seat: number | null | undefined) => players.find(player => player.seat === seat)?.name || 'The other player';
  const aimedAt = (target: string) => {
    const [kind, id] = target.split(':');
    if (kind === 'p') return seatName(Number(id));
    if (kind === 's') return view.stack?.find(item => item.stackId === Number(id))?.label || 'something on the stack';
    const card = cardOf(Number(id)) ?? players.flatMap(player => player.graveyard ?? []).find(one => one.id === Number(id));
    return card ? cardName(card) : 'something that is gone';
  };
  const graveyard = players.find(player => player.seat === graveyardSeat);

  const choose = (option: PromptOption) => {
    if (!interactive || !prompt) return;
    const next = pick(prompt, option, current);
    const card = touched.current ? option.card ?? cardOf(option.objectId) ?? null : null;
    if (!('type' in next)) setDraft({ ...next, read: card });
    else if (card && current.look !== option.value) setDraft({ ...current, read: card, look: option.value });
    else send(next);
  };

  const clickCard = (card: CardView) => {
    if (!interactive || typeof card.id !== 'number' || !prompt) return;
    if (prompt.kind === 'block') {
      const blocker = options.find(option => option.objectId === current.blocker);
      if (blocker?.canBlock?.includes(card.id)) {
        setDraft(toggleBlock(blocker, card.id, current));
        return;
      }
    }
    const target = prompt.attackTargets?.find(one => one.value === `o:${card.id}`);
    if (target) {
      setDraft({ ...current, target: target.value });
      return;
    }
    const option = optionOf(card.id);
    if (option) {
      choose(option);
      return;
    }
    const able = actions.get(card.id);
    // The first click only picks a card, so that nothing is cast by a slip or unread. The second one plays it.
    if (able?.length === 1 && able[0].move.type === 'play' && current.menu === card.id) send(able[0].move);
    else if (able) setDraft({ ...current, menu: current.menu === card.id ? null : card.id, read: null });
    else if (touched.current) setDraft({ ...current, menu: null, read: card });
  };

  const attackers = new Map((view.combat?.attackers ?? []).map(attacker => [attacker.id, attacker]));
  const blocking = new Set((view.combat?.blockers ?? []).map(blocker => blocker.blockerId));
  const clickable = (card: CardView) => {
    if (optionOf(card.id) || (typeof card.id === 'number' && prompt?.attackTargets?.some(target => target.value === `o:${card.id}`))) return true;
    if (prompt?.kind === 'block' && options.some(option => option.objectId === current.blocker && option.canBlock?.includes(card.id ?? -1))) return true;
    const able = actions.get(card.id ?? -1);
    return Boolean(able?.some(action => action.move.type === 'play' || !view.legalActions?.abilities?.some(ability =>
      ability.isMana && ability.objectId === action.id && action.move.type === 'use' && ability.index === action.move.index)));
  };
  const picked = (card: CardView) => {
    const option = optionOf(card.id);
    return Boolean(option && (current.picks.includes(option.value) || current.attacks[option.value] !== undefined || current.blocks[option.value] || current.blocker === card.id));
  };
  const tile = (card: BattlefieldCardView, extra: { onTable?: boolean; className?: string; style?: CSSProperties; pile?: number } = {}) => (
    <CardTile
      key={card.id}
      card={card}
      assetBaseUrl={data.assetBaseUrl}
      usable={clickable(card)}
      attacking={attackers.has(card.id)}
      blocking={blocking.has(card.id)}
      selected={picked(card) || (current.menu !== null && current.menu === card.id)}
      badge={card.attachedTo ? `On ${nameOf(card.attachedTo)}` : undefined}
      back={players.find(player => player.seat === card.owner)?.back}
      onClick={() => clickCard(card)}
      onHover={setHovered}
      tracked
      {...extra}
    />
  );
  const holds = new Set(battlefield.flatMap(card => typeof card.attachedTo === 'number' ? [card.attachedTo] : []));
  const board = (seat: number | undefined, landsFirst: boolean) => {
    const cards = battlefield.filter(card => card.controller === seat);
    const others = cards.filter(card => !isLand(card)).map(card => tile(card, { onTable: true }));
    // The cards of a pile stay beside each other in the row, so that each one can still be clicked and followed.
    const lands = pileLands(cards.filter(isLand), holds, card => ({ picked: picked(card), usable: clickable(card) })).map(({ card, at, of }) => tile(card, of < 2 ? { onTable: true } : {
      onTable: true,
      pile: at === of - 1 ? of : undefined,
      className: ['mtg-card-piled', at ? 'mtg-card-atop' : '', at < of - 1 ? 'mtg-card-under' : ''].join(' '),
      style: at ? { left: (at - of + 1) * pileStep(of) } : { marginRight: (of - 1) * pileStep(of) },
    }));
    return (landsFirst ? [lands, others] : [others, lands]).map((row, at) => <div key={at} className="mtg-board-row">{row}</div>);
  };
  const hud = (player: typeof self) => {
    if (!player) return null;
    const option = options.find(one => one.seat !== undefined && one.seat === player.seat);
    return (
      <PlayerHud
        player={player}
        assetBaseUrl={data.assetBaseUrl}
        isActive={view.activeSeat === player.seat}
        own={!watching && player === self}
        hasPriority={Boolean(view.waitingOn?.includes(player.seat ?? -1))}
        onPick={option && interactive ? () => choose(option) : undefined}
        picked={option && current.picks.includes(option.value)}
        onGraveyard={() => setGraveyardSeat(graveyardSeat === player.seat ? null : player.seat ?? null)}
      />
    );
  };

  // What can be done with the clicked card, or with cards that are nowhere to be clicked (in a graveyard, in exile).
  const menu = current.menu !== null
    ? actions.get(current.menu) ?? []
    : [...actions.values()].flat().filter(action => !inSight.has(action.id));
  const preview: BattlefieldCardView | null = battlefield.find(card => card.id !== undefined && card.id === hovered?.id) ?? hovered ?? hand[0] ?? null;
  const previewSrc = preview && cardImageUrl(data.assetBaseUrl, preview.scryfallId, 'normal', preview.transformed ? 'back' : 'front');

  return (
    <Stage view={view} onPointerDown={event => { touched.current = event.pointerType === 'touch'; }} moving={moving} picks={current.picks.join()} assetBaseUrl={data.assetBaseUrl}>
      <Arrows arrows={over ? [] : arrowsOf(view, current)} />
      <div className="mtg-arena-main">
        {message ? <NoticeBox>{message}</NoticeBox> : null}
        {transport.wsStatus === 'reconnecting' && <NoticeBox>The connection was lost. Trying to get back to the game.</NoticeBox>}
        {over && (
          <div className="mtg-panel mtg-result" role="status">
            <strong>{typeof view.winner !== 'number' ? 'The game is a draw.' : !watching && view.winner === view.viewerSeat ? 'You won the game.' : `${seatName(view.winner)} won the game.`}</strong>
            {result && prize(result) && <span>{result.first ? `You beat ${view.battle?.name ?? 'your opponent'} for the first time and get` : 'You get'} {prize(result)}.</span>}
            <DoneList done={result?.done} />
            {result?.unlocked?.length ? <span>{unlockedText(result.unlocked)}</span> : null}
            <div className="mtg-controls">
              <Button color="good" onClick={() => act('leave')}>{view.battle ? 'Back to the battles' : 'Back to the tables'}</Button>
              {!watching && view.practice ? <Button disabled={!interactive} onClick={() => act('create_match', { value: view.battle?.id ? `battle:${view.battle.id}` : 'practice' })}>Play it again</Button> : null}
            </div>
          </div>
        )}

        {opponents.length > 1 && (
          <div className="mtg-opponents-strip" aria-label="Opponents">
            {opponents.map(player => (
              <button key={player.seat} type="button" onClick={() => setOpponentSeat(player.seat ?? null)}
                className={`mtg-opponent-tab ${player === opponent ? 'mtg-opponent-tab-active' : ''} ${player.lost ? 'mtg-opponent-tab-lost' : ''}`}>
                <strong>{player.name}</strong>: {player.life} life{player.lost ? ' (out)' : ''}
              </button>
            ))}
          </div>
        )}
        {hud(opponent)}

        <div className="mtg-battlefield" aria-label="Battlefield">
          <div className="mtg-board-half mtg-board-far" data-spot={`board:${opponent?.seat}`} aria-label={`${opponent?.name ?? 'Opponent'}'s side`}>{board(opponent?.seat, true)}</div>
          {attackers.size > 0 && (
            <div className="mtg-combat-strip" aria-label="Combat">
              {[...attackers.values()].map(({ id, target }) => {
                const blockers = (view.combat?.blockers ?? []).filter(blocker => blocker.attackerIds?.includes(id ?? -1)).map(blocker => nameOf(blocker.blockerId ?? -1));
                const [kind, at] = (target ?? '').split(':');
                return (
                  <span key={id}>
                    {nameOf(id ?? -1)} attacks {kind === 'o' ? nameOf(Number(at)) : seatName(Number(at))}{blockers.length ? `, blocked by ${blockers.join(' and ')}` : ''}.
                  </span>
                );
              })}
            </div>
          )}
          <hr className="mtg-board-divider" />
          <div className="mtg-board-half" data-spot={`board:${self?.seat}`} aria-label={watching ? `${self?.name ?? 'Player'}'s side` : 'Your side'}>{board(self?.seat, false)}</div>
        </div>

        <div className="mtg-phase-bar">
          <div className="mtg-steps" aria-label="Steps of the turn">
            <span className="mtg-badge">Turn {view.turn ?? 1}</span>
            {STEPS.map(({ label, steps }) => (
              <span key={label} className={`mtg-step ${steps.includes(view.step ?? '') && view.stage === 'playing' ? 'mtg-step-active' : ''}`}>{label}</span>
            ))}
          </div>
          <div className="mtg-controls">
            {watching && <span className="mtg-badge">You are watching</span>}
            <Button selected={moving} tooltip="Whether cards move over the table when they are drawn, played or destroyed." onClick={() => setMoving(!moving)}>
              Moving cards: {moving ? 'on' : 'off'}
            </Button>
            {!watching && !over && (
              <>
                <Button disabled={!interactive} selected={Boolean(self?.autoPass)} tooltip="Passes for you whenever you have nothing to play or use."
                  onClick={() => send({ type: 'set_auto_pass', autoPass: !self?.autoPass })}>
                  Skip steps with nothing to do: {self?.autoPass ? 'on' : 'off'}
                </Button>
                {conceding ? (
                  <>
                    <Button disabled={!interactive} onClick={() => { setConceding(false); send({ type: 'concede' }); }}>Yes, give up</Button>
                    <Button onClick={() => setConceding(false)}>Keep playing</Button>
                  </>
                ) : <Button disabled={!interactive} onClick={() => setConceding(true)}>Give up</Button>}
              </>
            )}
            {!over && <Button onClick={() => act('leave')}>Back to the tables</Button>}
          </div>
        </div>

        {prompt && (
          <PromptBar view={view} prompt={prompt} draft={current} reading={cardOf(current.menu) ?? current.read} setDraft={setDraft} send={send} act={choose} nameOf={nameOf} onBoard={id => inSight.has(id)}
            menu={menu} passing={!watching && Boolean(self?.passing)} interactive={interactive} assetBaseUrl={data.assetBaseUrl} onHover={setHovered} />
        )}
        {hud(self)}

        {!watching && (
          <div className="mtg-hand" aria-label="Your hand">
            {hand.length === 0 ? <span className="mtg-badge">Your hand is empty</span> : hand.map((card, index) => {
              const off = index - (hand.length - 1) / 2;
              return tile(card, { className: 'mtg-hand-card', style: { transform: `rotate(${off * 1.5}deg) translateY(${Math.abs(off) * 1.5}px)` } });
            })}
          </div>
        )}
      </div>

      <aside className="mtg-sidebar">
        <div className="mtg-panel">
          <h3>Card</h3>
          {preview ? (
            <>
              {previewSrc && <img key={previewSrc} className="mtg-preview-img" src={previewSrc} alt="" draggable={false} onError={event => { event.currentTarget.style.display = 'none'; }} />}
              <div className="mtg-preview-meta">
                <strong>{cardName(preview)}</strong> <span>{preview.manaCost || ''}</span>
                <div>{preview.typeLine || (preview.types ?? []).join(' ')}</div>
                {preview.text && <div className="mtg-preview-text">{preview.text}</div>}
                {preview.keywords?.length ? <div>Has {preview.keywords.join(', ')}</div> : null}
                {cardNotes(preview).map(({ label, note }) => <div key={label} className="mtg-preview-note"><strong>{label}.</strong> {note}</div>)}
              </div>
            </>
          ) : <div className="mtg-preview-meta">Point at a card to read it.</div>}
        </div>

        {graveyard && (
          <div className="mtg-panel">
            <h3>{graveyard.name}'s graveyard</h3>
            <div className="mtg-log-list">
              {(graveyard.graveyard ?? []).map((card, index) => <div key={card.id ?? index} className="mtg-log-line" onMouseEnter={() => setHovered(card)}>{cardName(card)}</div>)}
            </div>
            <Button onClick={() => setGraveyardSeat(null)}>Close</Button>
          </div>
        )}

        <div className="mtg-panel">
          <h3>Stack ({view.stack?.length ?? 0})</h3>
          <div className="mtg-stack-list">
            {[...(view.stack ?? [])].reverse().map(item => {
              const option = options.find(one => one.stackId !== undefined && one.stackId === item.stackId);
              return (
                <div key={item.stackId ?? item.objectId} className="mtg-stack-item" data-stack={item.objectId} data-stack-item={item.stackId}>
                  <strong>{item.label || 'Ability'}</strong>{item.kicked ? ' (kicked)' : ''}{item.copy ? ' (copy)' : ''}
                  {item.text && <div>{item.text}</div>}
                  {item.targets?.length ? <div>Aimed at {item.targets.map(aimedAt).join(', ')}</div> : null}
                  {option && <Button disabled={!interactive} onClick={() => choose(option)}>Choose this</Button>}
                </div>
              );
            })}
            {!view.stack?.length && <span>Nothing waits to resolve.</span>}
          </div>
        </div>

        <div className="mtg-panel">
          <h3>What happened</h3>
          <div className="mtg-log-list">
            {[...(view.recentLog ?? [])].reverse().map((line, index) => <div key={index} className="mtg-log-line">{line}</div>)}
          </div>
        </div>
      </aside>
    </Stage>
  );
}
