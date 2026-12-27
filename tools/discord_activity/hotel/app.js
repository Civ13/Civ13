// The page of Hotel Delphine that Discord opens: checks a guest in, follows the room they are in, and turns taps into
// what they do. The room itself is drawn in room.js.
import { Painter } from './paint.js';
import { Art, project, Room, turnedOnce } from './room.js';

const $ = id => document.getElementById(id), sleep = ms => new Promise(r => setTimeout(r, ms));
const canvas = $('view'), QUIET = "The hotel isn't answering. Trying again.";
const signin = $('signin'), signinLink = $('signin-link');

// The handshake of Discord's Embedded App SDK: without it Discord keeps its loading screen up.
const params = new URLSearchParams(location.search), frame = params.get('frame_id'), inDiscord = Boolean(frame && window.parent !== window);
if (inDiscord) {
  const hello = { v: 1, encoding: 'json', client_id: document.querySelector('script[data-application]').dataset.application, frame_id: frame, ...(params.get('platform') === 'desktop' ? { sdk_version: '2.5.0' } : {}) };
  (window.parent.opener ?? window.parent).postMessage([0, hello], document.referrer || '*');
}

for (const link of document.querySelectorAll('a[href]')) {
  const raw = link.getAttribute('href');
  if (raw === '../') {
    const next = new URLSearchParams(location.search);
    next.set('view', 'hub');
    link.href = `../?${next.toString()}`;
  } else {
    link.href += location.search; // Discord's own parameters go along, for the next page's handshake
  }
}

// ---- The service ----

async function ask(path, body, signal) {
  const response = await fetch(`/api/hotel/${path}`, body ? { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) } : { signal });
  const answer = await response.json().catch(() => ({}));
  if (response.status === 401 && !inDiscord) showSignIn(answer);
  return { status: response.status, ...(response.ok ? answer : { error: 'failed', message: QUIET, ...answer }) };
}

/** Shows the browser sign-in prompt in the entry card. */
function showSignIn(answer) {
  if (!signin || inDiscord) return;
  if (signinLink && answer.login) signinLink.href = `${answer.login}?next=${encodeURIComponent(location.pathname)}`;
  $('entry').hidden = false;
  $('top').hidden = $('bar').hidden = true;
  shut();
  $('entry-said').textContent = answer.message ?? QUIET;
  signin.hidden = false;
  $('name').hidden = true;
  $('entry').querySelector('button.main').hidden = true;
  $('entry').querySelector('label').hidden = true;
}

/** Does something in the hotel, and says why when it can't be done. */
async function act(what, more = {}) {
  const answer = await ask('do', { do: what, ...more }).catch(() => ({ error: 'offline', message: QUIET }));
  if (answer.error === 'absent') { leave(answer.message); return answer; }
  if (answer.status === 401 && !inDiscord) { leave(answer.message); showSignIn(answer); return answer; }
  if (answer.said ?? answer.message) toast(answer.said ?? answer.message);
  return answer;
}

let toasting = 0;
function toast(text) {
  $('toast').textContent = text;
  $('toast').classList.add('on');
  clearTimeout(toasting);
  toasting = setTimeout(() => $('toast').classList.remove('on'), 2600);
}

// ---- Checking in ----

let painter = null, art = null, room = null, lists = null, me = null, following = null, zoom = 1, arranging = false;
const muted = new Set(), history = [], names = new Map();
const launcherWebView = typeof window !== 'undefined' ? window.chrome?.webview ?? null : null;
let lastLauncherState = '';

function notifyLauncher(force = false) {
  if (!launcherWebView || typeof launcherWebView.postMessage !== 'function') return;
  const payload = {
    type: 'state',
    tab: 'page',
    gameId: 'hotel',
    gameName: 'Hotel Delphine',
    land: room?.id || 'hotel',
    playing: Boolean(me),
    joinUrl: null,
  };
  const encoded = JSON.stringify(payload);
  if (!force && encoded === lastLauncherState) return;
  lastLauncherState = encoded;
  try { launcherWebView.postMessage(payload); } catch { /* host closed */ }
}

