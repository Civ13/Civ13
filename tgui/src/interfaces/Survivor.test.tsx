import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen } from '@testing-library/react';
import { render } from '../testing';
import { screens } from '../fixtures.mts';
import { SurvivorChoice, SurvivorSheet } from './Survivor';
afterEach(cleanup);
const props = (name: string, change: Record<string, unknown> = {}, interactive = true) => {
  const fixture = screens.find(one => one.name === name)!;
  return { template: fixture.template, interactive, act: vi.fn(), data: { ...fixture.data, ...change } };
};
const line = (name: string) => screen.getByRole('button', { name: new RegExp(`^(✓)?${name}`) });
describe('choosing a survivor', () => {
  it('shows occupations, good traits and bad traits together', () => {
    render(<SurvivorChoice {...props('survivor-choice')} />);
    for (const name of ['Occupation', 'Good traits', 'Bad traits']) expect(screen.getByRole('region', { name })).toBeTruthy();
    expect(line('Carpenter').getAttribute('aria-pressed')).toBe('true');
    expect(line('Brave').textContent).toContain('−4');
    expect(line('Smoker').textContent).toContain('+3');
  });
  it('sends a choice, and leaves a trait out from the list or from the top', () => {
    const ui = props('survivor-choice'); render(<SurvivorChoice {...ui} />);
    fireEvent.click(line('Cook'));
    expect(ui.act).toHaveBeenLastCalledWith('work', { value: 'Cook' });
    fireEvent.click(line('Smoker'));
    expect(ui.act).toHaveBeenLastCalledWith('trait', { value: 'Smoker' });
    fireEvent.click(screen.getByRole('button', { name: 'Leave out Light on their feet' }));
    expect(ui.act).toHaveBeenLastCalledWith('trait', { value: 'Light on their feet' });
  });
  it('says why a trait cannot be taken and does not send it', () => {
    const ui = props('survivor-choice'); render(<SurvivorChoice {...ui} />);
    expect(screen.getByText(/You are 6 points short/)).toBeTruthy();
    fireEvent.focus(line('Clumsy'));
    expect(screen.getByText(/It does not go with light on their feet/)).toBeTruthy();
    fireEvent.click(line('Clumsy'));
    expect(ui.act).not.toHaveBeenCalled();
  });
  it('begins only when the points add up', () => {
    const short = props('survivor-choice'); render(<SurvivorChoice {...short} />);
    fireEvent.click(screen.getByText('Begin'));
    expect(short.act).not.toHaveBeenCalled();
    cleanup();
    const ready = props('survivor-choice', { points: 1, problem: null }); render(<SurvivorChoice {...ready} />);
    expect(screen.getByText('1 point left')).toBeTruthy();
    fireEvent.click(screen.getByText('Begin'));
    expect(ready.act).toHaveBeenLastCalledWith('begin', { value: 1 });
  });
  it('opens the world rules in place of the lists', () => {
    render(<SurvivorChoice {...props('survivor-choice')} />);
    fireEvent.click(screen.getByText('World rules'));
    expect(screen.getByText('Speed of the dead')).toBeTruthy();
    expect(screen.queryByRole('region', { name: 'Occupation' })).toBeNull();
    fireEvent.click(screen.getByText('Back'));
    expect(screen.getByRole('region', { name: 'Occupation' })).toBeTruthy();
  });
  it('sends nothing while read-only', () => {
    const ui = props('survivor-choice', {}, false); render(<SurvivorChoice {...ui} />);
    fireEvent.click(line('Cook'));
    expect(ui.act).not.toHaveBeenCalled();
  });
});
describe('the survivor sheet', () => {
  it('shows condition, skills and clothes', () => {
    render(<SurvivorSheet {...props('survivor-sheet')} />);
    expect(screen.getByText('Bleeding!')).toBeTruthy();
    expect(screen.getByText('118%')).toBeTruthy();
    expect(screen.getByRole('region', { name: 'Trades' }).textContent).toContain('Carpentry learns fast5');
    expect(screen.getByText('Hole in jeans')).toBeTruthy();
  });
  it('says so when nothing is wrong', () => {
    render(<SurvivorSheet {...props('survivor-sheet', { conditions: [], load: 40 })} />);
    expect(screen.getByText('You are doing well.')).toBeTruthy();
  });
});
