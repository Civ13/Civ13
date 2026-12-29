import { Component, type PointerEventHandler, type ReactNode, createRef } from 'react';
import { backImage } from './art';
import { CardTile } from './cards';
import { type Beat, ends, plan } from './motion';
import type { CardView, GameView, RecentEvent } from './types';

/** Where something is in the window: its middle, and how large it is when it is not turned. */
type Place = { x: number; y: number; width: number; height: number; turned?: boolean; group?: 'table' | 'hand'; node?: HTMLElement };
type Places = Map<number, Place>;
type Snapshot = { beats: Beat[]; cards: Places; stack: Places; lag: number };
/** A spell shown in the middle. */
type Shown = { key: string; card: CardView };

type Props = {
  view: GameView;
  moving: boolean;
  /** What the player has picked so far, since a picked land moves to a pile of its own. */
  picks?: string;
  /** Suppresses Stage's horizontal FLIP on hand cards while the player is manually drag-reordering. */
  skipHandFlip?: boolean;
  assetBaseUrl?: string | null;
  onPointerDown?: PointerEventHandler;
  children: ReactNode;
};

const EASE = 'cubic-bezier(0.35, 0.05, 0.25, 1)';
const SOFT = 'ease-in-out';
/** How wide a card is when it goes into a pile. */
const PILE = 24;
/** The shortest a glow may last, so that it never becomes a flash. */
const GLOW = 650;
/** Cards that move together start a little after one another. */
const STAGGER = 70;
const MOST_BACKS = 7;

const nothing = () => {};

function placeOf(node: HTMLElement): Place {
  const box = node.getBoundingClientRect();
  return { x: box.left + box.width / 2, y: box.top + box.height / 2, width: node.offsetWidth, height: node.offsetHeight, turned: node.classList.contains('mtg-card-turned'), node };
}

/**
 * Plays what happened between one view and the next over the table. The table
 * itself always shows the newest view, and can be used while it plays.
 */
export class Stage extends Component<Props, { shown: Shown[] }, Snapshot | null> {
  state: { shown: Shown[] } = { shown: [] };
  private readonly root = createRef<HTMLDivElement>();
  private readonly layer = createRef<HTMLDivElement>();
  private readonly running = new Set<Animation>();
  private readonly timers = new Set<ReturnType<typeof setTimeout>>();
  private until = 0;
  /** Spells whose show was ended, which are still to be taken away. */
  private stale = false;

  getSnapshotBeforeUpdate(before: Props): Snapshot | null {
    const { view, moving, picks } = this.props;
    const same = before.view === view;
    if (same && before.moving === moving && before.picks === picks) return null;
    const another = before.view.matchId !== view.matchId;
    if (!moving || another) this.stop();
    if (!moving || another || document.hidden || !this.layer.current?.animate) return null;
    const beats = same ? [] : plan(before.view, view);
    // Lands change piles when they are tapped or picked, also when nothing else happens.
    if (!beats.length) return { beats, ...this.places(), lag: same ? 0 : Math.max(0, this.until - performance.now()) };
    // What the player did themselves is shown at once. Anything else waits for the end of what plays now.
    const left = this.until - performance.now();
    const own = beats.some(beat => beat.events.some(event => event.seat === view.viewerSeat && (event.type === 'cast' || event.from === 'hand')));
    if (own || left > 2500) this.stop();
    return { beats, ...this.places(), lag: Math.max(0, this.until - performance.now()) };
  }

  componentDidUpdate(_before: Props, _state: unknown, snapshot: Snapshot | null) {
    if (snapshot) this.play(snapshot);
    else if (this.stale) {
      this.stale = false;
      if (this.state.shown.length) this.setState({ shown: [] });
    }
  }

  componentWillUnmount() {
    this.stop();
  }

  render() {
    return (
      <div className={`mtg-arena ${this.props.moving ? 'mtg-moving' : ''}`} ref={this.root} onPointerDownCapture={this.props.onPointerDown}>
        {this.props.children}
        <div className="mtg-layer" ref={this.layer} aria-hidden="true">
          {this.state.shown.map(({ key, card }) => (
            <div key={key} className="mtg-shown" data-shown={key}>
              <CardTile card={card} assetBaseUrl={this.props.assetBaseUrl} className="mtg-card-large" onHover={nothing} />
            </div>
          ))}
        </div>
      </div>
    );
  }

