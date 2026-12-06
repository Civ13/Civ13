import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen, within } from '@testing-library/react';
import { render } from '../testing';

vi.mock('tgui-core/components', () => ({
  Button: ({ children, onClick, disabled, className }: any) => <button type="button" className={className} disabled={disabled} onClick={onClick}>{children}</button>,
}));
import { WeaponInspect, arrange, sentence } from './WeaponInspect';
import { screens } from '../fixtures.mts';
import type { ScreenProps } from '../types';

afterEach(cleanup);
const fixture = (name: string) => screens.find(entry => entry.name === name)!.data;
const ui = (data: ScreenProps['data'] = fixture('weapon-inspect'), interactive = true): ScreenProps => ({ template: 'weapon_inspect.tmpl', data, interactive, act: vi.fn() });
const slot = (name: string) => screen.getByRole('group', { name: `${name} slot` });
const tile = (name: string) => screen.getByTitle(name);
const transfer = () => ({ setData: vi.fn(), effectAllowed: '' });

describe('Inspect Weapon window', () => {
  it('shows status, what the work needs, each slot with its tool and the carried parts', () => {
    render(<WeaponInspect {...ui()} />);
    expect(screen.getByRole('group', { name: 'Status' }).textContent).toContain('Fires Yes');
    expect(screen.getByRole('group', { name: 'To work on it' }).textContent).toContain('Screwdriver Not carried');
    expect(slot('Muzzle').textContent).toContain('by hand');
    expect(slot('Muzzle').textContent).toContain('bayonet');
    expect(slot('Muzzle').textContent).toContain('Without it: handling 87% to 100%, weight 3.52 kg to 3.07 kg.');
    expect(slot('Optic').textContent).toContain('needs a screwdriver');
    expect(slot('Optic').textContent).toContain('Empty');
    expect(slot('Optic').textContent).toContain('Iron sights in use');
    expect(slot('Optic').textContent).toContain('You carry: red dot sight, long scope');
    expect(slot('Underbarrel').textContent).toContain('needs a firearm bench');
    const tray = screen.getByRole('region', { name: 'Attachments you carry' });
    expect(within(tray).getAllByRole('listitem')).toHaveLength(5);
    expect(within(tray).getByText("Can't fit: fit a rail adapter first.")).toBeTruthy();
    expect(within(tray).getByText('Fits the underbarrel: handling 87% to 92%, weight 3.52 kg to 3.67 kg.')).toBeTruthy();
    expect(document.body.textContent).not.toContain('—');
  });
  it('fits with the Fit button, and refuses a part that is blocked', () => {
    const props = ui(); render(<WeaponInspect {...props} />);
    const blocked = tile('red dot sight').closest('li')!;
    expect(blocked.className).toContain('winsp-part-off');
    expect((within(blocked).getByText('Fit') as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(tile('red dot sight'));
    expect(tile('red dot sight').getAttribute('aria-pressed')).toBe('false');
    fireEvent.click(within(tile('foregrip').closest('li')!).getByText('Fit'));
    expect(props.act).toHaveBeenCalledExactlyOnceWith('fit', { value: '[0x20000b2]' });
  });
  it('fits by selecting a part and then pressing its slot', () => {
    const props = ui(); render(<WeaponInspect {...props} />);
    expect(screen.queryByText('Fit here')).toBeNull();
    fireEvent.click(tile('foregrip'));
    expect(tile('foregrip').getAttribute('aria-pressed')).toBe('true');
    expect(slot('Underbarrel').className).toContain('winsp-slot-lit');
    expect(slot('Optic').className).not.toContain('winsp-slot-lit');
    expect(screen.getByRole('status').textContent).toBe('Fits the underbarrel: handling 87% to 92%, weight 3.52 kg to 3.67 kg.');
    fireEvent.click(within(slot('Underbarrel')).getByText('Fit here'));
    expect(props.act).toHaveBeenCalledExactlyOnceWith('fit', { value: '[0x20000b2]' });
    expect(tile('foregrip').getAttribute('aria-pressed')).toBe('false');
    fireEvent.click(tile('foregrip'));
    fireEvent.click(slot('Underbarrel'));
    expect(props.act).toHaveBeenCalledTimes(2);
  });
  it('lights the slot a hovered part goes to, and the parts that go in a hovered slot', () => {
    render(<WeaponInspect {...ui()} />);
    fireEvent.mouseEnter(tile('long scope').closest('li')!);
    expect(slot('Optic').className).toContain('winsp-slot-no');
    expect(screen.getByRole('status').textContent).toBe("Can't fit long scope: needs a screwdriver.");
    fireEvent.mouseLeave(tile('long scope').closest('li')!);
    fireEvent.mouseEnter(slot('Optic'));
    expect(tile('long scope').closest('li')!.className).toContain('winsp-part-lit');
    expect(tile('red dot sight').closest('li')!.className).toContain('winsp-part-lit');
    expect(tile('foregrip').closest('li')!.className).not.toContain('winsp-part-lit');
    expect(screen.getByRole('status').textContent).toBe('2 parts you carry go in the optic slot.');
  });
  it('fits a part dragged onto its slot and shows the preview over it, but not on another slot', () => {
    const props = ui(); render(<WeaponInspect {...props} />);
    const dataTransfer = transfer();
    fireEvent.dragStart(tile('foregrip'), { dataTransfer });
    expect(slot('Underbarrel').className).toContain('winsp-slot-lit');
    expect(screen.getByRole('status').textContent).toBe('Drop it on the underbarrel slot.');
    expect(fireEvent.dragOver(slot('Optic'), { dataTransfer })).toBe(true);
    fireEvent.drop(slot('Optic'), { dataTransfer });
    expect(props.act).not.toHaveBeenCalled();
    fireEvent.dragStart(tile('foregrip'), { dataTransfer });
    // An accepted drag-over is the one whose default is prevented.
    expect(fireEvent.dragOver(slot('Underbarrel'), { dataTransfer })).toBe(false);
    expect(slot('Underbarrel').className).toContain('winsp-slot-drop');
    expect(screen.getByRole('status').textContent).toBe('Fits the underbarrel: handling 87% to 92%, weight 3.52 kg to 3.67 kg.');
    fireEvent.drop(slot('Underbarrel'), { dataTransfer });
    expect(props.act).toHaveBeenCalledExactlyOnceWith('fit', { value: '[0x20000b2]' });
    expect(tile('red dot sight').getAttribute('draggable')).toBe('false');
  });
  it('removes with the Remove button or by dragging the fitted part to the tray', () => {
    const props = ui(); render(<WeaponInspect {...props} />);
    fireEvent.click(within(slot('Muzzle')).getByText('Remove'));
    expect(props.act).toHaveBeenLastCalledWith('remove', { value: 'muzzle' });
    const tray = screen.getByRole('region', { name: 'Attachments you carry' });
    const dataTransfer = transfer();
    fireEvent.dragStart(within(slot('Muzzle')).getByTitle('bayonet'), { dataTransfer });
    expect(tray.textContent).toContain('Drop here to remove it.');
    expect(fireEvent.dragOver(tray, { dataTransfer })).toBe(false);
    expect(screen.getByRole('status').textContent).toBe('Without it: handling 87% to 100%, weight 3.52 kg to 3.07 kg.');
    fireEvent.drop(tray, { dataTransfer });
    expect(props.act).toHaveBeenCalledTimes(2);
    expect(props.act).toHaveBeenLastCalledWith('remove', { value: 'muzzle' });
  });
  it('shows why a fitted part cannot be removed and disables Remove', () => {
    const data = fixture('weapon-inspect');
    const props = ui({ ...data, sockets: data.sockets.map((socket: any) => socket.part ? { ...socket, part: { ...socket.part, block: 'unload it first', preview: null } } : socket) });
    render(<WeaponInspect {...props} />);
    expect(slot('Muzzle').textContent).toContain("Can't remove: unload it first.");
    expect((within(slot('Muzzle')).getByText('Remove') as HTMLButtonElement).disabled).toBe(true);
    expect(within(slot('Muzzle')).getByTitle('bayonet').getAttribute('draggable')).toBe('false');
  });
  it('shows the internal parts on their own view with the magazines, and sends the part actions', () => {
    const props = ui(); render(<WeaponInspect {...props} />);
    expect(screen.getByRole('tab', { name: 'Attachments' }).getAttribute('aria-selected')).toBe('true');
    fireEvent.click(screen.getByRole('tab', { name: 'Internals' }));
    expect(slot('Barrel').textContent).toContain('Harrow barrel (7.62x39mm)82% condition');
    expect(slot('Furniture').textContent).toContain('Empty');
    expect(screen.getByText(/Takes:/).parentElement!.textContent).toBe('Takes: Harrow magazine (7.62x39mm), Harrow drum (7.62x39mm).');
    fireEvent.click(within(slot('Feed')).getByText('Remove'));
    expect(props.act).toHaveBeenLastCalledWith('part_remove', { value: 'feed' });
    const stock = tile('Harrow folding stock').closest('li')!;
    expect(stock.textContent).toContain('64% condition. With it fitted: handling 87% to 94%, fires 7.62x39mm.');
    expect(stock.textContent).toContain('Take it out of your bag to salvage it.');
    expect((within(stock).getByText('Salvage') as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(within(stock).getByText('Fit'));
    expect(props.act).toHaveBeenLastCalledWith('part_fit', { value: '[0x20000a2]' });
    const well = tile('Harrow magazine well (5.45x39mm)').closest('li')!;
    expect(well.textContent).toContain("100% condition. Can't fit: the feed slot is already filled. With it fitted: handling stays 100%, would not fire");
    fireEvent.click(within(well).getByText('Salvage'));
    expect(props.act).toHaveBeenLastCalledWith('part_salvage', { value: '[0x20000a1]' });
    const dataTransfer = transfer();
    fireEvent.dragStart(tile('Harrow folding stock'), { dataTransfer });
    fireEvent.dragOver(slot('Furniture'), { dataTransfer });
    fireEvent.drop(slot('Furniture'), { dataTransfer });
    expect(props.act).toHaveBeenLastCalledWith('part_fit', { value: '[0x20000a2]' });
  });
  it('asks before salvaging: confirm or keep', () => {
    const props = ui(fixture('weapon-inspect-internals')); render(<WeaponInspect {...props} />);
    expect(screen.getByRole('tab', { name: 'Internals' }).getAttribute('aria-selected')).toBe('true');
    const ask = screen.getByRole('group', { name: 'Salvage Harrow magazine well (5.45x39mm)' });
    expect(ask.textContent).toContain('Salvaging destroys Harrow magazine well (5.45x39mm) (100%) and returns 2 steel, 1 iron.');
    fireEvent.click(within(ask).getByText('Salvage it'));
    expect(props.act).toHaveBeenLastCalledWith('part_salvage_confirm', { value: '[0x20000a1]' });
    fireEvent.click(within(ask).getByText('Keep'));
    expect(props.act).toHaveBeenLastCalledWith('part_salvage_cancel');
  });
  it.each([['busy', fixture('weapon-inspect-busy'), true], ['read-only', fixture('weapon-inspect'), false]])('disables every action while %s', (kind, data, interactive) => {
    const props = ui(data, interactive); render(<WeaponInspect {...props} />);
    if (kind === 'busy') {
      expect(screen.getByText('Work in progress')).toBeTruthy();
      expect(screen.getByRole('status').textContent).toBe('Work is under way on this weapon. Wait for it to finish.');
    }
    for (const button of screen.getAllByText(/^(Fit|Remove)$/)) expect((button as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(tile('foregrip'));
    expect(tile('foregrip').getAttribute('aria-pressed')).toBe('false');
    expect(tile('foregrip').getAttribute('draggable')).toBe('false');
    const dataTransfer = transfer();
    fireEvent.dragStart(within(slot('Muzzle')).getByTitle('bayonet'), { dataTransfer });
    fireEvent.drop(screen.getByRole('region', { name: 'Attachments you carry' }), { dataTransfer });
    expect(props.act).not.toHaveBeenCalled();
  });
  it('draws a weapon with no internals, no parts and no pictures', () => {
    render(<WeaponInspect {...ui({ name: 'Old musket', sockets: [{ id: 'muzzle', label: 'Muzzle', tool: 'by hand', x: 0.9, y: 0.1 }] })} />);
    expect(screen.queryByRole('tab')).toBeNull();
    expect(slot('Muzzle').textContent).toContain('Empty');
    expect(screen.getByText('You carry no attachments.')).toBeTruthy();
    cleanup();
    render(<WeaponInspect {...ui({})} />);
    expect(screen.getByText('This weapon takes no attachments.')).toBeTruthy();
  });
  it('accepts only pictures the server names in its own form', () => {
    const good = `winsp_${'a'.repeat(32)}.png`, part = `stor_${'b'.repeat(32)}.png`;
    const data = fixture('weapon-inspect');
    const view = render(<WeaponInspect {...ui({ ...data, image: good, carried: [{ ...data.carried[1], image: part }, { ...data.carried[0], image: 'http://example.invalid/x.png' }] })} />);
    expect(Array.from(view.container.querySelectorAll('img')).map(img => img.getAttribute('src'))).toEqual([good, part]);
  });
  it('puts slot boxes on the side of the picture nearer their place, top to bottom', () => {
    const at = (id: string, x: number, y: number) => ({ id, x, y });
    const sides = arrange([at('optic', 0.56, 0.3), at('rail', 0.46, 0.4), at('muzzle', 0.9, 0.1), at('under', 0.72, 0.44)]);
    expect(sides.left.map(s => s.id)).toEqual(['optic', 'rail']);
    expect(sides.right.map(s => s.id)).toEqual(['muzzle', 'under']);
    expect(arrange([at('muzzle', 0.9, 0.1)]).right).toHaveLength(1);
    expect(sentence('needs a screwdriver')).toBe('Needs a screwdriver.');
    expect(sentence('Done.')).toBe('Done.');
    expect(sentence(null)).toBe('');
  });
});
