// The page of Hotel Delphine that Discord opens: checks a guest in, follows the room they are in,
// handles look customization, personal rooms, decorating, audio, social tools, and minigames.
import { Painter } from './paint.js';
import { Art, project, Room, turnedOnce } from './room.js';
import { PIANO_KEYS, Soundscape } from './audio.js';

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
    link.href += location.search;
  }
}

// ---- The service ----

async function ask(path, body, signal) {
  const response = await fetch(`/api/hotel/${path}`, body ? { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) } : { signal });
  const answer = await response.json().catch(() => ({}));
  if (response.status === 401 && !inDiscord) showSignIn(answer);
  return { status: response.status, ...(response.ok ? answer : { error: 'failed', message: QUIET, ...answer }) };
}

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
  $('entry-look').hidden = true;
  $('entry').querySelector('label').hidden = true;
}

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
  toasting = setTimeout(() => $('toast').classList.remove('on'), 3000);
}

// ---- Audio ----

const audio = new Soundscape();
$('top-vol').value = String(audio.volume);
$('top-audio').classList.toggle('muted-audio', audio.muted);

const unlockAudio = () => audio.unlock();
addEventListener('pointerdown', unlockAudio, { passive: true });
addEventListener('keydown', unlockAudio, { passive: true });

$('top-audio').onclick = () => {
  const mutedNow = audio.toggleMute();
  $('top-audio').classList.toggle('muted-audio', mutedNow);
  toast(mutedNow ? 'Sound muted.' : 'Sound on.');
};
$('top-vol').oninput = () => {
  audio.unlock();
  audio.setVolume($('top-vol').value);
  $('top-audio').classList.toggle('muted-audio', audio.muted || audio.volume === 0);
};
$('top-radio').onchange = () => {
  const station = $('top-radio').value;
  if (station) act('radio_station', { station });
};

// ---- State ----

let painter = null, art = null, room = null, lists = null, me = null, myPlayer = null, profile = null, isMod = false;
let following = null, whisperLoop = null, zoom = 1, arranging = false;
let roomsTab = 'public', roomsCache = [], friendsList = [];
let draftLook = { woman: 0, skin: 0, hair: '', hair_colour: '', outfit: '', badge: '' };
let pendingLook = null, lookFromEntry = false;
let placingKind = null, placingDir = 2;
let activeGameThing = null, pianoDismissed = false, lastDoing = null;
let selectedCreateWall = '#e8dec9', selectedSettingsWall = '#e8dec9';
const doorbellQueue = [];
const muted = new Set(), history = [], names = new Map(), typingBoxes = new Map();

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
catch { $('entry-said').textContent = "This device can't draw the hotel. Try another one."; $('entry').querySelector('button.main').disabled = true; }

const DEFAULT_STATIONS = [
  { id: 'lounge', name: 'Lounge Jazz' },
  { id: 'coastal', name: 'Coastal Ambient' },
  { id: 'synthwave', name: 'Synthwave' },
];
const DEFAULT_FLOORS = [
  { id: 'boards', name: 'Warm Boards' },
  { id: 'carpet', name: 'Plush Carpet' },
  { id: 'tile', name: 'Bistro Tile' },
  { id: 'marble', name: 'Lobby Marble' },
  { id: 'deck', name: 'Rooftop Deck' },
];
const DEFAULT_WALL_COLOURS = [
  { hex: '#e8dec9', name: 'Cream' },
  { hex: '#d4e2dc', name: 'Seafoam' },
  { hex: '#e7cfc2', name: 'Terracotta' },
  { hex: '#cfd8e3', name: 'Slate Blue' },
  { hex: '#dcd2e4', name: 'Lavender' },
  { hex: '#e4d5a7', name: 'Champagne' },
];

const ready = painter && (async () => {
  for (;;) {
    const answer = await ask('start').catch(() => ({ message: QUIET }));
    if (answer.things) { lists = answer; break; }
    if (answer.status === 401 && !inDiscord) { showSignIn(answer); return; }
    $('entry-said').textContent = answer.message ?? QUIET;
    await sleep(2000);
  }
  if (lists.is_mod) isMod = true;
  $('entry-said').textContent = '';
  art = new Art(painter, ask);
  art.start(lists);
  room = new Room(painter, art);
  room.kinds = { ...lists.kinds, ...lists.hall_kinds }; // what only a hall has isn't in the catalogue

  for (const [box, all, prefix] of [['dances', lists.dances, 'dance:'], ['gestures', lists.gestures, '']]) $(box).append(...all.map((name, i) => {
    const button = document.createElement('button');
    button.textContent = name[0].toUpperCase() + name.slice(1);
    button.dataset.name = name;
    if (i < 10) button.append(Object.assign(document.createElement('kbd'), { textContent: (i + 1) % 10 }));
    button.onclick = () => prefix ? act('dance', guest()?.doing === `dance:${name}` ? {} : { name }) : act('gesture', { name });
    return button;
  }));

  populateStaticPickers();
  buildPiano();
  requestAnimationFrame(tick);
})();

function populateStaticPickers() {
  const stations = lists.stations?.length ? lists.stations : DEFAULT_STATIONS;
  $('top-radio').replaceChildren(...stations.map(s => Object.assign(document.createElement('option'), { value: s.id, textContent: s.name })));

  const floors = lists.floors?.length ? lists.floors : DEFAULT_FLOORS;
  for (const selId of ['cr-floor', 'set-floor']) {
    $(selId).replaceChildren(...floors.map(f => Object.assign(document.createElement('option'), { value: f.id, textContent: f.name })));
  }

  const walls = lists.wall_colours?.length ? lists.wall_colours : DEFAULT_WALL_COLOURS;
  selectedCreateWall = walls[0].hex;
  selectedSettingsWall = walls[0].hex;
  renderWallSwatches('cr-walls', walls, () => selectedCreateWall, hex => { selectedCreateWall = hex; });
  renderWallSwatches('set-walls', walls, () => selectedSettingsWall, hex => { selectedSettingsWall = hex; });

  const tracks = lists.tracks ?? [];
  $('jukebox-tracks').replaceChildren(...tracks.map(t => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = t.title ?? t.id;
    btn.onclick = () => act('jukebox_add', { track: t.id });
    return btn;
  }));
}

function renderWallSwatches(containerId, walls, getVal, setVal) {
  const box = $(containerId);
  const draw = () => {
    box.replaceChildren(...walls.map(w => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'swatch';
      btn.style.background = w.hex;
      btn.title = w.name ?? w.hex;
      btn.setAttribute('aria-label', w.name ?? w.hex);
      btn.setAttribute('aria-pressed', getVal().toLowerCase() === w.hex.toLowerCase());
      btn.onclick = () => { setVal(w.hex); draw(); };
      return btn;
    }));
  };
  draw();
  box._refresh = draw;
}

// ---- Checking in ----

try { $('name').value = localStorage.getItem('hotel-name') ?? ''; } catch { /* ignore */ }

$('entry-look').onclick = async () => {
  await ready;
  lookFromEntry = true;
  openPanel('look');
};

