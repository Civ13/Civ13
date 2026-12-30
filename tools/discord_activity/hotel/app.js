// The page of Hotel Delphine that Discord opens: checks a guest in, follows the room they are in,
// handles live character previewing, full wardrobe & tailoring customization, personal rooms, decorating, audio, social tools, and minigames.
import { Painter } from './paint.js';
import { Art, project, Room, turnedOnce } from './room.js';
import { PreviewStage } from './preview.js';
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

const lookJsonCache = new Map();
const moveJsonCache = new Map();

async function ask(path, body, signal) {
  if (!body && path.startsWith('look?id=')) {
    const id = path.slice('look?id='.length);
    if (lookJsonCache.has(id)) return lookJsonCache.get(id);
    const req = rawAsk(path, null, signal).then(ans => {
      if (ans.error) lookJsonCache.delete(id);
      return ans;
    });
    lookJsonCache.set(id, req);
    if (lookJsonCache.size > 240) lookJsonCache.delete(lookJsonCache.keys().next().value);
    return req;
  }
  if (!body && path.startsWith('move?name=')) {
    const name = decodeURIComponent(path.slice('move?name='.length));
    if (moveJsonCache.has(name)) return moveJsonCache.get(name);
    const req = rawAsk(path, null, signal).then(ans => {
      if (ans.error) moveJsonCache.delete(name);
      return ans;
    });
    moveJsonCache.set(name, req);
    return req;
  }
  return rawAsk(path, body, signal);
}

async function rawAsk(path, body, signal) {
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
  $('entry-mirror-slot').hidden = true;
  $('name').hidden = true;
  $('entry').querySelector('button.main').hidden = true;
  $('entry-look').hidden = true;
  $('entry').querySelector('label').hidden = true;
}

async function act(what, more = {}) {
  const answer = await ask('do', { do: what, ...more }).catch(() => ({ error: 'offline', message: QUIET }));
  if (answer.error === 'absent') { leave(answer.message); return answer; }
  if (answer.status === 401 && !inDiscord) { leave(answer.message); showSignIn(answer); return answer; }
  if (answer.profile) syncProfileMeta(answer.profile);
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

const EMPTY_LOOK = () => ({
  woman: 0,
  skin: 0,
  eye_colour: '#5a4028',
  hair: 'Short Hair',
  hair_colour: '#4a3020',
  hair_design: null,
  facial_hair: 'Shaved',
  facial_colour: '',
  outfit: 1,
  custom_under: '',
  under_fabric: '',
  suit: '',
  shoes: '',
  head: '',
  glasses: '',
  neck: '',
  neck_colour: '#8b2635',
  gloves: '',
  belt: '',
  badge: 'guest',
});

let painter = null, art = null, room = null, preview = null, lists = null, me = null, myPlayer = null, profile = null, isMod = false;
let following = null, whisperLoop = null, zoom = 1, arranging = false;
let roomsTab = 'public', roomsCache = [], friendsList = [];
let draftLook = EMPTY_LOOK(), committedLook = EMPTY_LOOK();
let pendingLook = null, lookFromEntry = false, lookTab = 'body', hairFilter = 'fit', hairMode = 'single', outfitCat = 'all', outfitFit = 'all';
let previewDrink = '', previewTimer = 0, previewSeq = 0, liveSyncTimer = 0, lookDirty = false;
let tailorSlot = 'under', tailorBodyId = 'made_shirt', tailorFabric = 'cloth', tailorColors = ['#e8dec9'], tailorOptions = [];
let placingKind = null, placingDir = 2;
let activeGameThing = null, pianoDismissed = false, lastDoing = null;
let selectedCreateWall = '#e8dec9', selectedSettingsWall = '#e8dec9';
const doorbellQueue = [];
const muted = new Set(), history = [], names = new Map(), typingBoxes = new Map();

// Mount mirror inside entry screen initially
$('entry-mirror-slot').append($('mirror-box'));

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

preview = new PreviewStage(
  $('look-canvas'),
  id => ask(`look?id=${encodeURIComponent(id)}`),
  name => ask(`move?name=${encodeURIComponent(name)}`),
  label => { $('mirror-angle').textContent = label; $('mirror-spin').setAttribute('aria-pressed', preview.autoSpin); },
);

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
  populateMirrorPoses();
  initTailorDefaults();
  buildPiano();
  requestAnimationFrame(tick);

  // Load saved profile immediately so returning & first-time guests see their character before check-in
  const p = await ask('profile').catch(() => null);
  if (p && !p.error) {
    applyProfile(p);
    if (!$('name').value && p.name) $('name').value = p.name;
    if (p.preview_id) preview?.showLook(p.preview_id);
    else requestPreview(true);
  } else {
    requestPreview(true);
  }
})();

function populateMirrorPoses() {
  const sel = $('mirror-pose');
  const core = [
    ['idle', 'Pose: Stand & breathe'],
    ['walk', 'Pose: Walk cycle'],
    ['sit', 'Pose: Seated'],
  ];
  const baseGroup = document.createElement('optgroup');
  baseGroup.label = 'Basic poses';
  for (const [val, label] of core) baseGroup.append(Object.assign(document.createElement('option'), { value: val, textContent: label }));

  const gestureGroup = document.createElement('optgroup');
  gestureGroup.label = 'Gestures';
  for (const g of lists.gestures ?? []) {
    gestureGroup.append(Object.assign(document.createElement('option'), { value: `gesture:${g}`, textContent: `Gesture: ${g[0].toUpperCase() + g.slice(1)}` }));
  }

  const danceGroup = document.createElement('optgroup');
  danceGroup.label = 'Dances';
  for (const d of lists.dances ?? []) {
    danceGroup.append(Object.assign(document.createElement('option'), { value: `dance:${d}`, textContent: `Dance: ${d[0].toUpperCase() + d.slice(1)}` }));
  }
  sel.replaceChildren(baseGroup, gestureGroup, danceGroup);
}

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

