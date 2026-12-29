import { Button, NoticeBox, Section } from 'tgui-core/components';
import type { ScreenProps } from '../types';
import { list, str } from './common';
import { Card, Pill, Row, Rows } from './kit';

export function EftPostRaid(ui: ScreenProps) {
  const { data, act, interactive } = ui;
  const alive = !!data.alive;
  const wasScav = !!data.was_scav;
  const outcome = str(data.outcome) || (alive ? 'Survived' : 'Killed in Action');
  const xpLines = list(data.xp_lines);
  const skills = list(data.skills_learned);
  const scavLoot = list(data.scav_loot);
  const healCost = Number(data.heal_cost_rub ?? 0);
  const freeHeal = !!data.free_heal;
  const health = Number(data.health ?? 100);
  const maxHealth = Number(data.max_health ?? 100);

  return <>
    <Section title={`Post-Raid Report - ${str(data.map_title) || 'Extraction Raid'}`}>
      <Rows>
        <Row label="Outcome"><Pill tone={alive ? 'good' : 'warn'}>{outcome}</Pill></Row>
        <Row label="Raid type">{wasScav ? 'Free Scav Run' : 'PMC Raid'}</Row>
        <Row label="Raid level">{str(data.raid_level ?? 1)}</Row>
        <Row label="Total XP"><Pill tone="info">+{str(data.total_xp ?? 0)} XP</Pill></Row>
        <Row label="Scav standing">{str(data.scav_standing ?? 0)}</Row>
        <Row label="Health">{health} / {maxHealth}</Row>
      </Rows>
    </Section>

    <Section title="Experience Breakdown">
      {xpLines.length === 0
        ? <NoticeBox>No XP events recorded on this raid.</NoticeBox>
        : <Rows>
          {xpLines.map((line, i) => <Row key={i} label={str(line.label)}>+{str(line.xp)} XP</Row>)}
        </Rows>}
      {skills.length > 0 && <p className="kit-hint">Skills improved: {skills.map(s => str(s)).join(', ')}</p>}
    </Section>

    <Section title="Therapist Post-Raid Care">
      <Card>
        <div className="kit-card-head">
          <div>
            <strong>Medical Stabilization</strong>
            <div className="kit-hint">
              {health >= maxHealth
                ? 'You are already at full health.'
                : freeHeal
                  ? 'Free care for raiders at level 5 or below.'
                  : `Restore full health for ${healCost} RUB.`}
            </div>
          </div>
          <div className="kit-card-actions">
            <Button disabled={!interactive || health >= maxHealth} onClick={() => act('therapist_heal')}>
              {freeHeal ? 'Heal (Free)' : `Heal (${healCost} RUB)`}
            </Button>
          </div>
        </div>
      </Card>
    </Section>

    {wasScav && alive && <Section
      title="Scav-to-Stash Transfer"
      buttons={<>
        <Button disabled={!interactive || scavLoot.length === 0} onClick={() => act('scav_transfer')}>Move All to Stash</Button>
        <Button disabled={!interactive || scavLoot.length === 0} onClick={() => act('scav_sell_fence')}>Sell All to Fence</Button>
      </>}
    >
      {scavLoot.length === 0
        ? <NoticeBox>All extracted Scav items have been transferred or sold.</NoticeBox>
        : scavLoot.map((item, i) => <Card key={i}>
          <div className="kit-card-head">
            <div>
              <strong>{str(item.name)}</strong>{' '}
              {item.found_in_raid && <Pill tone="good">FIR</Pill>}
              <div className="kit-hint">Fence buyback: {str(item.sell_rub)} RUB</div>
            </div>
          </div>
        </Card>)}
    </Section>}
  </>;
}