$('look-entry-done').onclick = () => {
  lookFromEntry = false;
  shut();
};

$('entry').addEventListener('submit', async event => {
  event.preventDefault();
  if (!painter) return;
  await ready;
  audio.unlock();
  const name = $('name').value.trim(), answer = await ask('do', { do: 'enter', name }).catch(() => ({ message: QUIET }));
  if (!answer.me) { $('entry-said').textContent = answer.said ?? answer.message ?? QUIET; return; }
  try { localStorage.setItem('hotel-name', name); } catch { /* ignore */ }
  me = answer.me;
  isMod = Boolean(answer.is_mod);
  if (answer.profile) applyProfile(answer.profile);
  if (pendingLook) {
    const patch = pendingLook;
    pendingLook = null;
    act('set_look', patch);
  }
  lookFromEntry = false;
  shut();
  $('entry').hidden = true;
  $('top').hidden = $('bar').hidden = false;
  document.activeElement?.blur();
  notifyLauncher();
  refreshFriends();
  follow(answer.room);
  followWhispers();
});

function applyProfile(p) {
  profile = p;
  if (p.player) myPlayer = p.player;
  draftLook = {
    woman: Number(p.woman ? 1 : 0),
    skin: p.skin ?? 0,
    hair: p.hair ?? '',
    hair_colour: p.hair_colour ?? '',
    outfit: p.outfit ?? '',
    badge: p.badge ?? '',
  };
}

function leave(message) {
  following?.abort();
  whisperLoop?.abort();
  me = null;
  audio.setRadio(false);
  notifyLauncher();
  $('entry').hidden = false;
  $('top').hidden = $('bar').hidden = true;
  $('doorbell-banner').hidden = $('dance-banner').hidden = true;
  closeOverlays();
  closeCards();
  shut();
  arrange(false);
  $('entry-said').textContent = message;
}

const guest = () => room?.guests.get(me);
const isRoomOwner = () => Boolean(room?.plan?.owner && myPlayer && room.plan.owner === myPlayer);

// ---- Following the room & private inbox ----

async function follow(id) {
  following?.abort();
  const mine = following = new AbortController();
  let got = 0;
  room.id = id;
  room.pan = null;
  closeOverlays();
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
    const self = guest();
    if (self?.player && !myPlayer) myPlayer = self.player;
    if (news.whole && isRoomOwner()) fetchDoorbells();
    refresh();
  }
}

async function followWhispers() {
  whisperLoop?.abort();
  const mine = whisperLoop = new AbortController();
  let after = 0;
  while (whisperLoop === mine && me) {
    let data;
    try { data = await ask(`whispers?after=${after}`, null, mine.signal); }
    catch { if (mine.signal.aborted) return; await sleep(3000); continue; }
    if (whisperLoop !== mine) return;
    if (data.error || data.status === 404) { await sleep(3500); continue; }
    if (typeof data.number === 'number') after = data.number;
    for (const ev of data.events ?? []) handlePrivateEvent(ev);
    await sleep(1800);
  }
}

function handlePrivateEvent(ev) {
  const [, what, ...rest] = ev;
  if (what === 'whisper') {
    const [fromId, fromPlayer, fromName, , text] = rest;
    if (fromPlayer && myPlayer && fromPlayer === myPlayer) return; // already displayed on send
    const who = room?.guests.get(fromId) ?? { id: fromId ?? 0, name: fromName ?? 'Guest' };
    say(who, text, true, `Whisper from ${who.name}`);
    audio.pop(true);
    if (!room?.guests.has(fromId)) toast(`Whisper from ${who.name}: ${text}`);
  } else if (what === 'doorbell') {
    const [roomId, fromPlayer, fromName] = rest;
    doorbellQueue.push({ roomId, fromPlayer, fromName });
    audio.bell();
    renderDoorbellBanner();
  } else if (what === 'doorbell_result') {
    const [roomId, allow] = rest;
    if (allow) {
      toast('The host let you in.');
      act('room', { id: roomId }).then(ans => { if (ans.room) follow(ans.room); });
    } else {
      toast('The host declined your doorbell request.');
    }
  }
}

async function fetchDoorbells() {
  if (!room?.id) return;
  const data = await ask(`doorbells?room=${encodeURIComponent(room.id)}`).catch(() => ({}));
  for (const req of data.requests ?? []) {
    if (!doorbellQueue.some(q => q.roomId === room.id && q.fromPlayer === req.player)) {
      doorbellQueue.push({ roomId: room.id, fromPlayer: String(req.player), fromName: req.name ?? 'Guest' });
    }
  }
  renderDoorbellBanner();
}

function renderDoorbellBanner() {
  const next = doorbellQueue[0];
  $('doorbell-banner').hidden = !next;
  if (next) $('doorbell-text').textContent = `${next.fromName} rang the doorbell.`;
}
$('doorbell-allow').onclick = async () => {
  const req = doorbellQueue.shift();
  renderDoorbellBanner();
  if (req) await act('doorbell_reply', { room: req.roomId, target: String(req.fromPlayer), allow: true });
};
$('doorbell-deny').onclick = async () => {
  const req = doorbellQueue.shift();
  renderDoorbellBanner();
  if (req) await act('doorbell_reply', { room: req.roomId, target: String(req.fromPlayer), allow: false });
};

/** What the page itself shows of a room event. */
function heard(what, id, ...rest) {
  if (what === 'whole') {
    for (const bubble of bubbles.splice(0)) bubble.box.remove();
    settled = false;
    if (!room.plan.arrange && !isRoomOwner()) arrange(false);
    syncRadioAudio();
  }
  if (what === 'say') {
    say(room.guests.get(id), rest[0], false);
    audio.pop(false);
  }
  if (what === 'ring') audio.bell();
  if (what === 'walk' && id === me) audio.step();
  if (what === 'drink') audio.sip();
  if (what === 'piano') {
    const note = rest[0];
    if (id !== me) audio.note(note, true);
  }
  if (what === 'thing' || what === 'thing_add' || what === 'thing_remove' || what === 'radio') syncRadioAudio();
  if (what === 'dice') {
    const [name, sides, result] = rest;
    const msg = `${name} rolled a d${sides}: ${result}`;
    audio.dice();
    $('dice-result').textContent = msg;
    addSystemHistory(msg);
    toast(msg);
  }
  if (what === 'ttt') renderTTT();
  if (what === 'cards') {
    const [thing, game] = rest;
    if (game) {
      const [, names] = game, msg = names.length > 1 ? `${names[1]} joined ${names[0]}'s card game.` : `${names[0]} opened a card game. Click the table to play or watch.`;
      if (id !== me) toast(msg);
      addSystemHistory(msg);
    }
    if (!$('game-overlay').hidden && thing === activeGameThing) refreshCards();
  }
  if (what === 'jukebox') renderJukebox();
  if (what === 'dance_prompt') renderDanceBanner();
  if (what === 'dance_match') {
    const [dance, streak] = rest;
    const who = room.guests.get(id);
    if (who) {
      const msg = streak > 1 ? `${who.name} matched ${dance} (${streak} in a row)!` : `${who.name} matched ${dance}!`;
      toast(msg);
      addSystemHistory(msg);
    }
  }
}

