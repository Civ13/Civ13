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
    this.attrs = {};
    this.classList = { add() {}, remove() {} };
    this.text = '';
  }
  get textContent() { return this.text + this.children.map(child => child.textContent).join(''); }
  set textContent(text) { this.text = text; this.children.length = 0; }
  get firstChild() { return this.children[0]; }
  find(id) { return this.id === id ? this : this.children.map(child => child.find(id)).find(Boolean); }
  addEventListener(type, callback) { this.handlers.set(type, callback); }
  setAttribute(name, value) { this.attrs[name] = String(value); }
  removeAttribute(name) { delete this.attrs[name]; }
  appendChild(child) { this.children.push(child); return child; }
  contains() { return false; }
  focus() {}
  getContext() { return { drawImage: image => { this.drawn = image; } }; }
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
const intervals = new Map();
const requests = [];
let timerId = 0;

function fetch(path, options) {
  if (path === '/api/prepare' || path === '/api/act' || path === '/api/operator') {
    assert.equal(options.method, 'POST');
    assert.equal(options.headers['Content-Type'], 'application/json');
  } else assert.ok(['/api/session', '/api/status', '/api/receipts'].includes(path));
  return new Promise((resolve, reject) => requests.push({ path, body: options.body ? JSON.parse(options.body) : null, respond(data, status = 200) {
    resolve({ ok: status < 400, status, text: async () => JSON.stringify(data) });
  }, fail() { reject(new Error('fixture network error')); } }));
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

// sheet: true gives the page a working confirm sheet; without it the browser's own confirm box answers yes.
// pictures: false is a browser that cannot decode a picture from its bytes.
function loadPanel({ sheet = false, pictures = true } = {}) {
  elements.clear();
  timers.clear();
  intervals.clear();
  requests.length = 0;
  if (sheet) {
    const dialog = getElement('confirm');
    dialog.showModal = () => { dialog.open = true; };
    dialog.close = () => { dialog.open = false; };
  }
  const panel = join(__dirname, '..', 'WebPanel', 'www', 'panel.js');
  vm.runInNewContext(fs.readFileSync(panel, 'utf8'), {
    document, fetch, navigator: {}, window: { addEventListener() {}, confirm: () => true,
      ...(pictures ? { atob, Blob, createImageBitmap: async blob => ({ width: 480, height: 480, bytes: blob.size, close() {} }) } : {}) },
    setInterval(callback, ms) { intervals.set(++timerId, callback); return timerId; },
    clearInterval(id) { intervals.delete(id); },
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

async function openOperator(regions = [{ id: 'north', name: 'Fixture North', stopped: null }], options) {
  loadPanel(options);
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
  assert.match(getElement('op-note').textContent, /^The world logs each lookup and change under this phone's name, Fixture\.$/);
  lookup({ region: 'north', action: 'status' }, { result: { players: 2, admins: 1, round_duration: '01:02', season: 'Fixture season',
    map: { title: 'Fixture map' }, persistence: { save_in_progress: 1, restart_busy: 0 } } });
  lookup({ region: 'north', action: 'players' }, { result: [
    { ckey: 'fixtureone', key: 'FixtureOne', inactivity: 9000, admin_rank: 'Fixture rank', mob: human, stat: 1, health: 40.5, area: 'Fixture field', agent_controlled: 0 },
    { ckey: 'Bad Ckey', key: 'FixtureTwo', inactivity: 10, mob: { ...human, ref: '[0x3000013]', name: 'Fixture Miner' }, stat: 2 },
    { ckey: 'Bad Ckey', key: 'FixtureThree', inactivity: 10 }] });
  lookup({ region: 'north', action: 'verbs' }, { region: 'north', verbs: [] });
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
  lookup({ region: 'south', action: 'verbs' }, { region: 'south', verbs: [] });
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

// ---- Operator page: changing one value ----

const engine = { ref: '[0x2000017]', type: '/obj/structure/engine/fixture', name: 'fixture engine', x: 3, y: 4, z: 2 };
const engineVars = { fuel: 5, label: 'Fixture text', owner: null, on: 0, ckey: 'fixtureone', x: 3, password: 'fixture', loc: tile,
  parts: { list_len: 2, list: [1, 2] }, notes: 'Fixture line one\nline two', long: 'x'.repeat(201) };
const token = 'c'.repeat(64);
const question = 'Change fuel on fixture engine in Fixture North from 5 to 7? The world logs it under this phone\'s name.';
const receipt = { id: 'fixture-change', device: 'Fixture', label: 'Set fuel on fixture engine', target: 'north', result: 'done',
  message: 'fuel is 7 now (was 5).', at: '2026-12-10T23:00:00Z', finished: '2026-12-10T23:00:01Z' };

const pencil = name => view().all(node => node.className === 'val-edit' && node.attrs['aria-label'] === 'Change ' + name)[0];
const editor = () => view().all(node => node.className === 'edit')[0];
const kindChip = text => editor().all(node => node.className === 'chip' && node.textContent === text)[0];
const pressed = () => editor().all(node => node.className === 'chip' && node.attrs['aria-pressed'] === 'true').map(node => node.textContent).join();
const typeValue = text => { const input = view().find('op-new-value'); input.value = text; input.handlers.get('input')(); };
const submit = () => editor().handlers.get('submit')({ preventDefault() {} });
const sheetOpen = () => getElement('confirm').open === true;
const changeBody = (name, value) => ({ action: 'change', region: 'north', target: '[0x2000017]', name, value });
const rowOf = name => shown(view().all(node => node.className === 'val' && node.all(inner => inner === pencil(name)).length)[0]);

// Opens the fixture engine's object view through Find, with a working confirm sheet.
async function openEngine(options = { sheet: true }, verbs = []) {
  await openOperator(undefined, options);
  lookup({ region: 'north', action: 'status' }, { result: {} });
  lookup({ region: 'north', action: 'players' }, { result: [] });
  lookup({ region: 'north', action: 'verbs' }, { region: 'north', verbs });
  await drain();
  view().find('op-type').value = '/obj/structure/engine';
  view().all(node => node.handlers.has('submit'))[0].handlers.get('submit')({ preventDefault() {} });
  lookup({ region: 'north', action: 'find', args: { type: '/obj/structure/engine' } }, { result: { results: [engine] } });
  await drain();
  tappable('fixture engine').click();
  lookup({ region: 'north', action: 'inspect', args: { target: '[0x2000017]' } }, { result: { ...engine, contents: [], contents_len: 0 } });
  await drain();
  lookup({ region: 'north', action: 'get_vars', args: { target: '[0x2000017]' } }, { result: { target: engine, vars: engineVars } });
  await drain();
}

test('only plain values the phone may set can be changed, and the editor checks what is typed before asking', async () => {
  await openEngine();
  const offered = Object.keys(engineVars).filter(name => pencil(name).hidden === false);
  assert.deepEqual(offered, ['fuel', 'label', 'owner', 'on'], 'no pencil for objects, lists, never-set names or text that cannot be typed back');
  assert.equal(editor(), undefined);

  pencil('fuel').click();
  assert.equal(view().find('op-new-value').value, '5', 'the editor starts from the value shown');
  assert.equal(pressed(), 'Number');
  for (const [typed, complaint] of [['seven', /Type a number, such as 7 or -0\.5\./], ['', /Type a number/], ['1e99', /That number is too large\./], [' 5 ', /It already has that value\./]]) {
    typeValue(typed);
    submit();
    assert.match(shown(editor()), complaint);
    assert.equal(requests.length, 0, 'nothing is sent for "' + typed + '"');
  }
  typeValue('7');
  assert.doesNotMatch(shown(editor()), /already has/, 'typing clears the complaint');
  submit();
  submit();
  assert.equal(requests.length, 1, 'a second tap while asking sends nothing');
  lookup(changeBody('fuel', 7), { error: 'fuel holds an object or a list, which the phone does not change.' }, 409);
  await drain();
  assert.match(shown(editor()), /fuel holds an object or a list, which the phone does not change\. Nothing was changed\./);
  assert.equal(sheetOpen(), false);

  // Text and nothing: the kind follows the value shown and can be switched.
  pencil('label').click();
  assert.equal(pressed(), 'Text');
  assert.equal(view().find('op-new-value').value, 'Fixture text');
  typeValue('7');
  submit();
  lookup(changeBody('label', '7'), { error: 'Fixture busy.' }, 429);
  await drain();
  kindChip('Number').click();
  submit();
  lookup(changeBody('label', 7), { error: 'Fixture busy.' }, 429);
  await drain();
  kindChip('Nothing').click();
  assert.equal(view().find('op-new-value').wrap.hidden, true);
  assert.doesNotMatch(shown(editor()), /Fixture busy/);
  submit();
  lookup(changeBody('label', null), { error: 'Fixture busy.' }, 429);
  await drain();
  assert.match(shown(editor()), /Fixture busy\. Nothing was changed\./);

  pencil('owner').click();
  assert.equal(pressed(), 'Nothing');
  submit();
  assert.match(shown(editor()), /It already has that value\./);
  kindChip('Text').click();
  submit();
  lookup(changeBody('owner', ''), { error: 'Fixture busy.' }, 429);
  await drain();
  editor().all(node => node.textContent === 'Cancel')[0].click();
  assert.equal(editor(), undefined, 'Cancel closes the editor');
  assert.equal(requests.length, 0);
});

test('a change is asked, confirmed once in the sheet and its receipt shown in the row', async () => {
  await openEngine();
  pencil('fuel').click();
  typeValue('7');
  submit();
  lookup(changeBody('fuel', 7), { confirmation: token, question, before: '5', after: '7', caution: true, expiresIn: 60 });
  await drain();
  assert.equal(sheetOpen(), true);
  assert.equal(getElement('confirm-title').textContent, 'Change fuel');
  assert.equal(getElement('confirm-question').textContent, question, 'the launcher\'s question is shown as sent');
  assert.match(shown(getElement('confirm-change')), /^\s*5\s+becomes 7$/);
  assert.equal(getElement('confirm-go').textContent, 'Confirm');
  assert.match(getElement('confirm-go').className, /caution/);
  assert.match(getElement('confirm-left').textContent, /^Confirm within (60|59) s$/);
  assert.equal(requests.length, 0, 'nothing is sent until Confirm');

  getElement('confirm-go').click();
  getElement('confirm-go').click();
  assert.equal(requests.length, 1, 'a second tap on Confirm sends nothing');
  assert.equal(getElement('confirm-go').disabled, true);
  // The answer is lost: the same confirmation can be sent again.
  requests.shift().fail();
  await drain();
  assert.equal(sheetOpen(), true);
  assert.match(getElement('confirm-error').textContent, /Try again - it cannot be sent twice\./);
  getElement('confirm-go').click();
  lookup({ action: 'confirm-change', confirmation: token }, receipt);
  await drain();
  assert.equal(sheetOpen(), false);
  assert.equal(editor(), undefined, 'the editor closes');
  assert.match(rowOf('fuel'), /fuel\s+5\s+Done\s+fuel is 7 now \(was 5\)\./);
  lookup({ region: 'north', action: 'get_vars', args: { target: '[0x2000017]', names: ['fuel'] } }, { result: { target: engine, vars: { fuel: 7 } } });
  await drain();
  assert.match(rowOf('fuel'), /fuel\s+7\s+Done\s+fuel is 7 now \(was 5\)\./, 'the row shows the value read back');
  assert.doesNotMatch(rowOf('fuel'), /Look again/);
  assert.match(getElement('receipts').textContent, /Set fuel on fixture engine.*Done.*fuel is 7 now/, 'the receipt is in Recent actions too');
  assert.equal(requests.length, 0);

  // Refused: the message as sent, the old value kept, and Look again reads just that value.
  pencil('fuel').click();
  assert.doesNotMatch(rowOf('fuel'), /Done/, 'opening the editor clears the last result');
  typeValue('9');
  submit();
  lookup(changeBody('fuel', 9), { confirmation: 'd'.repeat(64), question: 'Fixture question?', before: '7', after: '9', caution: true, expiresIn: 60 });
  await drain();
  getElement('confirm-go').click();
  lookup({ action: 'confirm-change', confirmation: 'd'.repeat(64) }, { ...receipt, id: 'fixture-refused', result: 'refused',
    message: 'Not changed: it is 6 now, not 7. Look again first.' });
  await drain();
  assert.match(rowOf('fuel'), /fuel\s+7\s+Refused\s+Not changed: it is 6 now, not 7\. Look again first\.\s+Look again/);
  assert.equal(requests.length, 0, 'a refused change does not read by itself');
  const look = view().all(node => node.textContent === 'Look again' && node.handlers.has('click'))[0];
  look.click();
  look.click();
  assert.equal(requests.length, 1);
  lookup({ region: 'north', action: 'get_vars', args: { target: '[0x2000017]', names: ['fuel'] } }, { result: { target: engine, vars: { fuel: 6 } } });
  await drain();
  assert.match(rowOf('fuel'), /fuel\s+6\s*$/, 'the row shows the value now and the old result is gone');

  // Unknown: said plainly, with the same offer.
  pencil('on').click();
  typeValue('1');
  submit();
  lookup(changeBody('on', 1), { confirmation: 'e'.repeat(64), question: 'Fixture question?', before: '0', after: '1', expiresIn: 60 });
  await drain();
  assert.doesNotMatch(getElement('confirm-go').className, /caution/);
  getElement('confirm-go').click();
  lookup({ action: 'confirm-change', confirmation: 'e'.repeat(64) }, { ...receipt, id: 'fixture-unknown', result: 'unknown',
    message: 'Sent, but it reads 0 now, not 1. The game may have changed it again.' });
  await drain();
  assert.match(rowOf('on'), /on\s+0\s+Unknown\s+Sent, but it reads 0 now, not 1\. The game may have changed it again\.\s+Look again/);
});

test('an expired confirmation changes nothing and the editor offers to ask again', async () => {
  await openEngine();
  pencil('fuel').click();
  typeValue('7');
  submit();
  lookup(changeBody('fuel', 7), { confirmation: token, question, before: '5', after: '7', caution: true, expiresIn: 60 });
  await drain();
  getElement('confirm-go').click();
  lookup({ action: 'confirm-change', confirmation: token }, { error: 'That confirmation has expired. Ask again.' }, 410);
  await drain();
  assert.equal(sheetOpen(), false);
  assert.match(shown(editor()), /That confirmation has expired, so nothing was changed\./);
  assert.equal(view().find('op-new-value').value, '7', 'what was typed is kept');
  const again = editor().all(node => node.textContent === 'Ask again')[0];
  assert.ok(again, 'the button offers to ask again');
  assert.match(rowOf('fuel'), /fuel\s+5/);
  submit();
  lookup(changeBody('fuel', 7), { confirmation: 'd'.repeat(64), question, before: '5', after: '7', caution: true, expiresIn: 0.001 });
  await drain();
  assert.equal(sheetOpen(), true);
  assert.equal(again.textContent, 'Change');

  // The sheet's own clock runs out before Confirm is tapped.
  await new Promise(resolve => setTimeout(resolve, 10));
  [...intervals.values()][0]();
  assert.equal(sheetOpen(), false);
  assert.equal(intervals.size, 0);
  assert.match(shown(editor()), /That confirmation has expired, so nothing was changed\./);
  assert.equal(again.textContent, 'Ask again');
  assert.equal(requests.length, 0);

  // Cancel in the sheet sends nothing and leaves the editor as it was.
  submit();
  lookup(changeBody('fuel', 7), { confirmation: 'e'.repeat(64), question, before: '5', after: '7', caution: true, expiresIn: 60 });
  await drain();
  getElement('confirm-cancel').click();
  assert.equal(sheetOpen(), false);
  assert.equal(requests.length, 0);
  assert.equal(view().find('op-new-value').value, '7');

  // Other refusals at Confirm are shown in the row as sent.
  submit();
  lookup(changeBody('fuel', 7), { confirmation: 'f'.repeat(64), question, before: '5', after: '7', caution: true, expiresIn: 60 });
  await drain();
  getElement('confirm-go').click();
  lookup({ action: 'confirm-change', confirmation: 'f'.repeat(64) }, { error: 'Fixture lookups are off.' }, 409);
  await drain();
  assert.equal(sheetOpen(), false);
  assert.match(shown(editor()), /Fixture lookups are off\. Nothing was changed\./);
});

test('without a confirm sheet the browser asks, and the receipt still lands in the row', async () => {
  await openEngine({ sheet: false });
  pencil('fuel').click();
  typeValue('7');
  submit();
  lookup(changeBody('fuel', 7), { confirmation: token, question, before: '5', after: '7', caution: true, expiresIn: 60 });
  await drain();
  lookup({ action: 'confirm-change', confirmation: token }, receipt);
  await drain();
  assert.match(rowOf('fuel'), /Done\s+fuel is 7 now \(was 5\)\./);
  lookup({ region: 'north', action: 'get_vars', args: { target: '[0x2000017]', names: ['fuel'] } }, { error: 'Fixture North did not answer.' }, 502);
  await drain();
  assert.match(rowOf('fuel'), /fuel\s+5\s+Done.*Fixture North did not answer\. The value shown may be out of date\./);
});

// ---- Operator page: admin verbs from the PC's list ----

const clean = { verb: 'cmd_admin_fixture_clean', label: 'Fixture clean', args: ['target'] };
const heal = { verb: 'cmd_admin_fixture_heal', label: 'Fixture heal', args: ['target', 'number'] };
const weather = { verb: 'fixture_weather', label: 'Fixture weather', args: ['text'] };
const toggle = { verb: 'fixture_toggle', label: 'Fixture toggle', args: [] };
const verbQuestion = 'Run Fixture heal (cmd_admin_fixture_heal) in Fixture North with ckey:bob, 5? The world logs it under this phone\'s name.';
const verbReceipt = { id: 'fixture-verb', device: 'Fixture', label: 'Run Fixture heal with ckey:bob, 5', target: 'north', result: 'done',
  message: 'Fixture output line one. ' + 'Fixture output goes on. '.repeat(12), at: '2026-12-10T23:00:00Z', finished: '2026-12-10T23:00:02Z' };

const verbRow = label => view().all(node => node.className === 'row' && node.handlers.has('click') && node.textContent.startsWith(label))[0];
const verbChip = label => view().all(node => node.className === 'chip' && node.handlers.has('click') && node.textContent === label)[0];
const arg = at => view().find('op-verb-arg-' + at);
const typeArg = (at, text) => { arg(at).value = text; arg(at).handlers.get('input')(); };
const runBody = (verb, args) => ({ action: 'run-verb', region: 'north', verb: verb.verb, args });

async function openVerbs(verbs, options = { sheet: true }) {
  await openOperator(undefined, options);
  lookup({ region: 'north', action: 'status' }, { result: {} });
  lookup({ region: 'north', action: 'players' }, { result: [] });
  lookup({ region: 'north', action: 'verbs' }, { region: 'north', verbs });
  await drain();
}

test('the operator page lists the verbs the PC chose, and says who chooses them when there are none', async () => {
  await openVerbs([clean, heal, weather, toggle, { verb: 'fixture_odd', label: 'Fixture odd', args: ['object'] }, { verb: 'bad name', label: 'Fixture bad', args: [] }]);
  const home = shown(view());
  assert.match(home, /Verbs\s+Fixture clean\s+cmd_admin_fixture_clean\s+Asks for a target\s+Fixture heal\s+cmd_admin_fixture_heal\s+Asks for a target, a number/);
  assert.match(home, /Fixture weather\s+fixture_weather\s+Asks for text\s+Fixture toggle\s+fixture_toggle\s+Find/);
  assert.doesNotMatch(home, /Fixture odd|Fixture bad/, 'a verb this page could not ask for is not offered');
  assert.doesNotMatch(home, /PC owner/);

  // Refresh asks again; an empty list is one plain line.
  getElement('refresh').handlers.get('click')();
  lookup({}, { regions: [{ id: 'north', name: 'Fixture North', stopped: null }] });
  await drain();
  lookup({ region: 'north', action: 'status' }, { result: {} });
  lookup({ region: 'north', action: 'players' }, { result: [] });
  lookup({ region: 'north', action: 'verbs' }, { region: 'north', verbs: [] });
  await drain();
  assert.match(shown(view()), /Verbs\s+The PC owner chooses which verbs a phone may run, in the launcher's Phone panel\.\s+Find/);
  assert.equal(verbRow('Fixture clean'), undefined);

  getElement('refresh').handlers.get('click')();
  lookup({}, { regions: [{ id: 'north', name: 'Fixture North', stopped: null }] });
  await drain();
  lookup({ region: 'north', action: 'status' }, { result: {} });
  lookup({ region: 'north', action: 'players' }, { result: [] });
  lookup({ region: 'north', action: 'verbs' }, { error: 'Fixture North did not answer.' }, 502);
  await drain();
  assert.match(shown(view()), /Verbs\s+Fixture North did not answer\.\s+Find/);
  assert.doesNotMatch(shown(view()), /PC owner/);
  assert.equal(requests.length, 0);
});

test('a verb\'s form checks each argument before asking and sends them in order', async () => {
  await openVerbs([clean, heal, weather, toggle]);
  verbRow('Fixture heal').click();
  assert.match(shown(editor()), /Target\s+A player as ckey:name or a map tile as turf:x,y,z\. For an object, open it and choose Fixture heal under Run on this\.\s+Number\s+Cancel\s+Run/);
  submit();
  assert.match(shown(editor()), /Target: Type a player as ckey:name, a map tile as turf:x,y,z or an object reference such as \[0x2000017\]\./);
  for (const typed of ['bob', 'ckey:', 'ckey:bad_name', 'turf:1,2', 'turf:0,2,3', '0x2000017']) {
    typeArg(0, typed);
    submit();
    assert.match(shown(editor()), /Target: Type a player/, typed);
  }
  typeArg(0, ' CKEY:Bob ');
  assert.doesNotMatch(shown(editor()), /Type a player/, 'typing clears the complaint');
  for (const [typed, complaint] of [['', /Number: Type a number, such as 7 or -0\.5\./], ['five', /Number: Type a number/], ['1e99', /Number: That number is too large\./]]) {
    typeArg(1, typed);
    submit();
    assert.match(shown(editor()), complaint);
  }
  assert.equal(requests.length, 0, 'nothing is sent until every argument is right');
  typeArg(1, '5');
  submit();
  submit();
  verbRow('Fixture toggle').click();
  assert.equal(requests.length, 1, 'a second tap while asking sends nothing');
  lookup(runBody(heal, ['ckey:bob', 5]), { error: 'Fixture North does not offer cmd_admin_fixture_heal to the phone panel.' }, 403);
  await drain();
  assert.match(shown(editor()), /Fixture North does not offer cmd_admin_fixture_heal to the phone panel\. Nothing was run\./);
  assert.equal(sheetOpen(), false);
  typeArg(0, 'turf:012,7,1');
  typeArg(1, '-0,5');
  submit();
  lookup(runBody(heal, ['turf:12,7,1', -0.5]), { error: 'Fixture busy.' }, 429);
  await drain();
  typeArg(0, '[0x2000017]');
  submit();
  lookup(runBody(heal, ['[0x2000017]', -0.5]), { error: 'Fixture busy.' }, 429);
  await drain();

  // Text: something on one line, 200 characters at most. One form is open at a time.
  verbRow('Fixture weather').click();
  assert.equal(view().all(node => node.className === 'edit').length, 1);
  assert.doesNotMatch(shown(editor()), /Fixture busy|Target/);
  for (const [typed, complaint] of [['', /^.*Type some text\./], ['   ', /Type some text\./], ['x'.repeat(201), /Text can be 200 characters at most\./], ['one\ntwo', /Text cannot have line breaks\./]]) {
    typeArg(0, typed);
    submit();
    assert.match(shown(editor()), complaint);
    assert.doesNotMatch(shown(editor()), /Text: /, 'a form with one field does not name it');
  }
  assert.equal(requests.length, 0);
  typeArg(0, 'Fixture rain');
  submit();
  lookup(runBody(weather, ['Fixture rain']), { error: 'Fixture busy.' }, 429);
  await drain();
  editor().all(node => node.textContent === 'Cancel')[0].click();
  assert.equal(editor(), undefined, 'Cancel closes the form');

  // A verb with nothing to type asks at once; its error sits in its row.
  verbRow('Fixture toggle').click();
  verbRow('Fixture toggle').click();
  assert.equal(editor(), undefined);
  assert.equal(requests.length, 1);
  lookup(runBody(toggle, []), { error: 'That verb is not on the PC\'s list for the phone.' }, 403);
  await drain();
  assert.match(shown(view()), /Fixture toggle\s+fixture_toggle\s+That verb is not on the PC's list for the phone\. Nothing was run\./);
  assert.equal(requests.length, 0);
});

test('a verb is confirmed once in the sheet with the launcher\'s question, and its receipt shows the world\'s output', async () => {
  await openVerbs([clean, heal]);
  verbRow('Fixture heal').click();
  typeArg(0, 'ckey:bob');
  typeArg(1, '5');
  submit();
  lookup(runBody(heal, ['ckey:bob', 5]), { confirmation: token, question: verbQuestion, expiresIn: 60, caution: true });
  await drain();
  assert.equal(sheetOpen(), true);
  assert.equal(getElement('confirm-title').textContent, 'Fixture heal');
  assert.equal(getElement('confirm-question').textContent, verbQuestion, 'the launcher\'s question is shown as sent');
  assert.equal(getElement('confirm-change').hidden, true);
  assert.equal(getElement('confirm-go').textContent, 'Run');
  assert.match(getElement('confirm-go').className, /caution/);
  assert.match(getElement('confirm-left').textContent, /^Confirm within (60|59) s$/);
  assert.equal(requests.length, 0, 'nothing is sent until Run');

  getElement('confirm-go').click();
  getElement('confirm-go').click();
  assert.equal(requests.length, 1, 'a second tap sends nothing');
  requests.shift().fail();
  await drain();
  assert.equal(sheetOpen(), true);
  assert.match(getElement('confirm-error').textContent, /Try again - it cannot be sent twice\./);
  getElement('confirm-go').click();
  lookup({ action: 'confirm-verb', confirmation: token }, verbReceipt);
  await drain();
  assert.equal(sheetOpen(), false);
  assert.equal(editor(), undefined, 'the form closes');
  const said = shown(view());
  assert.match(said, /Fixture heal\s+cmd_admin_fixture_heal\s+Asks for a target, a number\s+Done\s+Run Fixture heal with ckey:bob, 5\s+Fixture output line one\./);
  assert.ok(said.includes(verbReceipt.message.trim()), 'the whole output is shown');
  assert.match(getElement('receipts').textContent, /Run Fixture heal with ckey:bob, 5.*Done.*Fixture output line one/, 'the receipt is in Recent actions too');
  assert.equal(requests.length, 0);

  // Failed and refused say what the launcher said; opening the form again clears the old result.
  for (const [result, word, message] of [['failed', 'Failed', 'It stopped with an error: fixture runtime.'], ['refused', 'Refused', 'Not run: Fixture North did not answer.'],
    ['unknown', 'Unknown', 'Still running in the world after 10 seconds. It may be waiting for an answer on screen; check on the PC.']]) {
    verbRow('Fixture heal').click();
    assert.doesNotMatch(shown(view()), /Fixture output|fixture runtime|did not answer/);
    typeArg(0, 'ckey:bob');
    typeArg(1, '5');
    submit();
    lookup(runBody(heal, ['ckey:bob', 5]), { confirmation: 'd'.repeat(64), question: verbQuestion, expiresIn: 60, caution: true });
    await drain();
    getElement('confirm-go').click();
    lookup({ action: 'confirm-verb', confirmation: 'd'.repeat(64) }, { ...verbReceipt, id: 'fixture-' + result, result, message });
    await drain();
    assert.ok(shown(view()).replace(/\s+/g, ' ').includes(word + ' Run Fixture heal with ckey:bob, 5 ' + message), result);
  }
  assert.equal(requests.length, 0);
});

test('an expired verb confirmation runs nothing and offers to ask again', async () => {
  await openVerbs([heal, toggle]);
  verbRow('Fixture heal').click();
  typeArg(0, 'ckey:bob');
  typeArg(1, '5');
  submit();
  lookup(runBody(heal, ['ckey:bob', 5]), { confirmation: token, question: verbQuestion, expiresIn: 60, caution: true });
  await drain();
  getElement('confirm-go').click();
  lookup({ action: 'confirm-verb', confirmation: token }, { error: 'That confirmation has expired. Ask again.' }, 410);
  await drain();
  assert.equal(sheetOpen(), false);
  assert.match(shown(editor()), /That confirmation has expired, so nothing was run\./);
  assert.equal(arg(0).value, 'ckey:bob', 'what was typed is kept');
  const again = editor().all(node => node.textContent === 'Ask again')[0];
  assert.ok(again, 'the button offers to ask again');
  submit();
  lookup(runBody(heal, ['ckey:bob', 5]), { confirmation: 'd'.repeat(64), question: verbQuestion, expiresIn: 0.001, caution: true });
  await drain();
  assert.equal(sheetOpen(), true);
  assert.equal(again.textContent, 'Run');

  // The sheet's own clock runs out before Run is tapped.
  await new Promise(resolve => setTimeout(resolve, 10));
  [...intervals.values()][0]();
  assert.equal(sheetOpen(), false);
  assert.equal(intervals.size, 0);
  assert.match(shown(editor()), /That confirmation has expired, so nothing was run\./);
  assert.equal(requests.length, 0);

  // Cancel in the sheet sends nothing; another refusal at Run is shown as sent.
  submit();
  lookup(runBody(heal, ['ckey:bob', 5]), { confirmation: 'e'.repeat(64), question: verbQuestion, expiresIn: 60 });
  await drain();
  assert.doesNotMatch(getElement('confirm-go').className, /caution/);
  getElement('confirm-cancel').click();
  assert.equal(sheetOpen(), false);
  assert.equal(requests.length, 0);
  submit();
  lookup(runBody(heal, ['ckey:bob', 5]), { confirmation: 'f'.repeat(64), question: verbQuestion, expiresIn: 60 });
  await drain();
  getElement('confirm-go').click();
  lookup({ action: 'confirm-verb', confirmation: 'f'.repeat(64) }, { error: 'That verb is no longer on the PC\'s list for the phone.' }, 403);
  await drain();
  assert.match(shown(editor()), /That verb is no longer on the PC's list for the phone\. Nothing was run\./);

  // A verb without a form says where to tap again.
  verbRow('Fixture toggle').click();
  lookup(runBody(toggle, []), { confirmation: 'a'.repeat(64), question: 'Fixture question?', expiresIn: 60, caution: true });
  await drain();
  getElement('confirm-go').click();
  lookup({ action: 'confirm-verb', confirmation: 'a'.repeat(64) }, { error: 'That confirmation has expired. Ask again.' }, 410);
  await drain();
  assert.match(shown(view()), /Fixture toggle\s+fixture_toggle\s+That confirmation has expired, so nothing was run\. Tap Fixture toggle to ask again\./);
});

test('an object offers the verbs that take one target, already filled in with that object', async () => {
  await openEngine({ sheet: true }, [clean, heal, weather, toggle, { verb: 'fixture_swap', label: 'Fixture swap', args: ['target', 'target'] }]);
  assert.match(shown(view()), /Reference\s+\[0x2000017\]\s+View around this\s+Radius\s+7\s+4\s+2\s+Take picture\s+Run on this\s+Fixture clean\s+Fixture heal\s+Contents \(0\)/);
  assert.equal(verbChip('Fixture weather'), undefined, 'a verb without a target is not offered on an object');
  assert.equal(verbChip('Fixture swap'), undefined, 'a verb with two targets is not offered on an object');
  assert.equal(verbChip('Fixture clean').attrs['aria-label'], 'Run Fixture clean on fixture engine');

  // One target and nothing else: the question comes at once.
  verbChip('Fixture clean').click();
  verbChip('Fixture clean').click();
  assert.equal(requests.length, 1);
  assert.equal(view().all(node => node.className === 'edit').length, 0);
  lookup(runBody(clean, ['[0x2000017]']), { confirmation: token, question: 'Fixture question?', expiresIn: 60, caution: true });
  await drain();
  assert.equal(getElement('confirm-question').textContent, 'Fixture question?');
  getElement('confirm-go').click();
  lookup({ action: 'confirm-verb', confirmation: token }, { ...verbReceipt, label: 'Run Fixture clean with [0x2000017]', message: 'Done.' });
  await drain();
  assert.match(shown(view()), /Run on this\s+Fixture clean\s+Fixture heal\s+Done\s+Run Fixture clean with \[0x2000017\]\s+Done\.\s+Contents/);
  lookup({ region: 'north', action: 'get_vars', args: { target: '[0x2000017]' } }, { result: { target: engine, vars: { ...engineVars, fuel: 9 } } });
  await drain();
  assert.match(rowOf('fuel'), /fuel\s+9/, 'the values are read again after a verb ran on the object');
  assert.match(shown(view()), /Run Fixture clean with \[0x2000017\]/, 'the receipt stays');

  // More to type: the form names the object and asks only for the rest.
  verbChip('Fixture heal').click();
  assert.doesNotMatch(shown(view()), /Run Fixture clean with/, 'choosing another verb clears the last result');
  const form = view().all(node => node.className === 'edit')[0];
  assert.match(shown(form), /^\s*Fixture heal runs on fixture engine\.\s+Number\s+Cancel\s+Run\s*$/);
  assert.equal(arg(0), undefined, 'the target is not typed');
  form.handlers.get('submit')({ preventDefault() {} });
  assert.match(shown(form), /Type a number, such as 7 or -0\.5\./);
  assert.equal(requests.length, 0);
  typeArg(1, '5');
  form.handlers.get('submit')({ preventDefault() {} });
  lookup(runBody(heal, ['[0x2000017]', 5]), { error: 'Fixture busy.' }, 429);
  await drain();
  assert.match(shown(form), /Fixture busy\. Nothing was run\./);

  // An expired confirmation on a chip is said under the chips.
  verbChip('Fixture clean').click();
  lookup(runBody(clean, ['[0x2000017]']), { confirmation: 'd'.repeat(64), question: 'Fixture question?', expiresIn: 60, caution: true });
  await drain();
  getElement('confirm-go').click();
  lookup({ action: 'confirm-verb', confirmation: 'd'.repeat(64) }, { error: 'That confirmation has expired. Ask again.' }, 410);
  await drain();
  assert.match(shown(view()), /Run on this\s+Fixture clean\s+Fixture heal\s+That confirmation has expired, so nothing was run\. Tap Fixture clean to ask again\.\s+Contents/);
  assert.equal(requests.length, 0);
});

test('without a confirm sheet the browser asks before a verb runs', async () => {
  await openVerbs([toggle], { sheet: false });
  verbRow('Fixture toggle').click();
  lookup(runBody(toggle, []), { confirmation: token, question: 'Fixture question?', expiresIn: 60, caution: true });
  await drain();
  lookup({ action: 'confirm-verb', confirmation: token }, { ...verbReceipt, label: 'Run Fixture toggle', message: 'Done.' });
  await drain();
  assert.match(shown(view()), /Fixture toggle\s+fixture_toggle\s+Done\s+Run Fixture toggle\s+Done\./);
});

const lookPart = () => view().all(node => node.className === 'look')[0];
const lookGo = () => lookPart().all(node => node.className === 'act look-go')[0];
const radiusChip = radius => lookPart().all(node => node.className === 'chip' && node.textContent === String(radius))[0];
const picture = () => lookPart().all(node => node.className === 'look-pic')[0];
const viewBody = (target, radius) => ({ action: 'view', region: 'north', target, radius });
const png = Buffer.from('fixture picture').toString('base64');

test('an object, a player and a map tile offer a picture of the view around them, taken one at a time', async () => {
  await openEngine();
  assert.match(shown(lookPart()), /^\s*View around this\s+Radius\s+7\s+4\s+2\s+Take picture\s*$/);
  assert.equal(radiusChip(7).attrs['aria-pressed'], 'true', 'the widest view is chosen first');
  assert.equal(requests.length, 0, 'no picture is asked for until the button is tapped');

  lookGo().click();
  assert.match(shown(lookPart()), /Taking picture\.\.\.\s+Taking the picture\. This can take a few seconds\./);
  assert.equal(lookGo().attrs['aria-busy'], 'true');
  assert.equal(lookGo().attrs['aria-disabled'], 'true');
  lookGo().click();
  radiusChip(2).click();
  assert.equal(requests.length, 1, 'a second tap while the picture is being taken asks for nothing');
  lookup(viewBody('[0x2000017]', 7), { region: 'north', target: '[0x2000017]', name: 'fixture engine', radius: 7, png });
  await drain();
  await drain();
  assert.match(shown(lookPart()), /^\s*View around this\s+Radius\s+7\s+4\s+2\s+Take again\s+fixture engine\s+Radius 7 - Taken \S.*?\s*$/);
  assert.equal(picture().width, 480);
  assert.equal(picture().drawn.bytes, 'fixture picture'.length, 'the picture is drawn from the bytes the launcher sent');
  assert.equal(picture().attrs['aria-label'], 'View around fixture engine, radius 7');
  assert.equal(lookGo().attrs['aria-busy'], undefined);

  // Another radius is asked for on the next tap; the old picture stays up while the new one is taken and when it fails.
  radiusChip(4).click();
  assert.equal(radiusChip(4).attrs['aria-pressed'], 'true');
  assert.equal(requests.length, 0, 'choosing a radius alone asks for nothing');
  lookGo().click();
  assert.match(shown(lookPart()), /Taking picture\.\.\..*fixture engine\s+Radius 7 - Taken/);
  lookup(viewBody('[0x2000017]', 4), { error: 'Too many pictures from this phone. Wait a minute.' }, 429);
  await drain();
  assert.match(shown(lookPart()), /Take again\s+fixture engine\s+Radius 7 - Taken \S.*?\s+Too many pictures from this phone\. Wait a minute\.\s*$/);
  const failed = lookPart().all(node => node.className === 'error')[0];
  assert.equal(failed.attrs.role, 'alert');

  // Reading the object again keeps the picture; the next try clears the error.
  getElement('refresh').handlers.get('click')();
  lookup({ region: 'north', action: 'inspect', args: { target: '[0x2000017]' } }, { result: { ...engine, contents: [], contents_len: 0 } });
  await drain();
  lookup({ region: 'north', action: 'get_vars', args: { target: '[0x2000017]' } }, { result: { target: engine, vars: engineVars } });
  await drain();
  assert.match(shown(lookPart()), /fixture engine\s+Radius 7 - Taken/);
  lookGo().click();
  assert.doesNotMatch(shown(lookPart()), /Too many pictures/);
  lookup(viewBody('[0x2000017]', 4), { region: 'north', target: '[0x2000017]', name: 'fixture engine', radius: 4, png });
  await drain();
  await drain();
  assert.match(shown(lookPart()), /fixture engine\s+Radius 4 - Taken \S.*?\s*$/);

  // A map tile is asked for by its place, and the launcher's name for it is the caption.
  tappable('3, 4, 2').click();
  lookup({ region: 'north', action: 'inspect', args: { target: 'turf:3,4,2' } }, { result: { ...tile, x: 3, y: 4, z: 2, contents: [], contents_len: 0 } });
  await drain();
  lookup({ region: 'north', action: 'get_vars', args: { target: 'turf:3,4,2' } }, { result: { target: tile, vars: {} } });
  await drain();
  assert.match(shown(lookPart()), /^\s*View around this\s+Radius\s+7\s+4\s+2\s+Take picture\s*$/, 'each object has its own picture');
  radiusChip(2).click();
  lookGo().click();
  lookup(viewBody('turf:3,4,2', 2), { region: 'north', target: 'turf:3,4,2', name: '3, 4, 2', radius: 2, png });
  await drain();
  await drain();
  assert.match(shown(lookPart()), /Take again\s+3, 4, 2\s+Radius 2 - Taken/);
});

test('a picture that cannot be taken or shown says why in the page\'s error line', async () => {
  await openOperator();
  lookup({ region: 'north', action: 'status' }, { result: {} });
  lookup({ region: 'north', action: 'players' }, { result: [{ ckey: 'fixtureone', key: 'FixtureOne', mob: human }] });
  lookup({ region: 'north', action: 'verbs' }, { region: 'north', verbs: [] });
  await drain();
  tappable('Fixture Farmer').click();
  lookup({ region: 'north', action: 'inspect', args: { target: 'ckey:fixtureone' } }, { result: { ...human, job: { type: '/datum/job/fixture', ref: '[0x21000001]', name: 'Fixture job' }, contents: [], contents_len: 0 } });
  await drain();
  lookup({ region: 'north', action: 'get_vars', args: { target: 'ckey:fixtureone' } }, { result: { target: human, vars: { job: { type: '/datum/job/fixture', ref: '[0x21000001]', name: 'Fixture job' } } } });
  await drain();

  lookGo().click();
  lookup(viewBody('ckey:fixtureone', 7), { error: 'Fixture renderer is not installed on the PC.' }, 503);
  await drain();
  assert.match(shown(lookPart()), /^\s*View around this\s+Radius\s+7\s+4\s+2\s+Take picture\s+Fixture renderer is not installed on the PC\.\s*$/);
  assert.equal(picture(), undefined, 'no empty frame is left behind');
  assert.equal(lookGo().attrs['aria-disabled'], undefined, 'the button works again');

  lookGo().click();
  lookup(viewBody('ckey:fixtureone', 7), { region: 'north', target: 'ckey:fixtureone', name: 'Fixture Farmer', radius: 7, png: 'not a picture!' });
  await drain();
  assert.match(shown(lookPart()), /Take picture\s+The world sent an answer this page does not understand\.\s*$/);

  lookGo().click();
  const slow = requests.shift();
  assert.deepEqual(slow.body, viewBody('ckey:fixtureone', 7));
  slow.fail();
  await drain();
  assert.match(shown(lookPart()), /Take picture\s+Can't reach the launcher/);

  // Something that is not on the map has no picture to take.
  tappable('Fixture job').click();
  lookup({ region: 'north', action: 'inspect', args: { target: '[0x21000001]' } }, { result: { type: '/datum/job/fixture', ref: '[0x21000001]', name: 'Fixture job', contents: [], contents_len: 0 } });
  await drain();
  assert.equal(lookPart(), undefined);
});

test('a browser that cannot draw the picture says so', async () => {
  await openEngine({ sheet: true, pictures: false });
  lookGo().click();
  lookup(viewBody('[0x2000017]', 7), { region: 'north', target: '[0x2000017]', name: 'fixture engine', radius: 7, png });
  await drain();
  await drain();
  assert.match(shown(lookPart()), /Take picture\s+This browser could not show the picture\.\s*$/);
});

test('a picture the launcher is still drawing is asked for again until it is ready', async () => {
  await openEngine();
  const job = '0123456789abcdef0123456789abcdef';
  lookGo().click();
  lookup(viewBody('[0x2000017]', 7), { job, pending: true });
  await drain();
  assert.match(shown(lookPart()), /Taking the picture\./, 'still waiting while the launcher draws');
  const wait = [...timers].find(([, timer]) => timer.ms === 1500);
  assert.ok(wait, 'the page asks again shortly');
  timers.delete(wait[0]);
  wait[1].callback();
  lookup({ action: 'view-result', job }, { job, pending: true });
  await drain();
  const again = [...timers].find(([, timer]) => timer.ms === 1500);
  timers.delete(again[0]);
  again[1].callback();
  lookup({ action: 'view-result', job }, { region: 'north', target: '[0x2000017]', name: 'fixture engine', radius: 7, png });
  await drain();
  await drain();
  assert.match(shown(lookPart()), /Take again\s+fixture engine\s+Radius 7 - Taken/);

  lookGo().click();
  lookup(viewBody('[0x2000017]', 7), { job, pending: true });
  await drain();
  const third = [...timers].find(([, timer]) => timer.ms === 1500);
  timers.delete(third[0]);
  third[1].callback();
  lookup({ action: 'view-result', job }, { error: 'That picture is gone. Take it again.' }, 410);
  await drain();
  assert.match(shown(lookPart()), /That picture is gone\. Take it again\.\s*$/);
});
