import { useEffect, useRef, useState } from 'react';
import type { FishingData } from '../../data';
import type { ScreenProps } from '../../types';
import { Action, list, str } from '../common';
import { type FishInfo, type Happening, HEIGHT, type Phase, Pond, type Stand, WIDTH } from './pond';
import { Scene, type Water } from './scene';

// The Fishing window: the water from the side, with the fisher's line in it. The page plays the fishing (pond.ts) and
// draws it (scene.ts); the game says which fish are there and checks every catch (code/modules/1713/fishing_window.dm).
type UI = ScreenProps<FishingData>;
const waters: Water[] = ['river', 'sea', 'jungle', 'swamp', 'cave'];
const stands: Stand[] = ['bank', 'deck', 'ice'];
const colour = (value: unknown, other: string) => (/^#[0-9a-f]{6}$/i.test(str(value)) ? str(value) : other);

const ADVICE: Record<Phase, string> = {
  ready: 'Hold to draw the rod back, and let go to cast.',
  draws: 'Let go to cast.',
  flies: 'Let go to cast.',
  sinks: 'Tap to make the hook twitch. Strike when a fish bites.',
  fights: 'Hold to reel in. Let go while the fish runs, or the line snaps.',
};

function said(happening: Happening): string | null {
  switch (happening.what) {
    case 'cast': return '';
    case 'bite': return 'A bite! Strike now.';
    case 'hook': return `You hooked a ${happening.fish.name}.`;
    case 'missed': return `Too late. The ${happening.fish.name} let go.`;
    case 'snapped': return `The line snapped, and the ${happening.fish.name} is gone.`;
    case 'slipped': return `The line hung loose, and the ${happening.fish.name} slipped off the hook.`;
    case 'scared': return `You scared the ${happening.fish.name}.`;
    default: return null;
  }
}

/** Other water is another picture, so it starts afresh. */
export function Fishing(ui: UI) {
  const { water, stand, night } = ui.data;
  return <Waterside key={`${water} ${stand} ${night}`} {...ui} />;
}

function Waterside(ui: UI) {
  const { data } = ui;
  const fish = list(data.fish) as FishInfo[];
  const waiting = !!data.waiting;
  const sheet = useRef<HTMLCanvasElement>(null);
  const pond = useRef<Pond>(undefined);
  const [phase, setPhase] = useState<Phase>('ready');
  const [text, setText] = useState('');
  // The loop outlives a render, so it looks here for how things are.
  const now = useRef(ui);
  now.current = ui;
  pond.current ??= new Pond(Number(data.skill ?? 0), stands.find(stand => stand === data.stand) ?? 'bank');

  useEffect(() => {
    const water = pond.current!;
    water.skill = Number(data.skill ?? 0);
    water.hunger = Number(data.hunger ?? 1);
    water.stock(fish);
  });
  // What the game says of a catch comes last.
  useEffect(() => { if (data.news?.text) setText(str(data.news.text)); }, [data.news?.number]);

  useEffect(() => {
    // The test browser has no canvas and only complains when asked for one.
    const ctx = /jsdom/i.test(navigator.userAgent) ? null : sheet.current?.getContext('2d');
    const water = pond.current!;
    if (!ctx) return;
    const first = now.current.data;
    const scene = new Scene({
      water: waters.find(one => one === first.water) ?? 'river', stand: water.stand, night: !!first.night,
      hair: colour(first.hair, '#4a3424'), skin: colour(first.skin, '#dba982'), reel: !!first.reel,
    }, water);
    let frame = 0;
    let then = performance.now();
    const run = (time: number) => {
      water.step((time - then) / 1000);
      then = time;
      scene.draw(ctx, water);
      setPhase(water.phase);
      for (const happening of water.news()) {
        const { act } = now.current;
        const words = said(happening);
        if (words !== null) setText(words);
        if (happening.what === 'hook') act('hook', { value: happening.fish.id });
        else if (happening.what === 'cast' || happening.what === 'land' || happening.what === 'snapped' || happening.what === 'line_in') act(happening.what);
        else if (happening.what === 'slipped') act('line_in');
      }
      frame = requestAnimationFrame(run);
    };
    frame = requestAnimationFrame(run);
    return () => cancelAnimationFrame(frame);
  }, []);

  const press = () => {
    const { data: at, interactive } = now.current;
    // A line that is out can always be brought in; a new cast needs something to catch.
    if (interactive && !at.waiting && (list(at.fish).length || pond.current!.phase !== 'ready')) pond.current!.press();
  };
  useEffect(() => {
    // Letting go counts wherever the mouse is by then. Space comes here first, or it would press the last button again.
    const letGo = () => pond.current!.release();
    const key = (event: KeyboardEvent) => {
      if (event.code !== 'Space') return;
      event.preventDefault();
      event.stopPropagation();
      if (event.type === 'keyup') letGo();
      else if (!event.repeat) press();
    };
    window.addEventListener('pointerup', letGo);
    window.addEventListener('pointercancel', letGo);
    window.addEventListener('blur', letGo);
    window.addEventListener('keydown', key, true);
    window.addEventListener('keyup', key, true);
    return () => {
      window.removeEventListener('pointerup', letGo);
      window.removeEventListener('pointercancel', letGo);
      window.removeEventListener('blur', letGo);
      window.removeEventListener('keydown', key, true);
      window.removeEventListener('keyup', key, true);
    };
  }, []);

  const bait = Number(data.bait ?? 0);
  return <div className="fishing">
    <div className="fishing-water" role="img" aria-label="The water and your line" onPointerDown={press}>
      <canvas ref={sheet} width={WIDTH} height={HEIGHT} />
    </div>
    <p className="fishing-advice">{waiting ? 'You sit and wait for a bite.'
      : fish.length || phase !== 'ready' ? `${ADVICE[phase]} (Space or mouse)` : 'No fish are here now.'}</p>
    <p className="fishing-said" role="status">{text || '\u00a0'}</p>
    <div className="fishing-under">
      <Action ui={ui} action="wait" disabled={waiting || !fish.length || phase === 'fights'}>Sit and wait</Action>
      <div className="fishing-facts">
        {data.reading && <div>{str(data.reading)}</div>}
        {data.conditions && <div>{str(data.conditions)}</div>}
        <div>{bait ? `Bait for ${bait} more ${bait === 1 ? 'cast' : 'casts'}` : 'No bait'}</div>
      </div>
    </div>
  </div>;
}