  /** Ends everything that plays, which leaves the table as it is. */
  private stop() {
    for (const timer of this.timers) clearTimeout(timer);
    this.timers.clear();
    for (const animation of [...this.running]) animation.cancel();
    this.running.clear();
    this.layer.current?.querySelectorAll('.mtg-flyer, .mtg-ring, .mtg-float, .mtg-orb').forEach(node => node.remove());
    this.until = 0;
    this.stale = true;
  }

  private later(delay: number, task: () => void) {
    const timer = setTimeout(() => {
      this.timers.delete(timer);
      task();
    }, delay);
    this.timers.add(timer);
  }

  private places(): { cards: Places; stack: Places } {
    const cards: Places = new Map();
    const stack: Places = new Map();
    this.root.current?.querySelectorAll<HTMLElement>('.mtg-arena-main [data-card]').forEach(node => {
      cards.set(Number(node.dataset.card), { ...placeOf(node), group: node.closest('.mtg-hand') ? 'hand' : 'table' });
    });
    this.root.current?.querySelectorAll<HTMLElement>('[data-stack]').forEach(node => stack.set(Number(node.dataset.stack), { ...placeOf(node), width: PILE * 2 }));
    return { cards, stack };
  }

  /** A pile, a hand, a life total or a player's side of the table. */
  private spot(name: string): Place | undefined {
    const node = this.root.current?.querySelector<HTMLElement>(`[data-spot="${name}"]`);
    if (!node) return undefined;
    return name.startsWith('life') ? placeOf(node) : { ...placeOf(node), width: PILE };
  }

  private animate(node: HTMLElement, frames: Keyframe[], options: KeyframeAnimationOptions, gone = false) {
    const animation = node.animate(frames, { fill: 'backwards', ...options });
    this.running.add(animation);
    const over = () => {
      this.running.delete(animation);
      if (gone) node.remove();
    };
    animation.onfinish = over;
    animation.oncancel = over;
  }

  /** Puts something over the table with its middle at a place. */
  private put(node: HTMLElement, at: Place, width = at.width, height = at.height): HTMLElement {
    const origin = this.layer.current!.getBoundingClientRect();
    Object.assign(node.style, { left: `${at.x - origin.left - width / 2}px`, top: `${at.y - origin.top - height / 2}px`, width: `${width}px`, height: `${height}px` });
    this.layer.current!.append(node);
    return node;
  }

  /** A card that is over the table, on its way from one place to another. */
  private flyer(card: HTMLElement, at: Place): HTMLElement {
    const box = document.createElement('div');
    box.className = `mtg-flyer ${at.group === 'hand' ? 'mtg-hand' : 'mtg-board-row'}`;
    Object.assign(card.style, { margin: '0', top: '0', left: '0', width: `${at.width}px`, height: `${at.height}px` });
    // It leaves its pile, or is not in it yet.
    card.classList.remove('mtg-card-under');
    card.querySelector('.mtg-pile-count')?.remove();
    if (!at.turned) card.style.transform = 'none';
    box.append(card);
    return this.put(box, at);
  }

  /** The back of a player's card goes from one place to another. */
  private flyBack(seat: number | undefined, from: Place, to: Place, delay: number, time: number, vanish: boolean) {
    const base: Place = { ...from, width: 62, height: 86, group: 'table' };
    this.later(delay, () => {
      const card = document.createElement('div');
      card.className = 'mtg-card mtg-card-back';
      card.style.backgroundImage = backImage(this.props.assetBaseUrl, this.props.view.players?.find(player => player.seat === seat)?.back) ?? '';
      this.fly(this.flyer(card, base), base, from, to, 0, time, vanish);
    });
  }

  private fly(box: HTMLElement, base: Place, from: Place, to: Place, delay: number, duration: number, vanish = false) {
    const at = (place: Place) => ({ translate: `${place.x - base.x}px ${place.y - base.y}px`, scale: `${place.width / base.width}` });
    const frames: Keyframe[] = vanish ? [{ ...at(from), opacity: 1 }, { opacity: 1, offset: 0.6 }, { ...at(to), opacity: 0 }] : [at(from), at(to)];
    // One that waits where it is can still move in another part before.
    this.animate(box, frames, { delay, duration, easing: EASE, fill: from === base ? 'forwards' : 'both' }, true);
  }

  /** Keeps a card of the table unseen until its picture has flown there. */
  private hide(node: HTMLElement | undefined, duration: number) {
    if (node) this.animate(node, [{ opacity: 0 }, { opacity: 0 }], { duration });
  }

