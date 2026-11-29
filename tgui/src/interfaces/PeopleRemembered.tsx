import { useEffect, useRef, useState } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';
import type { PeopleRememberedData, RememberedPerson, RememberedPortrait } from '../data';
import type { ScreenProps } from '../types';
import { Action, list, str } from './common';
import { Pill } from './kit';

// The giver's own list of people they remember kindly or poorly. Each card is
// the person as the giver saw them: the portrait and name saved with the
// memory. Changing how they are remembered, the note, or forgetting them is
// one action each; the server checks every one again.
const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
// "2026-11-20" -> "20 Nov 2026"; anything else is shown as it came.
export function day(at: string): string {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(at);
  const month = match ? months[Number(match[2]) - 1] : undefined;
  return match && month ? `${Number(match[3])} ${month} ${match[1]}` : at;
}
// A saved portrait that is safe to draw: one palette digit per pixel, every digit a known colour.
export function portraitPixels(portrait: RememberedPortrait | undefined): { size: number; palette: string[]; pixels: string } | null {
  if (!portrait) return null;
  const size = Number(portrait.size), palette = list(portrait.palette).map(str), pixels = str(portrait.pixels);
  if (!Number.isInteger(size) || size < 1 || size > 64 || pixels.length !== size * size) return null;
  if (!palette.length || palette.length > 16 || !palette.every(colour => /^#[0-9a-f]{6}$/.test(colour))) return null;
  for (const digit of pixels) { const index = parseInt(digit, 16); if (Number.isNaN(index) || index >= palette.length) return null; }
  return { size, palette, pixels };
}
function Portrait({ person, name }: { person: RememberedPerson; name: string }) {
  const art = portraitPixels(person.portrait);
  const canvas = useRef<HTMLCanvasElement>(null);
  const key = art ? `${art.palette.join()}${art.pixels}` : '';
  useEffect(() => {
    const context = art && canvas.current ? canvas.current.getContext('2d') : null;
    if (!art || !context) return;
    for (let i = 0; i < art.pixels.length; i++) {
      context.fillStyle = art.palette[parseInt(art.pixels[i], 16)];
      context.fillRect(i % art.size, Math.floor(i / art.size), 1, 1);
    }
  }, [key]);
  if (!art) return <div className="remember-portrait remember-portrait--none" role="img" aria-label={`No portrait of ${name}`}><span aria-hidden="true" /></div>;
  return <div className="remember-portrait"><canvas ref={canvas} width={art.size} height={art.size} role="img" aria-label={`${name} as you saw them`} /></div>;
}
function Person({ ui, person, limit, locked }: { ui: ScreenProps<PeopleRememberedData>; person: RememberedPerson; limit: number; locked: boolean }) {
  const id = str(person.id), note = str(person.note), poorly = str(person.kind) === 'poorly';
  const name = str(person.name) || str(person.account) || id;
  const [draft, setDraft] = useState<string | null>(null);
  const [forgetting, setForgetting] = useState(false);
  const save = () => { if (draft !== null && draft.trim() !== note) ui.act('note', { value: id, note: draft.trim() }); setDraft(null); };
  const when = str(person.at) ? ` on ${day(str(person.at))}` : '';
  return <li className={`remember-card remember-card--${poorly ? 'poorly' : 'kindly'}`}>
    <Portrait person={person} name={name} />
    <div className="remember-body">
      <div className="remember-top">
        <h3>{name}</h3>
        <Pill tone={poorly ? 'warn' : 'good'}>{poorly ? 'Poorly' : 'Kindly'}</Pill>
      </div>
      <p className="remember-meta">Remembered{when}{person.name && person.account ? <> · account <span className="remember-account">{str(person.account)}</span></> : null}</p>
      {draft === null
        ? <p className={note ? 'remember-note' : 'remember-note remember-note--none'}>{note || 'No note.'}</p>
        : <div className="remember-edit">
          <textarea aria-label={`Your note about ${name}`} rows={3} maxLength={limit} autoFocus value={draft}
            placeholder="A private note for staff (optional)" onChange={event => setDraft(event.target.value)}
            onKeyDown={event => { if (event.key === 'Escape') setDraft(null); if (event.key === 'Enter' && (event.ctrlKey || event.metaKey)) save(); }} />
          <div className="remember-actions">
            <Button disabled={!ui.interactive} onClick={save}>Save note</Button>
            <Button onClick={() => setDraft(null)}>Cancel</Button>
            <span className="remember-count">{draft.length} / {limit}</span>
          </div>
        </div>}
      {draft === null && (forgetting
        ? <div className="remember-actions remember-actions--confirm">
          <span>Forget {name}? Your note goes too.</span>
          <Action ui={ui} action="forget" value={id}>Forget</Action>
          <Button onClick={() => setForgetting(false)}>Keep</Button>
        </div>
        : <div className="remember-actions">
          <span className="kit-choice" role="group" aria-label={`How you remember ${name}`}>
            <Action ui={ui} action="kind" value={id} params={{ kind: 'kindly' }} selected={!poorly} disabled={locked}>Kindly</Action>
            <Action ui={ui} action="kind" value={id} params={{ kind: 'poorly' }} selected={poorly} disabled={locked}>Poorly</Action>
          </span>
          <Button disabled={!ui.interactive || locked} onClick={() => setDraft(note)}>{note ? 'Edit note' : 'Add note'}</Button>
          <span className="remember-spacer" />
          <Button disabled={!ui.interactive} onClick={() => setForgetting(true)}>Forget...</Button>
        </div>)}
    </div>
  </li>;
}
type Filter = 'all' | 'kindly' | 'poorly';
export function PeopleRemembered(ui: ScreenProps<PeopleRememberedData>) {
  const { data } = ui;
  const [filter, setFilter] = useState<Filter>('all');
  const label = (person: RememberedPerson) => str(person.name) || str(person.account) || str(person.id);
  const people = list(data.people).slice().sort((a, b) => label(a).localeCompare(label(b)));
  const poorly = people.filter(person => str(person.kind) === 'poorly').length, kindly = people.length - poorly;
  const shown = filter === 'all' ? people : people.filter(person => (str(person.kind) === 'poorly') === (filter === 'poorly'));
  const limit = Number(data.note_limit) || 1000;
  const refusal = str(data.refusal);
  const filters: [Filter, string][] = [['all', `All ${people.length}`], ['kindly', `Kindly ${kindly}`], ['poorly', `Poorly ${poorly}`]];
  return <article className="remember" aria-label="People you remember">
    <div className="remember-head">
      <p>Only staff ever see these. Nobody is told how you remember them.</p>
      {people.length > 0 && <span className="kit-choice" role="group" aria-label="Show">{filters.map(([key, name]) =>
        <Button key={key} selected={filter === key} onClick={() => setFilter(key)}>{name}</Button>)}</span>}
    </div>
    {refusal && people.length > 0 && <NoticeBox>{refusal} Until then you can only forget people.</NoticeBox>}
    {!people.length
      ? <div className="remember-empty">
        <div className="remember-portrait remember-portrait--none" aria-hidden="true"><span /></div>
        <p className="remember-empty-title">You have not remembered anyone yet.</p>
        <p>Right-click a person and choose Remember.</p>
      </div>
      : shown.length
        ? <ul className="remember-list">{shown.map(person => <Person key={str(person.id)} ui={ui} person={person} limit={limit} locked={!!refusal} />)}</ul>
        : <p className="remember-nobody">You remember nobody {filter}.</p>}
  </article>;
}
