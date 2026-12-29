import { type ReactNode, useRef } from 'react';
import type { CombatOutcome, MinBlockerStatus } from './combat';
import type { BattlefieldCardView } from './types';

/** One thing that is true of a card on the table, shown on it. */
export type Mark = {
  key: string;
  /** What the mark says; short, since a card is small. */
  label: string;
  /** What it means, for the tooltip and the panel at the side. */
  note: string;
  icon?: ReactNode;
};

const icon = (path: string) => <svg className="mtg-mark-icon" viewBox="0 0 16 16" aria-hidden="true"><path d={path} /></svg>;
const STAR = 'M8 1.5l1.9 4.2 4.6.5-3.4 3.1.9 4.5L8 11.5l-4 2.3.9-4.5L1.5 6.2l4.6-.5z';
const FLAKE = 'M7.4 1h1.2v5.4l3.7-3.7.9.9-3.7 3.7H15v1.3H9.5l3.7 3.7-.9.9-3.7-3.7V15H7.4V9.5l-3.7 3.7-.9-.9 3.7-3.7H1V7.3h5.5L2.8 3.6l.9-.9 3.7 3.7z';
const TURN = 'M8 2.5a5.5 5.5 0 1 1-5.2 7.3l1.5-.5A3.9 3.9 0 1 0 8 4.1V6L4.2 3.3 8 .6z';

/** Counters that are shown as a round number on the card, as they change how strong it is. */
const STRENGTH = ['+1/+1', '-1/-1'];
/** Counters that a card shows elsewhere, or as a mark of its own. */
const OTHERWISE = [...STRENGTH, 'loyalty', 'defense', 'stun', 'shield'];

const isCreature = (card: BattlefieldCardView) => typeof card.power === 'number';
const has = (card: BattlefieldCardView, keyword: string) => Boolean(card.keywords?.some(one => one.toLowerCase() === keyword));
const counted = (label: string, count: number) => count > 1 ? `${label} ${count}` : label;
const many = (count: number, one: string) => `${count} ${one}${count === 1 ? '' : 's'}`;
const capitalize = (text: string) => text ? text[0].toUpperCase() + text.slice(1) : text;