  /** One slow glow around a card or a player. */
  private glow(kind: 'use' | 'aim' | 'hurt' | 'made', at: Place, delay: number, duration: number) {
    const ring = document.createElement('div');
    ring.className = `mtg-ring mtg-ring-${kind}`;
    const [width, height] = at.turned ? [at.height, at.width] : [at.width, at.height];
    this.put(ring, at, width + 8, height + 8);
    this.animate(ring, [{ opacity: 0 }, { opacity: 1, offset: 0.4 }, { opacity: 0 }], { delay, duration: Math.max(GLOW, duration), easing: SOFT, fill: 'both' }, true);
  }

  private number(text: string, kind: 'loss' | 'gain', at: Place, delay: number) {
    const node = document.createElement('div');
    node.className = `mtg-float mtg-float-${kind}`;
    node.textContent = text;
    this.put(node, at, 60, 30);
    this.animate(node, [
      { translate: '0 6px', opacity: 0 }, { translate: '0 0', opacity: 1, offset: 0.2 }, { translate: '0 -12px', opacity: 1, offset: 0.7 }, { translate: '0 -20px', opacity: 0 },
    ], { delay, duration: 1200, easing: 'linear', fill: 'both' }, true);
  }

  private play({ beats, cards: before, stack: stackBefore, lag }: Snapshot) {
    if (!this.layer.current) return;
    const { cards: after, stack: stackAfter } = this.places();
    const start = (beat: Beat) => beat.at + lag;
    if (beats.length) this.until = performance.now() + lag + ends(beats);

    const leaves = beats.filter(beat => beat.kind === 'leave');
    const arrives = beats.find(beat => beat.kind === 'arrive');
    const dealt = beats.find(beat => beat.kind === 'deal');
    const settle = leaves.length ? start(leaves[leaves.length - 1]) + leaves[leaves.length - 1].time / 2 : arrives ? start(arrives) : lag;
    for (const [id, now] of after) {
      const was = before.get(id);
      if (!was || was.group !== now.group || !now.node) continue;
      if (this.props.skipHandFlip && now.group === 'hand') continue;
      const [x, y] = [was.x - now.x, was.y - now.y];
      // When nothing happened, only what changed its place in the row moves, and not a table that was pushed up or down.
      if (Math.abs(x) + (beats.length ? Math.abs(y) : 0) > 1) {
        const delay = now.group === 'table' ? settle : dealt ? start(dealt) : lag;
        this.animate(now.node, [{ translate: `${x}px ${y}px` }, { translate: '0px 0px' }], { delay, duration: 380, easing: EASE, composite: 'add' });
      }
    }

    // A card that is gone from its place waits there until its part comes.
    const ghosts = new Map<number, { box: HTMLElement; place: Place }>();
    const ghost = (id: number | undefined) => {
      if (id === undefined) return undefined;
      const place = before.get(id);
      if (!ghosts.has(id) && place?.node && after.get(id)?.group !== place.group) ghosts.set(id, { box: this.flyer(place.node, place), place });
      return ghosts.get(id);
    };

    const middle = this.middle();
    const casts = beats.filter(beat => beat.kind === 'cast' && beat.events[0].card);
    const shown = new Set(casts.map(beat => beat.events[0].id));
    // Until the others have closed up, a card is still where it was.
    const at = (id: number, when: number): Place | undefined => {
      const [was, now] = [before.get(id), after.get(id)];
      return now && was && was.group === now.group && when < settle ? { ...now, x: was.x, y: was.y } : now ?? ghosts.get(id)?.place;
    };
    const locate = (target: string | undefined, when: number): Place | undefined => {
      const [kind, id] = (target ?? '').split(':');
      return kind === 'p' ? this.spot(`life:${id}`) : kind === 'o' ? at(Number(id), when) : undefined;
    };

    // Everything that leaves is put over the table first, since other parts look for it there.
    for (const { events } of beats) for (const event of events) if (event.type === 'move' && !after.has(event.id ?? -1)) ghost(event.id);

    beats.forEach((beat, index) => {
      const when = start(beat);
      if (beat.kind === 'ability') {
        for (const event of beat.events) {
          const source = at(event.id ?? -1, when);
          if (source) this.glow('use', source, when, beat.time);
        }
      }
      if (beat.kind === 'cast' || beat.kind === 'ability') {
        for (const target of new Set(beat.events.flatMap(event => event.targets ?? []))) {
          const place = locate(target, when);
          if (place) this.glow('aim', place, when + beat.time * 0.3, beat.time * 0.7);
        }
      }
      if (beat.kind === 'deal') this.deal(beat, when, after);
      if (beat.kind === 'strike') this.strike(beat, when, id => at(id, when) ?? (shown.has(id) ? middle : undefined), target => locate(target, when), ghosts);
      if (beat.kind === 'leave') {
        beat.events.forEach((event, nr) => {
          const delay = when + Math.min(nr * STAGGER, beat.time / 2);
          const pile = this.spot(`${event.to}:${event.seat}`);
          const goal = after.get(event.id ?? -1);
          const gone = ghost(event.id);
          if (gone && pile && !event.token) {
            this.fly(gone.box, gone.place, gone.place, goal ?? pile, delay, beat.time, !goal);
            if (goal) this.hide(goal.node, delay + beat.time);
          } else if (gone) {
            this.animate(gone.box, [{ opacity: 1, scale: '1' }, { opacity: 0, scale: '0.86' }], { delay, duration: beat.time, easing: SOFT, fill: 'forwards' }, true);
          } else if (event.from === 'hand' && pile) {
            const hand = this.spot(`hand:${event.seat}`);
            if (hand) this.flyBack(event.seat, hand, pile, delay, beat.time, true);
          }
        });
      }
      if (beat.kind === 'arrive') {
        beat.events.forEach((event, nr) => {
          const goal = after.get(event.id ?? -1);
          if (!goal?.node) return;
          const delay = when + Math.min(nr * STAGGER, beat.time / 2);
          const old = ghost(event.id);
          // The spell in the middle flies there itself.
          if (this.followed(beats, index, event)) this.hide(goal.node, when + beat.time);
          else if (old) {
            this.fly(old.box, old.place, old.place, goal, delay, beat.time);
            this.hide(goal.node, delay + beat.time);
          } else {
            const from = stackBefore.get(event.id ?? -1) ?? this.spot(`${event.from}:${event.seat}`);
            if (from) this.arrive(goal, from, delay, beat.time);
            else {
              this.animate(goal.node, [{ opacity: 0, scale: '0.7' }, { opacity: 1, scale: '1' }], { delay, duration: beat.time, easing: EASE });
              this.glow('made', goal, delay + beat.time / 2, GLOW);
            }
          }
        });
      }
    });

    for (const { box } of ghosts.values()) this.later(lag + ends(beats) + STAGGER, () => box.remove());

    const old = this.stale ? [] : this.state.shown;
    this.stale = false;
    if (!casts.length && old === this.state.shown) return;
    this.setState({ shown: [...old, ...casts.map(beat => ({ key: `${beat.events[0].seq}`, card: beat.events[0].card! }))] }, () => {
      casts.forEach(beat => this.show(beats, beat, start, before, after, stackAfter, middle));
    });
  }