function syncRadioAudio() {
  if (!room?.plan) return;
  let radioOn = false;
  for (const t of room.things.values()) {
    if ((['radio', 'sound_desk'].includes(t.kind) && t.on) || (t.kind === 'jukebox' && (t.on || room.plan.jukebox?.current))) {
      radioOn = true;
      break;
    }
  }
  const station = room.plan.radio_station || $('top-radio').value || 'lounge';
  $('top-radio').hidden = !radioOn;
  if ($('top-radio').querySelector(`option[value="${CSS.escape(station)}"]`)) $('top-radio').value = station;
  audio.setRadio(radioOn, station);
}

function refresh() {
  const count = room.guests.size, cap = room.plan.max_guests, self = guest(), doing = self?.doing;
  $('room-name').textContent = room.plan.name;
  $('room-count').textContent = cap ? `${count}/${cap}` : (count === 1 ? '1 guest' : `${count} guests`);
  const canArrange = Boolean(room.plan.arrange || isRoomOwner());
  $('arrange-open').hidden = !canArrange;
  $('top-settings').hidden = !isRoomOwner();
  $('dance-host-wrap').hidden = !(room.id === 'dancehall' || isRoomOwner() || isMod);

  for (const button of $('dances').children) button.setAttribute('aria-pressed', doing === `dance:${button.dataset.name}`);
  if (!$('card').hidden) card(room.guests.get(room.chosen));

  // Piano overlay auto-open when sitting at piano
  if (doing === 'keys' && lastDoing !== 'keys') {
    pianoDismissed = false;
    $('piano-overlay').hidden = false;
  } else if (doing !== 'keys' && lastDoing === 'keys') {
    $('piano-overlay').hidden = true;
  }
  lastDoing = doing;

  syncRadioAudio();
  renderDanceBanner();
  if (!$('game-overlay').hidden) renderTTT();
  if (!$('jukebox-overlay').hidden) renderJukebox();
}

// ---- Dance Floor sync banner ----

function renderDanceBanner() {
  const prompt = room?.plan?.dance_prompt;
  if (!prompt?.dance) { $('dance-banner').hidden = true; return; }
  $('dance-banner').hidden = false;
  const label = prompt.dance[0].toUpperCase() + prompt.dance.slice(1);
  $('dance-text').textContent = `Dance challenge: ${label}`;
  $('dance-join').onclick = () => act('dance', { name: prompt.dance });
}
$('dance-call').onclick = () => act('dance_prompt', {});

// ---- Bubbles, history, names & typing ----

const bubbles = [];
const COLORS = ['#b84a36', '#2f6468', '#7a4a86', '#8a6416', '#2f5f9a', '#4f6f2a', '#9a3f68', '#5a4a3a'];

function addSystemHistory(text) {
  $('panel-history').querySelector('.none')?.remove();
  const li = document.createElement('li');
  li.className = 'sys';
  li.textContent = text;
  history.push($('panel-history').appendChild(li));
  if (history.length > 200) history.shift().remove();
}

function say(who, text, whisper = false, labelOverride = null) {
  if (!who) return;
  if (!whisper && muted.has(who.id)) return;
  const color = whisper ? '#6b3fa0' : COLORS[(who.id ?? 0) % COLORS.length];
  const write = box => {
    const name = document.createElement('b');
    name.textContent = labelOverride ?? who.name;
    name.style.color = color;
    box.append(name, text);
    return box;
  };
  $('panel-history').querySelector('.none')?.remove();
  const low = $('panel').scrollHeight - $('panel').scrollTop - $('panel').clientHeight < 40;
  const li = write(document.createElement('li'));
  if (whisper) li.className = 'whisper';
  history.push($('panel-history').appendChild(li));
  if (history.length > 200) history.shift().remove();
  if (low) $('panel').scrollTop = $('panel').scrollHeight;

  if (who.seen || room?.guests.has(who.id)) {
    const box = write(document.createElement('div'));
    box.className = whisper ? 'bubble whisper' : 'bubble';
    $('bubbles').append(box);
    bubbles.unshift({ who, box, until: performance.now() + 5000 + text.length * 60, width: box.offsetWidth, height: box.offsetHeight, y: null });
    while (bubbles.length > 14) bubbles.pop().box.remove();
  }
}

function layBubbles(now, spent) {
  const dpr = canvas.width / innerWidth, placed = [], top = 62;
  for (let i = bubbles.length - 1; i >= 0; i--) if (now > bubbles[i].until + 400) bubbles.splice(i, 1)[0].box.remove();
  for (const bubble of bubbles) {
    const [sx, sy] = bubble.who.seen ?? project(bubble.who.x ?? 1, bubble.who.y ?? 1, bubble.who.stands?.up), [px, py] = room.shown(sx, sy + 36).map(v => v / dpr);
    const x = Math.max(8, Math.min(innerWidth - bubble.width - 8, px - bubble.width / 2));
    let y = py - bubble.height;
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

let hovered = null;
function layNames() {
  const dpr = canvas.width / innerWidth, wanted = new Set([hovered, room.chosen].filter(id => id && room.guests.has(id)));
  for (const [id, box] of names) if (!wanted.has(id)) { box.remove(); names.delete(id); }
  for (const id of wanted) {
    const who = room.guests.get(id);
    if (!names.has(id)) { names.set(id, $('names').appendChild(document.createElement('span'))); names.get(id).className = id === me ? 'me' : ''; }
    const box = names.get(id), [px, py] = room.shown(...(who.seen ?? [0, 0])).map(v => v / dpr);
    const badgeInfo = who.badge && lists?.badges?.[who.badge];
    const label = badgeInfo ? `${who.name} [${badgeInfo.name}]` : who.name;
    if (box.textContent !== label) box.textContent = label;
    box.style.transform = `translate(${px.toFixed(1)}px, ${(py + 5).toFixed(1)}px) translateX(-50%)`;
  }
}

function layTyping() {
  const dpr = canvas.width / innerWidth;
  const active = new Set();
  for (const g of room.guests.values()) if (g.typing && g.seen) active.add(g.id);
  for (const [id, box] of typingBoxes) if (!active.has(id)) { box.remove(); typingBoxes.delete(id); }
  for (const id of active) {
    const who = room.guests.get(id);
    if (!typingBoxes.has(id)) {
      const dot = document.createElement('span');
      dot.className = 'typing-dot';
      dot.textContent = '...';
      typingBoxes.set(id, $('typing').appendChild(dot));
    }
    const box = typingBoxes.get(id), [px, py] = room.shown(who.seen[0], who.seen[1] + 38).map(v => v / dpr);
    box.style.transform = `translate(${px.toFixed(1)}px, ${(py - 18).toFixed(1)}px) translateX(-50%)`;
  }
}

// ---- Frame loop ----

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
  layTyping();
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
  if (arranging && placingKind) {
    const [x, y] = room.tileAt(...at(event));
    const draft = { id: null, kind: placingKind, dir: placingDir };
    if (room.fits(draft, x, y, placingDir)) {
      const kind = placingKind;
      placingKind = null;
      room.ghost = null;
      act('add_thing', { kind, x, y, dir: placingDir });
      $('arrange-said').textContent = 'Tap a piece of furniture, or open the Catalogue to add more.';
    } else {
      toast("It doesn't fit there.");
    }
    return;
  }
  const hit = room.hit(...at(event)), picked = arranging && hit.thing;
  drag = { x: event.clientX, y: event.clientY, pan: room.pan ?? [0, 0], moved: false, thing: picked ? hit.thing : null };
  if (picked) {
    room.picked = hit.thing.id;
    $('arrange-turn').disabled = false;
    $('arrange-remove').disabled = false;
    $('arrange-said').textContent = `${room.kinds[hit.thing.kind]?.[0] ?? hit.thing.kind}: drag it to another spot, turn it, or remove it.`;
  }
});

