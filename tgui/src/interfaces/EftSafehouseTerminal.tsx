import { useState } from 'react';
import { Button, NoticeBox, Section, Tabs } from 'tgui-core/components';
import type { ScreenProps } from '../types';
import { Action, list, str } from './common';
import { Card, Pill, Row, Rows } from './kit';

type TabId = 'deploy' | 'stash' | 'market' | 'insurance' | 'range';

export function EftSafehouseTerminal(ui: ScreenProps) {
  const { data, act, interactive } = ui;
  const [tab, setTab] = useState<TabId>('deploy');

  const houseLevel = Number(data.house_level ?? 1);
  const stashCount = Number(data.stash_count ?? 0);
  const stashCap = Number(data.stash_capacity ?? 16);
  const carriedCount = Number(data.carried_count ?? 0);
  const scavMinutes = Number(data.scav_minutes_left ?? 0);
  const scavStanding = Number(data.scav_standing ?? 0);
  const hasCar = !!data.has_car;
  const rooms = list(data.rooms);
  const jobs = list(data.jobs);
  const balances = list(data.balances);
  const insuranceEntries = list(data.insurance_entries);
  const rangeTargets = list(data.range_targets);

  return <>
    <Section
      title={`Safehouse Terminal - Level ${houseLevel}`}
      buttons={<>
        <Action ui={ui} action="save_stash">Save stash</Action>
        <Action ui={ui} action="classic_menu">Classic menu</Action>
      </>}
    >
      <Rows>
        <Row label="Active district">{str(data.map_title) || 'Extraction District'}</Row>
        <Row label="Stash">{stashCount} / {stashCap} roots ({carriedCount} carried)</Row>
        <Row label="Scav standing"><Pill tone={scavStanding >= 50 ? 'good' : scavStanding <= -20 ? 'warn' : 'info'}>{scavStanding}</Pill></Row>
      </Rows>
      {data.round_briefing && <p className="kit-hint">{str(data.round_briefing)}</p>}
      {data.conditions && <p className="kit-hint">{str(data.conditions)}</p>}
    </Section>

    <Tabs>
      <Tabs.Tab selected={tab === 'deploy'} onClick={() => setTab('deploy')}>Deploy</Tabs.Tab>
      <Tabs.Tab selected={tab === 'stash'} onClick={() => setTab('stash')}>Stash &amp; Rooms</Tabs.Tab>
      <Tabs.Tab selected={tab === 'market'} onClick={() => setTab('market')}>Black Market &amp; Traders</Tabs.Tab>
      <Tabs.Tab selected={tab === 'insurance'} onClick={() => setTab('insurance')}>Insurance ({insuranceEntries.length})</Tabs.Tab>
      <Tabs.Tab selected={tab === 'range'} onClick={() => setTab('range')}>Shooting Range</Tabs.Tab>
    </Tabs>

    {tab === 'deploy' && <Section title="Raid Deployment">
      <Card>
        <div className="kit-card-head">
          <div>
            <strong>PMC Raid</strong>
            <div className="kit-hint">Deploy with your carried loadout. Uninsured gear lost in a failed raid is forfeited.</div>
          </div>
          <div className="kit-card-actions">
            <Action ui={ui} action="deploy_pmc">Deploy PMC</Action>
            <Action ui={ui} action="deploy_insured">Insure &amp; Deploy</Action>
          </div>
        </div>
      </Card>
      <Card>
        <div className="kit-card-head">
          <div>
            <strong>Free Scav Run</strong>
            <div className="kit-hint">
              {scavMinutes > 0
                ? `Next free Scav run ready in ${scavMinutes} minute${scavMinutes === 1 ? '' : 's'}.`
                : 'Deploy empty-handed with a randomized Scav kit. Keep everything you extract.'}
            </div>
          </div>
          <div className="kit-card-actions">
            <Button disabled={!interactive || scavMinutes > 0 || carriedCount > 0} onClick={() => act('deploy_scav_run')}>
              {scavMinutes > 0 ? `Ready in ${scavMinutes}m` : 'Start Scav Run'}
            </Button>
          </div>
        </div>
      </Card>
      <Card>
        <div className="kit-card-head">
          <div>
            <strong>Group, Vehicle &amp; Hub</strong>
            <div className="kit-hint">Form a 2-4 raider squad, deploy your saved garage car, or visit the shared concourse.</div>
          </div>
          <div className="kit-card-actions">
            <Action ui={ui} action="raid_group">Raid Group</Action>
            {hasCar && <Action ui={ui} action="deploy_car">Deploy Car</Action>}
            <Action ui={ui} action="visit_hub">Visit Hub</Action>
            <Action ui={ui} action="raid_record">Raid Record</Action>
          </div>
        </div>
      </Card>
    </Section>}

    {tab === 'stash' && <Section
      title="Stash & Hideout Rooms"
      buttons={<>
        <Action ui={ui} action="inspect_stash">Inspect Stash</Action>
        <Action ui={ui} action="upgrade_house">Upgrade House</Action>
        <Action ui={ui} action="buy_car">Buy Car</Action>
        <Action ui={ui} action="manage_rooms">Start Crafting</Action>
      </>}
    >
      {rooms.map((room, i) => <Card key={i}>
        <div className="kit-card-head">
          <div>
            <strong>{str(room.name)}</strong> <Pill tone="info">Level {str(room.level)} / {str(room.max_level)}</Pill>
            <div className="kit-hint">{str(room.about)}</div>
            {room.next_cost && <div className="kit-hint">Next level: {str(room.next_cost)}</div>}
          </div>
          <div className="kit-card-actions">
            {room.next_cost && <Button disabled={!interactive} onClick={() => act('room_upgrade', { room: str(room.id) })}>Upgrade</Button>}
          </div>
        </div>
      </Card>)}
      {jobs.length > 0 && <Section title="Active Room Jobs" buttons={<Action ui={ui} action="room_collect">Collect Ready</Action>}>
        <Rows>
          {jobs.map((job, i) => <Row key={i} label={str(job.label)}>
            <Pill tone={job.ready ? 'good' : 'info'}>{job.ready ? 'Ready' : `${str(job.minutes_left)} min left`}</Pill>
          </Row>)}
        </Rows>
      </Section>}
    </Section>}

    {tab === 'market' && <Section title="Black Market & Traders">
      <Rows>
        {balances.map((b, i) => <Row key={i} label={str(b.code)}>{str(b.amount)}</Row>)}
      </Rows>
      <div className="kit-card-actions" style={{ marginTop: '8px' }}>
        <Action ui={ui} action="supplies">Supplies</Action>
        <Action ui={ui} action="traders">Specialist Traders</Action>
        <Action ui={ui} action="money_desk">Currency Exchange</Action>
      </div>
    </Section>}

    {tab === 'insurance' && <Section
      title="Insurance Returns"
      buttons={<Action ui={ui} action="manage_insurance">Full Mailbox</Action>}
    >
      <p className="kit-hint">Expiration policy: {str(data.insurance_expiration) || '6 rounds after arrival'}.</p>
      {insuranceEntries.length === 0
        ? <NoticeBox>No insurance returns are waiting in your mailbox.</NoticeBox>
        : insuranceEntries.map((entry, i) => <Card key={i}>
          <div className="kit-card-head">
            <div>
              <strong>{str(entry.name)}</strong>{' '}
              <Pill tone={entry.state === 'eligible' ? 'good' : entry.state === 'expired' ? 'warn' : 'info'}>{str(entry.state)}</Pill>
              <div className="kit-hint">
                ID {str(entry.item_id)} - {entry.state === 'expired' ? 'Expired' : `${str(entry.rounds_remaining)} round(s) left before expiration`}
              </div>
            </div>
            <div className="kit-card-actions">
              {entry.state === 'eligible' && <Button disabled={!interactive} onClick={() => act('claim_insurance', { item_id: str(entry.item_id) })}>Reclaim</Button>}
            </div>
          </div>
        </Card>)}
    </Section>}

    {tab === 'range' && <Section
      title="Safehouse Shooting Range"
      buttons={<Action ui={ui} action="reset_range">Reset Targets</Action>}
    >
      {rangeTargets.length === 0
        ? <NoticeBox>No shooting range targets detected near this terminal.</NoticeBox>
        : rangeTargets.map((t, i) => <Card key={i}>
          <div className="kit-card-head">
            <div>
              <strong>{str(t.name)} ({str(t.meters)}m)</strong>
              <div className="kit-hint">Hits: {str(t.hits)} | Total damage: {str(t.total_damage)} | Last hit: {str(t.last_damage)}</div>
              {t.last_shooter && <div className="kit-hint">Last shooter: {str(t.last_shooter)} ({str(t.last_weapon)})</div>}
            </div>
          </div>
        </Card>)}
    </Section>}
  </>;
}
