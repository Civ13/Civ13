import React from 'react';
import { afterEach, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen } from '@testing-library/react';
import { render } from '../testing';
vi.mock('tgui-core/components', () => ({
  NoticeBox: ({ children }: any) => <aside>{children}</aside>,
  Button: ({ children, onClick, disabled, selected }: any) => <button disabled={disabled} aria-pressed={selected ? 'true' : undefined} onClick={onClick}>{children}</button>,
}));
import { PeopleRemembered, day, portraitPixels } from './PeopleRemembered';
const props = (data: Record<string, unknown>, interactive = true) => ({ template: 'people_remembered.tmpl', interactive, act: vi.fn(), data });
const art = { size: 2, palette: ['#30271e', '#aabbcc'], pixels: '0110' };
const people = [
  { id: 'zed', account: 'zed', name: 'Zed Marsh', kind: 'poorly', at: '2026-11-18', note: 'Took the tools.', portrait: art },
  { id: 'amy', account: 'amy', name: 'Amy Reed', kind: 'kindly', at: '2026-11-20', note: '' },
  { id: 'oldfriend', account: 'oldfriend', kind: 'kindly', at: '', note: 'From before.' },
];
// jsdom has no canvas; the screen draws only when a context exists.
HTMLCanvasElement.prototype.getContext = (() => null) as any;
afterEach(cleanup);

it('keeps the empty state and offers no controls', () => {
  render(<PeopleRemembered {...props({ people: [], refusal: null })} />);
  expect(screen.getByText('You have not remembered anyone yet.')).toBeTruthy();
  expect(screen.getByText('Right-click a person and choose Remember.')).toBeTruthy();
  expect(screen.queryByRole('button')).toBeNull();
});

it('lists people by name with how, when, the note and a portrait or a placeholder', () => {
  render(<PeopleRemembered {...props({ people })} />);
  expect(screen.getAllByRole('heading', { level: 3 }).map(h => h.textContent)).toEqual(['Amy Reed', 'oldfriend', 'Zed Marsh']);
  expect(screen.getByText(/Remembered on 18 Nov 2026/)).toBeTruthy();
  expect(screen.getByText('Took the tools.')).toBeTruthy();
  expect(screen.getByText('No note.')).toBeTruthy();
  expect(screen.getByLabelText('Zed Marsh as you saw them').tagName).toBe('CANVAS');
  expect(screen.getByLabelText('No portrait of Amy Reed')).toBeTruthy();
  expect(screen.getByText('All 3')).toBeTruthy();
  fireEvent.click(screen.getByText('Poorly 1'));
  expect(screen.getAllByRole('heading', { level: 3 }).map(h => h.textContent)).toEqual(['Zed Marsh']);
});

it('changes how someone is remembered with one action', () => {
  const ui = props({ people });
  render(<PeopleRemembered {...ui} />);
  const group = screen.getByRole('group', { name: 'How you remember Amy Reed' });
  expect(group.querySelector('[aria-pressed="true"]')!.textContent).toBe('Kindly');
  fireEvent.click(group.querySelectorAll('button')[1]);
  expect(ui.act).toHaveBeenCalledWith('kind', { value: 'amy', kind: 'poorly' });
});

it('edits a note in place and sends it only when it changed', () => {
  const ui = props({ people, note_limit: 50 });
  render(<PeopleRemembered {...ui} />);
  fireEvent.click(screen.getByText('Edit note', { selector: '.remember-card--poorly button' }));
  const box = screen.getByLabelText('Your note about Zed Marsh') as HTMLTextAreaElement;
  expect(box.value).toBe('Took the tools.');
  expect(box.maxLength).toBe(50);
  fireEvent.click(screen.getByText('Save note'));
  expect(ui.act).not.toHaveBeenCalled();
  fireEvent.click(screen.getByText('Edit note', { selector: '.remember-card--poorly button' }));
  fireEvent.change(screen.getByLabelText('Your note about Zed Marsh'), { target: { value: ' Gave them back. ' } });
  fireEvent.click(screen.getByText('Save note'));
  expect(ui.act).toHaveBeenCalledWith('note', { value: 'zed', note: 'Gave them back.' });
  expect(screen.queryByLabelText('Your note about Zed Marsh')).toBeNull();
});

it('asks before forgetting', () => {
  const ui = props({ people: [people[0]] });
  render(<PeopleRemembered {...ui} />);
  fireEvent.click(screen.getByText('Forget...'));
  expect(ui.act).not.toHaveBeenCalled();
  fireEvent.click(screen.getByText('Keep'));
  fireEvent.click(screen.getByText('Forget...'));
  fireEvent.click(screen.getByText('Forget'));
  expect(ui.act).toHaveBeenCalledWith('forget', { value: 'zed' });
});

it('lets a giver who may no longer give only forget', () => {
  render(<PeopleRemembered {...props({ people: [people[0]], refusal: 'Only Discord-verified accounts can do this.' })} />);
  expect(screen.getByText(/Until then you can only forget people/)).toBeTruthy();
  expect((screen.getByText('Edit note') as HTMLButtonElement).disabled).toBe(true);
  expect((screen.getByText('Kindly', { selector: 'button' }) as HTMLButtonElement).disabled).toBe(true);
  expect((screen.getByText('Forget...') as HTMLButtonElement).disabled).toBe(false);
});

it('shows names and notes as inert text and refuses malformed portraits', () => {
  const view = render(<PeopleRemembered {...props({ people: [{ id: 'x', account: 'x', name: '<img src=x onerror=alert(1)>', kind: 'kindly', note: '<b>bold</b>' }] })} />);
  expect(view.container.querySelector('img')).toBeNull();
  expect(screen.getByText('<b>bold</b>')).toBeTruthy();
  expect(portraitPixels(art)).toEqual(art);
  expect(portraitPixels({ ...art, pixels: '011' })).toBeNull();
  expect(portraitPixels({ ...art, pixels: '0190' })).toBeNull();
  expect(portraitPixels({ ...art, palette: ['red', '#aabbcc'] })).toBeNull();
  expect(day('2026-01-05')).toBe('5 Jan 2026');
  expect(day('soon')).toBe('soon');
});