// ---- Mirror stage controls ----

function mountMirror(inStudio) {
  const box = $('mirror-box');
  box.classList.toggle('compact', !inStudio);
  if (inStudio) $('look-mirror-slot').append(box);
  else $('entry-mirror-slot').append(box);
}

$('mirror-left').onclick = () => { preview.autoSpin = false; preview.turn(-1); };
$('mirror-right').onclick = () => { preview.autoSpin = false; preview.turn(1); };
$('mirror-spin').onclick = () => {
  preview.autoSpin = !preview.autoSpin;
  $('mirror-spin').setAttribute('aria-pressed', preview.autoSpin);
};
$('mirror-zoom').onclick = () => {
  const next = preview.framing === 'face' ? 'full' : 'face';
  preview.setFraming(next);
  $('mirror-zoom').setAttribute('aria-pressed', next === 'face');
};
$('mirror-pose').onchange = () => preview.setMotion($('mirror-pose').value);
$('mirror-drink').onchange = () => { previewDrink = $('mirror-drink').value; requestPreview(true); };
$('mirror-light').onchange = () => { preview.backdrop = $('mirror-light').value; };

// ---- Checking in ----

try { $('name').value = localStorage.getItem('hotel-name') ?? ''; } catch { /* ignore */ }

$('entry-look').onclick = async () => {
  await ready;
  lookFromEntry = true;
  openPanel('look');
};

$('entry-random').onclick = async () => {
  await ready;
  randomizeDraftLook();
  await applyDraftLook(true);
};

$('look-entry-done').onclick = async () => {
  await applyDraftLook(true);
  lookFromEntry = false;
  shut();
};