canvas.addEventListener('pointermove', event => {
  if (!room?.plan) return;
  if (arranging && placingKind) {
    const [x, y] = room.tileAt(...at(event));
    const draft = { id: null, kind: placingKind, dir: placingDir };
    room.ghost = { thing: draft, x, y, dir: placingDir, fits: room.fits(draft, x, y, placingDir) };
    canvas.style.cursor = room.ghost.fits ? 'copy' : 'not-allowed';
    return;
  }
  if (!fingers.has(event.pointerId)) {
    const hit = event.pointerType === 'mouse' && me ? room.hit(...at(event)) : {};
    hovered = hit.guest?.id ?? null;
    canvas.style.cursor = hit.guest || (hit.thing && (arranging || room.kinds[hit.thing.kind]?.[1])) ? 'pointer' : 'default';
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
  if (hit.thing && room.kinds[hit.thing.kind]?.[1]) {
    act('use', { thing: hit.thing.id });
    if (['game_table', 'card_table'].includes(hit.thing.kind)) openGameOverlay(hit.thing.id);
    if (hit.thing.kind === 'jukebox') openJukeboxOverlay();
    return;
  }
  const [x, y, z = 0] = hit.tile ?? room.tileAt(px, py);
  if (!room.free(x, y, z)) return;
  room.mark = { x, y, z, time: performance.now() };
  act('walk', { x, y, z });
}

// ---- Panels, one at a time ----

const PANEL_NAMES = ['history', 'moves', 'rooms', 'friends', 'look', 'settings'];
const PANEL_TITLES = { history: 'Chat', moves: 'Dances and gestures', rooms: 'Rooms', friends: 'Friends', look: 'Customize look', settings: 'Room settings' };

function shut(keep = false) {
  $('panel').hidden = $('card').hidden = true;
  $('card-report-form').hidden = true;
  if (!keep && room) room.chosen = null;
  for (const button of document.querySelectorAll('[data-panel]')) button.setAttribute('aria-pressed', false);
}

function closeOverlays() {
  $('piano-overlay').hidden = true;
  $('game-overlay').hidden = true;
  $('jukebox-overlay').hidden = true;
}

async function openPanel(which) {
  shut();
  arrange(false);
  const navBtn = document.querySelector(`[data-panel="${which}"]`);
  if (navBtn) navBtn.setAttribute('aria-pressed', true);
  $('panel').hidden = false;
  $('panel-title').textContent = PANEL_TITLES[which] ?? which;
  for (const name of PANEL_NAMES) $(`panel-${name}`).hidden = name !== which;

  if (which === 'history') {
    if (!history.length && !$('panel-history').firstChild) { const none = document.createElement('li'); none.className = 'none'; none.textContent = 'Nobody has said anything yet.'; $('panel-history').append(none); }
    $('panel').scrollTop = $('panel').scrollHeight;
  }
  if (which === 'rooms') {
    $('room-create-form').hidden = true;
    const { rooms = lists.rooms ?? [] } = await ask('rooms').catch(() => ({}));
    roomsCache = rooms;
    renderRooms();
  }
  if (which === 'friends') {
    await refreshFriends();
    renderFriends();
  }
  if (which === 'look') {
    $('look-entry-done-wrap').hidden = !lookFromEntry;
    if (me && !profile) {
      const p = await ask('profile').catch(() => ({}));
      if (p && !p.error) applyProfile(p);
    }
    renderLookEditor();
  }
  if (which === 'settings') {
    populateSettingsForm();
  }
}

for (const button of document.querySelectorAll('[data-shut]')) button.onclick = () => shut();
for (const button of document.querySelectorAll('[data-panel]')) button.onclick = () => {
  const which = button.dataset.panel, open = button.getAttribute('aria-pressed') !== 'true';
  if (!open) { shut(); return; }
  lookFromEntry = false;
  openPanel(which);
};
for (const button of document.querySelectorAll('[data-moves]')) button.onclick = () => {
  for (const other of document.querySelectorAll('[data-moves]')) { other.setAttribute('aria-pressed', other === button); $(other.dataset.moves).hidden = other !== button; }
};
$('top-settings').onclick = () => openPanel('settings');

// ---- Phase 1: Look Editor ----

function renderLookEditor() {
  if (!lists) return;
  const woman = Number(draftLook.woman ? 1 : 0);
  for (const btn of $('look-body').children) {
    btn.setAttribute('aria-pressed', Number(btn.dataset.woman) === woman);
    btn.onclick = () => {
      draftLook.woman = Number(btn.dataset.woman);
      const hairList = (draftLook.woman ? lists.hairs?.female : lists.hairs?.male) ?? [];
      if (hairList.length && !hairList.includes(draftLook.hair)) draftLook.hair = hairList[0];
      const outfits = (lists.outfits ?? []).filter(o => Number(o.woman ? 1 : 0) === draftLook.woman && isOutfitUnlocked(o));
      if (outfits.length && !outfits.some(o => o.id === draftLook.outfit)) draftLook.outfit = outfits[0].id;
      sendLookUpdate({ woman: draftLook.woman, hair: draftLook.hair, outfit: draftLook.outfit });
      renderLookEditor();
    };
  }

  const skins = lists.skins ?? [];
  $('look-skins').replaceChildren(...skins.map(s => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'swatch';
    btn.style.background = s.hex ?? '#e0b899';
    btn.title = s.name ?? String(s.tone);
    btn.setAttribute('aria-label', s.name ?? String(s.tone));
    btn.setAttribute('aria-pressed', draftLook.skin === s.tone);
    btn.onclick = () => { draftLook.skin = s.tone; sendLookUpdate({ skin: s.tone }); renderLookEditor(); };
    return btn;
  }));

  const hairs = (woman ? lists.hairs?.female : lists.hairs?.male) ?? [];
  $('look-hairs').replaceChildren(...hairs.map(h => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = h;
    btn.setAttribute('aria-pressed', draftLook.hair === h);
    btn.onclick = () => { draftLook.hair = h; sendLookUpdate({ hair: h }); renderLookEditor(); };
    return btn;
  }));

  const hairColors = lists.hair_colours ?? [];
  $('look-hair-colors').replaceChildren(...hairColors.map(c => {
    const hex = typeof c === 'string' ? c : c.hex;
    const label = typeof c === 'string' ? c : (c.name ?? c.hex);
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'swatch';
    btn.style.background = hex;
    btn.title = label;
    btn.setAttribute('aria-label', label);
    btn.setAttribute('aria-pressed', String(draftLook.hair_colour).toLowerCase() === String(hex).toLowerCase());
    btn.onclick = () => { draftLook.hair_colour = hex; sendLookUpdate({ hair_colour: hex }); renderLookEditor(); };
    return btn;
  }));

  const outfits = (lists.outfits ?? []).filter(o => o.woman === undefined || Number(o.woman ? 1 : 0) === woman);
  $('look-outfits').replaceChildren(...outfits.map(o => {
    const unlocked = isOutfitUnlocked(o);
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = unlocked ? o.name : `${o.name} (Locked)`;
    if (!unlocked) btn.className = 'locked';
    btn.setAttribute('aria-pressed', draftLook.outfit === o.id);
    btn.onclick = () => {
      if (!unlocked) { toast(`Earn the "${o.unlock}" accolade in Civ13 to unlock this outfit.`); return; }
      draftLook.outfit = o.id;
      sendLookUpdate({ outfit: o.id });
      renderLookEditor();
    };
    return btn;
  }));

  const earned = new Set(profile?.badges_earned ?? []);
  const badgeEntries = [['', { name: 'None' }], ...Object.entries(lists.badges ?? {})];
  $('look-badges').replaceChildren(...badgeEntries.map(([id, info]) => {
    const unlocked = !id || earned.has(id) || info.source === 'starter';
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = unlocked ? info.name : `${info.name} (Locked)`;
    if (!unlocked) btn.className = 'locked';
    btn.title = info.desc ?? '';
    btn.setAttribute('aria-pressed', (draftLook.badge || '') === id);
    btn.onclick = () => {
      if (!unlocked) { toast(info.desc || 'Earn this badge in Hotel Delphine or Civ13.'); return; }
      draftLook.badge = id;
      sendLookUpdate({ badge: id });
      renderLookEditor();
    };
    return btn;
  }));
}

