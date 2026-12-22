// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, within } from '@testing-library/react';
afterEach(cleanup);
import type { CharacterSetupData } from '../data';
import type { ScreenProps } from '../types';
import { screens } from '../fixtures.mts';
import { CharacterSetup } from './CharacterSetup';

const sample = screens.find(fixture => fixture.name === 'character-setup')!.data as CharacterSetupData;
const open = (data: CharacterSetupData, interactive = true) => {
  const ui: ScreenProps<CharacterSetupData> = { template: 'character_setup.tmpl', interactive, act: vi.fn(), data };
  render(<CharacterSetup {...ui} />);
  return ui;
};

describe('character setup', () => {
  it('sends appearance choices as single typed actions', () => {
    const ui = open(sample);
    fireEvent.click(screen.getByText('Male'));
    expect(ui.act).toHaveBeenLastCalledWith('gender', { value: 'male' });
    fireEvent.click(within(screen.getByRole('group', { name: 'Hair colour' })).getByRole('button', { name: 'Red' }));
    expect(ui.act).toHaveBeenLastCalledWith('hair_color', { value: 'Red' });
    fireEvent.click(screen.getByText('Topknot'));
    expect(ui.act).toHaveBeenLastCalledWith('hair_style', { value: 'Topknot' });
    const age = screen.getByLabelText('Age');
    fireEvent.change(age, { target: { value: '41' } });
    fireEvent.blur(age);
    expect(ui.act).toHaveBeenLastCalledWith('age', { value: 41 });
    const name = screen.getByLabelText('Name');
    fireEvent.change(name, { target: { value: 'Ada Reed' } });
    fireEvent.keyDown(name, { key: 'Enter' });
    expect(ui.act).toHaveBeenLastCalledWith('name', { value: 'Ada Reed' });
  });

  it('does not send an unchanged or empty box', () => {
    const ui = open(sample);
    const name = screen.getByLabelText('Name');
    fireEvent.change(name, { target: { value: '  ' } });
    fireEvent.blur(name);
    fireEvent.change(name, { target: { value: 'Maren Holt' } });
    fireEvent.blur(name);
    expect(ui.act).not.toHaveBeenCalled();
  });

  it('shows the point balance and offers take, swap and remove', () => {
    const ui = open({ ...sample, tab: 'traits' });
    expect(screen.getByRole('status').textContent).toContain('Points over2');
    expect(screen.getByRole('status').textContent).toContain('Take 2 more points of drawbacks');
    fireEvent.click(screen.getByRole('button', { name: 'Remove Agile' }));
    expect(ui.act).toHaveBeenLastCalledWith('trait_remove', { value: 'Agile' });
    // Another playstyle replaces the chosen one; a paired trait swaps and says what goes.
    fireEvent.click(screen.getAllByText('Choose instead')[0]);
    expect(ui.act).toHaveBeenLastCalledWith('trait_swap', { value: 'Tinkerer' });
    expect(screen.getByText('Replaces Agile')).toBeTruthy();
    fireEvent.click(screen.getAllByText('Swap in')[0]);
    expect(ui.act).toHaveBeenLastCalledWith('trait_swap', { value: 'Slowness' });
    fireEvent.click(screen.getAllByText('Take')[0]);
    expect(ui.act).toHaveBeenLastCalledWith('trait_add', { value: 'Naturalist' });
    // A trait that cannot change yet says why and offers nothing.
    expect(screen.getByText('You can choose again in 5 days.')).toBeTruthy();
    expect(screen.getByText('A new field can be chosen 7 days after the last change.')).toBeTruthy();
  });

  it('narrows the picker by text, kind and category', () => {
    open({ ...sample, tab: 'traits' });
    fireEvent.change(screen.getByLabelText('Find a trait'), { target: { value: 'bleed' } });
    expect(screen.getByText('Hemophilia')).toBeTruthy();
    expect(screen.queryByText('Tinkerer')).toBeNull();
    fireEvent.change(screen.getByLabelText('Find a trait'), { target: { value: '' } });
    fireEvent.click(within(screen.getByRole('group', { name: 'Kind of trait' })).getByText('Drawbacks'));
    expect(screen.queryByText('Tall')).toBeNull();
    expect(screen.getByText('Short')).toBeTruthy();
    fireEvent.click(within(screen.getByRole('group', { name: 'Kind of trait' })).getByText('All'));
    fireEvent.click(screen.getByRole('button', { name: /^Senses and speech/ }));
    expect(screen.queryByText('Tall')).toBeNull();
    expect(screen.getByText('Stutter')).toBeTruthy();
  });

  it('keeps a living character to settings', () => {
    const ui = open({ ...sample, locked: 1, tab: 'traits' });
    expect(screen.getByText('You can change your character and traits once this one has died.')).toBeTruthy();
    for (const button of screen.getAllByText('Take')) expect(button.closest('.Button')!.className).toContain('Button--disabled');
    fireEvent.click(screen.getByRole('tab', { name: 'Settings' }));
    fireEvent.click(screen.getByText('Hide'));
    expect(ui.act).toHaveBeenLastCalledWith('toggle_off', { value: 'CHAT_OOC' });
  });

  it('copes with an empty snapshot', () => {
    open({});
    fireEvent.click(screen.getByRole('tab', { name: /Traits/ }));
    expect(screen.getByText('No trait matches.')).toBeTruthy();
  });
  it('lets a verified player choose a sign or leave it to the stars', () => {
    const ui = open({ ...sample, tab: 'chart' });
    fireEvent.click(within(screen.getByRole('group', { name: 'Signs' })).getAllByText('Choose')[1]);
    expect(ui.act).toHaveBeenLastCalledWith('birth_chart', { value: 'owl' });
    fireEvent.click(screen.getByText('Leave it to the stars'));
    expect(ui.act).toHaveBeenLastCalledWith('birth_chart', { value: 'random' });
    expect(screen.queryByText('Verify Discord')).toBeNull();
  });

  it('offers verification instead of a choice to an unverified player', () => {
    const ui = open({ ...sample, tab: 'chart', chart: { ...sample.chart, verified: 0 } });
    for (const button of within(screen.getByRole('group', { name: 'Signs' })).getAllByText('Choose')) fireEvent.click(button);
    expect(ui.act).not.toHaveBeenCalled();
    fireEvent.click(screen.getByText('Verify Discord'));
    expect(ui.act).toHaveBeenLastCalledWith('verify_discord', { value: 1 });
  });

  it('shows a living character its own sign', () => {
    open({ ...sample, tab: 'chart', locked: 1, chart: { ...sample.chart, current: 'owl' } }, false);
    expect(screen.getByText(/born under The Owl/)).toBeTruthy();
    expect(screen.queryByText('Leave it to the stars')).toBeNull();
  });
  it('lets a new character choose a martial school or none', () => {
    const ui = open({ ...sample, tab: 'martial' });
    const schools = within(screen.getByRole('group', { name: 'Schools' }));
    for (const name of ['Wrestling', 'Boxing', 'Wing Chun']) expect(schools.getByText(name)).toBeTruthy();
    expect(schools.getAllByText('Chosen').length).toBe(2); // the pill and the button of the saved pick
    fireEvent.click(schools.getAllByText('Choose')[0]);
    expect(ui.act).toHaveBeenLastCalledWith('martial_school', { value: 'boxing' });
    fireEvent.click(screen.getByText('No school'));
    expect(ui.act).toHaveBeenLastCalledWith('martial_school', { value: 'none' });
    expect(screen.queryByText('You can change your character and traits once this one has died.')).toBeNull();
  });

  it('shows when a closed school opens and still lets it be chosen', () => {
    const ui = open({ ...sample, tab: 'martial' });
    const card = screen.getByText('Wing Chun').closest('.setup-trait') as HTMLElement;
    expect(card.className).toContain('setup-martial-closed');
    expect(within(card).getByText('Opens in the Early Modern Age')).toBeTruthy();
    expect(screen.getByText('Boxing').closest('.setup-trait')!.className).not.toContain('setup-martial-closed');
    fireEvent.click(within(card).getByText('Choose'));
    expect(ui.act).toHaveBeenLastCalledWith('martial_school', { value: 'wing_chun' });
    cleanup();
    open({ ...sample, tab: 'martial', martial: { ...sample.martial, choice: 'wing_chun' } });
    expect(screen.getByText(/Wing Chun opens in the Early Modern Age\. Born in this land now/)).toBeTruthy();
  });

  it('shows a living character its own school without choices', () => {
    const text = 'You are a Novice of Boxing (3 of 40 points toward the next rank).';
    const ui = open({ ...sample, tab: 'martial', locked: 1, martial: { ...sample.martial, current: 'boxing', current_text: text } }, false);
    expect(screen.getByText(new RegExp('You are a Novice of Boxing'))).toBeTruthy();
    expect(within(screen.getByText('Boxing').closest('.setup-trait') as HTMLElement).getByText('Yours')).toBeTruthy();
    expect(screen.queryByText('Choose')).toBeNull();
    expect(screen.queryByText('Chosen')).toBeNull();
    expect(screen.queryByText('No school')).toBeNull();
    expect(screen.queryByText('You can change your character and traits once this one has died.')).toBeNull();
    expect(ui.act).not.toHaveBeenCalled();
    cleanup();
    open({ ...sample, tab: 'martial', locked: 1 }, false);
    expect(screen.getByText(/This character follows no school\./)).toBeTruthy();
  });
  it('numbers the wished posts and stays open to a living character', () => {
    const ui = open({ ...sample, tab: 'crew', locked: 1 });
    const service = within(screen.getByRole('group', { name: 'Service posts' }));
    fireEvent.click(service.getByText('1. Cook'));
    expect(ui.act).toHaveBeenLastCalledWith('crew_post', { value: 'service:Cook' });
    expect(service.getByText('2. Bartender')).toBeTruthy();
    fireEvent.click(service.getByText('Janitor'));
    expect(ui.act).toHaveBeenLastCalledWith('crew_post', { value: 'service:Janitor' });
    expect(screen.queryByText('You can change your character and traits once this one has died.')).toBeNull();
  });
  it('has no crew posts tab outside a crew round', () => {
    open({ ...sample, tab: 'crew', crew: undefined });
    expect(screen.queryByRole('tab', { name: 'Crew posts' })).toBeNull();
    expect(screen.getByRole('tab', { name: 'Character' }).getAttribute('aria-selected')).toBe('true');
  });
  it('shows a sign glyph only from a plain resource name', () => {
    const signs = [{ id: 'ox', name: 'The Ox', image: 'birth_sign_ox.png' }, { id: 'owl', name: 'The Owl', image: 'http://example.com/x.png' }];
    const { container } = render(<CharacterSetup template="character_setup.tmpl" interactive act={vi.fn()} data={{ ...sample, tab: 'chart', chart: { ...sample.chart, signs } }} />);
    const images = container.querySelectorAll('img.setup-chart-glyph');
    expect(images.length).toBe(1);
    expect(images[0].getAttribute('src')).toBe('birth_sign_ox.png');
  });
  it('shows the inline preview picture and refuses any other address', () => {
    const png = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGD4DwABBAEAwS2OUAAAAABJRU5ErkJggg==';
    const character = (front: string) => ({ ...sample, character: { ...sample.character, previews: [{ label: 'Body', front }, { label: 'Clothed', front }] } });
    open(character(png));
    expect(screen.getByAltText('Your character from the front').getAttribute('src')).toBe(png);
    for (const bad of ['setup_abc_1_front.png', 'https://example.com/x.png', 'data:text/html;base64,PHNjcmlwdD4=', `${png}" onerror="x`]) {
      cleanup();
      open(character(bad));
      expect(screen.queryByAltText('Your character from the front')).toBeNull();
    }
  });
});
