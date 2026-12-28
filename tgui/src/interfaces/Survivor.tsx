import { useState } from 'react';
import type { SurvivorChoiceData, SurvivorRules, SurvivorSheetData, SurvivorTrait, SurvivorWork } from '../data';
import type { ScreenProps } from '../types';
import { Action, list, str } from './common';
import { Pill, type Tone } from './kit';

// Outbreak's two windows. Both fit on one page: a survivor is chosen from three
// lists side by side, and the sheet in play shows skills beside clothes.

// Points as a column: what is given has a plus, what is paid a minus.
const signed = (points: unknown) => {
  const value = Number(points) || 0;
  return value > 0 ? `+${value}` : value < 0 ? `−${-value}` : '0';
};

function Rules({ rules }: { rules?: SurvivorRules }) {
  return <section className="sv-rules" aria-label="World rules">
    <h2>{str(rules?.title)}</h2>
    {list(rules?.notes).map((note, i) => <p key={i}>{str(note)}</p>)}
    <dl>{list(rules?.rows).map((row, i) => <div key={i}>
      <dt>{str(row.label)}</dt><dd>{row.tone ? <Pill tone="progress">{str(row.value)}</Pill> : str(row.value)}</dd></div>)}</dl>
  </section>;
}
function RulesButton({ open, onToggle }: { open: boolean; onToggle: () => void }) {
  return <button type="button" className="sv-link" aria-expanded={open} onClick={onToggle}>{open ? 'Back' : 'World rules'}</button>;
}

type Entry = SurvivorWork & Partial<SurvivorTrait>;
// One line that is a button as a whole. A line that cannot be picked stays
// reachable, so that pointing at it or tabbing to it still says why.
function Line({ ui, entry, action, picked, onLook }: { ui: ScreenProps; entry: Entry; action: string; picked: boolean; onLook: (entry: Entry) => void }) {
  const blocked = !ui.interactive || !!entry.refused || !!entry.fixed;
  return <li><button type="button" className={`sv-line${picked ? ' sv-picked' : ''}${entry.refused ? ' sv-refused' : ''}`}
    aria-pressed={picked} aria-disabled={blocked || undefined}
    onMouseEnter={() => onLook(entry)} onFocus={() => onLook(entry)}
    onClick={() => { onLook(entry); if (!blocked) ui.act(action, { value: str(entry.id) }); }}>
    <span className="sv-mark" aria-hidden="true">{picked ? '✓' : ''}</span>
    <span className="sv-name">{str(entry.name)}</span>
    {action === 'trait' && <span className="sv-text">{str(entry.text)}</span>}
    <span className="sv-points">{entry.fixed ? 'free' : signed(entry.points)}</span>
  </button></li>;
}

export function SurvivorChoice(ui: ScreenProps<SurvivorChoiceData>) {
  const { data, interactive } = ui;
  const [look, setLook] = useState<{ kind: 'work' | 'trait'; id: string } | null>(null);
  const [rules, setRules] = useState(false);
  const works = list(data.works), traits = list(data.traits);
  const work = works.find(entry => entry.id === data.occupation);
  const taken = traits.filter(trait => trait.taken);
  const points = Number(data.points) || 0;
  // Looked up again after every answer, so its reason is never an old one.
  const shown: Entry | undefined = look ? (look.kind === 'work' ? works : traits).find(entry => entry.id === look.id) : undefined;
  const column = (title: string, hint: string, kind: 'work' | 'trait', entries: Entry[]) => <section className={`sv-column sv-column-${kind}`} aria-label={title}>
    <h2>{title} <small>{hint}</small></h2>
    <ul>{entries.map(entry => <Line key={str(entry.id)} ui={ui} entry={entry} action={kind}
      picked={kind === 'work' ? entry.id === data.occupation : !!entry.taken || !!entry.fixed}
      onLook={found => setLook({ kind, id: str(found.id) })} />)}</ul>
  </section>;
  return <div className="sv">
    <div className="sv-head">
      <div className="sv-who"><strong>{str(data.occupation)}</strong>
        {taken.map(trait => <button key={str(trait.id)} type="button" className="sv-chip" disabled={!interactive} aria-label={`Leave out ${str(trait.name)}`}
          onClick={() => ui.act('trait', { value: str(trait.id) })}>{str(trait.name)} <span aria-hidden="true">×</span></button>)}
      </div>
      <Pill tone={points < 0 ? 'warn' : 'good'}>{points < 0 ? `${-points} points short` : `${points} ${points === 1 ? 'point' : 'points'} left`}</Pill>
      <RulesButton open={rules} onToggle={() => setRules(!rules)} />
      <Action ui={ui} action="clear">Start over</Action>
      <Action ui={ui} action="begin" disabled={!!data.problem}>Begin</Action>
    </div>
    {rules ? <Rules rules={data.rules} /> : <>
      <p className={`sv-about${!shown && data.problem ? ' sv-problem' : ''}`} aria-live="polite">
        {shown ? <><strong>{str(shown.name)}</strong> {str(shown.text)}{shown.fixed ? ' Comes with the occupation.' : ''}{shown.refused ? <em> {str(shown.refused)}</em> : null}</>
          : data.problem ? str(data.problem) : <><strong>{str(work?.name)}</strong> {str(work?.text)}</>}
      </p>
      <div className="sv-columns" onMouseLeave={() => setLook(null)}>
        {column('Occupation', '', 'work', works)}
        {column('Good traits', 'cost points', 'trait', traits.filter(trait => Number(trait.points) < 0))}
        {column('Bad traits', 'give points', 'trait', traits.filter(trait => Number(trait.points) > 0))}
      </div>
    </>}
  </div>;
}

