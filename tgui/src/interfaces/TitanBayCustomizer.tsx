import { Button, Section } from 'tgui-core/components';
import type { ScreenProps } from '../types';
import { list, str } from './common';
import { Card, Pill, Row, Rows } from './kit';

export function TitanBayCustomizer(ui: ScreenProps) {
  const { data, act, interactive } = ui;
  const chassis = str(data.chassis) || 'atlas';
  const warpfall = !!data.warpfall;
  const meter = Number(data.titan_meter ?? 0);
  const tactical = str(data.pilot_tactical) || 'grapple';
  const primary = str(data.pilot_primary) || 'r201';
  const antititan = str(data.pilot_antititan) || 'charge_rifle';
  const ordnance = str(data.pilot_ordnance) || 'arc_grenade';
  const hasActiveTitan = !!data.has_active_titan;

  const chassisOptions = list(data.chassis_options);
  const tacticalOptions = list(data.tactical_options);
  const primaryOptions = list(data.primary_options);
  const antititanOptions = list(data.antititan_options);
  const ordnanceOptions = list(data.ordnance_options);

  return <>
    <Section
      title="Titan Bay Customizer"
      buttons={<>
        <Button disabled={!interactive} onClick={() => act('issue_loadout')}>Issue Pilot Loadout</Button>
        <Button disabled={!interactive || meter < 100 || hasActiveTitan} onClick={() => act('call_titanfall')}>
          {hasActiveTitan ? 'Titan Deployed' : meter >= 100 ? 'Call Titanfall!' : `Titanfall ${meter}%`}
        </Button>
      </>}
    >
      <Rows>
        <Row label="Selected chassis"><Pill tone="info">{chassis.toUpperCase()}</Pill></Row>
        <Row label="Drop kit">
          <Button selected={!warpfall} disabled={!interactive} onClick={() => act('set_drop_kit', { warpfall: false })}>Dome Shield (5s)</Button>{' '}
          <Button selected={warpfall} disabled={!interactive} onClick={() => act('set_drop_kit', { warpfall: true })}>Warpfall (2s)</Button>
        </Row>
        <Row label="Titan build meter"><Pill tone={meter >= 100 ? 'good' : 'info'}>{meter}%</Pill></Row>
      </Rows>
    </Section>

    <Section title="Titan Chassis Archetypes">
      {chassisOptions.map((c, i) => <Card key={i}>
        <div className="kit-card-head">
          <div>
            <strong>{str(c.name)}</strong> <Pill tone="info">{str(c.core)}</Pill>
            <div className="kit-hint">Hull: {str(c.hull)} | Shield: {str(c.shield)} | Dashes: {str(c.dashes)}</div>
          </div>
          <div className="kit-card-actions">
            <Button selected={chassis === str(c.id)} disabled={!interactive} onClick={() => act('set_chassis', { chassis: str(c.id) })}>
              {chassis === str(c.id) ? 'Selected' : 'Select'}
            </Button>
          </div>
        </div>
      </Card>)}
    </Section>

    <Section title="Pilot Tactical & Frontier Arsenal">
      <Rows>
        <Row label="Tactical rig">
          {tacticalOptions.map((t, i) => <Button key={i} selected={tactical === str(t)} disabled={!interactive} onClick={() => act('set_tactical', { tactical: str(t) })}>
            {str(t).replace('_', ' ')}
          </Button>)}
        </Row>
        <Row label="Primary weapon">
          {primaryOptions.map((w, i) => <Button key={i} selected={primary === str(w)} disabled={!interactive} onClick={() => act('set_primary', { weapon: str(w) })}>
            {str(w).replace('_', ' ')}
          </Button>)}
        </Row>
        <Row label="Anti-Titan weapon">
          {antititanOptions.map((w, i) => <Button key={i} selected={antititan === str(w)} disabled={!interactive} onClick={() => act('set_antititan', { weapon: str(w) })}>
            {str(w).replace('_', ' ')}
          </Button>)}
        </Row>
        <Row label="Ordnance">
          {ordnanceOptions.map((o, i) => <Button key={i} selected={ordnance === str(o)} disabled={!interactive} onClick={() => act('set_ordnance', { ordnance: str(o) })}>
            {str(o).replace('_', ' ')}
          </Button>)}
        </Row>
      </Rows>
    </Section>
  </>;
}
