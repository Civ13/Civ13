/**
 * Focused unit tests for tools/discord_activity/planners.mjs:
 * verifies structured JSON-mode DesignPlanner responses (without regex HTML rewriting)
 * alongside preserved legacy HTML fallback.
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { Planners, isJsonPlannerAnswer, normalizeJsonPlannerAnswer, planRequest } from './planners.mjs';

test('planRequest accepts legacy ops and unified JSON-mode act op while rejecting bad input', () => {
  assert.deepEqual(planRequest({ op: 'page', kind: 'SHIP', format: 'json' }), {
    op: 'page',
    kind: 'SHIP',
    format: 'json',
  });
  assert.deepEqual(planRequest({ op: 'act', kind: 'ROCKET', action: 'load_preset', payload: '{"preset":"orbiter"}', format: 'json' }), {
    op: 'act',
    kind: 'ROCKET',
    action: 'load_preset',
    payload: '{"preset":"orbiter"}',
    format: 'json',
  });
  assert.equal(planRequest({ op: 'act', kind: 'ROCKET', action: '../evil' }), null);
  assert.equal(planRequest({ op: 'page', kind: 'SHIP', format: 'xml' }), null);
  assert.equal(planRequest({ op: 'unknown', kind: 'SHIP' }), null);
});

test('Planners.answer serves structured JSON mode cleanly without running regex HTML rewrites', async () => {
  const rawProse = 'Save to sheet: Example loaded. The sheet has not changed.';
  const fakeGame = {
    lands: async () => [{ id: 'land1', port: 1234 }],
    plan: async (_port, ask) => {
      if (ask.format === 'json') {
        return {
          mode: 'json',
          title: 'Ship draught',
          code: 'C13SHIP/1/Sloop/1,1,w,-,1,0',
          name: 'Sloop',
          pictures: { 'shipd_floor_w.png': 'icons/ship_designer/floor_w.png' },
          data: {
            revision: 1,
            catalog: { kind: 'SHIP', title: 'Ship draught', viewport: 'grid' },
            state: { name: 'Sloop', code: 'C13SHIP/1/Sloop/1,1,w,-,1,0' },
            status_text: rawProse,
          },
        };
      }
      return {
        html: '<html><head></head><body><button>Save to sheet</button><script>window.location="?x=1";</script></body></html>',
        calls: [['shipStatus', 'Saved on the sheet.']],
      };
    },
  };

  const planners = new Planners(fakeGame, '/unused');

  // JSON mode: no forApp regex rewriting, no page-shim.js wrapping, clean TGUI envelope
  const jsonAnswer = await planners.answer({ op: 'page', kind: 'SHIP', format: 'json' });
  assert.equal(isJsonPlannerAnswer(jsonAnswer), true);
  assert.equal(jsonAnswer.mode, 'json');
  assert.equal(jsonAnswer.template, 'design_planner.tmpl');
  assert.equal(jsonAnswer.tgui_base, '/window/land1');
  assert.equal(jsonAnswer.html, undefined);
  assert.equal(jsonAnswer.data.status_text, rawProse);

  // Legacy HTML fallback remains intact when DM sends HTML
  const htmlAnswer = await planners.answer({ op: 'page', kind: 'SHIP', format: 'html' });
  assert.equal(isJsonPlannerAnswer(htmlAnswer), false);
  assert.ok(htmlAnswer.html.includes('Save in the app'));
  assert.ok(htmlAnswer.html.includes('/page-shim.js'));
  assert.deepEqual(htmlAnswer.calls, [['shipStatus', 'Saved in the app.']]);
});

test('normalizeJsonPlannerAnswer fills defaults and validates tgui_base', () => {
  const normalized = normalizeJsonPlannerAnswer(
    { planner: { catalog: { viewport: 'slots' }, state: { name: 'Carbine', code: 'C13GUN/1/Carbine' } }, tgui_base: 'https://evil.invalid' },
    'GUN',
    'main',
  );
  assert.equal(normalized.mode, 'json');
  assert.equal(normalized.template, 'design_planner.tmpl');
  assert.equal(normalized.data.catalog.kind, 'GUN');
  assert.equal(normalized.code, 'C13GUN/1/Carbine');
  assert.equal(normalized.name, 'Carbine');
  assert.equal(normalized.tgui_base, '/window/main');

  const noLand = normalizeJsonPlannerAnswer(
    { planner: { catalog: { viewport: 'slots' } }, tgui_base: 'https://evil.invalid' },
    'GUN',
    null,
  );
  assert.equal(noLand.tgui_base, undefined);
});

test('Discord TGUI planner host uses external /tgui-plan-host.js with zero inline scripts (CSP-safe)', () => {
  const plannersJs = readFileSync(new URL('./public/planners.js', import.meta.url), 'utf8');
  const hostMatch = plannersJs.match(/export function buildTguiPlannerHostHtml[\s\S]*?\n\}/);
  assert.ok(hostMatch, 'buildTguiPlannerHostHtml must be exported');
  const htmlTemplate = hostMatch[0];
  assert.ok(htmlTemplate.includes('<script src="/tgui-plan-host.js"></script>'), 'must load external /tgui-plan-host.js');
  assert.ok(!/<script(?:\s+[^>]*)?>\s*[^<\s]/i.test(htmlTemplate), 'must contain zero inline <script> bodies');

  const hostBridge = readFileSync(new URL('./public/tgui-plan-host.js', import.meta.url), 'utf8');
  assert.ok(hostBridge.includes('window.Civ13Tgui'));
  assert.ok(hostBridge.includes('tgui_ready'));
  assert.ok(hostBridge.includes('tgui_update'));
});
