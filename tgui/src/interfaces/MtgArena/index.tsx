import { type CSSProperties, type KeyboardEvent as ReactKeyboardEvent, type MouseEvent as ReactMouseEvent, type PointerEvent as ReactPointerEvent, useEffect, useRef, useState } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';
import type { ScreenProps } from '../../types';
import { Arrows, arrowsOf } from './arrows';
import { cardImageUrl } from './art';
import { CardTile, PlayerHud, cardName, isLand } from './cards';
import { blockerOrderMap, combatOutcome, minBlockerStatus, ordinal } from './combat';
import { DRAG_THRESHOLD, type DragState, handDropIndex, hitTestArena, previewArrowOf } from './drag';
import { moveInOrder, orderedHand, sortHand, syncHandOrder } from './hand';
import { MtgLobby } from './lobby';
import { type Draft, PromptBar, draftKey, newDraft, pick, toggleBlock } from './prompt';
import { cardNotes } from './marks';
import { useMotion } from './motion';
import { unlockedText } from './looks';
import { DoneList, prize } from './parts';
import { groupAttachments, pileLands, pileStep, pileTokens } from './piles';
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
type InspectedZone = { kind: 'graveyard' | 'exile' | 'command' | 'hand'; seat?: number };

function isCreaturePermanent(card: BattlefieldCardView): boolean {
  return typeof card.power === 'number' || Boolean(card.types?.some(type => type.toLowerCase() === 'creature'));
}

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
  const [hoveredKey, setHoveredKey] = useState<string | null>(null);
  const [pinned, setPinned] = useState<CardView | null>(null);
  const [draft, setDraft] = useState<Draft | null>(null);
  const [opponentSeat, setOpponentSeat] = useState<number | null>(null);
  const [conceding, setConceding] = useState(false);
  const [inspectedZone, setInspectedZone] = useState<InspectedZone | null>(null);
  const [handOrder, setHandOrder] = useState<number[]>(() => {
    const initialPlayers = data.view?.players ?? [];
    const initialSelf = initialPlayers.find(player => player.seat === data.view?.viewerSeat) ?? initialPlayers[0];
    return syncHandOrder([], initialSelf?.hand ?? []);
  });
  const [drag, setDrag] = useState<DragState | null>(null);
  const dragRef = useRef<DragState | null>(null);
  dragRef.current = drag;
  const farOpponentSeatRef = useRef<number | undefined>(undefined);
  // The snapshot whose message is out of date because the game went on over the WebSocket.
  const [outdated, setOutdated] = useState<MtgArenaData | null>(null);
  const [moving, setMoving] = useMotion();
  // A finger can't point at a card to read it, so its first touch does that and its second one acts.
  const touched = useRef(false);
  const justDraggedRef = useRef(false);
  const mainRef = useRef<HTMLDivElement>(null);
  const handRef = useRef<HTMLDivElement>(null);
  const matchIdRef = useRef<string | undefined>(view?.matchId);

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

  // Sync client-side hand order when matchId changes or cards enter/leave hand.
  const rawSelf = (view?.players ?? []).find(player => player.seat === view?.viewerSeat) ?? (view?.players ?? [])[0];
  const rawHand = rawSelf?.hand ?? [];
  const rawHandKey = rawHand.map(card => card.id ?? '').join(',');
  useEffect(() => {
    if (matchIdRef.current !== view?.matchId) {
      matchIdRef.current = view?.matchId;
      setHandOrder(syncHandOrder([], rawHand));
      setPinned(null);
      setInspectedZone(null);
      dragRef.current = null;
      setDrag(null);
      return;
    }
    setHandOrder(prev => {
      const next = syncHandOrder(prev, rawHand);
      return next.length === prev.length && next.every((id, idx) => id === prev[idx]) ? prev : next;
    });
  }, [view?.matchId, rawHandKey]);

  const sendMoveRef = useRef<(move: GameMove) => void>(() => {});
  const chooseRef = useRef<(option: PromptOption) => void>(() => {});
  const currentRef = useRef<Draft | null>(null);
  const viewRef = useRef<GameView | null>(view);
  viewRef.current = view;

  // Global pointer listeners for drag-and-drop gameplay and hand reordering.
  const isDraggingAny = drag !== null;
  useEffect(() => {
    if (!isDraggingAny) return;
    const onMove = (event: PointerEvent) => {
      const curDrag = dragRef.current;
      if (!curDrag || event.pointerId !== curDrag.pointerId) return;
      const dist = Math.hypot(event.clientX - curDrag.startX, event.clientY - curDrag.startY);
      const active = curDrag.active || dist >= DRAG_THRESHOLD;
      if (!active) return;

      const arenaEl = mainRef.current?.closest('.mtg-arena') ?? null;
      const hit = hitTestArena(arenaEl, event.clientX, event.clientY);
      const v = viewRef.current;

      if (curDrag.kind === 'hand') {
        const handBox = handRef.current?.getBoundingClientRect();
        const aboveHand = Boolean(handBox && handBox.height > 0 && event.clientY < handBox.top - 12);
        const wantsPlay = curDrag.canPlay && (hit.inBattlefield || aboveHand) && !hit.inHand;
        if (wantsPlay) {
          const next: DragState = { ...curDrag, x: event.clientX, y: event.clientY, active: true, handMode: 'play', hoverTarget: 'board:play' };
          dragRef.current = next;
          setDrag(next);
        } else {
          const selfPlayer = (v?.players ?? []).find(player => player.seat === v?.viewerSeat) ?? (v?.players ?? [])[0];
          const count = selfPlayer?.hand?.length ?? 0;
          const slot = handDropIndex(handRef.current, event.clientX, count);
          setHandOrder(prev => moveInOrder(syncHandOrder(prev, selfPlayer?.hand ?? []), curDrag.sourceId, slot));
          const next: DragState = { ...curDrag, x: event.clientX, y: event.clientY, active: true, handMode: 'reorder', hoverTarget: null };
          dragRef.current = next;
          setDrag(next);
        }
        return;
      }

      let hoverTarget: string | null = null;
      if (curDrag.kind === 'block') {
        if (hit.cardId !== null && curDrag.validTargets.has(`o:${hit.cardId}`)) hoverTarget = `o:${hit.cardId}`;
      } else if (curDrag.kind === 'attack') {
        if (hit.cardId !== null && curDrag.validTargets.has(`o:${hit.cardId}`)) hoverTarget = `o:${hit.cardId}`;
        else if (hit.seat !== null && curDrag.validTargets.has(`p:${hit.seat}`)) hoverTarget = `p:${hit.seat}`;
        else if (hit.inFarBoard) {
          const farSeat = farOpponentSeatRef.current;
          const farTarget = typeof farSeat === 'number' && curDrag.validTargets.has(`p:${farSeat}`) ? `p:${farSeat}` : null;
          hoverTarget = farTarget ?? v?.prompt?.attackTargets?.[0]?.value ?? null;
        }
      } else if (curDrag.kind === 'target') {
        if (hit.cardId !== null && curDrag.validTargets.has(`o:${hit.cardId}`)) hoverTarget = `o:${hit.cardId}`;
        else if (hit.seat !== null && curDrag.validTargets.has(`p:${hit.seat}`)) hoverTarget = `p:${hit.seat}`;
      }

      const next: DragState = { ...curDrag, x: event.clientX, y: event.clientY, active: true, hoverTarget };
      dragRef.current = next;
      setDrag(next);
    };

    const onUp = (event: PointerEvent) => {
      const curDrag = dragRef.current;
      if (!curDrag || event.pointerId !== curDrag.pointerId) return;
      const wasActive = curDrag.active;
      const arenaEl = mainRef.current?.closest('.mtg-arena') ?? null;
      const hit = hitTestArena(arenaEl, event.clientX, event.clientY);
      const v = viewRef.current;
      const cur = currentRef.current;
      const prompt = v?.stage === 'over' ? null : v?.prompt ?? null;
      const options = prompt?.options ?? [];

      if (wasActive && v && cur && prompt) {
        justDraggedRef.current = true;
        setTimeout(() => { justDraggedRef.current = false; }, 0);

        if (curDrag.kind === 'hand') {
          if (curDrag.handMode === 'play' && curDrag.hoverTarget === 'board:play') {
            const playActions = (cardActions(v).get(curDrag.sourceId) ?? []).filter(action => action.move.type === 'play');
            if (playActions.length === 1) sendMoveRef.current(playActions[0].move);
            else if (playActions.length > 1) setDraft({ ...cur, menu: curDrag.sourceId, read: null });
          }
        } else if (curDrag.kind === 'block' && prompt.kind === 'block') {
          const blocker = options.find(option => option.objectId === curDrag.sourceId);
          if (blocker) {
            if (curDrag.hoverTarget?.startsWith('o:')) {
              const attackerId = Number(curDrag.hoverTarget.slice(2));
              if (blocker.canBlock?.includes(attackerId)) {
                setDraft(toggleBlock(blocker, attackerId, cur));
              }
            } else {
              // Dropped on empty space: clear this blocker's assignment.
              const { [blocker.value]: _removed, ...rest } = cur.blocks;
              setDraft({ ...cur, blocks: rest, blocker: cur.blocker === blocker.objectId ? null : cur.blocker });
            }
          }
        } else if (curDrag.kind === 'attack' && prompt.kind === 'attack') {
          const attacker = options.find(option => option.objectId === curDrag.sourceId);
          if (attacker) {
            if (curDrag.hoverTarget) {
              const { [attacker.value]: _prev, ...others } = cur.attacks;
              if (Object.keys(others).length < (prompt.max ?? options.length)) {
                setDraft({ ...cur, attacks: { ...others, [attacker.value]: curDrag.hoverTarget } });
              }
            } else if (hit.inOwnBoard && cur.attacks[attacker.value] !== undefined) {
              const { [attacker.value]: _removed, ...others } = cur.attacks;
              setDraft({ ...cur, attacks: others });
            }
          }
        } else if (curDrag.kind === 'target' && prompt.kind === 'choose') {
          if (curDrag.hoverTarget?.startsWith('o:')) {
            const id = Number(curDrag.hoverTarget.slice(2));
            const opt = options.find(option => option.objectId === id);
            if (opt) chooseRef.current(opt);
          } else if (curDrag.hoverTarget?.startsWith('p:')) {
            const seat = Number(curDrag.hoverTarget.slice(2));
            const opt = options.find(option => option.seat === seat);
            if (opt) chooseRef.current(opt);
          }
        }
      }

      dragRef.current = null;
      setDrag(null);
    };

    const onCancel = () => {
      dragRef.current = null;
      setDrag(null);
    };
    window.addEventListener('pointermove', onMove);
    window.addEventListener('pointerup', onUp);
    window.addEventListener('pointercancel', onCancel);
    return () => {
      window.removeEventListener('pointermove', onMove);
      window.removeEventListener('pointerup', onUp);
      window.removeEventListener('pointercancel', onCancel);
    };
  }, [isDraggingAny]);

  // Keyboard shortcuts: Space/Enter to Pass/Confirm, Shift+Enter for Pass Until, Esc to cancel/close.
  useEffect(() => {
    if (!interactive || !view || view.stage === 'over' || view.stage === 'waiting' || view.stage === 'closed') return;
    const onKeyDown = (event: KeyboardEvent) => {
      const target = event.target as HTMLElement | null;
      if (target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA' || target.tagName === 'SELECT' || target.isContentEditable)) {
        return;
      }
      const cur = currentRef.current;
      const prompt = view.prompt ?? null;

      if (event.key === 'Escape') {
        if (dragRef.current) {
          event.preventDefault();
          dragRef.current = null;
          setDrag(null);
          return;
        }
        if (cur && cur.menu !== null) {
          event.preventDefault();
          setDraft({ ...cur, menu: null });
          return;
        }
        if (pinned) {
          event.preventDefault();
          setPinned(null);
          return;
        }
        if (inspectedZone) {
          event.preventDefault();
          setInspectedZone(null);
          return;
        }
        if (prompt?.cancel) {
          event.preventDefault();
          sendMoveRef.current({ type: 'cancel' });
        }
        return;
      }

      if (!prompt || !cur) return;

      if (event.key === 'Enter' && event.shiftKey) {
        if (prompt.kind === 'priority' && view.legalActions?.canPassUntil) {
          event.preventDefault();
          sendMoveRef.current({ type: 'pass_until' });
        }
        return;
      }

      if (event.key === ' ' || event.key === 'Enter') {
        // Let focused buttons handle their own Space/Enter activation.
        if (target && target.tagName === 'BUTTON') return;
        if (prompt.kind === 'priority' && view.legalActions?.canPass) {
          event.preventDefault();
          sendMoveRef.current({ type: 'pass' });
        } else if (prompt.kind === 'attack') {
          event.preventDefault();
          sendMoveRef.current({ type: 'declare_attackers', attackerIds: Object.keys(cur.attacks).map(Number), targets: cur.attacks });
        } else if (prompt.kind === 'block') {
          event.preventDefault();
          sendMoveRef.current({ type: 'declare_blockers', blocks: cur.blocks });
        } else if (prompt.kind === 'damage') {
          const spent = Object.values(cur.damage).reduce((sum, amount) => sum + amount, 0);
          if (spent === (prompt.total ?? 0)) {
            event.preventDefault();
            sendMoveRef.current({ type: 'answer', promptId: prompt.id, values: cur.damage });
          }
        } else if (prompt.kind === 'choose' && (prompt.max ?? 0) > 1) {
          if (cur.picks.length >= Math.max(1, prompt.min ?? 0)) {
            event.preventDefault();
            sendMoveRef.current({ type: 'answer', promptId: prompt.id, values: cur.picks });
          }
        }
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [interactive, view, pinned, inspectedZone]);

  if (!view || view.stage === 'closed') return <MtgLobby data={data} interactive={interactive} act={act} />;

  const send = (move: GameMove) => transport.sendCommand({ ...move, expectedSeq: view.seq ?? 0 });
  sendMoveRef.current = send;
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
  farOpponentSeatRef.current = opponent?.seat;
  const battlefield = view.battlefield ?? [];
  const hand = orderedHand(self?.hand ?? [], handOrder);
  const over = view.stage === 'over';
  const result = over ? view.result : null;
  const prompt = over ? null : view.prompt ?? null;
  const current = draft?.key === draftKey(view) ? draft : newDraft(view);
  currentRef.current = current;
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

  const choose = (option: PromptOption) => {
    if (!interactive || !prompt) return;
    const next = pick(prompt, option, current);
    const card = touched.current ? option.card ?? cardOf(option.objectId) ?? null : null;
    if (!('type' in next)) setDraft({ ...next, read: card });
    else if (card && current.look !== option.value) setDraft({ ...current, read: card, look: option.value });
    else send(next);
  };
  chooseRef.current = choose;

  const togglePin = (card: CardView, event: ReactMouseEvent) => {
    event.preventDefault();
    setPinned(prev => prev?.id !== undefined && prev.id === card.id ? null : card);
  };

  const clickCard = (card: CardView) => {
    if (justDraggedRef.current) return;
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

  const targetChooseTargets = prompt?.kind === 'choose' && (prompt.max ?? 1) === 1
    ? new Set(options.flatMap(option => option.objectId !== undefined ? [`o:${option.objectId}`] : option.seat !== undefined ? [`p:${option.seat}`] : []))
    : new Set<string>();

  const beginDrag = (next: DragState) => {
    dragRef.current = next;
    setDrag(next);
  };

  const startCardDrag = (card: CardView, fromHand: boolean, event: ReactPointerEvent<HTMLButtonElement>) => {
    if (!interactive || over || event.button !== 0 || typeof card.id !== 'number') return;
    if (fromHand) {
      const canPlay = Boolean(prompt?.kind === 'priority' && actions.get(card.id)?.some(action => action.move.type === 'play'));
      beginDrag({
        kind: 'hand',
        sourceId: card.id,
        sourcePrefix: 'o',
        pointerId: event.pointerId,
        startX: event.clientX,
        startY: event.clientY,
        x: event.clientX,
        y: event.clientY,
        active: false,
        handMode: 'reorder',
        canPlay,
        validTargets: new Set(),
        hoverTarget: null,
      });
      return;
    }
    if (prompt?.kind === 'block') {
      const opt = optionOf(card.id);
      if (opt?.canBlock?.length) {
        beginDrag({
          kind: 'block',
          sourceId: card.id,
          sourcePrefix: 'o',
          pointerId: event.pointerId,
          startX: event.clientX,
          startY: event.clientY,
          x: event.clientX,
          y: event.clientY,
          active: false,
          handMode: 'reorder',
          canPlay: false,
          validTargets: new Set(opt.canBlock.map(id => `o:${id}`)),
          hoverTarget: null,
        });
      }
      return;
    }
    if (prompt?.kind === 'attack') {
      const opt = optionOf(card.id);
      if (opt) {
        beginDrag({
          kind: 'attack',
          sourceId: card.id,
          sourcePrefix: 'o',
          pointerId: event.pointerId,
          startX: event.clientX,
          startY: event.clientY,
          x: event.clientX,
          y: event.clientY,
          active: false,
          handMode: 'reorder',
          canPlay: false,
          validTargets: new Set((prompt.attackTargets ?? []).map(target => target.value)),
          hoverTarget: null,
        });
      }
      return;
    }
    if (targetChooseTargets.size > 0) {
      beginDrag({
        kind: 'target',
        sourceId: card.id,
        sourcePrefix: 'o',
        pointerId: event.pointerId,
        startX: event.clientX,
        startY: event.clientY,
        x: event.clientX,
        y: event.clientY,
        active: false,
        handMode: 'reorder',
        canPlay: false,
        validTargets: targetChooseTargets,
        hoverTarget: null,
      });
    }
  };

  const startStackDrag = (stackId: number | undefined, event: ReactPointerEvent<HTMLDivElement>) => {
    if (!interactive || over || event.button !== 0 || typeof stackId !== 'number' || targetChooseTargets.size === 0) return;
    beginDrag({
      kind: 'target',
      sourceId: stackId,
      sourcePrefix: 's',
      pointerId: event.pointerId,
      startX: event.clientX,
      startY: event.clientY,
      x: event.clientX,
      y: event.clientY,
      active: false,
      handMode: 'reorder',
      canPlay: false,
      validTargets: targetChooseTargets,
      hoverTarget: null,
    });
  };

  const attackers = new Map((view.combat?.attackers ?? []).map(attacker => [attacker.id, attacker]));
  const blocking = new Set((view.combat?.blockers ?? []).map(blocker => blocker.blockerId));
  const orderMap = blockerOrderMap(current.blocks, view.combat?.blockers);

  // Determine active blocker for live combat-outcome preview (either dragged blocker or click-selected blocker).
  const isBlockDragging = Boolean(drag?.active && drag.kind === 'block');
  const activePreviewBlockerId = isBlockDragging
    ? drag!.sourceId
    : (prompt?.kind === 'block' && current.blocker !== null ? current.blocker : null);
  const activePreviewAttackerId = isBlockDragging
    ? (drag?.hoverTarget?.startsWith('o:') ? Number(drag.hoverTarget.slice(2)) : null)
    : (hoveredKey?.startsWith('o:') ? Number(hoveredKey.slice(2)) : null);

  const previewOutcomeFor = (card: BattlefieldCardView) => {
    if (typeof card.id !== 'number' || activePreviewBlockerId === null || activePreviewAttackerId !== card.id) return null;
    if (!attackers.has(card.id)) return null;
    const blockerOption = optionOf(activePreviewBlockerId);
    if (!blockerOption?.canBlock?.includes(card.id)) return null;
    const candidate = battlefield.find(one => one.id === activePreviewBlockerId);
    if (!candidate) return null;
    // Include existing blockers assigned to this attacker plus the candidate blocker.
    const blockerIds = new Set<number>();
    for (const entry of view.combat?.blockers ?? []) {
      if (typeof entry.blockerId === 'number' && entry.attackerIds?.includes(card.id)) blockerIds.add(entry.blockerId);
    }
    for (const [bKey, aIds] of Object.entries(current.blocks)) {
      if (aIds.includes(card.id)) blockerIds.add(Number(bKey));
    }
    blockerIds.add(activePreviewBlockerId);
    const allBlockers = [...blockerIds].map(id => battlefield.find(one => one.id === id)).filter((one): one is BattlefieldCardView => Boolean(one));
    return combatOutcome(card, allBlockers, activePreviewBlockerId);
  };

  const blockerOrderFor = (card: BattlefieldCardView): string | undefined => {
    if (typeof card.id !== 'number') return undefined;
    const ranks: number[] = [];
    for (const [key, rank] of orderMap) {
      if (key.startsWith(`${card.id}:`)) ranks.push(rank);
    }
    return ranks.length ? ranks.map(ordinal).join('/') : undefined;
  };

  // Hover-linked host/attachment highlighting.
  const hoveredCardId = hoveredKey?.startsWith('o:') ? Number(hoveredKey.slice(2)) : null;
  const hoveredCardObj = hoveredCardId !== null ? battlefield.find(card => card.id === hoveredCardId) : undefined;
  const isLinkedAttachment = (card: BattlefieldCardView): boolean => {
    if (hoveredCardId === null || typeof card.id !== 'number') return false;
    if (card.attachedTo === hoveredCardId) return true;
    if (hoveredCardObj?.attachedTo === card.id) return true;
    return false;
  };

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

  const tile = (
    card: BattlefieldCardView,
    extra: { onTable?: boolean; fromHand?: boolean; className?: string; style?: CSSProperties; pile?: number; onKeyDown?: (event: ReactKeyboardEvent<HTMLButtonElement>) => void } = {},
  ) => {
    const { fromHand, onKeyDown, ...tileExtra } = extra;
    const cardKey = typeof card.id === 'number' ? `o:${card.id}` : null;
    const attackerEntry = typeof card.id === 'number' ? attackers.get(card.id) : undefined;
    const isDragBlock = Boolean(drag?.active && drag.kind === 'block');
    const isDropTarget = Boolean(
      drag?.active && drag.kind !== 'hand' && cardKey && drag.validTargets.has(cardKey),
    );
    const isDimmed = Boolean(isDragBlock && attackerEntry && cardKey && !drag?.validTargets.has(cardKey));
    const isDragging = Boolean(drag?.active && drag.sourcePrefix === 'o' && drag.sourceId === card.id);
    return (
      <CardTile
        key={card.id}
        card={card}
        assetBaseUrl={data.assetBaseUrl}
        usable={clickable(card)}
        attacking={attackers.has(card.id)}
        blocking={blocking.has(card.id)}
        selected={picked(card) || (current.menu !== null && current.menu === card.id)}
        badge={card.attachedTo ? `On ${nameOf(card.attachedTo)}` : undefined}
        minBlockers={attackerEntry ? minBlockerStatus(attackerEntry, current.blocks, view.combat?.blockers) : null}
        blockOrder={blockerOrderFor(card)}
        outcome={previewOutcomeFor(card)}
        dimmed={isDimmed}
        dropTarget={isDropTarget}
        dragging={isDragging}
        linked={isLinkedAttachment(card)}
        back={players.find(player => player.seat === card.owner)?.back}
        onClick={() => clickCard(card)}
        onPointerDown={event => startCardDrag(card, Boolean(fromHand), event)}
        onContextMenu={event => togglePin(card, event)}
        onAuxClick={event => { if (event.button === 1) togglePin(card, event); }}
        onKeyDown={onKeyDown}
        onHover={one => {
          setHovered(one);
          if (typeof one.id === 'number') setHoveredKey(`o:${one.id}`);
        }}
        onLeave={() => setHoveredKey(prev => prev === cardKey ? null : prev)}
        tracked
        {...tileExtra}
      />
    );
  };

  const holds = new Set(battlefield.flatMap(card => typeof card.attachedTo === 'number' ? [card.attachedTo] : []));
  const renderPiled = (
    piled: { card: BattlefieldCardView; at: number; of: number }[],
    attachedByHost?: Map<number, BattlefieldCardView[]>,
  ) => piled.map(({ card, at, of }) => {
    const extra = of < 2 ? { onTable: true } : {
      onTable: true,
      pile: at === of - 1 ? of : undefined,
      className: ['mtg-card-piled', at ? 'mtg-card-atop' : '', at < of - 1 ? 'mtg-card-under' : ''].join(' '),
      style: at ? { left: (at - of + 1) * pileStep(of) } : { marginRight: (of - 1) * pileStep(of) },
    };
    const attachments = typeof card.id === 'number' ? attachedByHost?.get(card.id) : undefined;
    if (attachments?.length) {
      return (
        <span key={`grp-${card.id}`} className="mtg-attached-group">
          {attachments.map((att, idx) => tile(att, { onTable: true, className: 'mtg-card-attached', style: { marginTop: `${idx * 4}px` } }))}
          {tile(card, extra)}
        </span>
      );
    }
    return tile(card, extra);
  });

  const board = (seat: number | undefined, landsFirst: boolean) => {
    const cards = battlefield.filter(card => card.controller === seat);
    const { standalone, attachedByHost } = groupAttachments(cards);
    const creatureCards = standalone.filter(isCreaturePermanent);
    const landCards = standalone.filter(card => isLand(card) && !isCreaturePermanent(card));
    const otherPermanentCards = standalone.filter(card => !isCreaturePermanent(card) && !isLand(card));

    const tokenLooks = (card: BattlefieldCardView) => ({
      picked: picked(card),
      usable: clickable(card),
      attacking: attackers.has(card.id),
      blocking: blocking.has(card.id),
    });

    const creatures = renderPiled(pileTokens(creatureCards, holds, tokenLooks), attachedByHost);
    const others = renderPiled(pileTokens(otherPermanentCards, holds, tokenLooks), attachedByHost);
    // The cards of a pile stay beside each other in the row, so that each one can still be clicked and followed.
    const lands = renderPiled(pileLands(landCards, holds, card => ({ picked: picked(card), usable: clickable(card) })), attachedByHost);

    const rows = landsFirst
      ? [lands, ...(others.length ? [others] : []), creatures]
      : [creatures, ...(others.length ? [others] : []), lands];
    return rows.map((row, at) => <div key={at} className="mtg-board-row">{row}</div>);
  };

  const playableIds = new Set((view.legalActions?.plays ?? []).map(play => play.id).filter((id): id is number => typeof id === 'number'));
  const toggleInspect = (next: InspectedZone) => {
    setInspectedZone(prev => prev && prev.kind === next.kind && prev.seat === next.seat ? null : next);
  };

  const hud = (player: typeof self) => {
    if (!player) return null;
    const option = options.find(one => one.seat !== undefined && one.seat === player.seat);
    const playerExile = (view.exile ?? []).filter(card => card.owner === player.seat);
    const playerCommand = (view.command ?? []).filter(card => card.owner === player.seat);
    const playableInGraveyard = (player.graveyard ?? []).filter(card => typeof card.id === 'number' && playableIds.has(card.id)).length;
    const playableInExile = playerExile.filter(card => typeof card.id === 'number' && playableIds.has(card.id)).length;
    const isDropTarget = Boolean(drag?.active && drag.kind !== 'hand' && typeof player.seat === 'number' && drag.validTargets.has(`p:${player.seat}`));
    return (
      <PlayerHud
        player={player}
        assetBaseUrl={data.assetBaseUrl}
        isActive={view.activeSeat === player.seat}
        own={!watching && player === self}
        hasPriority={Boolean(view.waitingOn?.includes(player.seat ?? -1))}
        onPick={option && interactive ? () => choose(option) : undefined}
        picked={option && current.picks.includes(option.value)}
        dropTarget={isDropTarget}
        onGraveyard={() => toggleInspect({ kind: 'graveyard', seat: player.seat })}
        exileCount={Math.max(player.counts?.exile ?? 0, playerExile.length)}
        onExile={() => toggleInspect({ kind: 'exile', seat: player.seat })}
        commandCount={playerCommand.length}
        onCommand={() => toggleInspect({ kind: 'command', seat: player.seat })}
        onRevealHand={() => toggleInspect({ kind: 'hand', seat: player.seat })}
        playableInGraveyard={playableInGraveyard}
        playableInExile={playableInExile}
      />
    );
  };

  // Resolve currently inspected sidebar zone (graveyard, exile, command, or revealed opponent hand).
  const inspectedPlayer = inspectedZone?.seat !== undefined ? players.find(player => player.seat === inspectedZone.seat) : undefined;
  const inspectedCards: CardView[] | null = inspectedZone
    ? inspectedZone.kind === 'graveyard'
      ? (inspectedPlayer?.graveyard ?? [])
      : inspectedZone.kind === 'exile'
        ? (view.exile ?? []).filter(card => inspectedZone.seat === undefined || card.owner === inspectedZone.seat)
        : inspectedZone.kind === 'command'
          ? (view.command ?? []).filter(card => inspectedZone.seat === undefined || card.owner === inspectedZone.seat)
          : (inspectedPlayer?.hand ?? [])
    : null;
  const inspectedTitle = inspectedZone
    ? inspectedZone.kind === 'graveyard'
      ? `${inspectedPlayer?.name ?? 'Player'}'s graveyard`
      : inspectedZone.kind === 'exile'
        ? `${inspectedPlayer?.name ?? 'Player'}'s exile`
        : inspectedZone.kind === 'command'
          ? `${inspectedPlayer?.name ?? 'Player'}'s command zone`
          : `${inspectedPlayer?.name ?? 'Opponent'}'s revealed hand`
    : '';

  // What can be done with the clicked card, or with cards that are nowhere to be clicked (in a graveyard, in exile).
  const menu = current.menu !== null
    ? actions.get(current.menu) ?? []
    : [...actions.values()].flat().filter(action => !inSight.has(action.id));
  const activePreviewCard = pinned ?? hovered;
  const preview: BattlefieldCardView | null = battlefield.find(card => card.id !== undefined && card.id === activePreviewCard?.id) ?? activePreviewCard ?? hand[0] ?? null;
  const previewSrc = preview && cardImageUrl(data.assetBaseUrl, preview.scryfallId, 'normal', preview.transformed ? 'back' : 'front');

  const handKeyDown = (card: CardView, event: ReactKeyboardEvent<HTMLButtonElement>) => {
    if (!event.altKey || typeof card.id !== 'number') return;
    if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
      event.preventDefault();
      const idx = handOrder.indexOf(card.id);
      if (idx >= 0) {
        setHandOrder(prev => moveInOrder(prev, card.id!, idx + (event.key === 'ArrowLeft' ? -1 : 1)));
      }
    }
  };

  return (
    <Stage
      view={view}
      onPointerDown={event => { touched.current = event.pointerType === 'touch'; }}
      moving={moving}
      picks={current.picks.join()}
      skipHandFlip={Boolean(drag?.kind === 'hand')}
      assetBaseUrl={data.assetBaseUrl}
    >
      <Arrows arrows={over ? [] : arrowsOf(view, current)} preview={previewArrowOf(drag)} focus={hoveredKey} />
      <div className="mtg-arena-main" ref={mainRef}>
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

        <div className={`mtg-battlefield ${drag?.active && drag.kind === 'hand' && drag.handMode === 'play' ? 'mtg-battlefield-drop-play' : ''}`} aria-label="Battlefield">
          <div className={`mtg-board-half mtg-board-far ${drag?.active && drag.kind === 'attack' ? 'mtg-board-attack-target' : ''}`} data-spot={`board:${opponent?.seat}`} aria-label={`${opponent?.name ?? 'Opponent'}'s side`}>{board(opponent?.seat, true)}</div>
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
          <div className="mtg-hand-wrap">
            {hand.length > 1 && (
              <div className="mtg-hand-tools" aria-label="Sort hand">
                <Button tooltip="Sort hand by mana value (lands first)" onClick={() => setHandOrder(sortHand(self?.hand ?? [], 'mana'))}>Sort: MV</Button>
                <Button tooltip="Sort hand with lands, creatures, then spells" onClick={() => setHandOrder(sortHand(self?.hand ?? [], 'lands'))}>Lands</Button>
              </div>
            )}
            <div className="mtg-hand" ref={handRef} aria-label="Your hand">
              {hand.length === 0 ? <span className="mtg-badge">Your hand is empty</span> : hand.map((card, index) => {
                const off = index - (hand.length - 1) / 2;
                return tile(card, {
                  fromHand: true,
                  className: 'mtg-hand-card',
                  style: { transform: `rotate(${off * 1.5}deg) translateY(${Math.abs(off) * 1.5}px)` },
                  onKeyDown: event => handKeyDown(card, event),
                });
              })}
            </div>
          </div>
        )}
      </div>

      <aside className="mtg-sidebar">
        <div className="mtg-panel">
          <div className="mtg-panel-head">
            <h3>Card</h3>
            {pinned && (
              <span className="mtg-controls">
                <span className="mtg-badge mtg-badge-pinned">Pinned</span>
                <Button onClick={() => setPinned(null)}>Unpin</Button>
              </span>
            )}
          </div>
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
          ) : <div className="mtg-preview-meta">Point at a card to read it. Right-click a card to pin it.</div>}
        </div>

        {inspectedZone && inspectedCards && (
          <div className="mtg-panel">
            <h3>{inspectedTitle}</h3>
            <div className="mtg-log-list">
              {inspectedCards.length === 0 && <span className="mtg-dim">Empty</span>}
              {inspectedCards.map((card, index) => {
                const cardPlayable = typeof card.id === 'number' ? actions.get(card.id) : undefined;
                return (
                  <div
                    key={card.id ?? index}
                    className={`mtg-log-line ${cardPlayable?.length ? 'mtg-log-line-playable' : ''}`}
                    onMouseEnter={() => setHovered(card)}
                    onContextMenu={event => togglePin(card, event)}
                  >
                    <span>{cardName(card)}</span>
                    {cardPlayable?.map(item => (
                      <Button key={item.label} disabled={!interactive} onClick={() => send(item.move)}>{item.label}</Button>
                    ))}
                  </div>
                );
              })}
            </div>
            <Button onClick={() => setInspectedZone(null)}>Close</Button>
          </div>
        )}

        <div className="mtg-panel">
          <h3>Stack ({view.stack?.length ?? 0})</h3>
          <div className="mtg-stack-list">
            {[...(view.stack ?? [])].reverse().map(item => {
              const option = options.find(one => one.stackId !== undefined && one.stackId === item.stackId);
              const stackKey = typeof item.stackId === 'number' ? `s:${item.stackId}` : null;
              return (
                <div
                  key={item.stackId ?? item.objectId}
                  className="mtg-stack-item"
                  data-stack={item.objectId}
                  data-stack-item={item.stackId}
                  onMouseEnter={() => { if (stackKey) setHoveredKey(stackKey); }}
                  onMouseLeave={() => setHoveredKey(prev => prev === stackKey ? null : prev)}
                  onPointerDown={event => startStackDrag(item.stackId, event)}
                >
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
