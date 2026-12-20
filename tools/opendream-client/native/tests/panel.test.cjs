'use strict';

const fs = require('node:fs');
const vm = require('node:vm');
const { join } = require('node:path');
const { test } = require('node:test');
const assert = require('node:assert/strict');

class FakeElement {
  constructor() {
    this.children = [];
    this.handlers = new Map();
    this.dataset = {};
    this.classList = { add() {}, remove() {} };
    this.text = '';
  }
  get textContent() { return this.text + this.children.map(child => child.textContent).join(''); }
  set textContent(text) { this.text = text; this.children.length = 0; }
  get firstChild() { return this.children[0]; }
  find(id) { return this.id === id ? this : this.children.map(child => child.find(id)).find(Boolean); }
  addEventListener(type, callback) { this.handlers.set(type, callback); }
  setAttribute() {}
  removeAttribute() {}
  appendChild(child) { this.children.push(child); return child; }
  contains() { return false; }
  focus() {}
  querySelectorAll() { return this.children.flatMap(child => child.dataset.act == null ? child.querySelectorAll() : [child]); }
  closest() { return this; }
}

const elements = new Map();
const getElement = id => {
  if (!elements.has(id)) elements.set(id, new FakeElement());
  return elements.get(id);
};
const document = {
  getElementById: getElement,
  createElement: () => new FakeElement(),
  createElementNS: () => new FakeElement(),
  createDocumentFragment: () => new FakeElement(),
  createTextNode: text => Object.assign(new FakeElement(), { textContent: text }),
  addEventListener() {},
  hidden: false
};
const timers = new Map();
const requests = [];
let timerId = 0;

function fetch(path, options) {
  if (path === '/api/prepare' || path === '/api/act') assert.equal(options.method, 'POST');
  else assert.ok(['/api/session', '/api/status', '/api/receipts'].includes(path));
  return new Promise(resolve => requests.push({ path, respond(data) {
    resolve({ ok: true, status: 200, text: async () => JSON.stringify(data) });
  } }));
}

function respond(path, data) {
  const request = requests.shift();
  assert.equal(request?.path, path);
  request.respond(data);
}

function poll() {
  const entry = [...timers].find(([, timer]) => timer.ms === 3000);
  assert.ok(entry, 'receipt poll scheduled');
  timers.delete(entry[0]);
  entry[1].callback();
}

function loadPanel() {
  elements.clear();
  timers.clear();
  requests.length = 0;
  const panel = join(__dirname, '..', 'WebPanel', 'www', 'panel.js');
  vm.runInNewContext(fs.readFileSync(panel, 'utf8'), {
    document, fetch, navigator: {}, window: { addEventListener() {}, confirm: () => true },
    clearInterval() {},
    setTimeout(callback, ms) { timers.set(++timerId, { callback, ms }); return timerId; },
    clearTimeout(id) { timers.delete(id); }
  });
}

const drain = () => new Promise(resolve => setImmediate(resolve));