/** Evergreen keyword icons rendered as a compact strip on creatures. */
const KEYWORD_BADGES: { match: (kw: string) => boolean; key: string; short: string; label: string; path: string }[] = [
  { match: k => k === 'flying', key: 'flying', short: 'Fly', label: 'Flying', path: 'M2 11c3-5 7-7 12-8-2 4-4 7-9 9l-3-1z' },
  { match: k => k === 'reach', key: 'reach', short: 'Rch', label: 'Reach', path: 'M3 13L13 3M8 3h5v5' },
  { match: k => k === 'double strike', key: 'doublestrike', short: '2S', label: 'Double strike', path: 'M3 13l4-8 2 2-4 8-2-2zm5-2l4-8 2 2-4 8-2-2z' },
  { match: k => k === 'first strike', key: 'firststrike', short: '1S', label: 'First strike', path: 'M9 1L3 9h4l-1 6 7-8H9l0-6z' },
  { match: k => k === 'deathtouch', key: 'deathtouch', short: 'DT', label: 'Deathtouch', path: 'M8 2a4.5 4.5 0 0 0-3 7.8V13h6V9.8A4.5 4.5 0 0 0 8 2zm-1.5 5a1 1 0 1 1 0-2 1 1 0 0 1 0 2zm3 0a1 1 0 1 1 0-2 1 1 0 0 1 0 2z' },
  { match: k => k === 'lifelink', key: 'lifelink', short: 'LL', label: 'Lifelink', path: 'M8 14s-5.5-3.5-5.5-7.2A3.2 3.2 0 0 1 8 4.6a3.2 3.2 0 0 1 5.5 2.2C13.5 10.5 8 14 8 14z' },
  { match: k => k === 'trample', key: 'trample', short: 'Trm', label: 'Trample', path: 'M2 12h12v2H2v-2zm2-2l4-7 4 7H4z' },
  { match: k => k === 'vigilance', key: 'vigilance', short: 'Vig', label: 'Vigilance', path: 'M1.5 8S4 4 8 4s6.5 4 6.5 4-2.5 4-6.5 4S1.5 8 1.5 8zm6.5 2a2 2 0 1 0 0-4 2 2 0 0 0 0 4z' },
  { match: k => k === 'menace', key: 'menace', short: 'Men', label: 'Menace', path: 'M2 5l4 3-4 3V5zm12 0l-4 3 4 3V5z' },
  { match: k => k === 'defender', key: 'defender', short: 'Def', label: 'Defender', path: 'M8 1.5L2.5 4v4.5c0 3.2 2.4 5.3 5.5 6 3.1-.7 5.5-2.8 5.5-6V4L8 1.5z' },
  { match: k => k === 'haste', key: 'haste', short: 'Hst', label: 'Haste', path: 'M2 5h7l-2 3h7l-7 5 1-3H2l3-2-3-3z' },
  { match: k => k === 'indestructible', key: 'indestructible', short: 'Ind', label: 'Indestructible', path: 'M8 1l6 3v5c0 3.5-2.6 5.4-6 6-3.4-.6-6-2.5-6-6V4l6-3zm0 2.2L4 5.2v3.6c0 2.3 1.7 3.7 4 4.2 2.3-.5 4-1.9 4-4.2V5.2L8 3.2z' },
  { match: k => k === 'hexproof' || k.startsWith('hexproof from'), key: 'hexproof', short: 'Hex', label: 'Hexproof', path: 'M8 1.5l5.5 3.2v6.6L8 14.5l-5.5-3.2V4.7L8 1.5z' },
  { match: k => k === 'ward' || k.startsWith('ward '), key: 'ward', short: 'Wrd', label: 'Ward', path: 'M8 2l5 2.5V8c0 3-2 5-5 6-3-1-5-3-5-6V4.5L8 2zm0 3v5' },
];

export function evergreenKeywords(card: BattlefieldCardView): { key: string; label: string; title: string; path: string }[] {
  if (!card.keywords?.length) return [];
  const found: { key: string; label: string; title: string; path: string }[] = [];
  const seen = new Set<string>();
  for (const raw of card.keywords) {
    const lower = raw.toLowerCase().trim();
    const spec = KEYWORD_BADGES.find(badge => badge.match(lower));
    if (spec && !seen.has(spec.key)) {
      seen.add(spec.key);
      found.push({ key: spec.key, label: spec.label, title: raw, path: spec.path });
    }
  }
  return found;
}