function isOutfitUnlocked(o) {
  if (!o.unlock) return true;
  return Boolean(profile?.unlocks?.includes(o.unlock) || profile?.unlocks?.includes(o.id) || profile?.badges_earned?.includes(o.unlock));
}

function sendLookUpdate(patch) {
  if (me) act('set_look', patch);
  else pendingLook = { ...(pendingLook ?? {}), ...patch };
}

// ---- Phase 2: Rooms & Owner Settings ----

for (const btn of document.querySelectorAll('[data-rooms-tab]')) {
  btn.onclick = () => {
    roomsTab = btn.dataset.roomsTab;
    for (const other of document.querySelectorAll('[data-rooms-tab]')) other.setAttribute('aria-pressed', other === btn);
    renderRooms();
  };
}
$('room-search').oninput = () => renderRooms();
$('room-create-open').onclick = () => { $('room-create-form').hidden = !$('room-create-form').hidden; };
$('cr-cancel').onclick = () => { $('room-create-form').hidden = true; };

$('room-create-form').addEventListener('submit', async event => {
  event.preventDefault();
  const name = $('cr-name').value.trim();
  if (!name) return;
  const answer = await act('create_room', { name, size: $('cr-size').value, wall: selectedCreateWall, floor: $('cr-floor').value });
  if (answer.room) {
    $('room-create-form').hidden = true;
    $('cr-name').value = '';
    shut();
    following?.abort();
    follow(answer.room);
  }
});

function renderRooms() {
  const q = $('room-search').value.trim().toLowerCase();
  const filtered = roomsCache.filter(r => {
    const isGuestRoom = Boolean(r.owner) || r.public === false;
    if (roomsTab === 'public' && isGuestRoom) return false;
    if (roomsTab === 'guest' && !isGuestRoom) return false;
    if (q && !String(r.name ?? '').toLowerCase().includes(q)) return false;
    return true;
  });
  if (!filtered.length) {
    const empty = document.createElement('p');
    empty.className = 'muted-line';
    empty.textContent = roomsTab === 'guest' ? 'No guest rooms match. Create yours above.' : 'No rooms match your search.';
    $('rooms').replaceChildren(empty);
    return;
  }
  $('rooms').replaceChildren(...filtered.map(r => {
    const go = document.createElement('button');
    go.type = 'button';
    go.className = 'room-item';
    const meta = document.createElement('span');
    meta.className = 'room-meta';
    const title = document.createElement('span');
    title.className = 'room-title';
    const lockTag = r.access === 'locked' ? '[Locked] ' : r.access === 'doorbell' ? '[Doorbell] ' : '';
    title.textContent = `${lockTag}${r.name}`;
    meta.append(title);
    if (r.owner) {
      const sub = document.createElement('span');
      sub.className = 'room-sub';
      sub.textContent = r.owner === myPlayer ? 'Your room' : 'Guest suite';
      meta.append(sub);
    }
    const many = document.createElement('small');
    const cap = r.max_guests ? `${r.guests}/${r.max_guests}` : (r.guests === 1 ? '1 guest' : `${r.guests} guests`);
    many.textContent = r.id === room.id ? `Here (${cap})` : cap;
    go.append(meta, many);
    if (r.id === room.id) go.setAttribute('aria-current', 'true');
    go.onclick = async () => {
      shut();
      if (r.id === room.id) return;
      const ans = await act('room', { id: r.id });
      if (ans.room && ans.room !== room.id) { following?.abort(); follow(ans.room); }
      else if (ans.doorbell) toast('Doorbell rung. Waiting for the host.');
    };
    return go;
  }));
}

function populateSettingsForm() {
  if (!room?.plan) return;
  $('set-name').value = room.plan.name ?? '';
  $('set-access').value = room.plan.access ?? 'open';
  $('set-arrange').checked = Boolean(room.plan.arrange);
  $('set-rugs').checked = Boolean(room.plan.rugs?.length);
  selectedSettingsWall = room.plan.wall ?? selectedSettingsWall;
  $('set-walls')._refresh?.();
  if (room.plan.floor) $('set-floor').value = room.plan.floor;
}

$('settings-form').addEventListener('submit', async event => {
  event.preventDefault();
  if (!room?.plan) return;
  const w = room.plan.width, d = room.plan.depth;
  const rugs = $('set-rugs').checked ? [[2, 2, Math.max(2, w - 2), Math.max(2, d - 2), '#8d3b32', '#c79a4b']] : [];
  const ans = await act('room_settings', {
    id: room.id,
    name: $('set-name').value.trim(),
    access: $('set-access').value,
    arrange: $('set-arrange').checked ? 1 : 0,
    wall: selectedSettingsWall,
    floor: $('set-floor').value,
    rugs,
  });
  if (!ans.error) { toast('Room settings saved.'); shut(); }
});

$('set-delete').onclick = async () => {
  if (!room?.plan) return;
  if (!confirm('Delete your room? Guests inside will return to the lobby.')) return;
  const ans = await act('delete_room', { id: room.id });
  if (!ans.error) {
    shut();
    following?.abort();
    follow(ans.room ?? 'lobby');
  }
};

