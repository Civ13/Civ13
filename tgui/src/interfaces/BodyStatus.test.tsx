import React from 'react';
import { afterEach, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen, within } from '@testing-library/react';
import { render } from '../testing';
vi.mock('tgui-core/components', () => ({
  Section: ({ children, title }: any) => <section aria-label={title}><h2>{title}</h2>{children}</section>,
  NoticeBox: ({ children }: any) => <aside>{children}</aside>,
}));
import { BodyStatus } from './BodyStatus';
import { screens } from '../fixtures.mts';
const props = (data: Record<string, unknown>) => ({ template: 'body_status.tmpl', interactive: true, act: vi.fn(), data });
const fixture = (name: string) => screens.find(entry => entry.name === name)!.data;
const group = (name: string, value: number, level: string, trend: string, sources = 'bread or grain') => ({ name, value, max: 150, adequate: 40, plenty: 100, level, trend, sources });
const section = (name: string) => screen.getByRole('region', { name });
const meter = (name: string) => screen.getByRole('meter', { name });
const fill = (name: string) => (meter(name).querySelector('.body-fill') as HTMLElement).style.width;
afterEach(cleanup);

it('shows the calorie store as a figure, a marked bar, a state word and the hours of work it covers', () => {
  const ui = props(fixture('body-status'));
  render(<BodyStatus {...ui} />);
  const calories = section('Calories');
  expect(calories.textContent).toContain('8,240 / 20,000 kcal Healthy');
  expect(calories.textContent).toContain('Enough for about 41 hours of ordinary work.');
  const bar = meter('Calorie store');
  expect(bar.getAttribute('aria-valuenow')).toBe('8240'); expect(bar.getAttribute('aria-valuemax')).toBe('20000');
  expect(bar.getAttribute('aria-valuetext')).toBe('8,240 of 20,000 kcal, healthy');
  expect(bar.className).toContain('body-good');
  expect(fill('Calorie store')).toBe('41.2%');
  expect(Array.from(bar.querySelectorAll('.body-mark')).map(mark => (mark as HTMLElement).style.left)).toEqual(['10%', '20%', '40%', '75%']);
  expect(Array.from(bar.querySelectorAll('.body-scale span')).map(mark => mark.textContent)).toEqual(['Low', 'Lean', 'Healthy', 'Well stocked']);
  expect(within(calories).queryAllByRole('button')).toHaveLength(0);
  expect(ui.act).not.toHaveBeenCalled();
});

it('marks the stuffed zone of the stomach and says so only when stuffed', () => {
  render(<BodyStatus {...props(fixture('body-status'))} />);
  expect(section('Stomach').textContent).toContain('62% full');
  expect(section('Stomach').textContent).not.toContain('Stuffed');
  expect(meter('Stomach').getAttribute('aria-valuemax')).toBe('150');
  expect((meter('Stomach').querySelector('.body-zone') as HTMLElement).style.left).toBe('66.67%');
  cleanup();
  render(<BodyStatus {...props(fixture('body-status-hungry'))} />);
  expect(section('Stomach').textContent).toContain('118% full Stuffed');
  expect(meter('Stomach').getAttribute('aria-valuetext')).toBe('118% full, stuffed');
});

it('lists the four nutrients with level, trend and what to eat for the short ones', () => {
  render(<BodyStatus {...props(fixture('body-status-hungry'))} />);
  const rows = within(screen.getByRole('list', { name: 'Nutrient reserves' })).getAllByRole('listitem').map(row => row.textContent);
  expect(rows).toEqual([
    'CarbohydratesAdequate▲ rising',
    'ProteinPlenty▲ rising',
    'FatLowsteadyEat meat, eggs, cheese, coconut or cooking oil.',
    'VitaminsDepleted▼ fallingEat vegetables, fruit, berries, turnips, mushrooms or pine bark tea.',
  ]);
  expect(meter('Vitamins').className).toContain('body-bad'); expect(meter('Fat').className).toContain('body-low'); expect(meter('Protein').className).toContain('body-good');
  expect(meter('Vitamins').getAttribute('aria-valuetext')).toBe('depleted, falling');
  expect(Array.from(meter('Protein').querySelectorAll('.body-mark')).map(mark => (mark as HTMLElement).style.left)).toEqual(['26.67%', '66.67%']);
  expect(section('Nutrients').querySelector('.body-legend')!.textContent).toBe('AdequatePlenty');
});