  /** Whether a card that comes onto the table is the spell that is shown just before. */
  private followed(beats: Beat[], index: number, event: RecentEvent): boolean {
    const last = beats[index - 1];
    return last?.kind === 'cast' && last.events[0].id === event.id && Boolean(last.events[0].card);
  }

  private middle(): Place {
    const box = (this.root.current?.querySelector('.mtg-battlefield') ?? this.root.current)!.getBoundingClientRect();
    return { x: box.left + box.width / 2, y: box.top + box.height / 2, width: 146, height: 204 };
  }

  /** A card flies in as it is on the table, with its picture if that has come by then. */
  private arrive(goal: Place, from: Place, delay: number, time: number) {
    this.hide(goal.node, delay + time);
    this.later(delay, () => {
      if (!goal.node?.isConnected) return;
      const copy = goal.node.cloneNode(true) as HTMLElement;
      this.fly(this.flyer(copy, goal), goal, from, goal, 0, time);
    });
  }

  /** The backs of cards go from one pile to another, such as from the library to a hand. */
  private deal(beat: Beat, at: number, after: Places) {
    beat.events.slice(0, MOST_BACKS).forEach((event, nr) => {
      const from = this.spot(`${event.from}:${event.seat}`);
      const card = event.id !== undefined && event.to === 'hand' ? after.get(event.id) : undefined;
      const to = card ?? this.spot(`${event.to}:${event.seat}`);
      if (!from || !to) return;
      const delay = at + nr * STAGGER;
      this.flyBack(event.seat, from, to, delay, beat.time, !card);
      this.hide(card?.node, delay + beat.time * 0.9);
    });
  }

