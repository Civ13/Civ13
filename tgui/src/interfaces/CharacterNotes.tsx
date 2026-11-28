import { Fragment, type ReactNode } from 'react';
import type { Data, ScreenProps } from '../types';
import { text } from './common';

const named = new Set(['amp', 'lt', 'gt', 'quot', 'apos', 'AMP', 'LT', 'GT', 'QUOT']);
export function notesText(encoded: string): string {
  if (encoded.includes('<') || /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(encoded)) throw new Error('Unsupported Notes text');
  for (const match of encoded.matchAll(/&(?=[A-Za-z#])/g)) {
    const start = match.index + 1, end = encoded.indexOf(';', start);
    if (end < 0 || end - start > 16) throw new Error('Unsupported Notes entity');
    const entity = encoded.slice(start, end);
    if (named.has(entity)) continue;
    if (!/^#[0-9]{1,7}$/.test(entity)) throw new Error('Unsupported Notes entity');
    const point = Number(entity.slice(1));
    if (point <= 0 || point > 0x10ffff || (point >= 0xd800 && point <= 0xdfff) || (point >= 127 && point <= 159) || (point < 32 && ![9, 10, 13].includes(point))) throw new Error('Unsupported Notes entity');
  }
  // Exactly one pure text decode. Never insert HTML or decode a second time.
  return text(encoded);
}
const flag = (value: unknown): boolean => {
  if (value === true || value === 1) return true;
  if (value === false || value === 0) return false;
  throw new Error('Invalid Notes formatting flag');
};
// A validated run: decoded text with its emphasis, or null for a line break.
type Run = { text: string; bold: boolean; italic: boolean } | null;
function parseView(data: Data) {
  let nodes = 0, units = 0;
  const take = () => { if (++nodes > 2048) throw new Error('Notes node budget'); };
  const array = (value: unknown): any[] => { if (!Array.isArray(value) || value.length > 2048) throw new Error('Invalid Notes array'); return value; };
  const runs = (value: unknown): Run[] => array(value).map(run => {
    take(); if (!run || typeof run !== 'object' || Array.isArray(run)) throw new Error('Invalid Notes run');
    if (Object.keys(run).length === 1 && (run.br === true || run.br === 1)) return null;
    if (Object.keys(run).sort().join(',') !== 'bold,italic,text' || typeof run.text !== 'string') throw new Error('Invalid Notes run');
    units += run.text.length; if (units > 65536) throw new Error('Notes text budget');
    return { text: notesText(run.text), bold: flag(run.bold), italic: flag(run.italic) };
  });
  const character = runs(data.character);
  const sections = array(data.sections).map(section => {
    take(); if (!section || typeof section !== 'object') throw new Error('Invalid Notes section');
    const title = runs(section.title);
    const entries = array(section.entries).map(entry => { take(); if (!entry || typeof entry !== 'object') throw new Error('Invalid Notes entry'); return runs(entry.runs); });
    return { title, entries };
  });
  return { character, sections, memory: runs(data.memory), discoveries: runs(data.discoveries) };
}

// Layout only from here on: validated runs are arranged, never decoded again,
// and every run the server sent is still drawn somewhere on the page.
const draw = (runs: Run[]): ReactNode[] => runs.map((run, index) => {
  if (!run) return <br key={index} />;
  let content: ReactNode = run.text;
  if (run.italic) content = <em>{content}</em>;
  if (run.bold) content = <strong>{content}</strong>;
  return <Fragment key={index}>{content}</Fragment>;
});
const plain = (runs: Run[]): string => runs.map(run => run ? run.text : '\n').join('');
const blank = (line: Run[]): boolean => line.every(run => !run || !run.text.trim());
function lines(runs: Run[]): Run[][] {
  const out: Run[][] = [[]];
  for (const run of runs) { if (run) out[out.length - 1].push(run); else out.push([]); }
  return out;
}
// Lines separated by an empty line form separate blocks.
function blocks(runs: Run[]): Run[][][] {
  const out: Run[][][] = []; let open = false;
  for (const line of lines(runs)) {
    if (blank(line)) { open = false; continue; }
    if (!open) { out.push([]); open = true; }
    out[out.length - 1].push(line);
  }
  return out;
}
function trimBreaks(runs: Run[]): Run[] {
  let start = 0, end = runs.length;
  while (start < end && !runs[start]) start++;
  while (end > start && !runs[end - 1]) end--;
  return runs.slice(start, end);
}

// "Born under the Ox, in early spring: a ploughman. Strengths: Strength +10. Weaknesses: Dexterity -10."
function birthChart(entry: Run[]) {
  const only = entry.length === 1 ? entry[0] : null;
  const match = only && !only.bold && !only.italic && /^(.+?\.) Strengths: (.*?)\. Weaknesses: (.*)\.$/s.exec(only.text);
  if (!match) return null;
  const side = (value: string) => value.split(', ').filter(part => part.length > 0).map(part => {
    const stat = /^(.+) ([+-]\d+)$/s.exec(part);
    return stat ? { name: stat[1], amount: stat[2] } : { name: part, amount: '' };
  });
  return { lead: match[1], strengths: side(match[2]), weaknesses: side(match[3]) };
}
type Modifier = { name: string; amount: string };
function Modifiers({ title, tone, items }: { title: string; tone: 'good' | 'bad'; items: Modifier[] }) {
  return <div className={`notes-side notes-side--${tone}`}>
    <h4>{title}</h4>
    {items.length ? <ul>{items.map((item, index) => <li key={index}><span>{item.name}</span>{item.amount && <b>{item.amount}</b>}</li>)}</ul> : <p className="notes-none">None.</p>}
  </div>;
}
function Entries({ entries, chart }: { entries: Run[][]; chart?: boolean }) {
  return <>{entries.map((entry, index) => {
    const parsed = chart ? birthChart(entry) : null;
    if (!parsed) return <p key={index} className="notes-entry">{draw(trimBreaks(entry))}</p>;
    return <div key={index} className="notes-chart">
      <p className="notes-entry">{parsed.lead}</p>
      <div className="notes-sides">
        <Modifiers title="Strengths" tone="good" items={parsed.strengths} />
        <Modifiers title="Weaknesses" tone="bad" items={parsed.weaknesses} />
      </div>
    </div>;
  })}</>;
}
function Card({ title, count, empty, children }: { title: ReactNode; count?: number; empty?: boolean; children: ReactNode }) {
  return <section className={empty ? 'notes-card notes-card--empty' : 'notes-card'}>
    <div className="notes-title"><h3>{title}</h3>{count ? <span className="notes-count">{count}</span> : null}</div>
    {children}
  </section>;
}
function Memories({ runs }: { runs: Run[] }) {
  const entries = lines(runs).filter(line => !blank(line));
  const empty = !entries.length || (entries.length === 1 && runs.length === 1 && plain(runs) === 'No memories stored.');
  if (empty) return <Card title="Memories" empty><p className="notes-none">{entries.length ? draw(entries[0]) : 'No memories stored.'}</p></Card>;
  return <Card title="Memories" count={entries.length}><ul className="notes-list">{entries.map((line, index) => <li key={index}>{draw(line)}</li>)}</ul></Card>;
}
function Discoveries({ runs }: { runs: Run[] }) {
  // The server's snapshot opens with its own "Discoveries" heading; the card supplies it here.
  let start = 0;
  while (start < runs.length && !runs[start]) start++;
  const heading = runs[start];
  const rest = heading && heading.bold && !heading.italic && heading.text === 'Discoveries' ? runs.slice(start + 1) : runs;
  const groups = blocks(rest);
  if (!groups.length || (groups.length === 1 && groups[0].length === 1 && plain(groups[0][0]) === 'No discoveries recorded.')) {
    return <Card title="Discoveries" empty><p className="notes-none">{groups.length ? draw(groups[0][0]) : 'No discoveries recorded.'}</p></Card>;
  }
  // An entry is "<b>label</b>: observation", then any caution lines. Italic lines after
  // the entries are the server's notices; anything else is drawn as plain lines.
  const isEntry = (group: Run[][]) => { const first = group[0][0]; return !!first && first.bold && !first.italic && (group[0].length > 1 || group.length > 1); };
  const entries = groups.filter(isEntry), others = groups.filter(group => !isEntry(group));
  const isNotice = (group: Run[][]) => group.every(line => line.every(run => !run || (run.italic && !run.bold)));
  return <Card title="Discoveries" count={entries.length}>
    {entries.length > 0 && <dl className="notes-discoveries">{entries.map((group, index) => {
      const [label, ...body] = group[0];
      const next = body[0];
      const observation = next && !next.bold && !next.italic && next.text.startsWith(': ') ? [{ ...next, text: next.text.slice(2) }, ...body.slice(1)] : body;
      return <Fragment key={index}>
        <dt>{label!.text}</dt>
        <dd>{draw(observation)}{group.slice(1).map((line, lineIndex) => <span key={lineIndex} className="notes-caution">{draw(line)}</span>)}</dd>
      </Fragment>;
    })}</dl>}
    {others.map((group, index) => <p key={index} className={isNotice(group) ? 'notes-notice' : 'notes-lines'}>{group.map((line, lineIndex) => <span key={lineIndex}>{draw(line)}</span>)}</p>)}
  </Card>;
}
export function CharacterNotes({ data }: ScreenProps) {
  // Complete validation precedes rendering. Existing application boundary sends
  // malformed/out-of-budget snapshots to the server's cached classic fallback.
  const view = parseView(data);
  // The first "Role" note joins the name in the header; other sections keep their order.
  const roleIndex = view.sections.findIndex(section => plain(section.title) === 'Role');
  const role = view.sections[roleIndex];
  return <article className="character-notes" aria-label="Character notes">
    <header className="notes-head">
      <h2><span className="notes-eyebrow">You are </span><span className="notes-name">{draw(view.character)}</span></h2>
      {role && <section className="notes-role"><h3>{draw(role.title)}</h3><Entries entries={role.entries} /></section>}
    </header>
    {view.sections.map((section, index) => index === roleIndex ? null : <Card key={index} title={draw(section.title)}>
      <Entries entries={section.entries} chart={plain(section.title).toLowerCase() === 'birth chart'} />
    </Card>)}
    <Memories runs={view.memory} />
    <Discoveries runs={view.discoveries} />
    <p className="notes-foot">These notes are for reading only. Use the 'Notes' verb in the 'IC' tab to re-open this window.</p>
  </article>;
}
