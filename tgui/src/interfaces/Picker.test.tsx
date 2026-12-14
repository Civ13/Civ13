import React, { act } from 'react';
import { afterEach, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen } from '@testing-library/react';
import { render } from '../testing';
import { Picker } from './Picker';
import { interfaces } from './index';
const props = (data: Record<string, unknown>, interactive = true) => ({ template: 'picker.tmpl', interactive, act: vi.fn(), data });
const many = Array.from({ length: 9 }, (_, i) => ({ id: i + 1, name: `Tool ${i + 1}`, desc: i === 4 ? 'Cuts reeds' : 'Plain' }));
afterEach(cleanup);

it('is registered for the picker template', () => {
  expect(interfaces['picker.tmpl']).toBe(Picker);
});

it('shows each option with its description and details and answers with its id', () => {
  const ui = props({ message: 'What do you want to knap?', options: [
    { id: 1, name: 'Sharp flake', desc: 'A flake.', details: ['About 4 s'], image: 'pick_0123456789abcdef0123456789abcdef.png' },
    { id: 2, name: 'Spearhead', desc: 'A long point.', details: ['About 8 s', '30% chance it breaks'] }] });
  const view = render(<Picker {...ui} />);
  expect(screen.getByText('What do you want to knap?')).toBeTruthy();
  expect(screen.getByText('A long point.')).toBeTruthy();
  expect(screen.getByText('30% chance it breaks')).toBeTruthy();
  expect(view.container.querySelectorAll('img').length).toBe(1);
  expect(screen.queryByRole('searchbox')).toBeNull();
  fireEvent.click(screen.getByText('Spearhead'));
  expect(ui.act).toHaveBeenCalledWith('answer', { value: 2 });
});

it('only shows pictures the picker itself sent', () => {
  const ui = props({ message: 'Pick', options: [{ id: 1, name: 'Odd', image: 'http://example.invalid/x.png' }] });
  const view = render(<Picker {...ui} />);
  expect(view.container.querySelector('img')).toBeNull();
});

it('shows why an option cannot be picked and does not answer with it', () => {
  const ui = props({ message: 'Pick', options: [{ id: 1, name: 'Hand axe', why: 'Needs a larger flint' }] });
  render(<Picker {...ui} />);
  expect(screen.getByText('Needs a larger flint')).toBeTruthy();
  fireEvent.click(screen.getByText('Hand axe'));
  expect(ui.act).not.toHaveBeenCalled();
});

it('cancels with answer 0', () => {
  const ui = props({ message: 'Pick', options: [{ id: 1, name: 'One' }] });
  render(<Picker {...ui} />);
  fireEvent.click(screen.getByText('Cancel'));
  expect(ui.act).toHaveBeenCalledWith('answer', { value: 0 });
});

it('searches long lists by name and description, and Enter picks a single match', () => {
  const ui = props({ message: 'Pick', options: many });
  render(<Picker {...ui} />);
  const box = screen.getByRole('searchbox');
  fireEvent.change(box, { target: { value: 'reeds' } });
  expect(screen.queryByText('Tool 1')).toBeNull();
  expect(screen.getByText('Tool 5')).toBeTruthy();
  fireEvent.keyDown(box, { key: 'Enter' });
  expect(ui.act).toHaveBeenCalledWith('answer', { value: 5 });
  fireEvent.change(box, { target: { value: 'zzz' } });
  expect(screen.getByText('Nothing matches that search.')).toBeTruthy();
});

it('does nothing while the window is not interactive', () => {
  const ui = props({ message: 'Pick', options: [{ id: 1, name: 'One' }], more_images: 1 }, false);
  render(<Picker {...ui} />);
  fireEvent.click(screen.getByText('One'));
  expect(ui.act).not.toHaveBeenCalled();
});