/** Everything a card on the table shows about itself, the most pressing first. */
export function cardMarks(card: BattlefieldCardView): Mark[] {
  const counters = card.counters ?? {};
  const marks: Mark[] = [];
  const add = (key: string, label: string, note: string, picture?: ReactNode) => marks.push({ key, label, note, icon: picture });
  if (counters.stun) {
    add('stunned', counted('Stunned', counters.stun), `It has ${many(counters.stun, 'stun counter')}. When it would untap, it loses one of them instead.`, icon(STAR));
  }
  if (card.frozen) add('frozen', 'Frozen', 'It stays tapped in the next untap step of its controller.', icon(FLAKE));
  if (card.sick && isCreature(card) && !has(card, 'haste')) {
    add('new', 'New', "It came under its player's control this turn, so it cannot attack or be tapped for its abilities yet.");
  }
  if (counters.shield) add('shield', counted('Shield', counters.shield), 'The next time it would be destroyed or dealt damage, a shield counter is removed instead.');
  if (card.shields) add('regenerates', 'Regenerates', 'The next time it would be destroyed this turn, it is tapped instead.');
  if (typeof card.goadedBy === 'number') add('goaded', 'Goaded', 'It has to attack each turn, and not the player who goaded it if it can attack another.');
  if (card.suspected) add('suspected', 'Suspected', 'It has menace and cannot block.');
  if (card.prepared) add('prepared', 'Prepared', 'Its player may cast a copy of its spell.');
  if (card.isCommander) add('commander', 'Commander', 'This permanent is a commander.');
  if (card.faceDown && card.veil) add('veil', capitalize(card.veil), `It is face down via ${card.veil}.`);
  if (card.chosen) add('chosen', `Chosen: ${card.chosen}`, `The chosen value for this permanent is ${card.chosen}.`);
  if (card.doors?.length || card.subtypes?.some(sub => sub.toLowerCase() === 'room')) {
    const doors = card.doors ?? [];
    const hasLeft = doors.includes('left');
    const hasRight = doors.includes('right');
    const doorLabel = hasLeft && hasRight ? 'Doors: L+R' : hasLeft ? 'Door: L' : hasRight ? 'Door: R' : 'Doors: Locked';
    const doorNote = doors.length ? `Unlocked doors: ${doors.join(', ')}.` : 'Both Room doors are locked.';
    add('doors', doorLabel, doorNote);
  }
  for (const [kind, count] of Object.entries(counters)) {
    if (count && !OTHERWISE.includes(kind)) add(`counter-${kind}`, `${count} ${kind}`, `It has ${many(count, `${kind} counter`)}.`);
  }
  return marks;
}

/** What is true of a card in full sentences, for the panel at the side. */
export function cardNotes(card: BattlefieldCardView): { label: string; note: string }[] {
  const notes = cardMarks(card).map(({ label, note }) => ({ label, note }));
  for (const kind of STRENGTH) {
    const count = card.counters?.[kind];
    if (count) notes.push({ label: `${count > 1 ? `${count} x ` : ''}${kind} counter${count > 1 ? 's' : ''}`, note: `Its power and toughness are ${count} ${kind.startsWith('+') ? 'higher' : 'lower'}.` });
  }
  if (card.tapped) notes.unshift({ label: 'Tapped', note: isCreature(card) ? 'It cannot attack or block until it untaps.' : 'It has been used, and untaps at the start of its player’s next turn.' });
  if (card.token) notes.push({ label: 'Token', note: 'It was made by a spell or an ability, and is gone once it leaves the table.' });
  return notes;
}

/** How often a value has changed since it was first shown, to play an effect only on a change. */
export function useChanges(value: string | number): number {
  const seen = useRef({ value, count: 0 });
  if (seen.current.value !== value) seen.current = { value, count: seen.current.count + 1 };
  return seen.current.count;
}

/** Whether a creature is now stronger or weaker than its card says. */
function strength(card: BattlefieldCardView): string {
  if (typeof card.power !== 'number' || typeof card.toughness !== 'number' || typeof card.printedPower !== 'number' || typeof card.printedToughness !== 'number') return '';
  const change = card.power - card.printedPower + card.toughness - card.printedToughness;
  return change > 0 ? 'mtg-card-pt-up' : change < 0 ? 'mtg-card-pt-down' : '';
}

/** Power and toughness, loyalty or defense, in the corner of the card. */
function Strength({ card }: { card: BattlefieldCardView }) {
  const damage = card.damage ?? 0;
  const creature = typeof card.power === 'number' && typeof card.toughness === 'number';
  const change = strength(card);
  const text = creature ? `${card.power}/${card.toughness}${damage > 0 ? ` (-${damage})` : ''}` : `${card.loyalty ?? card.defense ?? ''}`;
  const changes = useChanges(text);
  if (!text) return null;
  const title = creature
    ? `Power ${card.power}, toughness ${card.toughness}${change ? `; the card says ${card.printedPower}/${card.printedToughness}` : ''}${damage > 0 ? `; ${damage} damage this turn` : ''}`
    : typeof card.loyalty === 'number' ? 'Loyalty' : 'Defense';
  return (
    <span key={changes} title={title} className={['mtg-card-pt', damage > 0 ? 'mtg-card-pt-damaged' : '', change, changes ? 'mtg-changed' : ''].filter(Boolean).join(' ')}>
      {change && <span className="mtg-card-pt-arrow" aria-hidden="true">{change === 'mtg-card-pt-up' ? '▲' : '▼'}</span>}{text}
    </span>
  );
}

