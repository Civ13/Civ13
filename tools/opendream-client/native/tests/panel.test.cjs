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
  all(test) { return this.children.flatMap(child => (test(child) ? [child] : []).concat(child.all(test))); }
  click() { this.handlers.get('click')(); }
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
  if (path === '/api/prepare' || path === '/api/act' || path === '/api/operator') {
    assert.equal(options.method, 'POST');
    assert.equal(options.headers['Content-Type'], 'application/json');
  } else assert.ok(['/api/session', '/api/status', '/api/receipts'].includes(path));
  return new Promise(resolve => requests.push({ path, body: options.body ? JSON.parse(options.body) : null, respond(data, status = 200) {
    resolve({ ok: status < 400, status, text: async () => JSON.stringify(data) });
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

// ---- Operator page ----

const shown = node => node.hidden ? '' : node.text + node.children.map(shown).join(' ');
const view = () => getElement('op-view');
const tappable = text => view().all(node => node.handlers.has('click') && node.textContent.includes(text))[0];

// Answers the next operator lookup after checking what the page asked for.
function lookup(body, data, status) {
  const request = requests.shift();
  assert.equal(request?.path, '/api/operator');
  assert.deepEqual(request.body, body);
  request.respond(data, status);
}

async function openOperator(regions = [{ id: 'north', name: 'Fixture North', stopped: null }]) {
  loadPanel();
  respond('/api/session', { paired: true, device: 'Fixture', operator: true });
  await drain();
  respond('/api/status', {});
  await drain();
  assert.equal(getElement('tabs').hidden, false, 'the page switch shows for an operator phone');
  assert.equal(requests.length, 0, 'no lookup is sent before the Operator page is opened');
  getElement('tab-op').click();
  assert.equal(getElement('op').hidden, false);
  assert.equal(getElement('board-page').hidden, true);
  lookup({}, { regions });
  await drain();
}

const human = { ref: '[0x3000012]', type: '/mob/living/human', name: 'Fixture Farmer', x: 12, y: 7, z: 1 };
const pack = { ref: '[0x2001a44]', type: '/obj/item/storage/backpack', name: 'fixture backpack' };
const tile = { ref: '[0x1004f2a]', type: '/turf/floor/grass', name: 'grass', x: 12, y: 7, z: 1 };

test('a phone without the operator role keeps the plain board', async () => {
  loadPanel();
  respond('/api/session', { paired: true, device: 'Fixture', operator: false });
  await drain();
  assert.equal(getElement('tabs').hidden, true);
  assert.equal(requests.length, 1);
  respond('/api/status', {});
  await drain();
  assert.equal(requests.length, 0);
});

test('the operator page lists the world and players, and opens a player by ckey with their values', async () => {
  await openOperator();
  assert.match(getElement('op-note').textContent, /^Read only\. .*Fixture\.$/);
  lookup({ region: 'north', action: 'status' }, { result: { players: 2, admins: 1, round_duration: '01:02', season: 'Fixture season',
    map: { title: 'Fixture map' }, persistence: { save_in_progress: 1, restart_busy: 0 } } });
  lookup({ region: 'north', action: 'players' }, { result: [
    { ckey: 'fixtureone', key: 'FixtureOne', inactivity: 9000, admin_rank: 'Fixture rank', mob: human, stat: 1, health: 40.5, area: 'Fixture field', agent_controlled: 0 },
    { ckey: 'Bad Ckey', key: 'FixtureTwo', inactivity: 10, mob: { ...human, ref: '[0x3000013]', name: 'Fixture Miner' }, stat: 2 },
    { ckey: 'Bad Ckey', key: 'FixtureThree', inactivity: 10 }] });
  await drain();
  const home = shown(view());
  assert.match(home, /Map\s+Fixture map.*Round time\s+01:02.*Players\s+2.*Admins\s+1.*Season\s+Fixture season.*Saving/);
  assert.doesNotMatch(home, /Restarting/);
  assert.match(home, /Players \(3\).*Fixture Farmer\s+FixtureOne\s+Fixture field - 12, 7, 1 - Health 40\.5.*Fixture rank.*Unconscious.*Idle 15 min/);
  assert.match(home, /Fixture Miner.*Dead.*FixtureThree/);
  assert.equal(tappable('FixtureThree'), undefined, 'a player with nothing to look up is not a button');

  tappable('Fixture Miner').click();
  lookup({ region: 'north', action: 'inspect', args: { target: '[0x3000013]' } }, { error: 'Fixture not found.' }, 404);
  await drain();
  assert.match(shown(view()), /Fixture Miner.*Fixture not found\..*FixtureThree/, 'the error sits in the row that was tapped');
  assert.match(shown(view()), /Players \(3\)/, 'the page stays where it was');

  tappable('Fixture Farmer').click();
  lookup({ region: 'north', action: 'inspect', args: { target: 'ckey:fixtureone' } }, { result: { ...human, desc: 'Fixture description.', density: 1,
    loc: tile, area: 'Fixture field', contents: [pack, { type: '/obj/item/fixture', name: 'loose thing' }], contents_len: 5, ckey: 'fixtureone', stat: 0, health: 40.5, max_health: 100 } });
  await drain();
  lookup({ region: 'north', action: 'get_vars', args: { target: 'ckey:fixtureone' } }, { result: { target: human, vars: {
    zeta: null, alpha: 3, back: pack, job: { type: '/datum/job/fixture' }, title: 'Fixture text', empty: '',
    tools: { list_len: 9, truncated: true, list: [pack, 'spare', { list_len: 4 }] },
    skills: { list_len: 2, truncated: false, assoc: [['digging', 80], ['notes', { list_len: 0 }]] } } } });
  await drain();
  const object = shown(view());
  assert.match(object, /Back\s+Fixture North\s+Fixture Farmer/, 'the trail starts at the region');
  assert.match(object, /Fixture description\..*Location\s+12, 7, 1.*Area\s+Fixture field.*Player\s+fixtureone.*Health\s+40\.5 of 100.*Solid\s+Yes/);
  assert.doesNotMatch(object, /Inside/, 'standing on a map tile is the Location line');
  assert.match(object, /Contents \(5\).*fixture backpack.*loose thing.*Showing the first 2 of 5\./);
  assert.equal(tappable('loose thing'), undefined, 'an object without a reference is not a button');
  assert.match(object, /8 values\s+alpha\s+3\s+back\s+fixture backpack\s+\/obj\/item\/storage\/backpack\s+empty\s+""\s+job\s+\/datum\/job\/fixture/);
  assert.match(object, /skills\s+List of 2\s+"digging"\s+=\s+80\s+"notes"\s+=\s+Empty list\s+title\s+"Fixture text"/);
  assert.match(object, /tools\s+List of 9\s+fixture backpack.*"spare"\s+List of 4\s+Showing the first 3 of 9\.\s+zeta\s+null/);

  const filter = view().all(node => node.type === 'search')[0];
  filter.value = 'BACKPACK';
  filter.handlers.get('input')();
  assert.match(shown(view()), /2 of 8 values\s+back\s.*tools\s/);
  assert.doesNotMatch(shown(view()), /alpha|zeta|skills/);
  filter.value = 'no such value';
  filter.handlers.get('input')();
  assert.match(shown(view()), /0 of 8 values\s+No value matches\./);
  filter.value = '';
  filter.handlers.get('input')();

  // The Location line opens the map tile; a value opens the object it names; Back and the trail return.
  tappable('12, 7, 1').click();
  lookup({ region: 'north', action: 'inspect', args: { target: 'turf:12,7,1' } }, { result: { ...tile, contents: [human], contents_len: 1 } });
  await drain();
  lookup({ region: 'north', action: 'get_vars', args: { target: 'turf:12,7,1' } }, { error: 'Fixture busy.' }, 429);
  await drain();
  assert.match(shown(view()), /Fixture North\s+Fixture Farmer\s+grass.*Location\s+12, 7, 1.*Contents \(1\).*Values\s+Fixture busy\./);
  assert.equal(view().all(node => node.className === 'link').length, 0, 'a map tile does not link to itself');
  tappable('Back').click();
  assert.match(shown(view()), /8 values/, 'back shows the earlier view without asking again');
  assert.equal(requests.length, 0);

  view().all(node => node.handlers.has('click') && node.textContent.startsWith('fixture backpack') && node.className === 'link')[0].click();
  lookup({ region: 'north', action: 'inspect', args: { target: '[0x2001a44]' } }, { result: { ...pack, loc: human, contents: [], contents_len: 0 } });
  await drain();
  lookup({ region: 'north', action: 'get_vars', args: { target: '[0x2001a44]' } }, { result: { target: pack, vars: {} } });
  await drain();
  assert.match(shown(view()), /Inside\s+Fixture Farmer.*Contents \(0\)\s+Nothing inside\..*No values\./);

  // Refresh asks for the open object again.
  getElement('refresh').handlers.get('click')();
  lookup({ region: 'north', action: 'inspect', args: { target: '[0x2001a44]' } }, { error: 'Fixture North did not answer.' }, 502);
  await drain();
  assert.match(shown(view()), /Fixture North did not answer\..*fixture backpack/);

  tappable('Fixture North').click();
  assert.match(shown(view()), /Players \(3\)/, 'the trail goes straight back to the region');
  getElement('tab-board').click();
  assert.equal(getElement('op').hidden, true);
  assert.equal(getElement('board-page').hidden, false);
});

test('find checks what is typed, sends only valid details and shows results inline', async () => {
  await openOperator([{ id: 'north', name: 'Fixture North', stopped: 'Fixture lookups are off.' }, { id: 'south', name: 'Fixture South', stopped: null }]);
  // The first region that takes lookups is chosen.
  lookup({ region: 'south', action: 'status' }, { result: {} });
  lookup({ region: 'south', action: 'players' }, { result: { players: [] } });
  await drain();
  assert.match(shown(view()), /The world answered with no details\..*Players \(0\)\s+Nobody is connected\./);

  const input = id => view().find(id);
  const submit = () => view().all(node => node.handlers.has('submit'))[0].handlers.get('submit')({ preventDefault() {} });
  input('op-type').value = 'obj/Bad Type';
  submit();
  assert.match(shown(view()), /Type a path such as \/obj\/item/);
  assert.equal(requests.length, 0, 'a bad type is not sent');
  input('op-type').value = ' Obj/Structure/Engine/ ';
  input('op-level').value = '0';
  submit();
  assert.match(shown(view()), /Level is a whole number from 1 to 999\./);
  assert.equal(requests.length, 0);
  input('op-name').value = ' engine ';
  input('op-level').value = '2';
  submit();
  lookup({ region: 'south', action: 'find', args: { type: '/obj/structure/engine', name: 'engine', z: 2 } },
    { result: { results: [{ ref: '[0x2004001]', type: '/obj/structure/engine/fixture', name: 'fixture engine', x: 3, y: 4, z: 2 }], limited: 1, scan_capped: 0 } });
  await drain();
  assert.equal(input('op-type').value, '/obj/structure/engine');
  assert.match(shown(view()), /1 found\s+fixture engine\s+\/obj\/structure\/engine\/fixture\s+3, 4, 2.*Showing the first 1\./);
  assert.doesNotMatch(shown(view()), /Level is a whole number/);

  input('op-name').value = '';
  input('op-level').value = '';
  submit();
  lookup({ region: 'south', action: 'find', args: { type: '/obj/structure/engine' } }, { error: 'Fixture too large.' }, 409);
  await drain();
  assert.match(shown(view()), /Fixture too large\./);

  // A region whose lookups are off shows why and asks nothing.
  tappable('Fixture North').click();
  assert.match(shown(view()), /Fixture lookups are off\./);
  assert.doesNotMatch(shown(view()), /Players|Find/);
  assert.equal(requests.length, 0);
});
