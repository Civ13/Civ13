import { useState } from 'react';
import { Button } from 'tgui-core/components';
import { cardImageUrl } from './art';
import { CardTile, cardName } from './cards';
import type { CardView, GameMove, GameView, PromptOption, PromptView } from './types';

/** What a player has picked but not sent yet. It belongs to one question and is gone with it. */
export type Draft = {
  key: string;
  picks: string[];
  /** Attacker => what it attacks. */
  attacks: Record<string, string>;
  target: string | null;
  /** Blocker => the attackers it blocks. */
  blocks: Record<string, number[]>;
  blocker: number | null;
  damage: Record<string, number>;
  /** The card whose menu is open. */
  menu: number | null;
  /** On a touchscreen: the card that was touched to read it, and the option that a second touch chooses. */
  read: CardView | null;
  look: string | null;
};

/** Gives each target what destroys it, and the last one the rest. */
function sharedOut(prompt: PromptView): Record<string, number> {
  let left = prompt.total ?? 0;
  const options = prompt.options ?? [];
  return Object.fromEntries(options.map((option, at) => {
    const share = at === options.length - 1 ? left : Math.min(left, option.lethal ?? 0);
    left -= share;
    return [option.value, share];
  }));
}

export function draftKey(view: GameView): string {
  return `${view.matchId}:${view.seq}:${view.prompt?.id}`;
}

export function newDraft(view: GameView): Draft {
  const prompt = view.prompt;
  return {
    key: draftKey(view), picks: [], attacks: {}, target: prompt?.attackTargets?.[0]?.value ?? null,
    blocks: {}, blocker: null, damage: prompt?.kind === 'damage' ? sharedOut(prompt) : {}, menu: null, read: null, look: null,
  };
}

/** What a click on something that is asked about does: a changed draft, or the answer itself. */
export function pick(prompt: PromptView, option: PromptOption, draft: Draft): Draft | GameMove {
  if (prompt.kind === 'attack') {
    const { [option.value]: chosen, ...others } = draft.attacks;
    if (chosen !== undefined && chosen === draft.target) return { ...draft, attacks: others };
    if (chosen === undefined && Object.keys(others).length >= (prompt.max ?? 0)) return draft;
    return { ...draft, attacks: { ...others, [option.value]: draft.target ?? '' } };
  }
  if (prompt.kind === 'block') {
    const canBlock = option.canBlock ?? [];
    if (canBlock.length === 1) return toggleBlock(option, canBlock[0], draft);
    return { ...draft, blocker: draft.blocker === option.objectId ? null : option.objectId ?? null };
  }
  if ((prompt.max ?? 1) === 1) return { type: 'answer', promptId: prompt.id, values: [option.value] };
  if (draft.picks.includes(option.value)) return { ...draft, picks: draft.picks.filter(value => value !== option.value) };
  return draft.picks.length >= (prompt.max ?? 1) ? draft : { ...draft, picks: [...draft.picks, option.value] };
}

export function toggleBlock(blocker: PromptOption, attacker: number, draft: Draft): Draft {
  const { [blocker.value]: chosen = [], ...others } = draft.blocks;
  if (chosen.includes(attacker)) {
    const left = chosen.filter(id => id !== attacker);
    return { ...draft, blocks: left.length ? { ...others, [blocker.value]: left } : others };
  }
  const most = blocker.most ?? 1;
  return { ...draft, blocks: { ...others, [blocker.value]: [...chosen, attacker].slice(-most) }, blocker: most > 1 ? draft.blocker : null };
}