$('entry').addEventListener('submit', async event => {
  event.preventDefault();
  if (!painter) return;
  await ready;
  audio.unlock();
  if (lookDirty || pendingLook) await applyDraftLook(true);
  const name = $('name').value.trim(), answer = await ask('do', { do: 'enter', name }).catch(() => ({ message: QUIET }));
  if (!answer.me) { $('entry-said').textContent = answer.said ?? answer.message ?? QUIET; return; }
  try { localStorage.setItem('hotel-name', name); } catch { /* ignore */ }
  me = answer.me;
  isMod = Boolean(answer.is_mod);
  if (answer.profile) applyProfile(answer.profile);
  if (pendingLook) {
    const patch = pendingLook;
    pendingLook = null;
    await act('set_look', patch);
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

function cloneLook(src) {
  return {
    woman: Number(src.woman ? 1 : 0),
    skin: Number.isFinite(Number(src.skin)) ? Number(src.skin) : 0,
    eye_colour: src.eye_colour || '#5a4028',
    hair: src.hair || 'Short Hair',
    hair_colour: src.hair_colour || '#4a3020',
    hair_design: Array.isArray(src.hair_design) && src.hair_design.length === 3 ? [...src.hair_design] : null,
    facial_hair: src.facial_hair || 'Shaved',
    facial_colour: src.facial_colour ?? '',
    outfit: Number(src.outfit) || 1,
    custom_under: src.custom_under ?? '',
    under_fabric: src.under_fabric ?? '',
    suit: src.suit ?? '',
    shoes: src.shoes ?? '',
    head: src.head ?? '',
    glasses: src.glasses ?? '',
    neck: src.neck ?? '',
    neck_colour: src.neck_colour ?? '#8b2635',
    gloves: src.gloves ?? '',
    belt: src.belt ?? '',
    badge: src.badge ?? '',
  };
}

function syncProfileMeta(p) {
  if (!p || p.error) return;
  profile = p;
  if (p.player) myPlayer = p.player;
}

function applyProfile(p) {
  syncProfileMeta(p);
  draftLook = cloneLook(p);
  committedLook = cloneLook(p);
  hairMode = draftLook.hair_design ? 'mix' : 'single';
  lookDirty = false;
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
  mountMirror(false);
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
    if (fromPlayer && myPlayer && fromPlayer === myPlayer) return;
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
  if (preview && (!$('entry').hidden || (!$('panel').hidden && !$('panel-look').hidden))) {
    preview.draw(now);
    $('mirror-status').hidden = !preview.loading;
  }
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
const PANEL_TITLES = { history: 'Chat', moves: 'Dances and gestures', rooms: 'Rooms', friends: 'Friends', look: 'Wardrobe & Character Studio', settings: 'Room settings' };

function shut(keep = false) {
  $('panel').hidden = $('card').hidden = true;
  $('panel').classList.remove('look-open', 'look-from-entry');
  $('card-report-form').hidden = true;
  if (!me && !$('entry').hidden) mountMirror(false);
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
  $('panel').classList.toggle('look-open', which === 'look');
  $('panel').classList.toggle('look-from-entry', which === 'look' && lookFromEntry);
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
    mountMirror(true);
    $('look-entry-done').hidden = !lookFromEntry;
    $('look-apply').hidden = lookFromEntry;
    $('look-live-wrap').hidden = !me || lookFromEntry;
    if (!profile) {
      const p = await ask('profile').catch(() => ({}));
      if (p && !p.error) applyProfile(p);
    }
    renderLookEditor();
    requestPreview(true);
  }
  if (which === 'settings') {
    populateSettingsForm();
  }
}

for (const button of document.querySelectorAll('[data-shut]')) button.onclick = () => { lookFromEntry = false; shut(); };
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

// ---- Wardrobe & Character Studio ----

function isOutfitUnlocked(o) {
  if (!o?.unlock) return true;
  return Boolean(profile?.unlocks?.includes(o.unlock) || profile?.unlocks?.includes(o.id) || profile?.badges_earned?.includes(o.unlock));
}

function isBadgeUnlocked(id, info) {
  if (!id) return true;
  const earned = new Set(profile?.badges_earned ?? []);
  return earned.has(id) || info?.source === 'starter';
}

function currentLockedReason() {
  if (!draftLook.custom_under) {
    const o = (lists?.outfits ?? []).find(x => x.id === Number(draftLook.outfit));
    if (o && !isOutfitUnlocked(o)) {
      const badgeName = lists?.badges?.[o.unlock]?.name ?? o.unlock;
      return `${o.name} is locked. Earn the "${badgeName}" accolade in Civ13 to wear it in rooms.`;
    }
  }
  if (draftLook.badge) {
    const b = lists?.badges?.[draftLook.badge];
    if (b && !isBadgeUnlocked(draftLook.badge, b)) {
      return `Badge "${b.name}" is locked. ${b.desc ?? ''}`;
    }
  }
  return '';
}

function serializeLookPayload(src = draftLook) {
  return {
    woman: Boolean(src.woman),
    skin: Number(src.skin) || 0,
    eye_colour: src.eye_colour || '#5a4028',
    hair: src.hair || 'Short Hair',
    hair_colour: src.hair_colour || '#4a3020',
    hair_design: Array.isArray(src.hair_design) && src.hair_design.length === 3 ? src.hair_design : [],
    facial_hair: src.facial_hair || 'Shaved',
    facial_colour: src.facial_colour || '',
    outfit: Number(src.outfit) || 1,
    custom_under: src.custom_under || '',
    under_fabric: src.under_fabric || '',
    suit: src.suit || '',
    shoes: src.shoes || '',
    head: src.head || '',
    glasses: src.glasses || '',
    neck: src.neck || '',
    neck_colour: src.neck_colour || '',
    gloves: src.gloves || '',
    belt: src.belt || '',
    badge: src.badge || '',
  };
}

function requestPreview(immediate = false) {
  clearTimeout(previewTimer);
  const run = async () => {
    const seq = ++previewSeq;
    const payload = { ...serializeLookPayload(draftLook), ...(previewDrink ? { drink: previewDrink } : {}) };
    const ans = await ask('preview', payload).catch(() => null);
    if (seq !== previewSeq || !ans?.id) return;
    preview?.showLook(ans.id);
    // Warm the room's Art cache too when checked in so applying is 0ms
    if (art && !currentLockedReason()) art.look(ans.id);
  };
  if (immediate) run();
  else previewTimer = setTimeout(run, 110);
}

function onDraftChanged(immediatePreview = true) {
  lookDirty = true;
  updateStudioChrome();
  requestPreview(immediatePreview);
  if (currentLockedReason()) return;
  if (me && $('look-live').checked && !lookFromEntry) {
    clearTimeout(liveSyncTimer);
    liveSyncTimer = setTimeout(() => applyDraftLook(false), immediatePreview ? 40 : 220);
  } else if (!me) {
    pendingLook = serializeLookPayload(draftLook);
  }
}

async function applyDraftLook(showFeedback = true) {
  const locked = currentLockedReason();
  if (locked) {
    if (showFeedback) toast(locked);
    return false;
  }
  const payload = serializeLookPayload(draftLook);
  const ans = await act('set_look', payload);
  if (!ans.error && !ans.said) {
    committedLook = cloneLook(draftLook);
    pendingLook = null;
    lookDirty = false;
    updateStudioChrome();
    if (showFeedback && !lookFromEntry) toast('Look updated.');
    return true;
  }
  return false;
}

function randomizeDraftLook() {
  if (!lists) return;
  const pick = arr => arr[Math.floor(Math.random() * arr.length)];
  const woman = Math.random() < 0.5 ? 1 : 0;
  const unlockedOutfits = (lists.outfits ?? []).filter(o => isOutfitUnlocked(o) && Number(o.woman ? 1 : 0) === woman);
  const pool = unlockedOutfits.length ? unlockedOutfits : (lists.outfits ?? []).filter(isOutfitUnlocked);
  const hairs = (woman ? lists.hairs?.female : lists.hairs?.male) ?? lists.hairs?.all ?? ['Short Hair'];
  const hcols = lists.hair_colours ?? ['#4a3020'];
  const ecols = (lists.eye_colours ?? []).map(e => e.hex ?? e);
  const skins = lists.skins ?? [{ tone: 0 }];
  const fhairs = lists.facial_hairs ?? ['Shaved'];
  const suits = ['', '', '', ...(lists.suits ?? []).map(s => s.id)];
  const glasses = ['', '', '', '', ...(lists.eyewear ?? []).map(g => g.id)];
  const necks = ['', '', '', ...(lists.neckwear ?? []).map(n => n.id)];
  const hats = ['', '', '', '', ...(lists.headwear ?? []).map(h => h.id)];
  const accents = lists.accent_colours ?? ['#8b2635'];

  draftLook = {
    ...EMPTY_LOOK(),
    woman,
    skin: pick(skins).tone ?? 0,
    eye_colour: ecols.length ? pick(ecols) : '#5a4028',
    hair: pick(hairs),
    hair_colour: pick(hcols),
    hair_design: null,
    facial_hair: !woman && Math.random() < 0.35 ? pick(fhairs) : 'Shaved',
    facial_colour: '',
    outfit: pool.length ? pick(pool).id : 1,
    suit: pick(suits),
    head: pick(hats),
    glasses: pick(glasses),
    neck: pick(necks),
    neck_colour: pick(accents),
    badge: draftLook.badge || 'guest',
  };
  hairMode = 'single';
  onDraftChanged(true);
  if (!$('panel-look').hidden) renderLookEditor();
}

$('look-random').onclick = () => randomizeDraftLook();
$('look-reset').onclick = () => {
  draftLook = cloneLook(committedLook);
  hairMode = draftLook.hair_design ? 'mix' : 'single';
  lookDirty = false;
  onDraftChanged(true);
  renderLookEditor();
};
$('look-apply').onclick = () => applyDraftLook(true);

for (const btn of document.querySelectorAll('[data-look-tab]')) {
  btn.onclick = () => {
    lookTab = btn.dataset.lookTab;
    for (const other of document.querySelectorAll('[data-look-tab]')) {
      const on = other === btn;
      other.setAttribute('aria-pressed', on);
      $(`look-sec-${other.dataset.lookTab}`).hidden = !on;
    }
    if (lookTab === 'tailor') syncTailorFromDraft();
    renderLookEditor();
  };
}

for (const btn of $('look-hair-mode').children) {
  btn.onclick = () => {
    hairMode = btn.dataset.hmode;
    if (hairMode === 'single') {
      draftLook.hair_design = null;
      onDraftChanged(true);
    } else if (!draftLook.hair_design) {
      const base = validMixHairs()[0] ?? 'Short Hair';
      const cur = validMixHairs().includes(draftLook.hair) ? draftLook.hair : base;
      draftLook.hair_design = [cur, cur, cur];
      onDraftChanged(true);
    }
    renderLookEditor();
  };
}

for (const btn of $('look-hair-filter').children) {
  btn.onclick = () => { hairFilter = btn.dataset.hfilter; renderLookEditor(); };
}
$('look-hair-search').oninput = () => renderLookEditor();
$('look-fhair-search').oninput = () => renderLookEditor();

$('look-eye-hex').oninput = () => { draftLook.eye_colour = $('look-eye-hex').value; onDraftChanged(false); updateColorHighlights(); };
$('look-hair-hex').oninput = () => { draftLook.hair_colour = $('look-hair-hex').value; onDraftChanged(false); updateColorHighlights(); };
$('look-fhair-hex').oninput = () => { draftLook.facial_colour = $('look-fhair-hex').value; onDraftChanged(false); updateColorHighlights(); };
$('look-fhair-match').onclick = () => { draftLook.facial_colour = ''; onDraftChanged(true); renderLookEditor(); };
$('look-accent-hex').oninput = () => { draftLook.neck_colour = $('look-accent-hex').value; onDraftChanged(false); updateColorHighlights(); };

for (const btn of $('look-outfit-cat').children) {
  btn.onclick = () => { outfitCat = btn.dataset.ocat; renderLookEditor(); };
}
for (const btn of $('look-outfit-fit').children) {
  btn.onclick = () => { outfitFit = btn.dataset.ofit; renderLookEditor(); };
}
$('look-clear-custom-under').onclick = () => {
  draftLook.custom_under = '';
  draftLook.under_fabric = '';
  onDraftChanged(true);
  renderLookEditor();
};
$('look-clear-layers').onclick = () => {
  Object.assign(draftLook, { suit: '', head: '', glasses: '', neck: '', gloves: '', shoes: '', belt: '' });
  onDraftChanged(true);
  renderLookEditor();
};

function validMixHairs() {
  const raw = (draftLook.woman ? lists?.hairs?.female : lists?.hairs?.male) ?? [];
  return raw;
}

function updateStudioChrome() {
  const locked = currentLockedReason();
  $('mirror-lock-badge').hidden = !locked;
  $('look-lock-note').hidden = !locked;
  $('look-lock-note').textContent = locked;
  $('look-apply').disabled = Boolean(locked);

  // Active modular layer summary pills under the mirror
  const tags = [];
  const labelOf = (arr, id) => arr?.find(x => x.id === id)?.name ?? id;
  if (draftLook.custom_under) tags.push(['Base: Tailored', () => { draftLook.custom_under = ''; draftLook.under_fabric = ''; }]);
  if (draftLook.suit) tags.push([draftLook.suit.startsWith('C13CLOTH/') ? 'Outer: Tailored' : labelOf(lists?.suits, draftLook.suit), () => { draftLook.suit = ''; }]);
  if (draftLook.head) tags.push([draftLook.head.startsWith('C13CLOTH/') ? 'Hat: Tailored' : labelOf(lists?.headwear, draftLook.head), () => { draftLook.head = ''; }]);
  if (draftLook.glasses) tags.push([labelOf(lists?.eyewear, draftLook.glasses), () => { draftLook.glasses = ''; }]);
  if (draftLook.neck) tags.push([labelOf(lists?.neckwear, draftLook.neck), () => { draftLook.neck = ''; }]);
  if (draftLook.gloves) tags.push([draftLook.gloves.startsWith('C13CLOTH/') ? 'Gloves: Tailored' : labelOf(lists?.gloves, draftLook.gloves), () => { draftLook.gloves = ''; }]);
  if (draftLook.shoes) tags.push([draftLook.shoes.startsWith('C13CLOTH/') ? 'Shoes: Tailored' : labelOf(lists?.footwear, draftLook.shoes), () => { draftLook.shoes = ''; }]);
  if (draftLook.belt) tags.push(['Waist: Tailored', () => { draftLook.belt = ''; }]);

  $('look-worn-summary').replaceChildren(...tags.map(([text, clearFn]) => {
    const span = document.createElement('span');
    span.className = 'worn-tag';
    const x = document.createElement('button');
    x.type = 'button';
    x.textContent = '\u00d7';
    x.title = `Remove ${text}`;
    x.onclick = () => { clearFn(); onDraftChanged(true); renderLookEditor(); };
    span.append(text, x);
    return span;
  }));
}

function updateColorHighlights() {
  for (const [boxId, val] of [
    ['look-eye-colors', draftLook.eye_colour],
    ['look-hair-colors', draftLook.hair_colour],
    ['look-fhair-colors', draftLook.facial_colour],
    ['look-accent-colors', draftLook.neck_colour],
  ]) {
    for (const b of $(boxId).children) {
      b.setAttribute('aria-pressed', Boolean(val) && String(b.dataset.hex).toLowerCase() === String(val).toLowerCase());
    }
  }
}

function renderSwatches(boxId, list, currentHex, onPick) {
  $(boxId).replaceChildren(...(list ?? []).map(item => {
    const hex = typeof item === 'string' ? item : item.hex;
    const label = typeof item === 'string' ? item : (item.name ?? item.hex);
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'swatch';
    btn.dataset.hex = hex;
    btn.style.background = hex;
    btn.title = label;
    btn.setAttribute('aria-label', label);
    btn.setAttribute('aria-pressed', Boolean(currentHex) && String(currentHex).toLowerCase() === String(hex).toLowerCase());
    btn.onclick = () => onPick(hex);
    return btn;
  }));
}

function renderSlotChips(boxId, noneLabel, items, currentVal, onPick) {
  const entries = [{ id: '', name: noneLabel }, ...(items ?? [])];
  if (currentVal && String(currentVal).startsWith('C13CLOTH/')) {
    entries.splice(1, 0, { id: currentVal, name: 'Custom Tailored (active)' });
  }
  $(boxId).replaceChildren(...entries.map(item => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = item.name;
    btn.setAttribute('aria-pressed', (currentVal || '') === item.id);
    btn.onclick = () => onPick(item.id);
    return btn;
  }));
}

function renderLookEditor() {
  if (!lists) return;
  updateStudioChrome();
  const woman = Number(draftLook.woman ? 1 : 0);

  // 1. Body & Face
  for (const btn of $('look-body').children) {
    btn.setAttribute('aria-pressed', Number(btn.dataset.woman) === woman);
    btn.onclick = () => {
      draftLook.woman = Number(btn.dataset.woman);
      if (draftLook.hair_design) {
        const allowed = new Set(validMixHairs());
        if (!draftLook.hair_design.every(z => allowed.has(z))) draftLook.hair_design = null;
      }
      onDraftChanged(true);
      renderLookEditor();
    };
  }

  const skins = lists.skins ?? [];
  const activeSkin = skins.find(s => s.tone === draftLook.skin);
  $('look-skin-label').textContent = activeSkin ? `- ${activeSkin.name}` : '';
  $('look-skins').replaceChildren(...skins.map(s => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'swatch';
    btn.style.background = s.hex ?? '#e0b899';
    btn.title = s.name ?? String(s.tone);
    btn.setAttribute('aria-label', s.name ?? String(s.tone));
    btn.setAttribute('aria-pressed', draftLook.skin === s.tone);
    btn.onclick = () => { draftLook.skin = s.tone; onDraftChanged(true); renderLookEditor(); };
    return btn;
  }));

  $('look-eye-hex').value = /^#[0-9a-f]{6}$/i.test(draftLook.eye_colour) ? draftLook.eye_colour : '#5a4028';
  renderSwatches('look-eye-colors', lists.eye_colours, draftLook.eye_colour, hex => {
    draftLook.eye_colour = hex;
    $('look-eye-hex').value = hex;
    onDraftChanged(true);
    renderLookEditor();
  });

  // 2. Hair & Barber
  for (const b of $('look-hair-mode').children) b.setAttribute('aria-pressed', b.dataset.hmode === hairMode);
  $('look-hair-single-box').hidden = hairMode !== 'single';
  $('look-hair-mix-box').hidden = hairMode !== 'mix';

  for (const b of $('look-hair-filter').children) b.setAttribute('aria-pressed', b.dataset.hfilter === hairFilter);
  const hairPool = hairFilter === 'all'
    ? (lists.hairs?.all ?? [...new Set([...(lists.hairs?.male ?? []), ...(lists.hairs?.female ?? [])])])
    : ((woman ? lists.hairs?.female : lists.hairs?.male) ?? []);
  const hq = $('look-hair-search').value.trim().toLowerCase();
  const shownHairs = hq ? hairPool.filter(h => h.toLowerCase().includes(hq)) : hairPool;
  $('look-hairs').replaceChildren(...shownHairs.map(h => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = h;
    btn.setAttribute('aria-pressed', !draftLook.hair_design && draftLook.hair === h);
    btn.onclick = () => { draftLook.hair = h; draftLook.hair_design = null; onDraftChanged(true); renderLookEditor(); };
    return btn;
  }));

  if (hairMode === 'mix') {
    const mixChoices = validMixHairs();
    const curMix = Array.isArray(draftLook.hair_design) && draftLook.hair_design.length === 3
      ? draftLook.hair_design
      : [mixChoices[0] ?? 'Short Hair', mixChoices[0] ?? 'Short Hair', mixChoices[0] ?? 'Short Hair'];
    ['mix-crown', 'mix-sides', 'mix-back'].forEach((selId, idx) => {
      const sel = $(selId);
      sel.replaceChildren(...mixChoices.map(h => Object.assign(document.createElement('option'), { value: h, textContent: h, selected: curMix[idx] === h })));
      sel.onchange = () => {
        draftLook.hair_design = [$('mix-crown').value, $('mix-sides').value, $('mix-back').value];
        onDraftChanged(true);
      };
    });
  }

  $('look-hair-hex').value = /^#[0-9a-f]{6}$/i.test(draftLook.hair_colour) ? draftLook.hair_colour : '#4a3020';
  renderSwatches('look-hair-colors', lists.hair_colours, draftLook.hair_colour, hex => {
    draftLook.hair_colour = hex;
    $('look-hair-hex').value = hex;
    onDraftChanged(true);
    renderLookEditor();
  });

  const fhq = $('look-fhair-search').value.trim().toLowerCase();
  const fhairs = (lists.facial_hairs ?? ['Shaved']).filter(f => !fhq || f.toLowerCase().includes(fhq));
  $('look-fhairs').replaceChildren(...fhairs.map(f => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = f;
    btn.setAttribute('aria-pressed', (draftLook.facial_hair || 'Shaved') === f);
    btn.onclick = () => { draftLook.facial_hair = f; onDraftChanged(true); renderLookEditor(); };
    return btn;
  }));

  $('look-fhair-match').setAttribute('aria-pressed', !draftLook.facial_colour);
  $('look-fhair-hex').value = /^#[0-9a-f]{6}$/i.test(draftLook.facial_colour) ? draftLook.facial_colour : ($('look-hair-hex').value || '#4a3020');
  renderSwatches('look-fhair-colors', lists.hair_colours, draftLook.facial_colour, hex => {
    draftLook.facial_colour = hex;
    $('look-fhair-hex').value = hex;
    onDraftChanged(true);
    renderLookEditor();
  });

  // 3. Outfits
  $('look-custom-under-banner').hidden = !draftLook.custom_under;
  for (const b of $('look-outfit-cat').children) b.setAttribute('aria-pressed', b.dataset.ocat === outfitCat);
  for (const b of $('look-outfit-fit').children) b.setAttribute('aria-pressed', b.dataset.ofit === outfitFit);

  const outfits = (lists.outfits ?? []).filter(o => {
    if (outfitCat !== 'all' && o.category && o.category !== outfitCat) return false;
    if (outfitFit === 'fit' && o.woman !== undefined && Number(o.woman ? 1 : 0) !== woman) return false;
    return true;
  });
  $('look-outfits').replaceChildren(...outfits.map(o => {
    const unlocked = isOutfitUnlocked(o);
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = unlocked ? o.name : `${o.name} (Preview)`;
    if (!unlocked) btn.className = 'locked';
    btn.setAttribute('aria-pressed', !draftLook.custom_under && Number(draftLook.outfit) === o.id);
    btn.onclick = () => {
      draftLook.outfit = o.id;
      draftLook.custom_under = '';
      onDraftChanged(true);
      renderLookEditor();
    };
    return btn;
  }));

  // 4. Modular Wardrobe
  renderSlotChips('look-suits', 'None', lists.suits, draftLook.suit, val => { draftLook.suit = val; onDraftChanged(true); renderLookEditor(); });
  renderSlotChips('look-heads', 'None', lists.headwear, draftLook.head, val => { draftLook.head = val; onDraftChanged(true); renderLookEditor(); });
  renderSlotChips('look-glasses', 'None', lists.eyewear, draftLook.glasses, val => { draftLook.glasses = val; onDraftChanged(true); renderLookEditor(); });
  renderSlotChips('look-necks', 'None', lists.neckwear, draftLook.neck, val => { draftLook.neck = val; onDraftChanged(true); renderLookEditor(); });
  renderSlotChips('look-gloves', 'None', lists.gloves, draftLook.gloves, val => { draftLook.gloves = val; onDraftChanged(true); renderLookEditor(); });
  renderSlotChips('look-shoes', 'Outfit default', lists.footwear, draftLook.shoes, val => { draftLook.shoes = val; onDraftChanged(true); renderLookEditor(); });

  $('look-accent-hex').value = /^#[0-9a-f]{6}$/i.test(draftLook.neck_colour) ? draftLook.neck_colour : '#8b2635';
  renderSwatches('look-accent-colors', lists.accent_colours, draftLook.neck_colour, hex => {
    draftLook.neck_colour = hex;
    $('look-accent-hex').value = hex;
    onDraftChanged(true);
    renderLookEditor();
  });

  // 5. Tailor Workshop
  renderTailorWorkshop();

  // 6. Closet & Badges
  renderSavedLooks();
  const badgeEntries = [['', { name: 'None' }], ...Object.entries(lists.badges ?? {})];
  $('look-badges').replaceChildren(...badgeEntries.map(([id, info]) => {
    const unlocked = isBadgeUnlocked(id, info);
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = unlocked ? info.name : `${info.name} (Locked)`;
    if (!unlocked) btn.className = 'locked';
    btn.title = info.desc ?? '';
    btn.setAttribute('aria-pressed', (draftLook.badge || '') === id);
    btn.onclick = () => {
      if (!unlocked) { toast(info.desc || 'Earn this badge in Hotel Delphine or Civ13.'); return; }
      draftLook.badge = id;
      onDraftChanged(true);
      renderLookEditor();
    };
    return btn;
  }));
}