// ---- Phase 3: Friends ----

async function refreshFriends() {
  const data = await ask('friends').catch(() => ({}));
  if (Array.isArray(data.friends)) friendsList = data.friends;
}

function renderFriends() {
  const box = $('friends-list');
  if (!friendsList.length) {
    const empty = document.createElement('p');
    empty.className = 'muted-line';
    empty.textContent = 'No friends yet. Tap a guest in the room to add them.';
    box.replaceChildren(empty);
    return;
  }
  box.replaceChildren(...friendsList.map(f => {
    const row = document.createElement('div');
    row.className = 'friend-row';
    const info = document.createElement('div');
    info.className = 'friend-info';
    const name = document.createElement('span');
    name.className = 'friend-name';
    const dot = document.createElement('span');
    dot.className = f.online ? 'dot on' : 'dot';
    name.append(dot, f.name ?? f.player);
    const where = document.createElement('span');
    where.className = 'friend-room';
    where.textContent = f.online ? (f.room_name ?? 'In the hotel') : 'Offline';
    info.append(name, where);

    const btns = document.createElement('div');
    btns.className = 'friend-btns';
    if (f.online && f.room_id && f.room_id !== room?.id) {
      const join = document.createElement('button');
      join.className = 'sm main';
      join.textContent = 'Join';
      join.onclick = async () => {
        shut();
        const ans = await act('room', { id: f.room_id });
        if (ans.room && ans.room !== room.id) { following?.abort(); follow(ans.room); }
        else if (ans.doorbell) toast('Doorbell rung. Waiting for the host.');
      };
      btns.append(join);
    }
    const rem = document.createElement('button');
    rem.className = 'sm plain';
    rem.textContent = 'Remove';
    rem.onclick = async () => {
      await act('friend_remove', { target: String(f.player) });
      await refreshFriends();
      renderFriends();
    };
    btns.append(rem);
    row.append(info, btns);
    return row;
  }));
}

// ---- Guest Card (Social + Owner + Mod) ----

function card(who) {
  if (!who) { shut(); return; }
  const thing = who.on && room.things.get(who.on), what = thing && room.kinds[thing.kind]?.[0]?.toLowerCase(), { doing } = who;
  const selfCard = who.id === me;
  $('card').hidden = false;
  $('card-name').textContent = who.name;

  const badgeInfo = who.badge && lists?.badges?.[who.badge];
  $('card-badge').hidden = !badgeInfo;
  if (badgeInfo) $('card-badge').textContent = badgeInfo.name;

  let status = selfCard ? 'That is you.'
    : doing?.startsWith('dance:') ? `Dancing: ${doing.slice(6)}`
    : doing === 'sit' ? `Sitting on the ${what ?? 'seat'}`
    : doing === 'lie' ? 'Lying down'
    : doing === 'keys' ? `Playing the ${what ?? 'piano'}`
    : doing === 'drums' ? 'Playing the drums'
    : doing === 'decks' ? 'Playing records'
    : doing === 'mic' ? 'At the microphone'
    : doing === 'arcade' ? 'Playing an arcade game'
    : doing === 'read' ? 'Reading'
    : 'Here in the room';
  if (who.drink && !selfCard) status += ` (holding ${who.drink})`;
  $('card-doing').textContent = status;

  $('card-wave').hidden = $('card-whisper').hidden = $('card-friend').hidden = $('card-mute').hidden = selfCard;
  $('card-mute').textContent = muted.has(who.id) ? 'Show chat' : 'Hide chat';

  const isFriend = Boolean(who.player && friendsList.some(f => f.player === who.player));
  $('card-friend').textContent = isFriend ? 'Remove friend' : 'Add friend';

  $('card-owner-row').hidden = selfCard || !isRoomOwner();
  $('card-mod-row').hidden = selfCard || !isMod;
  $('card-mod-mute').textContent = who.muted ? 'Unmute' : 'Mute';
  $('card-report-wrap').hidden = selfCard || isMod;
  $('card-report-form').hidden = true;
}

$('card-wave').onclick = () => { act('gesture', { name: 'wave' }); shut(); };
$('card-whisper').onclick = () => {
  const who = room.guests.get(room.chosen);
  shut();
  if (!who) return;
  $('line').value = `/w ${who.name} `;
  $('line').focus();
};
$('card-friend').onclick = async () => {
  const who = room.guests.get(room.chosen);
  if (!who) return;
  const target = String(who.player ?? who.id);
  const isFriend = Boolean(who.player && friendsList.some(f => f.player === who.player));
  await act(isFriend ? 'friend_remove' : 'friend_add', { target });
  await refreshFriends();
  card(room.guests.get(who.id));
};
$('card-mute').onclick = () => { const id = room.chosen; if (!muted.delete(id)) muted.add(id); card(room.guests.get(id)); };
$('card-room-kick').onclick = () => {
  const who = room.guests.get(room.chosen);
  if (who) act('room_kick', { target: String(who.player ?? who.id) });
  shut();
};
$('card-mod-mute').onclick = () => {
  const who = room.guests.get(room.chosen);
  if (!who) return;
  act(who.muted ? 'mod_unmute' : 'mod_mute', { target: String(who.player ?? who.id), minutes: 10 });
  shut();
};
$('card-mod-kick').onclick = () => {
  const who = room.guests.get(room.chosen);
  if (who) act('mod_kick', { target: String(who.player ?? who.id) });
  shut();
};
$('card-mod-ban').onclick = () => {
  const who = room.guests.get(room.chosen);
  if (!who) return;
  if (!confirm(`Ban ${who.name} from Hotel Delphine?`)) return;
  act('mod_ban', { target: String(who.player ?? who.id) });
  shut();
};
$('card-report').onclick = () => { $('card-report-form').hidden = !$('card-report-form').hidden; $('card-report-reason').focus(); };
$('card-report-cancel').onclick = () => { $('card-report-form').hidden = true; };
$('card-report-form').addEventListener('submit', async event => {
  event.preventDefault();
  const who = room.guests.get(room.chosen), reason = $('card-report-reason').value.trim();
  if (!who || !reason) return;
  await act('report', { target: String(who.player ?? who.id), reason });
  $('card-report-reason').value = '';
  shut();
});

// ---- Chat & Typing Indicator ----

let typingSent = false, typingTimer = 0;
function setTyping(active) {
  if (!me || typingSent === active) return;
  typingSent = active;
  ask('do', { do: 'typing', active: active ? 1 : 0 }).catch(() => {});
}
$('line').addEventListener('input', () => {
  const hasText = $('line').value.trim().length > 0;
  clearTimeout(typingTimer);
  if (hasText) {
    setTyping(true);
    typingTimer = setTimeout(() => setTyping(false), 3000);
  } else {
    setTyping(false);
  }
});
$('line').addEventListener('blur', () => { clearTimeout(typingTimer); setTyping(false); });