it('sums the balance up as adequate groups, the stamina bonus and enjoyment', () => {
  render(<BodyStatus {...props(fixture('body-status'))} />);
  const balance = section('Balance');
  expect(balance.textContent).toContain('3 of 4 nutrient groups adequate');
  expect(balance.textContent).toContain('+7% stamina');
  expect(balance.textContent).toContain('Enjoying your food');
  expect(balance.querySelectorAll('.body-pips i')).toHaveLength(4); expect(balance.querySelectorAll('.body-pip-on')).toHaveLength(3);
  cleanup();
  render(<BodyStatus {...props({ groups: [group('fat', 0, 'depleted', 'steady')], adequate_groups: 0, stamina_bonus: 0, enjoying: 0 })} />);
  expect(section('Balance').textContent).toContain('0 of 1 nutrient groups adequate');
  expect(section('Balance').textContent).toContain('0% stamina');
  expect(section('Balance').textContent).not.toContain('Enjoying');
});

it('shows the well fed bonuses beside the stamina stat, and how to earn them when there are none', () => {
  render(<BodyStatus {...props(fixture('body-status'))} />);
  const fed = section('Balance').querySelector('.body-fed')!;
  expect(fed.textContent).toBe('+3% practice3% stamina back on mining and choppingWell fed');
  expect(section('Balance').querySelectorAll('.body-stat')).toHaveLength(3);
  expect(section('Balance').textContent).toContain('Being well fed grows as every nutrient group nears plenty.');
  expect(section('Balance').textContent).not.toContain('Keep every nutrient group');
  cleanup();
  render(<BodyStatus {...props({ ...fixture('body-status'), practice_bonus: 10, work_refund: 8 })} />);
  expect(section('Balance').querySelector('.body-fed')!.textContent).toBe('+10% practice8% stamina back on mining and choppingWell fed');
  for (const none of [{ practice_bonus: 0, work_refund: 0 }, { practice_bonus: undefined, work_refund: undefined }, { practice_bonus: -4, work_refund: 'x' }]) {
    cleanup();
    render(<BodyStatus {...props({ ...fixture('body-status'), ...none })} />);
    const balance = section('Balance');
    expect(balance.querySelector('.body-fed')).toBeNull(); expect(balance.querySelectorAll('.body-stat')).toHaveLength(2);
    expect(balance.textContent).not.toContain('Well fed');
    expect(balance.textContent).toContain('+7% stamina');
    expect(balance.textContent).toContain('Keep every nutrient group above adequate, toward plenty, for faster practice and lighter mining and chopping.');
  }
});

it('shows malnourishment and scurvy only when the body has them', () => {
  render(<BodyStatus {...props(fixture('body-status'))} />);
  expect(screen.queryByRole('region', { name: 'Malnourishment' })).toBeNull();
  expect(screen.queryByRole('region', { name: 'Scurvy' })).toBeNull();
  cleanup();
  render(<BodyStatus {...props(fixture('body-status-hungry'))} />);
  const sick = section('Malnourishment');
  expect(sick.textContent).toContain('68 / 100 Severely malnourished');
  expect(meter('Malnourishment').className).toContain('body-bad');
  expect(Array.from(meter('Malnourishment').querySelectorAll('.body-scale span')).map(mark => mark.textContent)).toEqual(['Malnourished', 'Severe']);
  expect(within(sick).getByText('You have scurvy. Fruit or vegetables will cure it; pine bark tea helps.').tagName).toBe('ASIDE');
  cleanup();
  render(<BodyStatus {...props({ malnourishment: 12, malnourish_word: null })} />);
  expect(section('Malnourishment').textContent).toContain('12 / 100 Not yet malnourished');
  cleanup();
  render(<BodyStatus {...props({ malnourishment: 0, scurvy: 'You have scurvy.' })} />);
  expect(section('Scurvy').textContent).toBe('ScurvyYou have scurvy.');
  expect(screen.queryByRole('meter', { name: 'Malnourishment' })).toBeNull();
});

it('colours the bladder and bowels by stage, names the stage and notes busy kidneys', () => {
  render(<BodyStatus {...props(fixture('body-status-hungry'))} />);
  const rows = within(screen.getByRole('list', { name: 'Bladder and bowels' })).getAllByRole('listitem').map(row => row.textContent);
  expect(rows).toEqual(['BladderUrgentPee', 'BowelsReally need to goPoop']);
  expect(meter('Bladder').className).toContain('body-bad'); expect(meter('Bowels').className).toContain('body-low');
  expect(meter('Bladder').getAttribute('aria-valuemax')).toBe('550'); expect(meter('Bladder').getAttribute('aria-valuetext')).toBe('Urgent');
  expect((meter('Bowels').querySelector('.body-mark') as HTMLElement).style.left).toBe('81.82%');
  expect(section('Bladder and bowels').textContent).toContain('Your kidneys are clearing excess protein or salt');
  cleanup();
  render(<BodyStatus {...props(fixture('body-status'))} />);
  expect(within(screen.getByRole('list', { name: 'Bladder and bowels' })).getAllByRole('listitem').map(row => row.textContent)).toEqual(['BladderNeed to goPee', 'BowelsNo urgePoop']);
  expect(meter('Bladder').className).toContain('body-fair'); expect(meter('Bowels').className).toContain('body-plain');
  expect(section('Bladder and bowels').textContent).not.toContain('kidneys');
});