test('completed phone-panel actions stay complete through delayed responses', async () => {
  loadPanel();
  const at = '2026-12-10T23:00:00Z';
  const receipt = { id: 'fixture-first', label: 'Start', target: 'test-region', at, result: 'running', message: 'Sent.' };
  const other = { ...receipt, id: 'fixture-second', label: 'Stop', at: '2026-12-10T22:59:00Z' };
  const done = { ...receipt, result: 'done', message: 'Started.', finished: '2026-12-10T23:00:02Z' };
  respond('/api/session', { paired: true, device: 'Fixture' });
  await drain();
  respond('/api/status', { receipts: [receipt, other] });
  await drain();
  assert.match(getElement('receipts').textContent, /Start.*Running.*Stop.*Running/);
  poll();
  assert.equal(requests[0]?.path, '/api/receipts');
  getElement('refresh').handlers.get('click')();
  assert.equal(requests[1]?.path, '/api/status');
  const stalePoll = requests.shift();
  respond('/api/status', { receipts: [done, other] });
  await drain();
  assert.match(getElement('receipts').textContent, /Start.*Done.*Stop.*Running/);
  assert.match(getElement('toast-text').textContent, /Done.*Started/);
  stalePoll.respond({ receipts: [receipt, other] });
  await drain();
  assert.match(getElement('receipts').textContent, /Start.*Done.*Stop.*Running/, 'a delayed poll must not undo completion');
  poll();
  const failed = { ...other, result: 'failed', message: 'Failed to stop.', finished: '2026-12-10T23:00:03Z' };
  respond('/api/receipts', { receipts: [done, failed] });
  await drain();
  assert.match(getElement('receipts').textContent, /Start.*Done.*Stop.*Failed/);
  assert.match(getElement('toast-text').textContent, /Failed to stop/);
  const board = { regions: [{ id: 'test-region', name: 'Test land', run: 'running',
    actions: [{ id: 'start', target: 'test-region', label: 'Start' }] }], receipts: [done, failed] };
  respond('/api/status', board);
  await drain();
  const button = getElement('content').querySelectorAll('button')[0];
  getElement('content').handlers.get('click')({ target: button });
  respond('/api/prepare', { confirmation: 'a'.repeat(64) });
  await drain();
  assert.equal(requests[0]?.path, '/api/act');
  getElement('refresh').handlers.get('click')();
  const delayedAck = requests.shift();
  const newReceipt = { ...receipt, id: 'fixture-third', label: 'Restart' };
  const newDone = { ...done, id: newReceipt.id, label: newReceipt.label };
  respond('/api/status', { ...board, receipts: [newDone, done, failed] });
  await drain();
  delayedAck.respond(newReceipt);
  await drain();
  assert.match(getElement('receipts').textContent, /Restart.*Done.*Start.*Done.*Stop.*Failed/);
  assert.match(getElement('toast-text').textContent, /Restart.*Done/);
  respond('/api/status', { ...board, receipts: [newDone, done, failed] });
  await drain();
});

test('the phone board shows successful save times in UTC per region', async () => {
  loadPanel();
  respond('/api/session', { paired: true, device: 'Fixture' });
  await drain();
  const north = { id: 'north', name: 'Fixture North', run: 'running', lastSave: '2026-12-09T08:06:00Z' };
  const south = { id: 'south', name: 'Fixture South', run: 'running', lastSave: '2026-12-09T12:17:00Z' };
  const east = { id: 'east', name: 'Fixture East', run: 'running', lastSave: null };
  const west = { id: 'west', name: 'Fixture West', run: 'running' };
  const card = index => getElement('content').find('region-' + index).textContent;
  respond('/api/status', { regions: [north, south, east, west] });
  await drain();
  assert.match(card(0), /Fixture North.*Last successful save2026-12-09 08:06 UTC/);
  assert.match(card(1), /Fixture South.*Last successful save2026-12-09 12:17 UTC/);
  assert.match(card(2), /Fixture East.*Last successful saveUnavailable/);
  assert.match(card(3), /Fixture West.*Last successful saveUnavailable/);

  getElement('refresh').handlers.get('click')();
  respond('/api/status', { regions: [{ ...south, run: 'stopped' }, { ...north, run: 'working' }, { ...west, lastSave: 'invalid date' }] });
  await drain();
  assert.match(card(0), /Fixture South.*Last successful save2026-12-09 12:17 UTC/);
  assert.match(card(1), /Fixture North.*Last successful save2026-12-09 08:06 UTC/);
  assert.match(card(2), /Fixture West.*Last successful saveUnavailable/);
});

test('the Needs you list names the region and problem once; the next step stays on the card', async () => {
  loadPanel();
  respond('/api/session', { paired: true, device: 'Fixture' });
  await drain();
  const problem = { severity: 'needs-you', text: 'Fixture update failed', nextStep: 'Fixture next step.' };
  respond('/api/status', { regions: [{ id: 'north', name: 'Fixture North', run: 'running', problems: [problem] },
    { id: 'south', name: 'Fixture South', run: 'asleep' }] });
  await drain();
  const text = getElement('content').textContent;
  assert.match(text, /^1Running1Asleep0Stopped1Needs you/, 'summary tiles');
  assert.match(text, /Needs youFixture NorthFixture update failedRegions/, 'the list is the region and the problem only');
  assert.match(getElement('content').find('region-0').textContent, /Needs you: Fixture update failedNext: Fixture next step\./);
  assert.equal(text.split('Fixture next step.').length, 2, 'the next step is said once');
});