$('chat').addEventListener('submit', async event => {
  event.preventDefault();
  const text = $('line').value.trim();
  if (!text) return;
  $('line').value = '';
  clearTimeout(typingTimer);
  setTyping(false);

  const wMatch = text.match(/^\/(?:w|whisper)\s+(.+)$/i);
  if (wMatch) {
    const rest = wMatch[1].trim();
    // Match against a guest name in the room (longest match first) or fall back to first token
    let targetGuest = null, msg = '';
    for (const g of room.guests.values()) {
      if (g.id === me) continue;
      if (rest.toLowerCase().startsWith(g.name.toLowerCase() + ' ')) {
        if (!targetGuest || g.name.length > targetGuest.name.length) {
          targetGuest = g;
          msg = rest.slice(g.name.length).trim();
        }
      }
    }
    if (!targetGuest) {
      const sp = rest.indexOf(' ');
      if (sp <= 0) { toast('Use: /w Name message'); $('line').value = text; return; }
      const targetName = rest.slice(0, sp);
      msg = rest.slice(sp + 1).trim();
      const ans = await act('whisper', { target: targetName, text: msg });
      if (!ans.error && !ans.said) say(guest(), msg, true, `To ${targetName}`);
      return;
    }
    const ans = await act('whisper', { target: String(targetGuest.player ?? targetGuest.id), text: msg });
    if (!ans.error && !ans.said) say(guest(), msg, true, `To ${targetGuest.name}`);
    return;
  }

  const answer = await act('say', { text });
  if (answer.said || answer.error) $('line').value ||= text;
});

// ---- Arranging the furniture + Catalogue ----

function arrange(on) {
  arranging = on;
  placingKind = null;
  $('arrange').hidden = !on;
  $('catalogue').hidden = true;
  $('arrange-open').setAttribute('aria-pressed', on);
  if (!room) return;
  room.picked = room.ghost = null;
  $('arrange-turn').disabled = true;
  $('arrange-remove').disabled = true;
  $('arrange-said').textContent = 'Tap a piece of furniture to move it, or open the Catalogue to add more.';
}
$('arrange-open').onclick = () => { shut(); arrange(!arranging); };
$('arrange-done').onclick = () => arrange(false);
$('arrange-turn').onclick = () => {
  if (placingKind) {
    placingDir = turnedOnce(placingDir);
    if (room.ghost) room.ghost = { ...room.ghost, dir: placingDir, fits: room.fits(room.ghost.thing, room.ghost.x, room.ghost.y, placingDir) };
    return;
  }
  const thing = room.things.get(room.picked);
  if (!thing) return;
  let dir = thing.dir;
  for (let i = 0; i < 3; i++) { dir = turnedOnce(dir); if (room.fits(thing, thing.x, thing.y, dir)) break; }
  if (dir !== thing.dir && room.fits(thing, thing.x, thing.y, dir)) act('place', { thing: thing.id, x: thing.x, y: thing.y, dir });
  else toast("It can't be turned here.");
};
$('arrange-remove').onclick = async () => {
  if (!room.picked) return;
  const id = String(room.picked);
  room.picked = null;
  $('arrange-turn').disabled = true;
  $('arrange-remove').disabled = true;
  await act('remove_thing', { thing: id });
};
$('arrange-cat-toggle').onclick = () => {
  $('catalogue').hidden = !$('catalogue').hidden;
  if (!$('catalogue').hidden) renderCatalogue();
};
$('cat-search').oninput = () => renderCatalogue();

function renderCatalogue() {
  if (!lists?.kinds) return;
  const q = $('cat-search').value.trim().toLowerCase();
  const entries = Object.entries(lists.kinds).filter(([k, info]) => {
    const label = String(info[0] ?? k).toLowerCase();
    return !q || label.includes(q) || k.includes(q);
  });
  $('cat-list').replaceChildren(...entries.map(([kind, info]) => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = info[0] ?? kind;
    btn.setAttribute('aria-pressed', placingKind === kind);
    btn.onclick = () => {
      placingKind = kind;
      placingDir = 2;
      room.picked = null;
      $('arrange-turn').disabled = false;
      $('arrange-remove').disabled = true;
      $('catalogue').hidden = true;
      $('arrange-said').textContent = `Placing ${info[0] ?? kind}: tap the floor to place, or press T to turn.`;
    };
    return btn;
  }));
}

// ---- Phase 3 & 4 Overlays: Piano, Game Table, Jukebox ----

function buildPiano() {
  $('piano-keys').replaceChildren(...PIANO_KEYS.map(k => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = k.black ? 'pkey black' : 'pkey';
    btn.dataset.note = k.note;
    btn.textContent = k.label;
    btn.onpointerdown = e => { e.preventDefault(); playPianoKey(k.note, btn); };
    return btn;
  }));
}
function playPianoKey(note, btn) {
  audio.unlock();
  audio.note(note, false);
  ask('do', { do: 'piano_note', note }).catch(() => {});
  const el = btn ?? $('piano-keys').querySelector(`[data-note="${CSS.escape(note)}"]`);
  if (el) { el.classList.add('active'); setTimeout(() => el.classList.remove('active'), 180); }
}
$('piano-close').onclick = () => { pianoDismissed = true; $('piano-overlay').hidden = true; };

function openGameOverlay(thingId) {
  activeGameThing = thingId;
  $('game-overlay').hidden = false;
  $('jukebox-overlay').hidden = true;
  $('game-title').textContent = room.things.get(thingId)?.kind === 'card_table' ? 'Card Table' : 'Game Table';
  $('cards-section').hidden = true;
  refreshCards();
  renderTTT();
}
$('game-close').onclick = () => { $('game-overlay').hidden = true; };
$('dice-d6').onclick = () => act('roll_dice', { sides: 6 });
$('dice-d20').onclick = () => act('roll_dice', { sides: 20 });
$('ttt-join').onclick = () => act('ttt_join', activeGameThing ? { thing: String(activeGameThing) } : {});
$('ttt-reset').onclick = () => act('ttt_reset', {});

function renderTTT() {
  const ttt = room?.plan?.game?.ttt;
  const board = ttt?.board ?? Array(9).fill('');
  const status = !ttt ? 'Join to start a match.'
    : ttt.winner ? (ttt.winner === 'draw' ? 'Draw game.' : `${ttt.winner} wins!`)
    : ttt.turn ? `Turn: ${ttt.turn}`
    : 'Waiting for players.';
  $('ttt-status').textContent = status;
  $('ttt-board').replaceChildren(...board.map((cell, i) => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'ttt-cell';
    btn.textContent = cell || '';
    btn.disabled = Boolean(cell) || Boolean(ttt?.winner);
    btn.onclick = () => act('ttt_move', { cell: i + 1 });
    return btn;
  }));
}

// ---- The card game (mtg.mjs), in a window over the room ----

const CARDS_LOOK_MS = 5000;
let cardsAt = null, cardsGame = null;