it('lists recent meals newest first with energy, nutrients and how long ago', () => {
  render(<BodyStatus {...props(fixture('body-status-hungry'))} />);
  const rows = within(screen.getByRole('table', { name: 'Recent meals' })).getAllByRole('row').map(row => Array.from(row.children).map(cell => cell.textContent));
  expect(rows).toEqual([['Food', 'Energy', 'Nutrients', 'Eaten'], ['Salt pork', '980 kcal', 'Mostly protein, some fat', 'Just now'], ['Ship biscuit', '260 kcal', 'Mostly carbohydrate', '3 hours ago']]);
  cleanup();
  render(<BodyStatus {...props({ meals: [{ name: 'stew', kcal: 300, nutrients: 'Nutrients: mostly fat.', minutes_ago: 59 }, { name: 'tea', kcal: 5, nutrients: '', minutes_ago: 60 }] })} />);
  expect(screen.getByText('59 min ago')).toBeTruthy(); expect(screen.getByText('1 hour ago')).toBeTruthy();
  cleanup();
  render(<BodyStatus {...props({ meals: [] })} />);
  expect(screen.getByText('Nothing eaten recently.')).toBeTruthy();
});

it('copes with an empty or odd snapshot and keeps every bar inside its track', () => {
  render(<BodyStatus {...props({})} />);
  expect(section('Calories').textContent).toContain('0 / 20,000 kcal');
  expect(section('Calories').textContent).toContain('Nothing left to work on.');
  expect(screen.queryByRole('region', { name: 'Nutrients' })).toBeNull();
  expect(screen.queryByRole('region', { name: 'Bladder and bowels' })).toBeNull();
  cleanup();
  render(<BodyStatus {...props({ calories: 99999, calories_max: 20000, calories_word: 'odd', stomach_percent: -5, groups: [group('fibre', 900, 'odd', 'odd')],
    bladder: { value: 9999, stage: 9, urgent: 400, certain: 550 }, bowels: { value: 'x', stage: -2 } })} />);
  expect(fill('Calorie store')).toBe('100%'); expect(fill('Stomach')).toBe('0%'); expect(fill('Fibre')).toBe('100%'); expect(fill('Bladder')).toBe('100%'); expect(fill('Bowels')).toBe('0%');
  expect(meter('Calorie store').className).toContain('body-plain');
  expect(within(screen.getByRole('list', { name: 'Bladder and bowels' })).getAllByRole('listitem').map(row => row.textContent)).toEqual(['BladderUrgentPee', 'BowelsNo urgePoop']);
});

it('renders entity-encoded food names as inert text', () => {
  const view = render(<BodyStatus {...props({ meals: [{ name: '&lt;img src=x onerror=alert(1)&gt;', kcal: 1, nutrients: 'Nutrients: &lt;b&gt;fat&lt;/b&gt;.', minutes_ago: 2 }], scurvy: '&lt;script&gt;alert(1)&lt;/script&gt;' })} />);
  expect(view.container.textContent).toContain('<img src=x onerror=alert(1)>');
  expect(view.container.textContent).toContain('<script>alert(1)</script>');
  expect(view.container.querySelector('img,script,b')).toBeNull();
});

it('sends each toilet action from its corresponding indicator', () => {
  const ui = props(fixture('body-status'));
  render(<BodyStatus {...ui} />);
  for (const [indicator, label] of [['Bladder', 'Pee'], ['Bowels', 'Poop']]) {
    const row = meter(indicator).closest('li')!;
    fireEvent.click(within(row).getByRole('button', { name: label }));
    expect(ui.act).toHaveBeenLastCalledWith(label.toLowerCase());
  }
  expect(ui.act).toHaveBeenCalledTimes(2);
});

it('keeps readings visible and explains disabled actions', () => {
  const ui = { ...props(fixture('body-status')), interactive: false };
  render(<BodyStatus {...ui} />);
  for (const label of ['Pee', 'Poop']) {
    const button = screen.getByRole('button', { name: label }) as HTMLButtonElement;
    expect(button.disabled).toBe(true);
    fireEvent.click(button);
  }
  expect(meter('Bladder')).toBeTruthy();
  expect(meter('Bowels')).toBeTruthy();
  expect(section('Bladder and bowels').textContent).toContain('conscious and able to act');
  expect(ui.act).not.toHaveBeenCalled();
});