it('shows a colour as the picture when there is none, and extra colours as chips', () => {
  const ui = props({ message: 'Pick', options: [
    { id: 1, name: 'madder red', swatches: ['#a8342c'] },
    { id: 2, name: 'Coat', image: 'pick_0123456789abcdef0123456789abcdef.png', swatches: ['#232f58', '#e0b030', 'red;x'] }] });
  const view = render(<Picker {...ui} />);
  const fills = view.container.querySelectorAll('.pick-pic-fill');
  expect(fills.length).toBe(1);
  expect((fills[0] as HTMLElement).style.background).toMatch(/168, 52, 44|#a8342c/i);
  expect(view.container.querySelectorAll('.pick-swatch').length).toBe(2);
});

it('stacks a layered picture and tints each layer inside its own shape', () => {
  const a = 'pick_0123456789abcdef0123456789abcdef.png';
  const b = 'pick_fedcba9876543210fedcba9876543210.png';
  const ui = props({ message: 'Pick', options: [{ id: 1, name: 'Coat', layers: [{ image: a, tint: '#3e5a86' }, { image: b, tint: '' }, { image: 'evil.png', tint: '#000000' }] }] });
  const view = render(<Picker {...ui} />);
  expect(view.container.querySelectorAll('.pick-layer').length).toBe(2);
  const tints = view.container.querySelectorAll('.pick-tint');
  expect(tints.length).toBe(1);
  expect((tints[0] as HTMLElement).style.maskImage || (tints[0] as HTMLElement).style.getPropertyValue('-webkit-mask-image')).toContain(a);
});

const pane = (extra: Record<string, unknown> = {}, id = 1) => props({ message: 'Choose a role', options: [
  { id: 1, name: 'Sergeant', details: ['Northmark'] }, { id: 2, name: 'Rifleman' }, { id: 3, name: 'Marksman', why: 'Every slot is filled' }],
  detail: { id, confirm: 'Join as Sergeant', notes: ['Lead your squad.'], chips: ['Rifle: good'],
    views: [{ label: 'Front', layers: [{ image: 'pick_0123456789abcdef0123456789abcdef.png', x: 0, y: 0 }, { image: 'pick_fedcba9876543210fedcba9876543210.png', tint: '#3e5a86', x: 2, y: -1 }, { image: 'evil.png' }] },
      { label: 'Back', layers: [{ image: 'pick_fedcba9876543210fedcba9876543210.png' }] }],
    groups: [{ title: 'Carried', items: [{ name: 'service rifle', image: 'pick_0123456789abcdef0123456789abcdef.png' }, { name: 'rifle magazine', count: 4 }] }, { title: 'Empty', items: [] }], ...extra } });

it('with a side pane, shows the row there and answers only from the pane button', () => {
  const ui = pane();
  const view = render(<Picker {...ui} />);
  expect(screen.getByRole('heading', { name: 'Sergeant' })).toBeTruthy();
  expect(screen.getByText('Lead your squad.')).toBeTruthy();
  expect(screen.getByText('Rifle: good')).toBeTruthy();
  expect(screen.getByText('service rifle')).toBeTruthy();
  expect(screen.getByText('x4')).toBeTruthy();
  expect(screen.queryByText('Empty')).toBeNull();
  // The big figure and the two side buttons: only sprites the picker sent are stacked.
  const figure = screen.getByRole('img', { name: 'Sergeant, front' });
  expect(figure.querySelectorAll('img').length).toBe(2);
  expect(figure.querySelectorAll('.pick-tint').length).toBe(1);
  expect((figure.querySelectorAll('.pick-layer')[1] as HTMLElement).style.transform).toBe('translate(8px, 4px)');
  expect(view.container.querySelectorAll('.pick-sides button').length).toBe(2);
  fireEvent.click(screen.getByText('Back'));
  expect(screen.getByRole('img', { name: 'Sergeant, back' }).querySelectorAll('img').length).toBe(1);
  expect(ui.act).not.toHaveBeenCalled();
  fireEvent.click(screen.getByText('Join as Sergeant'));
  expect(ui.act).toHaveBeenCalledWith('answer', { value: 1 });
});

it('asks for another row\'s pane on a click and waits for it before answering', () => {
  const ui = pane();
  render(<Picker {...ui} />);
  fireEvent.click(screen.getByText('Rifleman'));
  expect(ui.act).toHaveBeenCalledWith('detail', { value: 2 });
  expect(ui.act).not.toHaveBeenCalledWith('answer', expect.anything());
  expect(screen.getByRole('heading', { name: 'Rifleman' })).toBeTruthy();
  expect(screen.queryByText('Lead your squad.')).toBeNull();
  expect(screen.queryByText('Join as Sergeant')).toBeNull();
  expect((screen.getByRole('button', { name: 'Loading...' }) as HTMLButtonElement).disabled).toBe(true);
});

it('shows a row that cannot be picked in the pane with its reason and no way to answer', () => {
  const ui = pane({ confirm: 'Join as Marksman' }, 3);
  render(<Picker {...ui} />);
  expect(screen.getAllByText('Every slot is filled').length).toBe(2);
  const go = screen.getByText('Join as Marksman') as HTMLButtonElement;
  expect(go.disabled).toBe(true);
  fireEvent.click(go);
  expect(ui.act).not.toHaveBeenCalled();
});

it('asks again for a figure sprite that has not arrived yet', () => {
  vi.useFakeTimers();
  try {
    const ui = pane();
    render(<Picker {...ui} />);
    const first = screen.getByRole('img', { name: 'Sergeant, front' }).querySelector('img') as HTMLImageElement;
    expect(first.getAttribute('src')).toBe('pick_0123456789abcdef0123456789abcdef.png');
    fireEvent.error(first);
    act(() => { vi.advanceTimersByTime(300); });
    const again = screen.getByRole('img', { name: 'Sergeant, front' }).querySelector('img') as HTMLImageElement;
    expect(again.getAttribute('src')).toBe('pick_0123456789abcdef0123456789abcdef.png?1');
  } finally { vi.useRealTimers(); }
});
