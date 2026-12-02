import React from 'react';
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
