import { useEffect, useRef, useState } from 'react';
import { Button } from 'tgui-core/components';
import { type Ask } from './parts';
import type { HelpView } from './types';

/** How long the game server may stay silent before the player can ask again, in milliseconds. */
const SILENCE = 25_000;
const LONGEST_WISH = 300;

export type DeckHelp = {
  waiting: boolean;
  /** What was said last. */
  said: HelpView | null;
  failed: boolean;
  send: (words: string, cards: Record<string, number>) => void;
  clear: () => void;
};

/** Sends a wish for a deck, and looks again until the game server has the answer. */
export function useDeckHelp(ask: Ask, help: HelpView | null | undefined, refusal: string | null | undefined, onAnswer: (answer: HelpView) => void): DeckHelp {
  // What is waited for: a new answer, or one that already has an id.
  const [wanted, setWanted] = useState<string | null>(null);
  const [said, setSaid] = useState<HelpView | null>(null);
  const [failed, setFailed] = useState(false);
  const latest = useRef({ ask, onAnswer });
  latest.current = { ask, onAnswer };

  useEffect(() => {
    if (wanted === null || !help || (wanted !== 'new' && help.id !== wanted)) return;
    if (help.waiting) {
      setWanted(help.id ?? null);
      const next = setTimeout(() => latest.current.ask({ do: 'deck_help', id: help.id }), help.waiting * 1000);
      return () => clearTimeout(next);
    }
    setWanted(null);
    setSaid(help);
    latest.current.onAnswer(help);
  }, [help]);
  useEffect(() => {
    if (wanted !== null && refusal) setWanted(null);
  }, [refusal]);
  useEffect(() => {
    if (wanted === null) return;
    const silence = setTimeout(() => { setWanted(null); setFailed(true); }, SILENCE);
    return () => clearTimeout(silence);
  }, [wanted, help]);

  return {
    waiting: wanted !== null,
    said,
    failed,
    send: (words, cards) => {
      setSaid(null);
      setFailed(false);
      setWanted('new');
      ask({ do: 'deck_help', words, cards });
    },
    clear: () => { setSaid(null); setFailed(false); setWanted(null); },
  };
}

/** A line of an answer, with the names of cards in bold. */
function Line({ text }: { text: string }) {
  return <p>{text.split('**').map((part, at) => at % 2 ? <strong key={at}>{part}</strong> : part)}</p>;
}

/** The answer, and the swaps it proposes. */
export function HelpAnswer({ help }: { help: DeckHelp }) {
  if (help.waiting) return <p className="mtg-dim" role="status">Thinking about your cards. This can take up to a minute.</p>;
  if (help.failed) return <p role="status">No answer came. Try again in a moment.</p>;
  if (!help.said) return null;
  return (
    <div className="mtg-help-answer" role="status">
      {(help.said.lines ?? []).filter(Boolean).map((line, at) => <Line key={at} text={line} />)}
      {help.said.changes?.length ? (
        <ul>
          {help.said.changes.map((change, at) => (
            <li key={at}>
              {change.out ? <>Out: {change.count}x <strong>{change.out}</strong>. </> : null}
              {change.in ? <>In: {change.count}x <strong>{change.in}</strong>.</> : null}
              {change.why ? <span className="mtg-dim"> {change.why.replace(/^./, first => first.toUpperCase())}.</span> : null}
            </li>
          ))}
        </ul>
      ) : null}
    </div>
  );
}

/** The field for a wish or a question, sent with Enter or the button. */
export function WishField({ label, placeholder, button, disabled, empty, onSend, children }: {
  label: string;
  placeholder: string;
  button: string;
  disabled: boolean;
  /** Whether it can be sent without words. */
  empty?: boolean;
  onSend: (words: string) => void;
  children?: React.ReactNode;
}) {
  const [words, setWords] = useState('');
  const closed = disabled || (!empty && !words.trim());
  const send = () => { if (!closed) onSend(words.trim()); };
  return (
    <div className="mtg-wish">
      <input aria-label={label} placeholder={placeholder} value={words} maxLength={LONGEST_WISH} onChange={event => setWords(event.target.value)}
        onKeyDown={event => { if (event.key === 'Enter') { event.preventDefault(); send(); } }} />
      <div className="mtg-controls">
        {children}
        <Button color="good" disabled={closed} onClick={send}>{button}</Button>
      </div>
    </div>
  );
}