  /** Attackers lean towards what they hit and back again. Anything else sends a soft light there. */
  private strike(beat: Beat, at: number, source: (id: number) => Place | undefined, locate: (target?: string) => Place | undefined, ghosts: Map<number, { box: HTMLElement; place: Place }>) {
    const { time, events } = beat;
    const hit = at + time * 0.45;
    const attackers = new Set((this.props.view.combat?.attackers ?? []).map(attacker => attacker.id));
    const damage = events.filter(event => event.type === 'damage');
    const first = [...damage].sort((one, other) => Number(attackers.has(other.id)) - Number(attackers.has(one.id)));
    const leaning = new Set<number>();
    const met = new Set<string>();
    for (const { id = -1, target = '', combat } of first) {
      const from = source(id);
      const to = locate(target);
      if (!from || !to) continue;
      const [x, y] = [to.x - from.x, to.y - from.y];
      const far = Math.hypot(x, y) || 1;
      if (combat) {
        const node = ghosts.get(id)?.box ?? from.node;
        if (!node || leaning.has(id) || met.has(`o:${id}`)) continue;
        leaning.add(id);
        met.add(target);
        const lean = Math.min(70, far * 0.45) / far;
        this.animate(node, [{ translate: '0px 0px' }, { translate: `${x * lean}px ${y * lean}px`, offset: 0.45 }, { translate: '0px 0px' }], { delay: at, duration: time, easing: SOFT, composite: 'add' });
      } else {
        const orb = document.createElement('div');
        orb.className = 'mtg-orb';
        this.put(orb, from, 22, 22);
        this.animate(orb, [{ translate: '0px 0px', opacity: 0 }, { opacity: 0.9, offset: 0.3 }, { translate: `${x}px ${y}px`, opacity: 0 }], { delay: at, duration: time * 0.6, easing: SOFT, fill: 'both' }, true);
      }
    }

    const sums = new Map<string, number>();
    const count = (key: string, amount: number) => sums.set(key, (sums.get(key) ?? 0) + amount);
    const life = events.filter(event => event.type === 'life');
    for (const event of life) count(`p:${event.seat}${(event.amount ?? 0) > 0 ? ':gain' : ''}`, event.amount ?? 0);
    for (const event of damage) {
      // A player's damage is told as the life it costs.
      if (!life.some(one => `p:${one.seat}` === event.target && (one.amount ?? 0) < 0)) count(event.target ?? '', -(event.amount ?? 0));
    }
    for (const [key, amount] of sums) {
      const place = locate(key);
      if (!place || !amount) continue;
      if (amount < 0) this.glow('hurt', place, hit, time * 0.7);
      this.number(amount < 0 ? `-${-amount}` : `+${amount}`, amount < 0 ? 'loss' : 'gain', amount < 0 ? place : { ...place, x: place.x + 34 }, hit);
    }
  }

  /** Shows a spell in the middle, and then where it goes: to its place on the table, the stack or the graveyard. */
  private show(beats: Beat[], beat: Beat, start: (beat: Beat) => number, before: Places, after: Places, stack: Places, middle: Place) {
    const event = beat.events[0];
    const box = this.layer.current?.querySelector<HTMLElement>(`[data-shown="${event.seq}"]`);
    if (!box) return;
    this.put(box, middle);
    const id = event.id ?? -1;
    const next = beats[beats.indexOf(beat) + 1];
    const lands = next?.kind === 'arrive' && next.events.some(one => one.id === id);
    const strikes = next?.kind === 'strike' && next.events.some(one => one.id === id);
    const goal = lands ? after.get(id) : undefined;
    const from = before.get(id) ?? this.spot(`hand:${event.seat}`) ?? middle;
    const to = goal ?? (lands ? this.spot(`board:${event.seat}`) : stack.get(id) ?? this.spot(`graveyard:${event.seat}`)) ?? middle;
    const at = start(beat);
    const come = Math.min(320, beat.time * 0.35);
    const leave = next && (lands || strikes) ? start(next) + (strikes ? next.time * 0.5 : 0) : at + beat.time * 0.75;
    const go = lands && next ? next.time : 420;
    const life = leave + go - at;
    const step = (place: Place) => ({ translate: `${place.x - middle.x}px ${place.y - middle.y}px`, scale: `${place.width / middle.width}` });
    this.animate(box, [
      { ...step(from), opacity: 0, easing: EASE },
      { ...step(middle), opacity: 1, offset: Math.min(0.45, come / life), easing: 'linear' },
      { ...step(middle), opacity: 1, offset: Math.max(0.46, (leave - at) / life), easing: EASE },
      { ...step(to), opacity: goal ? 1 : 0 },
    ], { delay: at, duration: life, fill: 'both' });
    this.until = Math.max(this.until, performance.now() + at + life);
    this.later(at + life, () => this.setState(({ shown }) => ({ shown: shown.filter(one => one.key !== `${event.seq}`) })));
  }
}