/** The marks on a card. They stay upright when the card is turned, and off the line with the artist. */
export function CardMarks({
  card,
  badge,
  pile,
  minBlockers,
  blockOrder,
  outcome,
  onTable,
}: {
  card: BattlefieldCardView;
  badge?: string;
  pile?: number;
  minBlockers?: MinBlockerStatus | null;
  blockOrder?: string;
  outcome?: CombatOutcome | null;
  onTable?: boolean;
}) {
  const marks = cardMarks(card);
  const shown = marks.slice(0, marks.length > 3 ? 2 : 3);
  const rest = marks.slice(shown.length);
  const kwIcons = onTable && isCreature(card) ? evergreenKeywords(card) : [];
  return (
    <div className="mtg-card-marks">
      <div className="mtg-card-chips">
        {badge && <span className="mtg-chip mtg-chip-badge">{badge}</span>}
        {minBlockers && (
          <span
            className={`mtg-chip ${minBlockers.satisfied ? 'mtg-chip-menace-ok' : 'mtg-chip-menace'}`}
            title={`Needs at least ${minBlockers.required} blockers (${minBlockers.current} assigned).`}
          >
            {minBlockers.current}/{minBlockers.required}
          </span>
        )}
        {blockOrder && (
          <span className="mtg-chip mtg-chip-order" title={`Blocker order: ${blockOrder}`}>
            {blockOrder}
          </span>
        )}
        {outcome && (
          <span className={`mtg-chip mtg-chip-outcome mtg-chip-outcome-${outcome.tone}`} title={`Combat preview: ${outcome.label}`}>
            {outcome.label}
          </span>
        )}
        {shown.map(({ key, label, note, icon: picture }) => (
          <span key={`${key} ${label}`} className={`mtg-chip mtg-chip-${key.split('-')[0]}`} title={note}>{picture}{label}</span>
        ))}
        {rest.length > 0 && <span className="mtg-chip" title={rest.map(({ label }) => label).join(', ')}>+{rest.length}</span>}
      </div>
      {kwIcons.length > 0 && (
        <div className="mtg-kw-strip" aria-label="Keywords">
          {kwIcons.slice(0, 6).map(({ key, label, title, path }) => (
            <span key={key} className={`mtg-kw-icon mtg-kw-${key}`} title={title} aria-label={label}>
              <svg viewBox="0 0 16 16" aria-hidden="true"><path d={path} /></svg>
            </span>
          ))}
        </div>
      )}
      {card.counters?.stun ? (
        <span className="mtg-stars" aria-hidden="true">{[0, 1, 2].map(at => <span key={at}>{icon(STAR)}</span>)}</span>
      ) : null}
      {pile ? <span className="mtg-pile-count" title={`${pile} of them lie here.`}>x{pile}</span> : null}
      {card.tapped ? <span className="mtg-tap-mark" title="Tapped">{icon(TURN)}</span> : null}
      <div className="mtg-card-numbers">
        <div className="mtg-card-extras">
          {STRENGTH.map(kind => {
            const count = card.counters?.[kind];
            return count ? <span key={`${kind} ${count}`} className={`mtg-disc ${kind.startsWith('+') ? 'mtg-disc-up' : 'mtg-disc-down'}`} title={many(count, `${kind} counter`)}>{kind[0]}{count}</span> : null;
          })}
          {card.token ? <span className="mtg-token-mark" title="A token: it is gone once it leaves the table.">Token</span> : null}
        </div>
        <Strength card={card} />
      </div>
    </div>
  );
}