// ---- Phase 5: Custom Tailoring Workshop & C13CLOTH Design Codes ----

const TAILOR_SLOT_FIELD = {
  under: 'custom_under',
  suit: 'suit',
  head: 'head',
  gloves: 'gloves',
  shoes: 'shoes',
  belt: 'belt',
};

function tailorBodiesFor(slot) {
  return (lists?.tailoring ?? []).filter(b => b.slot === slot);
}

function initTailorDefaults() {
  const first = tailorBodiesFor('under')[0];
  if (first) loadTailorBody(first);
}

function bodyLabels(body) {
  if (Array.isArray(body?.labels) && body.labels.length) return body.labels;
  if (body?.labels && typeof body.labels === 'object') {
    const keys = Object.keys(body.labels);
    if (keys.length) return keys;
  }
  return ['Body'];
}

function loadTailorBody(body, colors = null, optionIndices = null) {
  tailorBodyId = body.id;
  const palette = lists?.accent_colours ?? ['#e8dec9', '#2b3a4a', '#8b2635', '#c84b31', '#4a3525'];
  const labels = bodyLabels(body);
  tailorColors = Array.from({ length: labels.length }, (_, i) => colors?.[i] ?? palette[i % palette.length]);
  tailorOptions = (body.options ?? []).map((opt, i) => optionIndices?.[i] ?? 1);
}