if (launcherWebView && typeof launcherWebView.addEventListener === 'function') {
  launcherWebView.addEventListener('message', event => {
    if (event?.data?.type === 'launcher_hello') notifyLauncher(true);
  });
}
notifyLauncher();

try { painter = new Painter(canvas); painter.begin([18, 30, 36], { x: 0, y: 0, scale: 1 }); }
catch { $('entry-said').textContent = "This device can't draw the hotel. Try another one."; $('entry').querySelector('button').disabled = true; }

const ready = painter && (async () => {
  for (;;) {
    const answer = await ask('start').catch(() => ({ message: QUIET }));
    if (answer.things) { lists = answer; break; }
    if (answer.status === 401 && !inDiscord) { showSignIn(answer); return; }
    $('entry-said').textContent = answer.message ?? QUIET;
    await sleep(2000);
  }
  $('entry-said').textContent = '';
  art = new Art(painter, ask);
  art.start(lists);
  room = new Room(painter, art);
  room.kinds = lists.kinds;
  for (const [box, all, prefix] of [['dances', lists.dances, 'dance:'], ['gestures', lists.gestures, '']]) $(box).append(...all.map((name, i) => {
    const button = document.createElement('button');
    button.textContent = name[0].toUpperCase() + name.slice(1);
    button.dataset.name = name;
    if (i < 10) button.append(Object.assign(document.createElement('kbd'), { textContent: (i + 1) % 10 }));
    button.onclick = () => prefix ? act('dance', guest()?.doing === `dance:${name}` ? {} : { name }) : act('gesture', { name });
    return button;
  }));
  requestAnimationFrame(tick);
})();

try { $('name').value = localStorage.getItem('hotel-name') ?? ''; } catch { /* Discord may not let the page keep anything */ }
$('entry').addEventListener('submit', async event => {
  event.preventDefault();
  if (!painter) return;
  await ready;
  const name = $('name').value.trim(), answer = await ask('do', { do: 'enter', name }).catch(() => ({ message: QUIET }));
  if (!answer.me) { $('entry-said').textContent = answer.said ?? answer.message ?? QUIET; return; }
  try { localStorage.setItem('hotel-name', name); } catch { /* as above */ }
  me = answer.me;
  $('entry').hidden = true;
  $('top').hidden = $('bar').hidden = false;
  document.activeElement?.blur();
  notifyLauncher();
  follow(answer.room);
});

function leave(message) {
  following?.abort();
  me = null;
  notifyLauncher();
  $('entry').hidden = false;
  $('top').hidden = $('bar').hidden = true;
  shut();
  $('entry-said').textContent = message;
}

const guest = () => room?.guests.get(me);

// ---- Following the room ----

async function follow(id) {
  following?.abort();
  const mine = following = new AbortController();
  let got = 0;
  room.id = id;
  room.pan = null;
  notifyLauncher();
  while (following === mine) {
    let news;
    try { news = await ask(`room?id=${encodeURIComponent(id)}&got=${got}`, null, mine.signal); }
    catch { if (mine.signal.aborted) return; news = { message: QUIET }; }
    if (following !== mine) return;
    if (news.status === 401 && !inDiscord) { leave(news.message); showSignIn(news); return; }
    if (!news.number) { toast(news.message ?? QUIET); await sleep(1500); continue; }
    got = news.number;
    room.take(news, heard);
    if (me && !room.guests.has(me)) { leave('You were away for a while. Check in again.'); return; }
    refresh();
  }
}

/** What the page itself shows of an event. */
function heard(what, id, text) {
  if (what === 'whole') { for (const bubble of bubbles.splice(0)) bubble.box.remove(); settled = false; if (!room.plan.arrange) arrange(false); }
  if (what === 'say') say(room.guests.get(id), text);
}

