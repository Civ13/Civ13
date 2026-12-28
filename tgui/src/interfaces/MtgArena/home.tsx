import { useEffect, useRef, useState } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';
import { Collection } from './collection';
import { Decks } from './decks';
import { HowToPlay, StarterPick } from './intro';
import { TableList } from './lobby';
import { Looks, unlockedText } from './looks';
import { OpenedPack, Packs } from './packs';
import { type Ask, several, useKeys } from './parts';
import { Missions, SoloBattles } from './solo';
import type { CardPageView, DeckDetailView, HomeView, LooksView, MtgArenaData, PackView, PocketView } from './types';

const TABS = ['Play', 'Packs', 'Cards', 'Decks', 'Missions', 'Backs and lands'] as const;
type Tab = typeof TABS[number];

/** What a sale or a purchase came to. */
function receipt({ bought, sold }: PocketView): string | null {
  if (bought) return `You bought ${bought.names?.join(', ')} for ${several(bought.points ?? 0, 'point')}.`;
  if (sold) return `You sold ${several(sold.cards ?? 0, 'card')} for ${several(sold.points ?? 0, 'point')}.`;
  return null;
}

/** Everything between games: solo battles, tables, packs, cards, decks and missions. */
export function MtgHome({ data, pocket, home, interactive, act }: {
  data: MtgArenaData;
  pocket: PocketView;
  home: HomeView;
  interactive: boolean;
  act: (action: string, params?: { value?: string; payload?: string }) => void;
}) {
  const [tab, setTab] = useState<Tab>('Play');
  const [teaching, setTeaching] = useState(!home.starter);
  const [page, setPage] = useState<CardPageView | null>(null);
  const [deck, setDeck] = useState<DeckDetailView | null>(null);
  const [pack, setPack] = useState<PackView | null>(null);
  const [looks, setLooks] = useState<LooksView | null>(null);
  const [note, setNote] = useState<string | null>(null);
  // The answer that was there when the window opened is old news, and so is one that is only shown again.
  const seen = useRef(pocket.nr);
  const shown = useRef<Record<string, unknown>>({});
  const opened = useRef<Record<string, unknown> | null>(null);
  useEffect(() => {
    if (pocket.nr === seen.current) return;
    seen.current = pocket.nr;
    if (pocket.cards) setPage(pocket.cards);
    if (pocket.deck) setDeck(pocket.deck);
    if (pocket.pack) setPack(pocket.pack);
    if (pocket.looks) setLooks(pocket.looks);
    setNote([receipt(pocket), unlockedText(pocket.unlocked)].filter(Boolean).join(' ') || null);
  }, [pocket.nr]);

  const disabled = !interactive || Boolean(data.offline);
  const ask: Ask = request => {
    if (disabled) return;
    if (request.do === 'cards') shown.current = request;
    if (request.do === 'open_pack') opened.current = request;
    const changes = request.do === 'buy' || request.do === 'sell' || request.do === 'sell_extras';
    act('pocket', { payload: JSON.stringify(changes ? { ...request, show: shown.current } : request) });
  };
  const go = (next: Tab) => { setTab(next); setPack(null); setNote(null); setTeaching(false); };
  const free = !teaching && Boolean(home.starter);
  const tabs = TABS.filter(one => one !== 'Backs and lands' || home.newLooks !== undefined);
  useKeys(free ? Object.fromEntries(tabs.map((one, at) => [`${at + 1}`, () => go(one)])) : {});

  const again = opened.current?.with === 'won' ? Boolean(home.packs) : opened.current?.with === 'points' && (home.points ?? 0) >= (home.sets?.find(set => set.code === opened.current?.set)?.price ?? Infinity);
  const message = data.statusMessage || (data.offline ? 'The card game is not available right now. Try again in a moment.' : note);
  const waiting = (home.packs ?? 0) + ((home.freePackIn ?? 0) <= 0 ? 1 : 0);
  const news: Partial<Record<Tab, number>> = { Packs: waiting, 'Backs and lands': home.newLooks };
  const active = home.decks?.find(one => one.active);
  const quiet = () => {};

  return (
    <div className="mtg-home">
      <header className="mtg-title-row">
        <nav className="mtg-controls" aria-label="Parts of the game">
          {tabs.map((one, at) => (
            <Button key={one} disabled={!home.starter} selected={free && tab === one} onClick={() => go(one)}>
              {at + 1}. {one}{news[one] ? ` (${news[one]})` : ''}
            </Button>
          ))}
        </nav>
        <div className="mtg-controls">
          <span className="mtg-badge">{several(home.points ?? 0, 'point')}</span>
          <span className="mtg-badge">{home.wins ?? 0} won, {home.losses ?? 0} lost</span>
          <Button selected={teaching} onClick={() => setTeaching(!teaching)}>How to play</Button>
        </div>
      </header>
      {message ? <NoticeBox>{message}</NoticeBox> : null}

      {teaching ? <HowToPlay done={home.starter ? 'Close' : 'Pick a deck'} onDone={() => setTeaching(false)} assetBaseUrl={data.assetBaseUrl} card={home.chapters?.[0]?.stages?.find(stage => stage.id === 'ranger')?.card} />
        : !home.starter ? <StarterPick starters={home.starters ?? []} assetBaseUrl={data.assetBaseUrl} disabled={disabled} onHover={quiet} onPick={starter => ask({ do: 'starter', starter })} />
          : pack ? <OpenedPack pack={pack} back={home.back} assetBaseUrl={data.assetBaseUrl} onClose={() => setPack(null)} again={again && !disabled ? () => ask(opened.current ?? {}) : undefined} />
            : tab === 'Packs' ? <Packs home={home} ask={ask} disabled={disabled} />
              : tab === 'Cards' ? <Collection home={home} page={page} ask={ask} assetBaseUrl={data.assetBaseUrl} disabled={disabled} />
                : tab === 'Decks' ? <Decks home={home} page={page} deck={deck} ask={ask} assetBaseUrl={data.assetBaseUrl} disabled={disabled} onHover={quiet} help={pocket.help} refusal={data.statusMessage} />
                  : tab === 'Missions' ? <Missions home={home} />
                    : tab === 'Backs and lands' ? <Looks home={home} looks={looks} ask={ask} assetBaseUrl={data.assetBaseUrl} disabled={disabled} />
                    : (
                      <>
                        <SoloBattles home={home} assetBaseUrl={data.assetBaseUrl} disabled={disabled} onHover={quiet} onFight={battle => act('create_match', { value: `battle:${battle}` })} />
                        <section className="mtg-panel" aria-label="Other games">
                          <div className="mtg-title-row">
                            <span>{active ? <>You play with <strong>{active.name}</strong>.{active.problem ? ` It can't be played yet. ${active.problem}` : ''}</> : 'You have no deck in use, so you get a ready-made one.'}</span>
                            <div className="mtg-controls">
                              <Button onClick={() => go('Decks')}>Change deck</Button>
                              <Button disabled={disabled} tooltip="Against the computer, with 20 life each. It pays nothing." onClick={() => act('create_match', { value: 'practice' })}>Practice game</Button>
                              <Button disabled={disabled} tooltip="Another player can join it." onClick={() => act('create_match', { value: 'table' })}>Open a table for two</Button>
                              <Button disabled={!interactive} onClick={() => act('refresh')}>Refresh</Button>
                            </div>
                          </div>
                          <TableList data={data} closed={disabled} act={act} />
                        </section>
                      </>
                    )}
    </div>
  );
}