// Each group goes under the shorter column, so that both end at about the same height.
function halves(groups: NonNullable<SurvivorSheetData['skills']>) {
  const columns = [{ lines: 0, groups: [] as typeof groups }, { lines: 0, groups: [] as typeof groups }];
  for (const group of groups) {
    const column = columns[1].lines < columns[0].lines ? columns[1] : columns[0];
    column.groups.push(group);
    column.lines += list(group.skills).length + 1;
  }
  return columns.map(column => column.groups);
}
const badness: Record<number, Tone> = { 1: 'muted', 2: 'progress', 3: 'warn' };
export function SurvivorSheet({ data }: ScreenProps<SurvivorSheetData>) {
  const [rules, setRules] = useState(false);
  const conditions = list(data.conditions), load = Number(data.load) || 0;
  return <div className="sv">
    <div className="sv-head">
      <div className="sv-who"><strong>{str(data.occupation)}</strong>
        {list(data.traits).map(trait => <span key={str(trait.name)} className="sv-chip" title={str(trait.text)}>{str(trait.name)}</span>)}</div>
      <RulesButton open={rules} onToggle={() => setRules(!rules)} />
    </div>
    {rules ? <Rules rules={data.rules} /> : <>
      <div className="sv-now">
        <span className="sv-how" role="group" aria-label="How you are">{conditions.length
          ? conditions.map(one => <Pill key={str(one.text)} tone={badness[Number(one.bad)] ?? 'muted'}>{str(one.text)}{Number(one.bad) === 3 ? '!' : ''}</Pill>)
          : 'You are doing well.'}</span>
        <span>Load {load > 100 ? <Pill tone="warn">{load}%</Pill> : <b>{load}%</b>}</span>
        <span>Dead put down <b>{str(data.kills)}</b></span>
        <span>Days here <b>{str(data.days)}</b></span>
      </div>
      <div className="sv-sheet">
        <div className="sv-skills">{halves(list(data.skills)).map((groups, i) => <div key={i}>{groups.map(group => <section key={str(group.name)} aria-label={str(group.name)}>
          <h2>{str(group.name)}</h2>
          <ul>{list(group.skills).map(skill => {
            const level = Number(skill.level) || 0;
            return <li key={str(skill.name)} className={level ? undefined : 'sv-untrained'}>
              <span className="sv-name">{str(skill.name)}{skill.pace ? <small> {str(skill.pace)}</small> : null}</span>
              <span className="sv-bar" aria-hidden="true"><i style={{ width: `${Math.min(level, 10) * 10}%` }} /></span>
              <span className="sv-points">{level}</span></li>;
          })}</ul></section>)}</div>)}</div>
        <table className="sv-clothes"><caption>Your clothes stop</caption>
          <thead><tr><th scope="col">Part</th><th scope="col">Nails</th><th scope="col">Teeth</th></tr></thead>
          <tbody>{list(data.clothes).map(row => <tr key={str(row.part)}>
            <th scope="row">{str(row.part)}{row.holes ? <small>Hole in {str(row.holes)}</small> : null}</th><td>{str(row.nails)}%</td><td>{str(row.teeth)}%</td></tr>)}</tbody>
        </table>
      </div>
    </>}
  </div>;
}