function refresh() {
  const count = room.guests.size, doing = guest()?.doing;
  $('room-name').textContent = room.plan.name;
  $('room-count').textContent = count === 1 ? '1 guest' : `${count} guests`;
  $('arrange-open').hidden = !room.plan.arrange;
  for (const button of $('dances').children) button.setAttribute('aria-pressed', doing === `dance:${button.dataset.name}`);
  if (!$('card').hidden) card(room.guests.get(room.chosen));
}

// ---- Bubbles, newest lowest ----

const bubbles = [];
const COLORS = ['#b84a36', '#2f6468', '#7a4a86', '#8a6416', '#2f5f9a', '#4f6f2a', '#9a3f68', '#5a4a3a'];
function say(who, text) {
  if (!who) return;
  const color = COLORS[who.id % COLORS.length], write = box => {
    const name = document.createElement('b');
    name.textContent = who.name;
    name.style.color = color;
    box.append(name, text);
    return box;
  };
  if (muted.has(who.id)) return;
  $('panel-history').querySelector('.none')?.remove();
  const low = $('panel').scrollHeight - $('panel').scrollTop - $('panel').clientHeight < 40;
  history.push($('panel-history').appendChild(write(document.createElement('li'))));
  if (history.length > 200) history.shift().remove();
  if (low) $('panel').scrollTop = $('panel').scrollHeight;
  const box = write(document.createElement('div'));
  box.className = 'bubble';
  $('bubbles').append(box);
  bubbles.unshift({ who, box, until: performance.now() + 5000 + text.length * 60, width: box.offsetWidth, height: box.offsetHeight, y: null });
  while (bubbles.length > 14) bubbles.pop().box.remove();
}

function layBubbles(now, spent) {
  const dpr = canvas.width / innerWidth, placed = [], top = 62;
  for (let i = bubbles.length - 1; i >= 0; i--) if (now > bubbles[i].until + 400) bubbles.splice(i, 1)[0].box.remove();
  for (const bubble of bubbles) {
    const [sx, sy] = bubble.who.seen ?? project(bubble.who.x, bubble.who.y), [px, py] = room.shown(sx, sy + 36).map(v => v / dpr);
    const x = Math.max(8, Math.min(innerWidth - bubble.width - 8, px - bubble.width / 2));
    let y = py - bubble.height;
    // An older one goes up until it is clear of every newer one.
    for (let moved = true; moved;) {
      moved = false;
      for (const other of placed) if (x < other.x + other.width + 4 && x + bubble.width + 4 > other.x && y < other.y + other.height + 4 && y + bubble.height + 4 > other.y) { y = other.y - bubble.height - 4.01; moved = true; }
    }
    placed.push({ x, y, width: bubble.width, height: bubble.height });
    bubble.y = bubble.y === null ? y : bubble.y + (y - bubble.y) * Math.min(1, spent / 90);
    bubble.box.style.transform = `translate(${x.toFixed(1)}px, ${bubble.y.toFixed(1)}px)`;
    bubble.box.classList.toggle('gone', now > bubble.until || y < top);
  }
}

/** Names over oneself, whoever is chosen and whoever the pointer is on. */
let hovered = null;
function layNames() {
  const dpr = canvas.width / innerWidth, wanted = new Set([hovered, room.chosen].filter(id => id && room.guests.has(id)));
  for (const [id, box] of names) if (!wanted.has(id)) { box.remove(); names.delete(id); }
  for (const id of wanted) {
    const who = room.guests.get(id);
    if (!names.has(id)) { names.set(id, $('names').appendChild(document.createElement('span'))); names.get(id).className = id === me ? 'me' : ''; }
    const box = names.get(id), [px, py] = room.shown(...(who.seen ?? [0, 0])).map(v => v / dpr);
    if (box.textContent !== who.name) box.textContent = who.name;
    box.style.transform = `translate(${px.toFixed(1)}px, ${(py + 5).toFixed(1)}px) translateX(-50%)`;
  }
}

// ---- Each picture ----

