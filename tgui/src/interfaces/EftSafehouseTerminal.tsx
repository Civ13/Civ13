import { useState } from 'react';
import { Button, NoticeBox, Section, Tabs } from 'tgui-core/components';
import type { ScreenProps } from '../types';
import { Action, list, str } from './common';
import { Card, Pill, Row, Rows } from './kit';

type TabId = 'deploy' | 'career' | 'stash' | 'market' | 'tasks' | 'insurance' | 'range';

export function EftSafehouseTerminal(ui: ScreenProps) {
  const { data, act, interactive } = ui;
  const [tab, setTab] = useState<TabId>('deploy');
  const [marketFilter, setMarketFilter] = useState('');

  const houseLevel = Number(data.house_level ?? 1);
  const raidLevel = Number(data.raid_level ?? 1);
  const stashCount = Number(data.stash_count ?? 0);
  const stashCap = Number(data.stash_capacity ?? 16);
  const carriedCount = Number(data.carried_count ?? 0);
  const scavMinutes = Number(data.scav_minutes_left ?? 0);
  const scavStanding = Number(data.scav_standing ?? 0);
  const hasCar = !!data.has_car;
  const rooms = list(data.rooms);
  const jobs = list(data.jobs);
  const balances = list(data.balances);
  const traders = list(data.traders);
  const barters = list(data.barters);
  const tasks = list(data.tasks);
  const fencePool = list(data.fence_pool);
  const restockMinutes = Number(data.restock_minutes ?? 180);
  const fleaFeePercent = Number(data.flea_fee_percent ?? 5);
  const insuranceEntries = list(data.insurance_entries);
  const rangeTargets = list(data.range_targets);
  const careerData = (data.career && typeof data.career === 'object') ? data.career as Record<string, any> : null;
  const activeCareer = str(careerData?.active_career) || 'scav';
  const careerOptions = list(careerData?.careers);
  const sharedMarket = (data.shared_market && typeof data.shared_market === 'object') ? data.shared_market as Record<string, any> : null;
  const sharedEntries = list(sharedMarket?.entries);
  const sharedLedger = list(sharedMarket?.ledger);
  const sharedParts = Number(sharedMarket?.parts_available ?? 0);
  const reserves = (data.reserves && typeof data.reserves === 'object') ? data.reserves as Record<string, any> : null;
  const waterReserve = Number(reserves?.water ?? 60);
  const powerReserve = Number(reserves?.power ?? 60);
  const reserveMax = Number(reserves?.max ?? 100);

  const query = marketFilter.trim().toLowerCase();
  const filteredBarters = barters.filter(b => !query || str(b.label).toLowerCase().includes(query) || str(b.trader).toLowerCase().includes(query));
  const filteredFence = fencePool.filter(f => !query || str(f.name).toLowerCase().includes(query));
  const filteredShared = sharedEntries.filter(e => !query || str(e.name).toLowerCase().includes(query) || str(e.category).toLowerCase().includes(query));

  return <>
    <Section
      title={`Safehouse Terminal - Level ${houseLevel}`}
      buttons={<>
        <Action ui={ui} action="therapist_heal">Therapist Heal</Action>
        <Action ui={ui} action="open_post_raid">Last Raid</Action>
        <Action ui={ui} action="save_stash">Save stash</Action>
        <Action ui={ui} action="classic_menu">Classic menu</Action>
      </>}
    >
      <Rows>
        <Row label="Active district">{str(data.map_title) || 'Extraction District'}</Row>
        <Row label="Raid level">{raidLevel}</Row>
        <Row label="Stash">{stashCount} / {stashCap} roots ({carriedCount} carried)</Row>
        {data.secure_container && <Row label="Secure container">{str(data.secure_container)} ({str(data.secure_slots)} slots)</Row>}
        <Row label="Scav standing"><Pill tone={scavStanding >= 50 ? 'good' : scavStanding <= -20 ? 'warn' : 'info'}>{scavStanding}</Pill></Row>
        <Row label="Active career"><Pill tone={activeCareer === 'pilot' ? 'info' : 'good'}>{activeCareer === 'pilot' ? 'Frontier Pilot (Dagger Shuttle)' : 'Scav / Mercenary (Hideout)'}</Pill></Row>
        <Row
          label="Water / Power reserve"
          buttons={<>
            <Action ui={ui} action="turn_in_water">Turn in Water</Action>
            <Action ui={ui} action="turn_in_power">Turn in Fuel</Action>
            <Button disabled={!interactive || waterReserve >= reserveMax} onClick={() => act('recharge_reserve', { kind: 'water' })}>+20 Water (1 part)</Button>
            <Button disabled={!interactive || powerReserve >= reserveMax} onClick={() => act('recharge_reserve', { kind: 'power' })}>+20 Power (1 part)</Button>
          </>}
        >
          <Pill tone={waterReserve >= 40 ? 'good' : 'warn'}>Water {waterReserve}/{reserveMax}</Pill>{' '}
          <Pill tone={powerReserve >= 40 ? 'good' : 'warn'}>Power {powerReserve}/{reserveMax}</Pill>
        </Row>
      </Rows>
      {data.round_briefing && <p className="kit-hint">{str(data.round_briefing)}</p>}
      {data.conditions && <p className="kit-hint">{str(data.conditions)}</p>}
    </Section>

    <Tabs>
      <Tabs.Tab selected={tab === 'deploy'} onClick={() => setTab('deploy')}>Deploy</Tabs.Tab>
      <Tabs.Tab selected={tab === 'career'} onClick={() => setTab('career')}>Career</Tabs.Tab>
      <Tabs.Tab selected={tab === 'stash'} onClick={() => setTab('stash')}>Stash &amp; Rooms</Tabs.Tab>
      <Tabs.Tab selected={tab === 'market'} onClick={() => setTab('market')}>Black Market &amp; Traders</Tabs.Tab>
      <Tabs.Tab selected={tab === 'tasks'} onClick={() => setTab('tasks')}>Tasks ({tasks.filter(t => !t.done).length})</Tabs.Tab>
      <Tabs.Tab selected={tab === 'insurance'} onClick={() => setTab('insurance')}>Insurance ({insuranceEntries.length})</Tabs.Tab>
      <Tabs.Tab selected={tab === 'range'} onClick={() => setTab('range')}>Shooting Range</Tabs.Tab>
    </Tabs>

    {tab === 'career' && <Section title="Dual Career & Staging Selector">
      <p className="kit-hint">Switch between Scav / Mercenary stealth looting and Frontier Pilot Commando operations. Both careers share the Warzone Black Market and safehouse reserves.</p>
      {careerOptions.length === 0
        ? <NoticeBox>Career staging options unavailable.</NoticeBox>
        : careerOptions.map((opt, i) => {
          const cid = str(opt.id);
          const selected = activeCareer === cid;
          return <Card key={i}>
            <div className="kit-card-head">
              <div>
                <strong>{str(opt.name)}</strong> {selected && <Pill tone="good">Active</Pill>}
                <div className="kit-hint">{str(opt.summary)}</div>
                {list(opt.perks).map((p, pi) => <div key={pi} className="kit-hint">- {str(p)}</div>)}
              </div>
              <div className="kit-card-actions">
                <Button disabled={!interactive || selected} onClick={() => act('set_career', { career: cid })}>
                  {selected ? 'Selected' : 'Switch Career'}
                </Button>
              </div>
            </div>
          </Card>;
        })}
    </Section>}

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

    {tab === 'market' && <Section
      title="Black Market & Traders"
      buttons={<>
        <Action ui={ui} action="supplies">Supplies</Action>
        <Action ui={ui} action="traders">Specialist Traders</Action>
        <Action ui={ui} action="money_desk">Currency Exchange</Action>
      </>}
    >
      <Rows>
        {balances.map((b, i) => <Row key={i} label={str(b.code)}>{str(b.amount)}</Row>)}
        <Row label="Trader restock">{restockMinutes} min remaining</Row>
        <Row label="Flea Market fee">{fleaFeePercent}% base listing fee</Row>
      </Rows>
      <div style={{ marginTop: '8px', marginBottom: '8px' }}>
        <input
          type="text"
          value={marketFilter}
          placeholder="Filter barters or Fence stock..."
          aria-label="Filter market offers"
          onChange={e => setMarketFilter(e.target.value)}
          style={{ width: '100%', padding: '4px 6px' }}
        />
      </div>
      {traders.length > 0 && <Section title="Trader Loyalty Levels (LL1-LL4)">
        <Rows>
          {traders.map((t, i) => <Row key={i} label={`${str(t.name)} (${str(t.currency)})`}>
            <Pill tone="good">LL{str(t.loyalty_level)}</Pill>{' '}
            <Pill tone="info">Rep {str(t.standing)}</Pill>
          </Row>)}
        </Rows>
      </Section>}
      {filteredBarters.length > 0 && <Section title="Trader Barters">
        {filteredBarters.map((b, i) => <Card key={i}>
          <div className="kit-card-head">
            <div>
              <strong>{str(b.label)}</strong>{' '}
              <Pill tone={b.unlocked ? 'good' : 'warn'}>LL{str(b.ll)}</Pill>{' '}
              <Pill tone="info">Stock {str(b.stock)}</Pill>
              <div className="kit-hint">Trader: {str(b.trader)} | Requires: {str(b.give_text)}</div>
            </div>
            <div className="kit-card-actions">
              <Button disabled={!interactive || !b.unlocked || Number(b.stock) <= 0} onClick={() => act('execute_barter', { barter_id: str(b.id) })}>
                Barter
              </Button>
            </div>
          </div>
        </Card>)}
      </Section>}
      <Section title={`Shared Warzone Black Market (${sharedParts} part${sharedParts === 1 ? '' : 's'} available)`}>
        {filteredShared.length === 0
          ? <NoticeBox>No shared warzone salvage listings match your filter.</NoticeBox>
          : filteredShared.map((item, i) => {
            const stock = Number(item.stock ?? 0);
            const canSell = Number(item.can_sell ?? 0);
            const itemId = str(item.id);
            const routeLocker = !item.eft_storable;
            return <Card key={i}>
              <div className="kit-card-head">
                <div>
                  <strong>{str(item.name)}</strong>{' '}
                  <Pill tone="info">{str(item.category)}</Pill>{' '}
                  <Pill tone={stock > 0 ? 'good' : 'warn'}>Stock {stock}</Pill>{' '}
                  {routeLocker && <Pill tone="muted">Dagger locker</Pill>}
                  <div className="kit-hint">{str(item.desc)}</div>
                  <div className="kit-hint">Buy: {str(item.buy_parts)} part{Number(item.buy_parts) === 1 ? '' : 's'} | Sell: +{str(item.sell_parts)} part{Number(item.sell_parts) === 1 ? '' : 's'}</div>
                </div>
                <div className="kit-card-actions">
                  <Button disabled={!interactive || stock <= 0 || sharedParts < Number(item.buy_parts ?? 1)} onClick={() => act('buy_shared_market', { item_id: itemId })}>
                    Buy
                  </Button>
                  {itemId !== 'workshop_part' && (
                    <Button disabled={!interactive || canSell <= 0} onClick={() => act('sell_shared_market', { item_id: itemId })}>
                      Sell ({canSell})
                    </Button>
                  )}
                </div>
              </div>
            </Card>;
          })}
        {sharedLedger.length > 0 && <Rows>
          {sharedLedger.map((tx, i) => <Row key={i} label={`${str(tx.kind)} (${str(tx.venue)})`}>{str(tx.item)} - {str(tx.note)}</Row>)}
        </Rows>}
      </Section>
      <Section title="Fence Uninsured Resale">
        {filteredFence.length === 0
          ? <NoticeBox>No uninsured raid gear currently on Fence's table.</NoticeBox>
          : filteredFence.map((f, i) => <Card key={i}>
            <div className="kit-card-head">
              <div>
                <strong>{str(f.name)}</strong> <Pill tone="info">{str(f.condition)}% cond</Pill>
                <div className="kit-hint">Price: {str(f.price_rub)} RUB</div>
              </div>
              <div className="kit-card-actions">
                <Button disabled={!interactive} onClick={() => act('buy_fence_item', { offer_id: str(f.id) })}>Buy</Button>
              </div>
            </div>
          </Card>)}
      </Section>
    </Section>}

    {tab === 'tasks' && <Section title="Trader Tasks & Quests">
      {tasks.length === 0
        ? <NoticeBox>No trader tasks available yet.</NoticeBox>
        : tasks.map((task, i) => <Card key={i}>
          <div className="kit-card-head">
            <div>
              <strong>{str(task.name)}</strong>{' '}
              <Pill tone={task.done ? 'good' : 'info'}>{task.done ? 'Completed' : str(task.trader)}</Pill>
              <div className="kit-hint">{str(task.text)}</div>
              {list(task.goals).map((g, gi) => <div key={gi} className="kit-hint">
                - {str(g.text)}: {str(g.current)} / {str(g.target)}
              </div>)}
            </div>
          </div>
        </Card>)}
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
