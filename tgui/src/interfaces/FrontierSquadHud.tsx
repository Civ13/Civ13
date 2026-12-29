import { Button, NoticeBox, ProgressBar, Section } from 'tgui-core/components';
import type { ScreenProps } from '../types';
import { Action, list, str } from './common';
import { Card, Pill, Row, Rows } from './kit';

export function FrontierSquadHud(ui: ScreenProps) {
  const { data, act, interactive } = ui;
  const members = list(data.members);
  const currentOrder = str(data.current_order) || 'form_up';
  const titanMeter = Number(data.titan_meter ?? 0);
  const mission = (data.mission && typeof data.mission === 'object') ? data.mission as Record<string, any> : null;
  const secondary = mission ? list(mission.secondary) : [];

  return <>
    <Section title="Squad Tactical Orders" buttons={<Action ui={ui} action="refresh">Refresh</Action>}>
      <div className="kit-card-actions">
        <Button selected={currentOrder === 'form_up'} disabled={!interactive} onClick={() => act('order_form_up', { value: 1 })}>Form Up</Button>
        <Button selected={currentOrder === 'search_destroy'} disabled={!interactive} onClick={() => act('order_search_destroy', { value: 1 })}>Search &amp; Destroy</Button>
        <Button selected={currentOrder === 'hold_overwatch'} disabled={!interactive} onClick={() => act('order_hold_overwatch', { value: 1 })}>Hold / Overwatch</Button>
        <Button selected={currentOrder === 'revive'} disabled={!interactive} onClick={() => act('order_revive', { value: 1 })}>Revive</Button>
      </div>
      <div className="kit-card-actions">
        <Action ui={ui} action="toggle_overwatch">Toggle Leader Overwatch</Action>
        <Button disabled={!interactive || titanMeter < 100} onClick={() => act('call_titanfall', { value: 1 })}>
          Call Titanfall ({titanMeter}%)
        </Button>
      </div>
    </Section>

    <Section title="Fireteam Status">
      {members.length === 0
        ? <NoticeBox>No squad members deployed.</NoticeBox>
        : members.map((m, i) => {
          const hp = Number(m.hp ?? 0);
          const maxHp = Math.max(1, Number(m.max_hp ?? 100));
          const downed = !!m.downed;
          const overwatch = !!m.overwatch;
          const suppressed = !!m.suppressed;
          return <Card key={i}>
            <div className="kit-card-head">
              <div>
                <strong>{str(m.callsign)}</strong> <Pill tone="info">{str(m.role)}</Pill> <Pill tone="info">{str(m.rank)}</Pill>
                {downed && <Pill tone="warn">DOWNED</Pill>}
                {overwatch && <Pill tone="good">OVERWATCH</Pill>}
                {suppressed && <Pill tone="warn">SUPPRESSED</Pill>}
                <div className="kit-hint">Cover: {str(m.cover)} | Order: {str(m.order)}</div>
              </div>
              <div>{hp} / {maxHp} HP</div>
            </div>
            <ProgressBar value={hp} minValue={0} maxValue={maxHp} />
          </Card>;
        })}
    </Section>

    {mission && <Section title={`Mission: ${str(mission.title)}`}>
      <p className="kit-hint">{str(mission.description)}</p>
      <Rows>
        <Row label="Primary goal">
          <Pill tone={mission.primary_complete ? 'good' : 'info'}>
            {str(mission.primary_done)} / {str(mission.primary_target)}{mission.evac_unlocked ? ' - EVAC READY' : ''}
          </Pill>
        </Row>
        {secondary.map((s, idx) => (
          <Row key={idx} label={str(s.label)}>
            <Pill tone={s.done ? 'good' : 'warn'}>{s.done ? 'Done' : 'Open'}</Pill>
          </Row>
        ))}
      </Rows>
    </Section>}
  </>;
}