let last = 0, settled = false;
const count = { frames: 0, ms: 0, from: 0 };
function tick(now) {
  requestAnimationFrame(tick);
  if (!room?.plan) return;
  const dpr = Math.min(devicePixelRatio || 1, 3), width = Math.round(innerWidth * dpr), height = Math.round(innerHeight * dpr);
  if (canvas.width !== width || canvas.height !== height) { canvas.width = width; canvas.height = height; settled = false; }
  const began = performance.now(), spent = Math.min(100, now - last);
  last = now;
  room.frame(guest(), width, height, zoom, { top: 60 * dpr, bottom: ($('bar').hidden ? 0 : $('bar').offsetHeight + 16 + (innerWidth <= 700 ? $('arrange').offsetHeight : 0)) * dpr }, settled ? 1 - Math.exp(-spent / 160) : 1);
  settled = true;
  room.draw(now);
  layBubbles(now, spent);
  layNames();
  count.frames++;
  count.ms += performance.now() - began;
  if (now - count.from > 1000) { Object.assign(canvas.dataset, { fps: Math.round(count.frames * 1000 / (now - count.from)), ms: (count.ms / count.frames).toFixed(2) }); Object.assign(count, { frames: 0, ms: 0, from: now }); }
}

// ---- Taps, drags and zoom ----

const fingers = new Map();
let drag = null;
const at = event => [event.clientX * canvas.width / innerWidth, event.clientY * canvas.height / innerHeight];
canvas.addEventListener('pointerdown', event => {
  if (!room?.plan || !me) return;
  canvas.setPointerCapture(event.pointerId);
  fingers.set(event.pointerId, [event.clientX, event.clientY]);
  if (fingers.size === 2) { const [a, b] = [...fingers.values()]; drag = { pinch: Math.hypot(a[0] - b[0], a[1] - b[1]), zoom }; room.ghost = null; return; }
  const hit = room.hit(...at(event)), picked = arranging && hit.thing;
  drag = { x: event.clientX, y: event.clientY, pan: room.pan ?? [0, 0], moved: false, thing: picked ? hit.thing : null };
  if (picked) { room.picked = hit.thing.id; $('arrange-turn').disabled = false; $('arrange-said').textContent = `${lists.kinds[hit.thing.kind][0]}: drag it to another spot, or turn it.`; }
});
canvas.addEventListener('pointermove', event => {
  if (!room?.plan) return;
  if (!fingers.has(event.pointerId)) {
    const hit = event.pointerType === 'mouse' && me ? room.hit(...at(event)) : {};
    hovered = hit.guest?.id ?? null;
    canvas.style.cursor = hit.guest || (hit.thing && (arranging || lists.kinds[hit.thing.kind][1])) ? 'pointer' : 'default';
    return;
  }
  fingers.set(event.pointerId, [event.clientX, event.clientY]);
  if (drag?.pinch) {
    if (fingers.size === 2) { const [a, b] = [...fingers.values()]; zoom = Math.max(0.5, Math.min(2.5, drag.zoom * Math.hypot(a[0] - b[0], a[1] - b[1]) / drag.pinch)); }
    return;
  }
  if (!drag) return;
  const dx = event.clientX - drag.x, dy = event.clientY - drag.y;
  if (Math.hypot(dx, dy) > 8) drag.moved = true;
  if (!drag.moved) return;
  if (drag.thing) {
    const [x, y] = room.tileAt(...at(event));
    room.ghost = { thing: drag.thing, x, y, dir: drag.thing.dir, fits: room.fits(drag.thing, x, y, drag.thing.dir) };
  } else {
    const scale = room.camera.scale * innerWidth / canvas.width;
    room.pan = [drag.pan[0] - dx / scale, drag.pan[1] + dy / scale];
  }
});
for (const kind of ['pointerup', 'pointercancel']) canvas.addEventListener(kind, event => {
  if (!fingers.delete(event.pointerId) || !drag) return;
  const { moved, thing, pinch } = drag;
  if (!fingers.size) drag = null;
  if (pinch || kind === 'pointercancel') { room.ghost = null; return; }
  if (thing) {
    const ghost = room.ghost;
    room.ghost = null;
    if (moved && ghost?.fits) { Object.assign(thing, { x: ghost.x, y: ghost.y }); act('place', { thing: thing.id, x: ghost.x, y: ghost.y, dir: ghost.dir }); }
    else if (moved) toast("It doesn't fit there.");
    return;
  }
  if (!moved) tap(...at(event));
});
canvas.addEventListener('wheel', event => { event.preventDefault(); zoom = Math.max(0.5, Math.min(2.5, zoom * Math.exp(-event.deltaY / 600))); }, { passive: false });