/** Asks the card game which games go on, and shows those of this table and the guest's own. */
async function refreshCards() {
  const table = activeGameThing;
  const answer = await fetch('/mtg/api/v1/matches').then(async r => ({ status: r.status, ...(await r.json()) })).catch(() => ({ status: 0 }));
  if (table !== activeGameThing || $('game-overlay').hidden) return;
  $('cards-section').hidden = answer.status === 404; // this host has no card game
  const games = answer.matches ?? [], [here] = room?.plan?.game?.cards?.[table] ?? [];
  const isMine = game => typeof game.yourSeat === 'number';
  const names = game => (game.players ?? []).map(p => p.name).join(' against ');
  const rows = games.filter(isMine).map(game => {
    const other = (game.players ?? []).find(p => p.seat !== game.yourSeat);
    return [game.stage === 'waiting' ? 'You are waiting for an opponent.' : `Your game against ${other?.name ?? 'somebody'}`, 'Go back', game, here ? null : table];
  });
  const live = games.find(game => game.matchId === here && !isMine(game));
  if (live) rows.push(live.joinable ? [`${names(live)} is waiting for an opponent.`, 'Play', live, table] : [names(live), 'Watch', live, null]);
  $('cards-list').replaceChildren(...(rows.length ? rows : [[Array.isArray(answer.matches) ? 'Nobody is playing here.' : "The card game isn't answering right now."]]).map(([text, label, game, at]) => {
    const li = document.createElement('li'), said = document.createElement('span');
    said.textContent = text;
    li.append(said);
    if (label) {
      const btn = document.createElement('button');
      btn.className = 'sm main';
      btn.textContent = label;
      btn.onclick = () => openCards(at, { match: game.matchId, ...(label === 'Watch' ? {} : { do: 'join' }) });
      li.append(btn);
    }
    return li;
  }));
  $('cards-new').hidden = Boolean(live) || games.some(game => isMine(game) && !game.practice && (game.matchId === here || game.stage !== 'waiting')); // a new table replaces one that waits elsewhere
}
setInterval(() => { if (me && !$('game-overlay').hidden && !$('cards-section').hidden) refreshCards(); }, CARDS_LOOK_MS);

function openCards(table, query = {}) {
  cardsAt = table;
  cardsGame = null;
  $('cards-frame').src = `/mtg?${new URLSearchParams({ in: 'hotel', ...query })}`;
  showCards();
}
function showCards() {
  closeOverlays();
  $('cards-back').hidden = true;
  $('cards-window').hidden = false;
  $('cards-frame').focus();
}
function closeCards() {
  cardsGame = null;
  $('cards-window').hidden = $('cards-back').hidden = true;
  $('cards-frame').removeAttribute('src');
}
/** Back to the room. A game the guest has a seat in goes on behind it, and a button leads back to it. */
$('cards-hide').onclick = () => {
  if (!cardsGame) { closeCards(); return; }
  $('cards-window').hidden = true;
  $('cards-back').hidden = false;
};
$('cards-back').onclick = showCards;
$('cards-new').onclick = () => openCards(activeGameThing, { do: 'table' });
$('cards-solo').onclick = () => openCards(activeGameThing);

/** The window says which game is on in it; one against another guest is noted at the table, for the others there. */
addEventListener('message', event => {
  const told = event.data?.mtg;
  if (event.origin !== location.origin || event.source !== $('cards-frame').contentWindow || !told || !me) return;
  const game = typeof told.match === 'string' && typeof told.seat === 'number' ? told.match : null;
  if (game && game !== cardsGame && !told.practice && room?.things.has(cardsAt)) ask('do', { do: 'cards_sit', thing: cardsAt, game }).catch(() => {});
  cardsGame = game;
});

function openJukeboxOverlay() {
  $('jukebox-overlay').hidden = false;
  $('game-overlay').hidden = true;
  renderJukebox();
}
$('jukebox-close').onclick = () => { $('jukebox-overlay').hidden = true; };
$('jukebox-skip').onclick = () => act('jukebox_skip', {});

function renderJukebox() {
  const jb = room?.plan?.jukebox;
  const trackName = id => lists?.tracks?.find(t => t.id === id)?.title ?? id;
  $('jukebox-now').textContent = jb?.current ? `Now playing: ${trackName(jb.current)}` : 'Nothing playing. Pick a track below.';
  const queue = jb?.queue ?? [];
  if (!queue.length) {
    const li = document.createElement('li');
    li.textContent = 'Queue is empty.';
    $('jukebox-queue').replaceChildren(li);
  } else {
    $('jukebox-queue').replaceChildren(...queue.map(id => Object.assign(document.createElement('li'), { textContent: trackName(id) })));
  }
}

// ---- Keyboard shortcuts ----

const OPENS = { KeyH: 'history', KeyG: 'moves', KeyR: 'rooms', KeyF: 'friends', KeyL: 'look' };
const HEADS = { KeyW: [1, 1], KeyA: [-1, 1], KeyS: [-1, -1], KeyD: [1, -1], ArrowUp: [1, 1], ArrowLeft: [-1, 1], ArrowDown: [-1, -1], ArrowRight: [1, -1] };
const held = new Set();
function stride() {
  const who = guest(), heads = [...held].map(key => HEADS[key]);
  if (!who || !heads.length) return;
  const dx = Math.sign(heads.reduce((sum, h) => sum + h[0], 0)), dy = Math.sign(heads.reduce((sum, h) => sum + h[1], 0)), to = (dx || dy) && room.step(who, dx, dy);
  if (to) ask('do', { do: 'walk', x: to[0], y: to[1], z: to[2] }).catch(() => {});
}
setInterval(stride, 300);

addEventListener('keydown', event => {
  if (!me || event.ctrlKey || event.metaKey || event.altKey) return;
  if (event.code === 'Escape') {
    if (placingKind) { placingKind = null; room.ghost = null; return; }
    shut();
    arrange(false);
    closeOverlays();
    document.activeElement?.blur();
    return;
  }
  if (document.activeElement?.closest('input, select, textarea')) return;

  // Piano keyboard playing when overlay is open
  if (!$('piano-overlay').hidden && !event.repeat) {
    const keyChar = event.key.toLowerCase();
    const match = PIANO_KEYS.find(k => k.key === keyChar);
    if (match) { playPianoKey(match.note); event.preventDefault(); return; }
  }

  if (event.code === 'Enter' && !document.activeElement?.closest('button, a')) $('line').focus();
  else if (event.repeat && event.code in HEADS) { /* held already */ }
  else if (event.code in HEADS) { held.add(event.code); room.pan = null; stride(); }
  else if (event.code in OPENS) document.querySelector(`[data-panel="${OPENS[event.code]}"]`)?.click();
  else if (event.code === 'KeyE' && (room?.plan?.arrange || isRoomOwner())) $('arrange-open').click();
  else if (event.code === 'KeyT' && arranging) $('arrange-turn').click();
  else if (/^Digit\d$/.test(event.code)) $(document.querySelector('[data-moves][aria-pressed="true"]').dataset.moves).children[(Number(event.code[5]) + 9) % 10]?.click();
  else return;
  event.preventDefault();
});
addEventListener('keyup', event => held.delete(event.code));
addEventListener('blur', () => held.clear());

if (matchMedia('(hover: none)').matches) $('line').placeholder = 'Say something';

/** For the tests. */
export const page = { get room() { return room; }, get me() { return me; }, act, art: () => art, audio };
