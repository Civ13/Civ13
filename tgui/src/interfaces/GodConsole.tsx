import React from 'react';
import { Button, NoticeBox, Section, Tabs } from 'tgui-core/components';
import type { GodConsoleData } from '../data';
import type { ScreenProps } from '../types';

const DEFAULT_TABS = [
  { id: 'today', label: 'Today' },
  { id: 'prayers', label: 'Prayers' },
  { id: 'followers', label: 'Followers' },
  { id: 'acts', label: 'Acts' },
  { id: 'signs', label: 'Signs' },
  { id: 'faiths', label: 'Faiths' },
  { id: 'gods', label: 'Pantheon' },
];

export function GodConsole({ data, act, interactive }: ScreenProps<GodConsoleData>) {
  const tabs = Array.isArray(data.tabs) && data.tabs.length ? data.tabs : DEFAULT_TABS;
  const activeTab = data.tab || tabs[0]?.id || 'today';
  const rows = Array.isArray(data.rows) ? data.rows : [];
  const actions = Array.isArray(data.actions) ? data.actions : [];
  const notes = Array.isArray(data.notes) ? data.notes : [];
  return (
    <Section title={data.god_name || 'Divine Console'}>
      <NoticeBox>
        {data.mode ? `Mode: ${data.mode}` : 'Mode: hybrid'}
        {typeof data.reserve === 'number' ? ` | Reserve: ${data.reserve}${typeof data.reserve_cap === 'number' ? ` / ${data.reserve_cap}` : ''}` : ''}
        {typeof data.might === 'number' ? ` | Might: ${data.might}x` : ''}
      </NoticeBox>
      <Tabs>
        {tabs.map(t => (
          <Tabs.Tab
            key={t.id || t.label}
            selected={activeTab === t.id}
            onClick={() => interactive && t.id && act('tab', { id: t.id })}>
            {t.label || t.id}
          </Tabs.Tab>
        ))}
      </Tabs>
      {notes.map((n, i) => <p key={i}>{n}</p>)}
      {rows.length > 0 && (
        <ul aria-label="Console entries">
          {rows.map((r, i) => (
            <li key={i}>
              <strong>{r.label}</strong>
              {r.value !== undefined ? `: ${r.value}` : ''}
              {r.detail ? ` - ${r.detail}` : ''}
              {r.action && interactive && (
                <Button onClick={() => act(r.action!, { id: r.id ?? '' })}>{r.action}</Button>
              )}
            </li>
          ))}
        </ul>
      )}
      {actions.length > 0 && (
        <div>
          {actions.map((a, i) => (
            <Button
              key={i}
              disabled={!interactive}
              onClick={() => a.action && act(a.action, { id: a.id ?? '' })}>
              {a.label || a.action}
            </Button>
          ))}
        </div>
      )}
    </Section>
  );
}
