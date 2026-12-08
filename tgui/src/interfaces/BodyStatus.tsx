import type { ReactNode } from 'react';
import { NoticeBox, Section } from 'tgui-core/components';
import type { BodyNutrient, BodyStatusData, BodyUrge } from '../data';
import type { ScreenProps } from '../types';
import { list, str } from './common';
import { Pill, SnapshotTable } from './kit';

// The server refreshes the body readings while the window is open.

// A bar's colour says how things stand; the label beside it always says the same in words.
type Shade = 'good' | 'fair' | 'low' | 'bad' | 'plain';
const pillTone = { good: 'good', fair: 'ready', low: 'progress', bad: 'warn', plain: 'muted' } as const;
function State({ shade, children }: { shade: Shade; children: ReactNode }) {
  return <Pill tone={pillTone[shade]} className={shade === 'bad' ? 'body-pill-bad' : undefined}>{children}</Pill>;
}
// Where v sits on a bar from 0 to max, as a CSS percentage kept inside the bar.
const share = (v: number, max: number) => `${Math.round(Math.min(Math.max(v / (max > 0 ? max : 1), 0), 1) * 10000) / 100}%`;
const num = (value: unknown) => { const n = Number(value); return Number.isFinite(n) ? n : 0; };
const count = (value: unknown) => Math.round(num(value)).toLocaleString('en-US');
const cap = (value: unknown) => { const s = str(value); return s.charAt(0).toUpperCase() + s.slice(1); };

type Mark = { at: number; label?: string };
// One horizontal bar from 0 to max. marks are thin lines across it, zoneFrom
// hatches the part above a limit, and labelled marks are named underneath.
function Meter({ label, value, max, shade, marks = [], zoneFrom, text }: { label: string; value: number; max: number; shade: Shade; marks?: Mark[]; zoneFrom?: number; text: string }) {
  const top = max > 0 ? max : 1;
  const at = (v: number) => share(v, top);
  const inside = marks.filter(mark => mark.at > 0 && mark.at < top);
  const named = inside.filter(mark => mark.label);
  return <div className={`body-meter body-${shade}`} role="meter" aria-label={label} aria-valuemin={0} aria-valuemax={top} aria-valuenow={Math.min(Math.max(value, 0), top)} aria-valuetext={text}>
    <div className="body-track">
      {zoneFrom !== undefined && zoneFrom < top && <span className="body-zone" style={{ left: at(zoneFrom) }} />}
      <span className="body-fill" style={{ width: at(value) }} />
      {inside.map((mark, index) => <span key={index} className="body-mark" style={{ left: at(mark.at) }} />)}
    </div>
    {named.length > 0 && <div className="body-scale" aria-hidden="true">{named.map((mark, index) => <span key={index} style={{ left: at(mark.at) }}>{mark.label}</span>)}</div>}
  </div>;
}
// A large figure with its unit and state: the line above a section's main bar.
function Figure({ value, unit, children }: { value: string; unit: string; children?: ReactNode }) {
  return <p className="body-figure"><strong>{value}</strong> <span>{unit}</span>{children ? <>{' '}{children}</> : null}</p>;
}

const calorieShade: Record<string, Shade> = { starving: 'bad', 'nearly spent': 'low', lean: 'fair', healthy: 'good', 'well stocked': 'good' };
function Calories({ data }: { data: BodyStatusData }) {
  const max = num(data.calories_max) || 20000, marks = data.calories_marks ?? {}, word = str(data.calories_word);
  const hours = num(data.work_hours);
  return <Section title="Calories">
    <Figure value={count(data.calories)} unit={`/ ${count(max)} kcal`}>{word && <State shade={calorieShade[word] ?? 'plain'}>{cap(word)}</State>}</Figure>
    <Meter label="Calorie store" value={num(data.calories)} max={max} shade={calorieShade[word] ?? 'plain'} text={`${count(data.calories)} of ${count(max)} kcal${word ? `, ${word}` : ''}`}
      marks={[{ at: num(marks.low), label: 'Low' }, { at: num(marks.lean), label: 'Lean' }, { at: num(marks.healthy), label: 'Healthy' }, { at: num(marks.set_point), label: 'Well stocked' }]} />
    <p className="kit-hint">{hours > 0 ? `Enough for about ${hours} ${hours === 1 ? 'hour' : 'hours'} of ordinary work.` : 'Nothing left to work on. Eat as soon as you can.'}</p>
  </Section>;
}