export function PromptBar({ view, prompt, draft, reading, setDraft, send, act, nameOf, onBoard, menu, passing, interactive, assetBaseUrl, onHover }: {
  view: GameView;
  prompt: PromptView;
  draft: Draft;
  /** The card to read here, in a window too narrow for the panel at the side. */
  reading: CardView | null;
  setDraft: (draft: Draft) => void;
  send: (move: GameMove) => void;
  /** A click on an option. */
  act: (option: PromptOption) => void;
  nameOf: (id: number) => string;
  /** Whether a card is already in sight, so that its name is enough here. */
  onBoard: (id: number) => boolean;
  /** Extra buttons while the player may act: what the clicked card, or a card out of sight, can do. */
  menu: { label: string; move: GameMove }[];
  /** Whether the player passes until something happens. */
  passing: boolean;
  interactive: boolean;
  assetBaseUrl?: string | null;
  onHover: (card: CardView) => void;
}) {
  const [typed, setTyped] = useState('');
  const options = prompt.options ?? [];
  const answer = (values: string[] | Record<string, number>) => send({ type: 'answer', promptId: prompt.id, values });
  const waiting = (view.waitingOn ?? []).map(seat => view.players?.find(player => player.seat === seat)?.name || 'the other player');

  const optionTile = (option: PromptOption) => {
    const at = draft.picks.indexOf(option.value);
    const selected = at >= 0 || draft.look === option.value || draft.attacks[option.value] !== undefined || Boolean(draft.blocks[option.value]) || (draft.blocker !== null && draft.blocker === option.objectId);
    if (option.card && !(option.objectId !== undefined && onBoard(option.objectId))) {
      return (
        <CardTile key={option.value} card={option.card} assetBaseUrl={assetBaseUrl} usable selected={selected}
          badge={at >= 0 && prompt.ordered ? `${at + 1}` : undefined} onClick={() => act(option)} onHover={onHover} />
      );
    }
    return (
      <Button key={option.value} disabled={!interactive} selected={selected} onClick={() => act(option)}>
        {at >= 0 && prompt.ordered ? `${at + 1}. ` : ''}{option.label}{option.detail ? ` (${option.detail})` : ''}
      </Button>
    );
  };

  const spent = Object.values(draft.damage).reduce((sum, amount) => sum + amount, 0);
  const left = (prompt.total ?? 0) - spent;
  const blocker = options.find(option => option.objectId !== undefined && option.objectId === draft.blocker);

  const looked = options.find(option => option.value === draft.look);
  const picture = reading && cardImageUrl(assetBaseUrl, reading.scryfallId, 'normal', reading.transformed ? 'back' : 'front');

  return (
    <section className={`mtg-prompt ${prompt.kind === 'wait' ? 'mtg-prompt-wait' : ''}`} aria-label="What you can do now">
      <div className="mtg-prompt-text" role="status">
        {prompt.kind === 'wait' && !prompt.text ? `Waiting for ${waiting.join(' and ') || 'the other player'}.` : prompt.text}
        {prompt.tip ? <div className="mtg-tip">Tip: {prompt.tip}</div> : null}
      </div>

      {reading && (
        <div className="mtg-reading">
          {picture && <img key={picture} src={picture} alt="" draggable={false} onError={event => { event.currentTarget.style.display = 'none'; }} />}
          <div>
            <strong>{cardName(reading)}</strong> {reading.manaCost || ''}
            <div>{reading.typeLine || (reading.types ?? []).join(' ')}</div>
            {reading.text && <div className="mtg-preview-text">{reading.text}</div>}
          </div>
        </div>
      )}
      {looked && <div className="mtg-controls"><Button disabled={!interactive} onClick={() => act(looked)}>Choose {looked.label}</Button></div>}
      {passing && prompt.kind === 'wait' && (
        <div className="mtg-controls">
          <span>You pass until something happens.</span>
          <Button disabled={!interactive} onClick={() => send({ type: 'stop_passing' })}>Stop passing</Button>
        </div>
      )}

      {prompt.kind === 'priority' && (
        <div className="mtg-controls">
          {menu.map(item => <Button key={item.label + JSON.stringify(item.move)} disabled={!interactive} onClick={() => send(item.move)}>{item.label}</Button>)}
          {draft.menu !== null && <Button onClick={() => setDraft({ ...draft, menu: null })}>Never mind</Button>}
          <Button disabled={!interactive || !view.legalActions?.canPass} onClick={() => send({ type: 'pass' })}>
            {view.stack?.length ? 'Pass and let the stack resolve' : 'Pass to the next step'}
          </Button>
          {view.legalActions?.canPassUntil ? (
            <Button disabled={!interactive} onClick={() => send({ type: 'pass_until' })}
              tooltip="Passes every step until your opponent does something, you are attacked or have to choose, or your next turn begins.">
              Pass until something happens
            </Button>
          ) : null}
        </div>
      )}

      {prompt.kind === 'attack' && (
        <>
          {(prompt.attackTargets?.length ?? 0) > 1 && (
            <div className="mtg-controls">
              <span>Attack:</span>
              {prompt.attackTargets?.map(target => (
                <Button key={target.value} selected={draft.target === target.value} onClick={() => setDraft({ ...draft, target: target.value })}>{target.label}</Button>
              ))}
            </div>
          )}
          <div className="mtg-prompt-options">{options.map(optionTile)}</div>
          <div className="mtg-controls">
            {options.length > 0 && Object.keys(draft.attacks).length === 0 && options.length <= (prompt.max ?? 0) && (
              <Button disabled={!interactive} onClick={() => setDraft({ ...draft, attacks: Object.fromEntries(options.map(option => [option.value, draft.target ?? ''])) })}>Choose all</Button>
            )}
            <Button disabled={!interactive} onClick={() => send({ type: 'declare_attackers', attackerIds: Object.keys(draft.attacks).map(Number), targets: draft.attacks })}>
              {Object.keys(draft.attacks).length ? `Attack with ${Object.keys(draft.attacks).length}` : 'Do not attack'}
            </Button>
          </div>
        </>
      )}

      {prompt.kind === 'block' && (
        <>
          <div className="mtg-prompt-options">{options.map(optionTile)}</div>
          {blocker && (
            <div className="mtg-controls">
              <span>{blocker.label} blocks:</span>
              {(blocker.canBlock ?? []).map(id => (
                <Button key={id} disabled={!interactive} selected={draft.blocks[blocker.value]?.includes(id)} onClick={() => setDraft(toggleBlock(blocker, id, draft))}>{nameOf(id)}</Button>
              ))}
            </div>
          )}
          {Object.entries(draft.blocks).map(([id, attackers]) => (
            <div key={id}>{nameOf(Number(id))} blocks {attackers.map(nameOf).join(' and ')}.</div>
          ))}
          <div className="mtg-controls">
            <Button disabled={!interactive} onClick={() => send({ type: 'declare_blockers', blocks: draft.blocks })}>
              {Object.keys(draft.blocks).length ? `Block with ${Object.keys(draft.blocks).length}` : 'Do not block'}
            </Button>
          </div>
        </>
      )}

      {prompt.kind === 'damage' && (
        <>
          {options.map(option => {
            const amount = draft.damage[option.value] ?? 0;
            const set = (next: number) => setDraft({ ...draft, damage: { ...draft.damage, [option.value]: next } });
            return (
              <div key={option.value} className="mtg-damage-row">
                <span>{option.label}{option.detail ? ` (${option.detail})` : ''}</span>
                <div className="mtg-controls">
                  <Button disabled={!interactive || amount <= 0} aria-label={`Less damage to ${option.label}`} onClick={() => set(amount - 1)}>-</Button>
                  <span className="mtg-badge">{amount}</span>
                  <Button disabled={!interactive || left <= 0} aria-label={`More damage to ${option.label}`} onClick={() => set(amount + 1)}>+</Button>
                </div>
              </div>
            );
          })}
          <div className="mtg-controls">
            <Button disabled={!interactive || left !== 0} onClick={() => answer(draft.damage)}>{left === 0 ? 'Deal the damage' : `${left} damage left to give`}</Button>
          </div>
        </>
      )}

      {(prompt.kind === 'choose' || prompt.kind === 'mulligan') && (
        <>
          {options.length > 0 && <div className="mtg-prompt-options">{options.map(optionTile)}</div>}
          {prompt.freeText ? (
            <form className="mtg-controls" onSubmit={event => {
              event.preventDefault();
              if (interactive && typed.trim()) answer([typed.trim()]);
            }}>
              <label>{prompt.freeText}: <input value={typed} maxLength={120} onChange={event => setTyped(event.target.value)} /></label>
              <button type="submit" className="mtg-submit" disabled={!interactive || !typed.trim()}>Choose this</button>
            </form>
          ) : null}
          <div className="mtg-controls">
            {(prompt.max ?? 0) > 1 && (
              <Button disabled={!interactive || draft.picks.length < Math.max(1, prompt.min ?? 0)} onClick={() => answer(draft.picks)}>
                Confirm ({draft.picks.length} of {prompt.min === prompt.max ? prompt.max : `up to ${prompt.max}`})
              </Button>
            )}
            {(prompt.buttons ?? []).map(button => (
              <Button key={button.value} disabled={!interactive || Boolean(button.disabled)} onClick={() => answer([button.value])}>{button.label}</Button>
            ))}
            {prompt.cancel ? <Button disabled={!interactive} onClick={() => send({ type: 'cancel' })}>Cancel</Button> : null}
          </div>
        </>
      )}
    </section>
  );
}