function buildTailorCode() {
  const body = (lists?.tailoring ?? []).find(b => b.id === tailorBodyId);
  if (!body) return '';
  const labels = bodyLabels(body);
  const cols = tailorColors.slice(0, labels.length).map(c => c.replace(/^#/, '').toLowerCase()).join('.') || '-';
  const nums = (body.options?.length ? tailorOptions.slice(0, body.options.length).join('.') : '-');
  return `C13CLOTH/1/${body.id}/${cols}/${nums}/-`;
}

function parseTailorCode(code) {
  if (typeof code !== 'string') return null;
  const parts = code.trim().split('/');
  if (parts.length < 6 || parts[0].toUpperCase() !== 'C13CLOTH' || parts[1] !== '1') return null;
  const bodyId = parts[2].toLowerCase();
  const body = (lists?.tailoring ?? []).find(b => b.id === bodyId);
  if (!body) return null;
  const cols = parts[3] === '-' ? [] : parts[3].split('.').map(h => `#${h.toLowerCase()}`);
  if (cols.some(h => !/^#[0-9a-f]{6}$/.test(h))) return null;
  const nums = parts[4] === '-' ? [] : parts[4].split('.').map(Number);
  if (nums.some(n => !Number.isInteger(n) || n < 1)) return null;
  return { body, cols, nums };
}

function syncTailorFromDraft() {
  const field = TAILOR_SLOT_FIELD[tailorSlot];
  const current = draftLook[field];
  if (current && String(current).startsWith('C13CLOTH/')) {
    const parsed = parseTailorCode(current);
    if (parsed) {
      loadTailorBody(parsed.body, parsed.cols, parsed.nums);
      return;
    }
  }
  const bodies = tailorBodiesFor(tailorSlot);
  if (bodies.length && !bodies.some(b => b.id === tailorBodyId)) loadTailorBody(bodies[0]);
}

function applyTailorToDraft() {
  const code = buildTailorCode();
  if (!code) return;
  const field = TAILOR_SLOT_FIELD[tailorSlot];
  draftLook[field] = code;
  if (['under', 'suit', 'head'].includes(tailorSlot)) draftLook.under_fabric = tailorFabric;
  $('tailor-code').value = code;
  onDraftChanged(true);
}

$('tailor-slot').onchange = () => {
  tailorSlot = $('tailor-slot').value;
  syncTailorFromDraft();
  renderLookEditor();
};
$('tailor-body').onchange = () => {
  const body = (lists?.tailoring ?? []).find(b => b.id === $('tailor-body').value);
  if (body) {
    loadTailorBody(body);
    applyTailorToDraft();
    renderLookEditor();
  }
};
$('tailor-fabric').onchange = () => {
  tailorFabric = $('tailor-fabric').value;
  applyTailorToDraft();
};
$('tailor-wear').onclick = () => { applyTailorToDraft(); renderLookEditor(); toast('Tailored piece equipped in preview.'); };
$('tailor-clear-slot').onclick = () => {
  const field = TAILOR_SLOT_FIELD[tailorSlot];
  draftLook[field] = '';
  onDraftChanged(true);
  renderLookEditor();
};
$('tailor-copy').onclick = async () => {
  const code = $('tailor-code').value.trim() || buildTailorCode();
  if (!code) return;
  try { await navigator.clipboard.writeText(code); toast('Clothing design code copied.'); }
  catch { $('tailor-code').select(); toast('Press Ctrl+C to copy the code.'); }
};
$('tailor-import').onclick = () => {
  const raw = $('tailor-code').value.trim();
  const parsed = parseTailorCode(raw);
  if (!parsed) { toast('Enter a valid C13CLOTH/1/... design code.'); return; }
  tailorSlot = parsed.body.slot;
  $('tailor-slot').value = tailorSlot;
  loadTailorBody(parsed.body, parsed.cols, parsed.nums);
  const field = TAILOR_SLOT_FIELD[tailorSlot];
  draftLook[field] = raw;
  onDraftChanged(true);
  renderLookEditor();
  toast(`Applied tailored ${parsed.body.name}.`);
};

function renderTailorWorkshop() {
  if (!lists?.tailoring?.length) return;
  $('tailor-slot').value = tailorSlot;
  const bodies = tailorBodiesFor(tailorSlot);
  if (bodies.length && !bodies.some(b => b.id === tailorBodyId)) loadTailorBody(bodies[0]);
  const body = bodies.find(b => b.id === tailorBodyId) ?? bodies[0];
  if (!body) return;

  $('tailor-body').replaceChildren(...bodies.map(b => Object.assign(document.createElement('option'), {
    value: b.id,
    textContent: b.name[0].toUpperCase() + b.name.slice(1),
    selected: b.id === body.id,
  })));

  const supportsWoven = ['under', 'suit', 'head'].includes(tailorSlot) && (body.fabrics ?? []).includes('cloth');
  $('tailor-fabric-wrap').hidden = !supportsWoven;
  if (supportsWoven) $('tailor-fabric').value = tailorFabric || draftLook.under_fabric || 'cloth';

  $('tailor-options').replaceChildren(...(body.options ?? []).map((opt, idx) => {
    const wrap = document.createElement('label');
    wrap.textContent = opt.label;
    const sel = document.createElement('select');
    sel.append(...(opt.variants ?? []).map((v, vi) => Object.assign(document.createElement('option'), {
      value: String(vi + 1),
      textContent: v,
      selected: (tailorOptions[idx] ?? 1) === vi + 1,
    })));
    sel.onchange = () => {
      tailorOptions[idx] = Number(sel.value) || 1;
      applyTailorToDraft();
    };
    wrap.append(sel);
    return wrap;
  }));

  const quickSwatches = (lists.accent_colours ?? []).slice(0, 8);
  $('tailor-colors').replaceChildren(...bodyLabels(body).map((label, idx) => {
    const row = document.createElement('div');
    row.className = 'tailor-color-row';
    const title = document.createElement('span');
    title.textContent = label;
    const controls = document.createElement('div');
    controls.className = 'tailor-color-controls';
    const picker = document.createElement('input');
    picker.type = 'color';
    picker.value = tailorColors[idx] ?? '#e8dec9';
    picker.oninput = () => {
      tailorColors[idx] = picker.value;
      $('tailor-code').value = buildTailorCode();
      const field = TAILOR_SLOT_FIELD[tailorSlot];
      draftLook[field] = $('tailor-code').value;
      onDraftChanged(false);
    };
    for (const sw of quickSwatches) {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'mini-swatch';
      b.style.background = sw;
      b.title = sw;
      b.onclick = () => {
        tailorColors[idx] = sw;
        picker.value = sw;
        applyTailorToDraft();
      };
      controls.append(b);
    }
    controls.append(picker);
    row.append(title, controls);
    return row;
  }));

  $('tailor-code').value = buildTailorCode();
}

// ---- Phase 6: Saved Wardrobe Closet & Share Codes ----

$('save-look-form').addEventListener('submit', async e => {
  e.preventDefault();
  const slotName = $('save-look-name').value.trim();
  if (!slotName) return;
  const locked = currentLockedReason();
  if (locked) { toast(locked); return; }
  const ans = await act('save_look', { slot_name: slotName, ...serializeLookPayload(draftLook) });
  if (!ans.error && !ans.said) {
    $('save-look-name').value = '';
    toast(`Saved "${slotName}" to your closet.`);
    renderSavedLooks();
  }
});

function buildLookShareCode() {
  return 'C13LOOK/' + btoa(unescape(encodeURIComponent(JSON.stringify(serializeLookPayload(draftLook)))));
}

function renderSavedLooks() {
  if (document.activeElement !== $('share-look-code')) {
    $('share-look-code').value = buildLookShareCode();
  }
  const box = $('saved-looks-list');
  const saved = profile?.saved_looks ?? [];
  if (!saved.length) {
    const empty = document.createElement('p');
    empty.className = 'muted-line';
    empty.textContent = 'No saved looks yet. Name your current outfit above to keep up to 8 presets.';
    box.replaceChildren(empty);
    return;
  }
  box.replaceChildren(...saved.map(entry => {
    const row = document.createElement('div');
    row.className = 'friend-row';
    const info = document.createElement('div');
    info.className = 'friend-info';
    const title = document.createElement('span');
    title.className = 'friend-name';
    title.textContent = entry.name;
    info.append(title);

    const btns = document.createElement('div');
    btns.className = 'friend-btns';
    const wear = document.createElement('button');
    wear.type = 'button';
    wear.className = 'sm main';
    wear.textContent = 'Wear';
    wear.onclick = () => {
      if (entry.look) {
        draftLook = cloneLook({ ...draftLook, ...entry.look });
        hairMode = draftLook.hair_design ? 'mix' : 'single';
        onDraftChanged(true);
        renderLookEditor();
      }
    };
    const del = document.createElement('button');
    del.type = 'button';
    del.className = 'sm plain';
    del.textContent = 'Delete';
    del.onclick = async () => {
      const ans = await act('delete_look', { slot_id: String(entry.id ?? entry.name) });
      if (!ans.error && !ans.said) renderSavedLooks();
    };
    btns.append(wear, del);
    row.append(info, btns);
    return row;
  }));
}

$('share-look-copy').onclick = async () => {
  const encoded = 'C13LOOK/' + btoa(unescape(encodeURIComponent(JSON.stringify(serializeLookPayload(draftLook)))));
  $('share-look-code').value = encoded;
  try { await navigator.clipboard.writeText(encoded); toast('Look share code copied.'); }
  catch { $('share-look-code').select(); toast('Press Ctrl+C to copy your look code.'); }
};

$('share-look-import').onclick = () => {
  const raw = $('share-look-code').value.trim();
  if (!raw.startsWith('C13LOOK/')) { toast('Paste a valid C13LOOK/... code.'); return; }
  try {
    const parsed = JSON.parse(decodeURIComponent(escape(atob(raw.slice(8)))));
    draftLook = cloneLook({ ...draftLook, ...parsed });
    hairMode = draftLook.hair_design ? 'mix' : 'single';
    onDraftChanged(true);
    renderLookEditor();
    toast('Look loaded into mirror.');
  } catch {
    toast('Could not read that look code.');
  }
};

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
  if (event.ctrlKey || event.metaKey || event.altKey) return;
  if (event.code === 'Escape') {
    if (placingKind) { placingKind = null; room?.ghost && (room.ghost = null); return; }
    lookFromEntry = false;
    shut();
    if (me) { arrange(false); closeOverlays(); }
    document.activeElement?.blur();
    return;
  }
  if (!me) return;
  if (document.activeElement?.closest('input, select, textarea')) return;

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
export const page = { get room() { return room; }, get me() { return me; }, act, art: () => art, preview: () => preview, audio };