function tap(px, py) {
  const hit = room.hit(px, py);
  document.activeElement?.blur();
  if (arranging) return;
  if (hit.guest) { room.chosen = hit.guest.id; shut(true); card(hit.guest); return; }
  shut();
  room.pan = null;
  if (hit.thing && lists.kinds[hit.thing.kind][1]) { act('use', { thing: hit.thing.id }); return; }
  const [x, y] = hit.tile ?? room.tileAt(px, py);
  if (!room.free(x, y)) return;
  room.mark = { x, y, time: performance.now() };
  act('walk', { x, y });
}

// ---- Panels, one at a time ----

function shut(keep = false) {
  $('panel').hidden = $('card').hidden = true;
  if (!keep && room) room.chosen = null;
  for (const button of document.querySelectorAll('[data-panel]')) button.setAttribute('aria-pressed', false);
}
for (const button of document.querySelectorAll('[data-shut]')) button.onclick = () => shut();
for (const button of document.querySelectorAll('[data-panel]')) button.onclick = async () => {
  const which = button.dataset.panel, open = button.getAttribute('aria-pressed') !== 'true';
  shut();
  arrange(false);
  if (!open) return;
  button.setAttribute('aria-pressed', true);
  $('panel').hidden = false;
  $('panel-title').textContent = { history: 'Chat', moves: 'Dances and gestures', rooms: 'Rooms' }[which];
  for (const name of ['history', 'moves', 'rooms']) $(`panel-${name}`).hidden = name !== which;
  if (which === 'history') {
    if (!history.length && !$('panel-history').firstChild) { const none = document.createElement('li'); none.className = 'none'; none.textContent = 'Nobody has said anything yet.'; $('panel-history').append(none); }
    $('panel').scrollTop = $('panel').scrollHeight;
  }
  if (which === 'rooms') {
    const { rooms = lists.rooms } = await ask('rooms').catch(() => ({}));
    $('rooms').replaceChildren(...rooms.map(({ id, name, guests }) => {
      const go = document.createElement('button'), many = document.createElement('small');
      many.textContent = id === room.id ? 'You are here' : guests === 1 ? '1 guest' : `${guests} guests`;
      go.append(name, many);
      if (id === room.id) go.setAttribute('aria-current', 'true');
      go.onclick = async () => { shut(); if (id === room.id) return; following?.abort(); follow((await act('room', { id })).room ?? room.id); }; // no longer listening when the old room says they left
      return go;
    }));
  }
};
for (const button of document.querySelectorAll('[data-moves]')) button.onclick = () => {
  for (const other of document.querySelectorAll('[data-moves]')) { other.setAttribute('aria-pressed', other === button); $(other.dataset.moves).hidden = other !== button; }
};

if (matchMedia('(hover: none)').matches) $('line').placeholder = 'Say something';

// ---- Keys: walk, talk, open what the bar has, and the first ten dances or gestures by number ----