function Stomach({ data }: { data: BodyStatusData }) {
  const percent = num(data.stomach_percent), max = num(data.stomach_max_percent) || 150, stuffed = !!data.stuffed;
  return <Section title="Stomach">
    <Figure value={`${count(percent)}%`} unit="full">{stuffed && <State shade="low">Stuffed</State>}</Figure>
    <Meter label="Stomach" value={percent} max={max} shade={stuffed ? 'low' : 'plain'} zoneFrom={100} marks={[{ at: 100, label: 'Full' }]} text={`${count(percent)}% full${stuffed ? ', stuffed' : ''}`} />
    <p className="kit-hint">{stuffed ? 'You are stuffed and move more slowly until it settles.' : 'Food here turns into calories as you digest. Past full you are stuffed.'}</p>
  </Section>;
}

const groupNames: Record<string, string> = { carbohydrate: 'Carbohydrates', protein: 'Protein', fat: 'Fat', vitamins: 'Vitamins' };
const levelShade: Record<string, Shade> = { depleted: 'bad', low: 'low', adequate: 'good', plenty: 'good' };
const trendWords: Record<string, string> = { rising: '▲ rising', falling: '▼ falling', steady: 'steady' };
function Nutrient({ group }: { group: BodyNutrient }) {
  const name = groupNames[str(group.name)] ?? cap(group.name), level = str(group.level), shade = levelShade[level] ?? 'plain';
  const short = level === 'depleted' || level === 'low';
  return <li>
    <strong className="body-name">{name}</strong>
    <Meter label={name} value={num(group.value)} max={num(group.max) || 150} shade={shade} marks={[{ at: num(group.adequate) }, { at: num(group.plenty) }]} text={`${level || 'unknown'}, ${str(group.trend) || 'steady'}`} />
    <span className="body-state"><State shade={shade}>{cap(level) || 'Unknown'}</State><span className={`body-trend body-trend-${str(group.trend) || 'steady'}`}>{trendWords[str(group.trend)] ?? 'steady'}</span></span>
    {short && group.sources && <p className="kit-hint body-tip">Eat {str(group.sources)}.</p>}
  </li>;
}
function Nutrients({ data }: { data: BodyStatusData }) {
  const groups = list(data.groups), first = groups[0];
  if (!groups.length) return null;
  const max = num(first?.max) || 150, at = (v: unknown) => share(num(v), max);
  return <Section title="Nutrients">
    <div className="body-legend" aria-hidden="true"><span /><span className="body-scale"><span style={{ left: at(first?.adequate) }}>Adequate</span><span style={{ left: at(first?.plenty) }}>Plenty</span></span><span /></div>
    <ul className="body-rows" aria-label="Nutrient reserves">{groups.map((group, index) => <Nutrient key={index} group={group} />)}</ul>
  </Section>;
}

function Balance({ data }: { data: BodyStatusData }) {
  const total = list(data.groups).length || 4, adequate = Math.min(Math.max(Math.round(num(data.adequate_groups)), 0), total), bonus = num(data.stamina_bonus);
  // Well fed: a bonus only, from 0 for an ordinary diet up to 10% as every group nears plenty (diet/diet.dm).
  const practice = Math.max(Math.round(num(data.practice_bonus)), 0), refund = Math.max(Math.round(num(data.work_refund)), 0), wellFed = practice > 0 || refund > 0;
  return <Section title="Balance">
    <div className="body-stats">
      <div className="body-stat"><span className="body-pips" aria-hidden="true">{Array.from({ length: total }, (_, index) => <i key={index} className={index < adequate ? 'body-pip-on' : undefined} />)}</span>
        <p><strong>{adequate} of {total}</strong> nutrient groups adequate</p></div>
      <div className="body-stat"><p className="body-bonus"><strong>{bonus > 0 ? `+${count(bonus)}%` : '0%'}</strong> stamina</p>
        {!!data.enjoying && <State shade="good">Enjoying your food</State>}</div>
      {wellFed && <div className="body-stat body-fed"><p className="body-bonus"><strong>+{count(practice)}%</strong> practice</p>
        <p>{count(refund)}% stamina back on mining and chopping</p><State shade="good">Well fed</State></div>}
    </div>
    <p className="kit-hint">Each adequate group adds to your stamina, and food you enjoy adds a little more.</p>
    <p className="kit-hint">{wellFed ? 'Being well fed grows as every nutrient group nears plenty.' : 'Keep every nutrient group above adequate, toward plenty, for faster practice and lighter mining and chopping.'}</p>
  </Section>;
}

