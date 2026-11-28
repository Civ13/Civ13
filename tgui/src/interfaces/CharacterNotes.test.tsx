import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen, within } from '@testing-library/react';
import { CharacterNotes, notesText } from './CharacterNotes';
import type { Data, ScreenProps } from '../types';
import { screens } from '../fixtures.mts';
import { TitleBar } from '../titlebar';
import { readers } from './index';
afterEach(cleanup);
const run = (text: string, bold = 0, italic = 0) => ({ text, bold, italic });
const br = { br: 1 };
const fixture = (name: string): ScreenProps => ({ template: 'character_notes.tmpl', interactive: false, act: vi.fn(), data: screens.find(entry => entry.name === name)!.data });
const card = (name: string) => screen.getByRole('heading', { name }).closest('section')!;
const ui = (data: Data = {}): ScreenProps => ({ template: 'character_notes.tmpl', interactive: false, act: vi.fn(), data: {
  character: [run('Fictional observer')], sections: [{ title: [run('Role')], entries: [{ runs: [run('Guard ', 1), run('the gate', 1, 1), { br: 1 }, run('Second line.')] }] }],
  memory: [run('Saved &amp; private &lt;script&gt;inert&lt;/script&gt;')],
  discoveries: [{ br: 1 }, run('Discoveries', 1), { br: 1 }, run('No discoveries recorded.', 0, 1)], ...data,
} });
describe('Character Notes', () => {
  it('renders character, ordered sections and semantic emphasis/breaks without controls', () => {
    const props = ui(); const { container } = render(<CharacterNotes {...props} />);
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe('You are Fictional observer');
    // The role sits with the name in the header.
    expect(screen.getByRole('heading', { name: 'Role' }).closest('header')).toBeTruthy();
    expect(screen.getByText('Guard').tagName).toBe('STRONG');
    expect(screen.getByText('the gate').closest('strong')).toBeTruthy();
    expect(screen.getByText('the gate').tagName).toBe('EM');
    expect(card('Role').querySelectorAll('br')).toHaveLength(1);
    expect(container.querySelectorAll('button,a,input,textarea,select')).toHaveLength(0); expect(props.act).not.toHaveBeenCalled();
  });
  it('decodes exactly once and keeps encoded markup inert', () => {
    const { container } = render(<CharacterNotes {...ui({ memory: [run('&amp;lt;b&amp;gt; literal &lt;img src=x onerror=alert(1)&gt;')] })} />);
    expect(container.textContent).toContain('&lt;b&gt; literal <img src=x onerror=alert(1)>');
    expect(container.querySelectorAll('img,script,[onerror]')).toHaveLength(0);
  });
  it('retains multilingual/emoji text and literal ampersands without slicing', () => {
    const value = 'Исследование 日本語 😀 & something &amp; preserved.';
    render(<CharacterNotes {...ui({ memory: [run(value)] })} />);
    expect(screen.getByText('Исследование 日本語 😀 & something & preserved.')).toBeTruthy();
  });
  it('clears all old sections and private text on a new complete snapshot', () => {
    const { rerender, container } = render(<CharacterNotes {...ui()} />);
    rerender(<CharacterNotes {...ui({ character: [run('Second reader')], sections: [], memory: [run('No memories stored.')], discoveries: [run('No discoveries recorded.')] })} />);
    expect(container.textContent).toContain('Second reader'); expect(screen.queryByRole('heading', { name: 'Role' })).toBeNull();
    expect(container.textContent).not.toContain('Saved & private'); expect(container.textContent).not.toContain('the gate');
  });
  it('rejects unsupported entities, malformed flags and raw markup for cached-classic recovery', () => {
    for (const value of ['&copy;', '&#128;', '&#0;', '&#55296;', '&#1114112;', '&#x27;', '&amp', '&QuOt;', '<b>raw</b>', 'x\u0000y']) expect(() => notesText(value)).toThrow();
    for (const value of ['&amp;', '&AMP;', '&quot;', '&apos;', '&#39;', '&#128512;', 'plain & text']) expect(() => notesText(value)).not.toThrow();
    expect(() => render(<CharacterNotes {...ui({ memory: [{ text: 'private', bold: '1', italic: 0 }] })} />)).toThrow();
    expect(() => render(<CharacterNotes {...ui({ memory: [{ text: '<script>raw</script>', bold: 0, italic: 0 }] })} />)).toThrow();
  });
  it('rejects oversized Unicode or node payloads whole rather than rendering a truncated subset', () => {
    expect(() => render(<CharacterNotes {...ui({ memory: [run('😀'.repeat(40000))] })} />)).toThrow();
    expect(() => render(<CharacterNotes {...ui({ memory: Array.from({ length: 2049 }, () => run('x')) })} />)).toThrow();
  });
  it('shows populated notes as a header, scannable birth chart and lists', () => {
    const { container } = render(<CharacterNotes {...fixture('character-notes')} />);
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe('You are Mara Flint');
    expect(card('Role').textContent).toContain('You are a Smith. Keep the forge lit');
    expect(screen.getAllByRole('heading', { level: 3 }).map(heading => heading.textContent)).toEqual(['Role', 'Birth chart', 'Known Languages', 'Memories', 'Discoveries']);
    const chart = card('Birth chart');
    expect(chart.textContent).toContain('Born under the Anvil, in early autumn: a smith, mason and toolmaker.');
    const strengths = within(chart).getByRole('heading', { name: 'Strengths' }).parentElement!, weaknesses = within(chart).getByRole('heading', { name: 'Weaknesses' }).parentElement!;
    expect([...strengths.querySelectorAll('li')].map(item => [...item.children].map(part => part.textContent))).toEqual([['Crafting', '+10'], ['Strength', '+5'], ['Stamina', '+5']]);
    expect([...weaknesses.querySelectorAll('li')].map(item => [...item.children].map(part => part.textContent))).toEqual([['Swimming', '-10'], ['Bows', '-5'], ['Farming', '-5']]);
    expect(within(card('Memories')).getAllByRole('listitem').map(item => item.textContent)).toEqual(['Owes Tom Reed two iron ingots.', 'The spare tongs are under the bench by the quench trough.', 'Promised Odo a ploughshare before the first frost.']);
    const found = card('Discoveries');
    expect([...found.querySelectorAll('dt')].map(term => term.textContent)).toEqual(['Speckled red berry', 'Pale blue berry', 'Carrot']);
    expect([...found.querySelectorAll('dd')].map(detail => detail.firstChild?.textContent)).toEqual(['smells sharp and sour.', 'smells faintly sweet.', 'you enjoy the taste of carrot.']);
    expect([...found.querySelectorAll('dd')[1].querySelectorAll('.notes-caution')].map(line => line.textContent)).toEqual(["One sample's smell. Eat with care.", 'An old note. The berries may have changed since.']);
    // The classic page's own heading is not repeated inside the card.
    expect(container.textContent!.match(/Discoveries/g)).toHaveLength(1);
    expect(container.querySelectorAll('.notes-card--empty')).toHaveLength(0);
    expect(container.querySelectorAll('button,a,input,textarea,select')).toHaveLength(0);
  });
  it('keeps empty memories and discoveries to one compact line each', () => {
    const { container } = render(<CharacterNotes {...fixture('character-notes-empty')} />);
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe('You are Odo Marsh');
    expect(screen.queryByRole('heading', { name: 'Role' })).toBeNull();
    for (const [name, line] of [['Memories', 'No memories stored.'], ['Discoveries', 'No discoveries recorded.']]) {
      expect(card(name).className).toContain('notes-card--empty');
      expect(card(name).textContent).toBe(name + line);
    }
    expect(container.querySelectorAll('ul,dl,br')).toHaveLength(0);
  });
  it('shows every long entry and notice whole', () => {
    const props = fixture('character-notes-narrow'); const { container } = render(<CharacterNotes {...props} />);
    const sent = JSON.stringify(props.data);
    for (const piece of ['Maximiliana Featherstonehaugh-Cholmondeley of the Dawnward Guild', 'A_very_long_unbroken_ledger_reference_that_has_no_spaces_and_must_still_wrap_inside_the_window_0123456789.', 'the guild has met.', 'wraps over several lines in a small window.']) {
      expect(sent).toContain(piece); expect(container.textContent).toContain(piece);
    }
    expect(within(card('Memories')).getAllByRole('listitem')).toHaveLength(4);
    expect([...card('Discoveries').querySelectorAll('.notes-notice span')].map(line => line.textContent)).toEqual(['Your discovery notes are full (256). New observations will not be written down.', 'Some notes are too long or damaged to show.']);
    expect(card('Discoveries').querySelectorAll('dt')).toHaveLength(4);
  });
  it('draws every run of notes it cannot arrange, in order', () => {
    const { container } = render(<CharacterNotes {...ui({
      sections: [{ title: [run('Birth chart')], entries: [{ runs: [run('Born under a strange sky. Strengths: unknown')] }, { runs: [run('Born under the Ox. Strengths: . Weaknesses: Luck.')] }] }],
      memory: [run('First'), br, br, run('second ', 0, 1), run('half', 1), br],
      discoveries: [run('Loose line'), br, br, run('Label only', 1), br, br, run('Named', 1), run(' without a colon'), br, br],
    })} />);
    const chart = card('Birth chart');
    expect(chart.textContent).toContain('Born under a strange sky. Strengths: unknown');
    expect(chart.textContent).toContain('Born under the Ox.');
    expect(within(chart).getByRole('heading', { name: 'Strengths' }).parentElement!.textContent).toBe('StrengthsNone.');
    expect(within(chart).getByRole('heading', { name: 'Weaknesses' }).parentElement!.textContent).toBe('WeaknessesLuck');
    expect(within(card('Memories')).getAllByRole('listitem').map(item => item.textContent)).toEqual(['First', 'second half']);
    expect(card('Discoveries').textContent).toBe('Discoveries1Named without a colonLoose lineLabel only');
    expect(container.querySelectorAll('.notes-lines')).toHaveLength(2); expect(container.querySelectorAll('.notes-notice')).toHaveLength(0);
  });
  it('states read-only quietly: a footnote and a calm title-bar status, only for Notes', () => {
    render(<CharacterNotes {...ui()} />);
    expect(screen.getByText(/These notes are for reading only\. Use the 'Notes' verb in the 'IC' tab to re-open this window\./)).toBeTruthy();
    expect([...readers]).toEqual(['character_notes.tmpl']);
    cleanup();
    render(<TitleBar title="Notes" status={1} reader onSlot={() => {}} onClose={() => {}} />);
    expect(screen.getByRole('img', { name: 'Read-only' }).className).toContain('--calm');
    cleanup();
    render(<TitleBar title="Notes" status={0} reader onSlot={() => {}} onClose={() => {}} />);
    expect(screen.getByRole('img', { name: 'Unavailable' }).className).toContain('--bad');
    cleanup();
    render(<TitleBar title="Circuit" status={1} onSlot={() => {}} onClose={() => {}} />);
    expect(screen.getByRole('img', { name: 'Read-only' }).className).toContain('--warn');
  });
});