const OPENS = { KeyH: 'history', KeyG: 'moves', KeyR: 'rooms' };
/** The ways of the room that go up, left, down and right in the picture. */
const HEADS = { KeyW: [1, 1], KeyA: [-1, 1], KeyS: [-1, -1], KeyD: [1, -1], ArrowUp: [1, 1], ArrowLeft: [-1, 1], ArrowDown: [-1, -1], ArrowRight: [1, -1] };
const held = new Set();
function stride() {
  const who = guest(), heads = [...held].map(key => HEADS[key]);
  if (!who || !heads.length) return;
  const dx = Math.sign(heads.reduce((sum, h) => sum + h[0], 0)), dy = Math.sign(heads.reduce((sum, h) => sum + h[1], 0)), at = who.at(room.clock());
  for (const [x, y] of [[2 * dx, 2 * dy], [dx, dy], [dx, 0], [0, dy]].map(([a, b]) => [Math.round(at.x) + a, Math.round(at.y) + b])) if ((dx || dy) && room.free(x, y)) { ask('do', { do: 'walk', x, y }).catch(() => {}); return; }
}
setInterval(stride, 300);
addEventListener('keydown', event => {
  if (!me || event.ctrlKey || event.metaKey || event.altKey) return;
  if (event.code === 'Escape') { shut(); arrange(false); document.activeElement?.blur(); return; }
  if (document.activeElement?.closest('input')) return;
  if (event.code === 'Enter' && !document.activeElement?.closest('button, a')) $('line').focus();
  else if (event.repeat && event.code in HEADS) { /* held already */ }
  else if (event.code in HEADS) { held.add(event.code); room.pan = null; stride(); }
  else if (event.code in OPENS) document.querySelector(`[data-panel=${OPENS[event.code]}]`).click();
  else if (event.code === 'KeyE' && room?.plan?.arrange) $('arrange-open').click();
  else if (event.code === 'KeyT' && arranging) $('arrange-turn').click();
  else if (/^Digit\d$/.test(event.code)) $(document.querySelector('[data-moves][aria-pressed="true"]').dataset.moves).children[(Number(event.code[5]) + 9) % 10]?.click();
  else return;
  event.preventDefault();
});
addEventListener('keyup', event => held.delete(event.code));
addEventListener('blur', () => held.clear());

function card(who) {
  if (!who) { shut(); return; }
  const thing = who.on && room.things.get(who.on), what = thing && lists.kinds[thing.kind][0].toLowerCase(), { doing } = who;
  $('card').hidden = false;
  $('card-name').textContent = who.name;
  $('card-doing').textContent = who.id === me ? 'That is you.' : doing?.startsWith('dance:') ? `Dancing: ${doing.slice(6)}` : doing === 'sit' ? `Sitting on the ${what}` : doing === 'lie' ? 'Lying down' : doing === 'keys' ? 'Playing the piano' : doing === 'read' ? 'Reading' : 'Here in the room';
  $('card-wave').hidden = $('card-mute').hidden = who.id === me;
  $('card-mute').textContent = muted.has(who.id) ? 'Show chat' : 'Hide chat';
}
$('card-wave').onclick = () => { act('gesture', { name: 'wave' }); shut(); };
$('card-mute').onclick = () => { const id = room.chosen; if (!muted.delete(id)) muted.add(id); card(room.guests.get(id)); };

$('chat').addEventListener('submit', async event => {
  event.preventDefault();
  const text = $('line').value.trim();
  if (!text) return;
  $('line').value = '';
  const answer = await act('say', { text });
  if (answer.said || answer.error) $('line').value ||= text;
});

// ---- Arranging the furniture ----

function arrange(on) {
  arranging = on;
  $('arrange').hidden = !on;
  $('arrange-open').setAttribute('aria-pressed', on);
  if (!room) return;
  room.picked = room.ghost = null;
  $('arrange-turn').disabled = true;
  $('arrange-said').textContent = 'Tap a piece of furniture, then drag it or turn it.';
}
$('arrange-open').onclick = () => { shut(); arrange(!arranging); };
$('arrange-done').onclick = () => arrange(false);
$('arrange-turn').onclick = () => {
  const thing = room.things.get(room.picked);
  if (!thing) return;
  // The next way round that it fits.
  let dir = thing.dir;
  for (let i = 0; i < 3; i++) { dir = turnedOnce(dir); if (room.fits(thing, thing.x, thing.y, dir)) break; }
  if (dir !== thing.dir && room.fits(thing, thing.x, thing.y, dir)) act('place', { thing: thing.id, x: thing.x, y: thing.y, dir });
  else toast("It can't be turned here.");
};

/** For the tests. */
export const page = { get room() { return room; }, get me() { return me; }, act, art: () => art };
