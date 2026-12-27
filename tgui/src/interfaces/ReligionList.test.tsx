import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, screen, within } from '@testing-library/react';
import { render } from '../testing';

vi.mock('tgui-core/components', () => ({
  Section: ({ children, title }: any) => <section><h2>{title}</h2>{children}</section>,
  NoticeBox: ({ children }: any) => <aside>{children}</aside>,
}));
import { ReligionList } from './ReligionList';
import type { ScreenProps } from '../types';

afterEach(cleanup);
const ui = (religions?: any): ScreenProps => ({
  template: 'religion_list.tmpl', data: { religions }, interactive: true, act: vi.fn(),
});
describe('Religion List snapshot', () => {
  it('retains the order sent and shows tradition and members, including 0, without exposing actions', () => {
    const props = ui([{ name: 'First', tradition: 'Priests', members: 7, grade: 2 }, { name: 'Second', tradition: 'Shamans', members: 2, grade: -1 },
      { name: 'Third', tradition: 'Monks', members: 0 }]);
    render(<ReligionList {...props} />);
    const rows = within(screen.getByRole('table', { name: 'Religion list' })).getAllByRole('row');
    expect(rows).toHaveLength(4);
    expect(within(rows[0]).getAllByRole('columnheader').map(header => header.textContent)).toEqual(['Religion', 'Tradition', 'Sanctuary', 'Members']);
    ['First', 'Second', 'Third'].forEach((name, i) => expect(within(rows[i + 1]).getByRole('rowheader').textContent).toBe(name));
    [['Priests', 'Church', '7'], ['Shamans', '-', '2'], ['Monks', '-', '0']].forEach((cells, i) =>
      expect(within(rows[i + 1]).getAllByRole('cell').map(item => item.textContent)).toEqual(cells));
    expect(screen.queryByRole('button')).toBeNull();
    expect(screen.queryByRole('link')).toBeNull();
    expect(props.act).not.toHaveBeenCalled();
  });
  it('replaces old names, traditions and member counts with the newly opened snapshot', () => {
    const props = ui([{ name: 'Old name', tradition: 'Cultists', members: 5 }]);
    const view = render(<ReligionList {...props} />);
    view.rerender(<ReligionList {...ui([{ name: 'Current name', tradition: 'Clerics', members: 9 }])} />);
    expect(screen.getByText('Current name')).toBeTruthy();
    expect(screen.getByText('Clerics')).toBeTruthy();
    expect(screen.getByText('9')).toBeTruthy();
    expect(screen.queryByText('Old name')).toBeNull();
    expect(screen.queryByText('Cultists')).toBeNull();
    expect(screen.queryByText('5')).toBeNull();
  });
  it.each([undefined, null, [], {}])('shows a useful empty state (%s)', religions => {
    render(<ReligionList {...ui(religions)} />);
    expect(screen.getByText('No religions have been founded.')).toBeTruthy();
    expect(screen.queryByRole('table')).toBeNull();
  });
  it('decodes server-escaped names only as text and keeps malformed member text inert', () => {
    const view = render(<ReligionList {...ui([{ name: '&lt;img src=x onerror=alert(1)&gt;', tradition: 'Priests', members: '<script>1</script>' }])} />);
    expect(screen.getByText('<img src=x onerror=alert(1)>')).toBeTruthy();
    expect(screen.getByText('<script>1</script>')).toBeTruthy();
    expect(view.container.querySelector('img,script')).toBeNull();
  });
});