function Deficiency({ data }: { data: BodyStatusData }) {
  const level = num(data.malnourishment), word = str(data.malnourish_word), scurvy = str(data.scurvy);
  if (level <= 0 && !word && !scurvy) return null;
  const shade: Shade = level >= 60 ? 'bad' : word ? 'low' : 'fair';
  return <Section title={level > 0 || word ? 'Malnourishment' : 'Scurvy'}>
    {(level > 0 || word) && <>
      <Figure value={count(level)} unit="/ 100"><State shade={shade}>{word ? cap(word) : 'Not yet malnourished'}</State></Figure>
      <Meter label="Malnourishment" value={level} max={100} shade={shade} marks={[{ at: 25, label: 'Malnourished' }, { at: 60, label: 'Severe' }]} text={`${count(level)} of 100${word ? `, ${word}` : ''}`} />
      <p className="kit-hint">It builds while you run short of calories or nutrients, and fades when you eat well and varied food.</p>
    </>}
    {scurvy && <NoticeBox>{scurvy}</NoticeBox>}
  </Section>;
}

const urgeWords = ['No urge', 'Need to go', 'Really need to go', 'Urgent'];
const urgeShade: Shade[] = ['plain', 'fair', 'low', 'bad'];
function Urge({ name, urge, button, ui }: { name: string; urge: BodyUrge; button: 'Pee' | 'Poop'; ui: ScreenProps<BodyStatusData> }) {
  const stage = Math.min(Math.max(Math.round(num(urge.stage)), 0), 3), max = num(urge.certain) || 550;
  return <li>
    <strong className="body-name">{name}</strong>
    <Meter label={name} value={num(urge.value)} max={max} shade={urgeShade[stage]} marks={[{ at: num(urge.urgent) }]} text={urgeWords[stage]} />
    <span className="body-state">
      <State shade={urgeShade[stage]}>{urgeWords[stage]}</State>
      <button type="button" className="Button" disabled={!ui.interactive} onClick={() => ui.act(button.toLowerCase())}>{button}</button>
    </span>
  </li>;
}
function Urges(ui: ScreenProps<BodyStatusData>) {
  const { data } = ui;
  if (!data.bladder && !data.bowels) return null;
  return <Section title="Bladder and bowels">
    <ul className="body-rows" aria-label="Bladder and bowels">
      {data.bladder && <Urge name="Bladder" urge={data.bladder} button="Pee" ui={ui} />}
      {data.bowels && <Urge name="Bowels" urge={data.bowels} button="Poop" ui={ui} />}
    </ul>
    {!ui.interactive && <p className="kit-hint">You need to be conscious and able to act to use these buttons.</p>}
    <p className="kit-hint">The line on each bar is where it becomes urgent. A full bar means an accident.</p>
    {!!data.kidney_busy && <p className="kit-hint body-kidneys">Your kidneys are clearing excess protein or salt, so you are thirstier and need to pee more often.</p>}
  </Section>;
}

function ago(minutes: unknown) {
  const m = Math.max(Math.round(num(minutes)), 0);
  if (m < 1) return 'Just now';
  if (m < 60) return `${m} min ago`;
  const hours = Math.floor(m / 60);
  return `${hours} ${hours === 1 ? 'hour' : 'hours'} ago`;
}
// "Nutrients: mostly protein, some fat." reads as "Mostly protein, some fat" in its own column.
const nutrientWords = (value: unknown) => cap(str(value).replace(/^Nutrients:\s*/i, '').replace(/\.$/, ''));

export function BodyStatus(ui: ScreenProps<BodyStatusData>) {
  const { data } = ui;
  return <div className="body-status">
    <Calories data={data} />
    <Stomach data={data} />
    <Nutrients data={data} />
    <Balance data={data} />
    <Deficiency data={data} />
    <Urges {...ui} />
    <SnapshotTable title="Recent meals" label="Recent meals" rows={data.meals} empty="Nothing eaten recently." columns={[
      { label: 'Food', cell: row => cap(row.name) },
      { label: 'Energy', align: 'right', cell: row => `${count(row.kcal)} kcal` },
      { label: 'Nutrients', cell: row => nutrientWords(row.nutrients) },
      { label: 'Eaten', align: 'right', cell: row => ago(row.minutes_ago) },
    ]} />
  </div>;
}
