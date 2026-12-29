import { useState } from 'react';
import { Button, NoticeBox, Section, Tabs } from 'tgui-core/components';
import type { ScreenProps } from '../types';
import { Action, list, str } from './common';
import { Card, Pill, Row, Rows } from './kit';

type DaggerTab = 'helm' | 'armory' | 'missions' | 'squad' | 'black_market' | 'firing_range';

const TACTICALS: { id: string; label: string; desc: string }[] = [
  { id: 'grapple', label: 'Grapple', desc: 'Fire a 7-tile tether onto a wall or structure and zip rapidly to the anchor (12s cooldown).' },
  { id: 'stim', label: 'Stim', desc: '5-second burst of rapid movement speed and minor tissue regeneration (18s cooldown).' },
  { id: 'cloak', label: 'Cloak', desc: '6-second optical camouflage that breaks on attacking or taking damage (20s cooldown).' },
];

export function DaggerShuttleTerminal(ui: ScreenProps) {
  const { data, act, interactive } = ui;
  const initialTab = (['helm', 'armory', 'missions', 'squad', 'black_market', 'firing_range'].includes(str(data.active_tab))
    ? str(data.active_tab)
    : 'helm') as DaggerTab;
  const [tab, setTab] = useState<DaggerTab>(initialTab);

  const fuel = Number(data.fuel ?? 0);
  const fuelMax = Number(data.fuel_max ?? 20);
  const state = str(data.state) || 'home';
  const tacticalMode = str(data.tactical_mode) || 'grapple';
  const hasJumpkit = !!data.has_jumpkit;
  const boostCharges = Number(data.boost_charges ?? 0);
  const marketItems = list(data.market_items);
  const rangeTargets = list(data.range_targets);
  const mission = (data.mission && typeof data.mission === 'object') ? data.mission as Record<string, any> : null;
  const missionContracts = list(data.mission_contracts);
  const squadRoster = list(data.squad_roster);

  return <>
    <Section title={str(data.shuttle_name) || 'Dagger Shuttle'}>
      <Rows>
        <Row label="Captain">{str(data.captain) || 'Unassigned'}</Row>
        <Row label="Fuel">{fuel} / {fuelMax}</Row>
        <Row label="Cargo clearance">{str(data.clearance) || 'rear cars'}</Row>
        <Row label="Round timer">{str(data.remaining_text) || 'Safe'}</Row>
      </Rows>
      {data.status_text && <p className="kit-hint">{str(data.status_text)}</p>}
    </Section>

    <Tabs>
      <Tabs.Tab selected={tab === 'helm'} onClick={() => setTab('helm')}>Helm</Tabs.Tab>
      <Tabs.Tab selected={tab === 'armory'} onClick={() => setTab('armory')}>Armory</Tabs.Tab>
      <Tabs.Tab selected={tab === 'missions'} onClick={() => setTab('missions')}>Missions</Tabs.Tab>
      <Tabs.Tab selected={tab === 'squad'} onClick={() => setTab('squad')}>Squad</Tabs.Tab>
      <Tabs.Tab selected={tab === 'black_market'} onClick={() => setTab('black_market')}>Black Market</Tabs.Tab>
      <Tabs.Tab selected={tab === 'firing_range'} onClick={() => setTab('firing_range')}>Firing Range</Tabs.Tab>
    </Tabs>

    {tab === 'helm' && <Section title="Dagger Helm Controls">
      <p className="kit-hint">Load shuttle fuel cells or coal directly on the helm console. Load boarding passes to clear forward Hauler sections for lift balloons.</p>
      <div className="kit-card-actions">
        {state === 'docked' && <Action ui={ui} action="depart_now">Depart Now</Action>}
        {state === 'inbound' && <>
          <Action ui={ui} action="match_speed">Match Hauler Speed</Action>
          <Action ui={ui} action="run_slower">Run Slower</Action>
          <Action ui={ui} action="run_faster">Run Faster</Action>
        </>}
      </div>
    </Section>}

    {tab === 'armory' && <Section title="Pilot Armory & Jumpkit">
      <Rows>
        <Row label="Jumpkit status"><Pill tone={hasJumpkit ? 'good' : 'warn'}>{hasJumpkit ? `Equipped (${boostCharges}/2 boost charges)` : 'Not equipped'}</Pill></Row>
        <Row label="Active tactical"><Pill tone="info">{tacticalMode.toUpperCase()}</Pill></Row>
      </Rows>
      {TACTICALS.map(item => <Card key={item.id}>
        <div className="kit-card-head">
          <div>
            <strong>{item.label}</strong> {tacticalMode === item.id && <Pill tone="good">Active</Pill>}
            <div className="kit-hint">{item.desc}</div>
          </div>
          <div className="kit-card-actions">
            <Button disabled={!interactive} onClick={() => act(hasJumpkit ? 'set_tactical' : 'equip_pilot', { tactical: item.id })}>
              {hasJumpkit ? (tacticalMode === item.id ? 'Selected' : `Select ${item.label}`) : `Equip (${item.label})`}
            </Button>
          </div>
        </div>
      </Card>)}
    </Section>}

    {tab === 'missions' && <Section title="Frontier Mission Contracts">
      {mission && <p className="kit-hint">Active: <strong>{str(mission.title)}</strong> ({str(mission.primary_done)}/{str(mission.primary_target)})</p>}
      {missionContracts.map((c, i) => <Card key={i}>
        <div className="kit-card-head">
          <div>
            <strong>{str(c.name)}</strong> {mission && str(mission.contract_id) === str(c.id) && <Pill tone="good">Active</Pill>}
            <div className="kit-hint">{str(c.desc)}</div>
          </div>
          <div className="kit-card-actions">
            <Button disabled={!interactive} onClick={() => act('select_mission', { contract_id: str(c.id) })}>Select</Button>
          </div>
        </div>
      </Card>)}
    </Section>}

    {tab === 'squad' && <Section title="Commando Fireteam Roster" buttons={<Action ui={ui} action="deploy_squad">Deploy Squad</Action>}>
      {squadRoster.length === 0
        ? <NoticeBox>No squadmates registered.</NoticeBox>
        : squadRoster.map((s, i) => <Card key={i}>
          <div className="kit-card-head">
            <div>
              <strong>{str(s.callsign)}</strong> <Pill tone="info">{str(s.role)}</Pill> <Pill tone="good">{str(s.rank)}</Pill>
              <div className="kit-hint">XP: {str(s.xp)}</div>
            </div>
          </div>
        </Card>)}
    </Section>}

    {tab === 'black_market' && <Section title="Frontier Black Market">
      {marketItems.map((item, i) => <Card key={i}>
        <div className="kit-card-head">
          <div>
            <strong>{str(item.name)}</strong> <Pill tone="info">{str(item.price)} {Number(item.price) === 1 ? 'part' : 'parts'}</Pill>
            <div className="kit-hint">{str(item.desc)}</div>
          </div>
          <div className="kit-card-actions">
            <Button disabled={!interactive} onClick={() => act('buy_market', { item_id: str(item.id) })}>Request</Button>
          </div>
        </div>
      </Card>)}
    </Section>}

    {tab === 'firing_range' && <Section
      title="Dagger Firing Range"
      buttons={<Action ui={ui} action="reset_range">Reset Targets</Action>}
    >
      {rangeTargets.length === 0
        ? <NoticeBox>No firing range targets detected near this terminal.</NoticeBox>
        : rangeTargets.map((t, i) => <Card key={i}>
          <div className="kit-card-head">
            <div>
              <strong>{str(t.name)} ({str(t.meters)}m)</strong>
              <div className="kit-hint">Hits: {str(t.hits)} | Total damage: {str(t.total_damage)} | Last hit: {str(t.last_damage)}</div>
            </div>
          </div>
        </Card>)}
    </Section>}
  </>;
}
