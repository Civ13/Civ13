import { useState } from 'react';
import { Button } from 'tgui-core/components';
import { CardTile } from './cards';
import { looksNamed } from './looks';
import { ColorDots, prize, timeLeft } from './parts';
import type { CardView, HomeView, MissionView } from './types';

/** The solo battles, one chapter at a time. */
export function SoloBattles({ home, assetBaseUrl, disabled, onFight, onHover }: {
  home: HomeView;
  assetBaseUrl?: string | null;
  disabled: boolean;
  onFight: (battle: string) => void;
  onHover: (card: CardView) => void;
}) {
  const chapters = home.chapters ?? [];
  const current = chapters.findIndex(chapter => chapter.stages?.some(stage => !stage.cleared));
  const [picked, setPicked] = useState<number | null>(null);
  const at = picked ?? (current < 0 ? chapters.length - 1 : current);
  const chapter = chapters[at];
  if (!chapter) return null;
  const next = chapter.stages?.find(stage => stage.open && !stage.cleared);
  return (
    <section aria-label="Solo battles">
      <div className="mtg-title-row">
        <h2>{chapter.name}</h2>
        <div className="mtg-controls">
          <Button disabled={at === 0} onClick={() => setPicked(at - 1)}>Chapter before</Button>
          <span>Chapter {at + 1} of {chapters.length}</span>
          <Button disabled={at === chapters.length - 1} onClick={() => setPicked(at + 1)}>Next chapter</Button>
        </div>
      </div>
      <p>{chapter.text}{chapter.unlocks?.length && chapter.stages?.some(stage => !stage.cleared) ? ` Win every battle here to unlock ${looksNamed(chapter.unlocks)}.` : ''}</p>
      <div className="mtg-stages">
        {(chapter.stages ?? []).map(stage => (
          <div key={stage.id} className={`mtg-stage ${stage === next ? 'mtg-stage-next' : ''} ${stage.open ? '' : 'mtg-stage-locked'}`}>
            {stage.card && <CardTile card={stage.card} assetBaseUrl={assetBaseUrl} className="mtg-card-large" onHover={onHover} />}
            <strong>{stage.name}</strong>
            <span>{stage.life} life <ColorDots colors={stage.colors} /></span>
            <span className="mtg-stage-text">{stage.cleared ? 'You won this one.' : `Prize: ${prize(stage)}`}</span>
            <Button color={stage === next ? 'good' : undefined} disabled={disabled || !stage.open} onClick={() => stage.id && onFight(stage.id)}>
              {stage.cleared ? 'Fight again' : stage.open ? 'Fight' : 'Win the one before'}
            </Button>
          </div>
        ))}
      </div>
    </section>
  );
}

function MissionList({ title, note, missions }: { title: string; note: string; missions: MissionView[] }) {
  return (
    <section className="mtg-panel" aria-label={title}>
      <h3>{title}</h3>
      <p className="mtg-dim">{note}</p>
      {missions.map(one => {
        const goal = one.goal ?? 1;
        const progress = Math.min(goal, one.progress ?? 0);
        return (
          <div key={one.label} className={`mtg-mission ${progress >= goal ? 'mtg-mission-done' : ''}`}>
            <div className="mtg-title-row"><strong>{one.label}</strong><span>{prize(one)}</span></div>
            <div className="mtg-bar"><div style={{ width: `${100 * progress / goal}%` }} /></div>
            <span className="mtg-dim">{progress >= goal ? 'Done, and paid' : `${progress} of ${goal}`}</span>
          </div>
        );
      })}
    </section>
  );
}

/** What pays points and packs besides battles. */
export function Missions({ home }: { home: HomeView }) {
  const { daily = [], weekly = [], dailyEndsIn = 0, weeklyEndsIn = 0 } = home.missions ?? {};
  return (
    <div className="mtg-missions">
      <MissionList title="Today" note={`New ones in ${timeLeft(dailyEndsIn)}.`} missions={daily} />
      <MissionList title="This week" note={`New ones in ${timeLeft(weeklyEndsIn)}.`} missions={weekly} />
      <MissionList title="Goals" note="Each is paid once." missions={home.goals ?? []} />
    </div>
  );
}
