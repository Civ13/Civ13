// The page Discord opens: says hello to the Discord client, follows the character on view and
// draws them, and starts or stops playing them (play.js).
import { Painter, unpack } from './paint.js';
import { showPlanners, hidePlanners } from './planners.js';
import { connect, hear, isPlaying, join, openSetup, quiet, start, stop } from './play.js';
import { spare } from './keys.js';
import { startVerify } from './verify.js';
import { asDump, Scene, TILES, VIEW } from './scene.js';

const applicationId = document.querySelector('script[data-application]').dataset.application;
const LINES = 4; // requests kept open, so that frames keep coming however long one travels
const $ = id => document.getElementById(id), canvas = $('view'), note = $('note'), slot = $('slot'), gameSelect = $('game'), gamePicker = $('game-picker'), slotPicker = $('slot-picker');
const signin = $('signin'), signinSaid = $('signin-said'), signinLink = $('signin-link');
const sleep = ms => new Promise(r => setTimeout(r, ms));

// The handshake of Discord's Embedded App SDK, the only part of it needed here: without it
// Discord keeps its loading screen up.
const params = new URLSearchParams(location.search), frame = params.get('frame_id'), inDiscord = Boolean(frame && window.parent !== window);
if (inDiscord) {
  discord([0, { v: 1, encoding: 'json', client_id: applicationId, frame_id: frame, ...(params.get('platform') === 'desktop' ? { sdk_version: '2.5.0' } : {}) }]);
}
for (const link of document.querySelectorAll('nav a')) link.href += location.search; // the hotel's page needs them too
function discord(message) { (window.parent.opener ?? window.parent).postMessage(message, document.referrer || '*'); }
/** Opens a web page in the player's browser. Only Discord may leave this page. */
function browse(url) {
  if (inDiscord) discord([1, { cmd: 'OPEN_EXTERNAL_LINK', args: { url }, nonce: crypto.randomUUID() }]);
  else window.open(url, '_blank', 'noopener');
}

const AUTH_SAID = {
  failed: "Discord sign-in didn't finish. Try again.",
  cancelled: 'Discord sign-in was cancelled.',
  not_invited: "This app isn't open here yet.",
};
/** Shows the browser sign-in prompt instead of the Discord Activity message. */
function promptSignIn(message, login = '/auth/login') {
  if (inDiscord || !signin) return say(message);
  const reason = params.get('auth');
  if (reason && AUTH_SAID[reason]) message = AUTH_SAID[reason];
  signinSaid.textContent = message || 'Sign in with your Discord account to use this page in a browser.';
  signinLink.href = `${login}?next=${encodeURIComponent(location.pathname)}`;
  signin.hidden = false;
  say('');
}
addEventListener('civ13-signin', event => {
  if (!inDiscord && event.detail?.login) promptSignIn(event.detail.message, event.detail.login);
});

// --- Drawing -----------------------------------------------------------------------------

const coarse = matchMedia('(pointer: coarse)');
const scene = new Scene(name => coarse.matches && spare(name));
let painter = null, drawer = null, news = [], changed = false;
try { painter = new Painter(canvas); painter.onRestored = () => { for (const sprite of scene.pictures()) painter.add(sprite); changed = true; }; }
catch {
  // No graphics chip to draw with: a worker draws each picture whole.
  drawer = new Worker('/draw.js', { type: 'module' });
  drawer.onmessage = ({ data }) => { drawer.busy = false; paste(data); };
  drawer.onerror = () => say('The picture could not be drawn on this device.');
}

function paste({ width, height, rgba, region: [x1, , , y2], center: [cx, cy] }) {
  if (canvas.width !== VIEW) canvas.width = canvas.height = VIEW;
  const g = canvas.getContext('2d'), half = (TILES - 1) / 2, size = VIEW / TILES;
  // Near the edge of the world the picture is cut short: keep the character in the middle.
  g.fillStyle = '#000';
  g.fillRect(0, 0, VIEW, VIEW);
  g.putImageData(new ImageData(new Uint8ClampedArray(rgba.buffer), width, height), (x1 - (cx - half)) * size, (cy + half - y2) * size);
}

/** Drawings and frames of the last second, for the tests. */
const count = { drawn: 0, told: 0, ms: 0 };
setInterval(() => { Object.assign(canvas.dataset, { drawn: count.drawn, told: count.told, ms: (count.ms / (count.drawn || 1)).toFixed(1) }); count.drawn = count.told = count.ms = 0; }, 1000);

/** How finely the view is drawn: a whole number of canvas pixels to each of the game's, so that none
 * is wider than another. A device that can't keep up gets fewer. */
let finest = 3, late = 0, last = 0;
function fineness(now) {
  const want = Math.max(1, Math.min(finest, Math.ceil(canvas.clientWidth * devicePixelRatio / VIEW - 0.05)));
  late = now - last < 200 ? Math.max(0, late + (now - last > 34 ? 1 : -1)) : late;
  last = now;
  if (late > 20 && want > 1) { finest = want - 1; late = 0; }
  return Math.min(want, finest);
}

function draw(now) {
  requestAnimationFrame(draw);
  if (!scene.center || $('live').hidden) return;
  if (drawer) {
    if (!changed || drawer.busy) return;
    drawer.busy = true;
    drawer.postMessage({ news, dump: asDump(scene, now) });
    news = [];
  } else {
    if (!changed && !scene.moving(now)) return;
    const began = performance.now();
    painter.paint(scene, now, VIEW * fineness(now));
    count.ms += performance.now() - began;
  }
  changed = false;
  count.drawn++;
}
requestAnimationFrame(draw);
new ResizeObserver(() => { changed = true; }).observe(canvas);

function take(body) {
  if (body.reset) painter?.clear();
  for (const sprite of [...body.sprites, ...(body.masks ?? []), ...(body.bricks ?? [])]) { unpack(sprite); painter?.add(sprite); }
  if (drawer) news.push({ reset: body.reset, sprites: body.sprites, appearances: body.appearances });
  scene.apply(body, performance.now());
  changed = true;
  count.told++;
  canvas.dataset.frame = body.number;
  $('who').textContent = body.name;
  hear(body);
  $('play').hidden = Boolean(body.playing || body.in_game);
  $('stop').hidden = !body.playing || Boolean(body.lobby);
  birth(Boolean(body.lobby));
  if (!body.lobby) made = true;
  say('');
}

function say(text) {
  if (note.firstChild?.textContent !== text) note.textContent = text;
  canvas.classList.toggle('stale', text !== '');
}

// --- Following -------------------------------------------------------------------------------

async function ask(url, options) {
  const response = await fetch(url, options), body = await response.json().catch(() => ({}));
  if (response.status === 401 && body.login && !inDiscord) promptSignIn(body.message, body.login);
  return { status: response.status, body };
}
const post = (url, body) => ask(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

let run = 0, view = null, games = [], activeGame = null;

function applyGameFeatures(game) {
  const hasPlanners = game ? game.planners !== false : true;
  $('tab-plan').hidden = !hasPlanners;
  if (!hasPlanners && !$('plan').hidden) show('live');
  const slots = game?.slots ?? [1, 2, 3, 4];
  const current = slot.value;
  slot.replaceChildren(
    Object.assign(document.createElement('option'), { value: '', textContent: 'My character' }),
    ...slots.map(n => Object.assign(document.createElement('option'), { value: String(n), textContent: `Slot ${n}` })),
  );
  slot.value = slots.includes(Number(current)) ? current : '';
  if (slotPicker) slotPicker.hidden = slots.length === 0;
}

async function loadGames() {
  try {
    const { status, body } = await ask('/api/games');
    if (status === 401 || status === 403) {
      if (status !== 401 || inDiscord || !body.login) say(body.message ?? "This app isn't open here yet.");
      return false;
    }
    if (status !== 200 || !Array.isArray(body.games) || !body.games.length) return true;
    games = body.games;
    activeGame = games.find(g => g.id === activeGame?.id) ?? games[0];
    if (gameSelect && gamePicker) {
      gameSelect.replaceChildren(...games.map(g => Object.assign(document.createElement('option'), { value: g.id, textContent: g.name })));
      gameSelect.value = activeGame.id;
      gamePicker.hidden = games.length <= 1;
    }
    applyGameFeatures(activeGame);
    return true;
  } catch {
    return true;
  }
}

// The tilted view is a choice this device remembers. It needs a graphics chip (tilt.js).
const TILTED = 'civ13-tilted';
let tilted = false;
try { tilted = Boolean(painter) && localStorage.getItem(TILTED) === '1'; } catch { /* storage is off */ }
const button = $('tilt');
button.hidden = !painter;
button.setAttribute('aria-pressed', tilted);
button.onclick = () => {
  tilted = !tilted;
  button.setAttribute('aria-pressed', tilted);
  try { localStorage.setItem(TILTED, tilted ? '1' : '0'); } catch { /* only for this visit then */ }
  if (view) post('/api/tilt', { view, tilt: tilted });
  canvas.focus({ preventScroll: true });
};
let made = false; // the view shows a character, not character setup
/** Reads the frames of one view until it ends. Returns what stopped it: {status, body}. */
async function read(id, mine) {
  const early = new Map(); // frames that overtook an earlier one
  let got = 0, over = null, missed = 0;
  const one = async () => {
    while (!over && mine === run) {
      const lost = missed;
      missed = 0;
      const { status, body } = await ask(`/api/frame?view=${id}&got=${got}${lost ? `&lost=${lost}` : ''}`);
      if (over || mine !== run) return;
      if (status !== 200 || body.waiting || body.restart) { over = { status, body }; return; }
      if (body.same) { if (early.size) missed = got + 1; continue; }
      if (body.number > got) early.set(body.number, body);
      while (early.has(got + 1)) { const next = early.get(++got); early.delete(got); take(next); }
      if (early.size > LINES) missed = got + 1;
    }
  };
  // One request alone first: it finds the character, and the first frame is the large one.
  await Promise.all(Array.from({ length: LINES }, async (_, i) => { while (i && !got && !over && mine === run) await sleep(20); return one(); }));
  return over;
}

/** Character setup for a new character: shown over the empty view until it is made. */
function birth(on) {
  $('birth').hidden = !on;
  document.body.classList.toggle('lobby', on);
}

/** Follows the character on view, or with `fresh` sets up a new one. `ask` puts the player's case to staff. */
async function follow({ fresh = false, ask = false } = {}) {
  const mine = ++run;
  let wait = 1000;
  quiet();
  birth(false);
  $('play').hidden = $('stop').hidden = true;
  say('Connecting to the game');
  while (mine === run) {
    try {
      const opened = await post('/api/watch', { slot: fresh ? null : Number(slot.value) || null, fresh, ask, tilt: tilted, ...(activeGame && { game: activeGame.id }) });
      if (mine !== run) return;
      if (opened.status !== 200) {
        if (opened.status === 401 && opened.body.login && !inDiscord) promptSignIn(opened.body.message, opened.body.login);
        else say(opened.body.message ?? "The game isn't answering right now.");
        if (opened.status === 401 || opened.status === 403) return;
        offer('Open the planners', () => show('plan'));
        await sleep(5000);
        continue;
      }
      if (signin) signin.hidden = true;
      view = opened.body.view;
      made = false;
      const ended = await read(view, mine);
      if (mine !== run) return;
      if (made) fresh = ask = false; // the new character is in the game: follow them from here
      const { status, body } = ended;
      wait = 1000;
      if (body.restart) continue;
      if (status === 410) { quiet(); say(body.message); return offer('Watch here', () => follow()); }
      if (status === 401 || status === 403) {
        if (status === 401 && body.login && !inDiscord) return promptSignIn(body.message, body.login);
        return say(body.message);
      }
      if (status !== 200) throw new Error(String(status));
      quiet();
      birth(false);
      $('play').hidden = $('stop').hidden = true;
      say(body.message);
      if (body.waiting === 'died' && !slot.value) return offer('Start a new character', () => follow({ fresh: true }));
      if (fresh && body.waiting !== 'wait') {
        // The land said no, or setup was closed: nothing changes until the player does something.
        if (body.waiting === 'review') return offer('Ask staff to let me in', () => follow({ fresh, ask: true }));
        return offer('Back', () => follow());
      }
      ask = false;
      if (!fresh && body.waiting === 'absent' && !slot.value) offer('Start a new character', () => follow({ fresh: true }));
      else offer('Open the planners', () => show('plan'));
      await sleep(3000);
    } catch (error) {
      if (mine !== run) return;
      console.warn(error);
      say('The connection dropped. Trying again.');
      await sleep(wait);
      wait = Math.min(wait * 2, 15000);
    }
  }
}

connect({
  scene,
  async post(body) {
    try {
      const { body: answer } = await post('/api/play', { view, ...body });
      return answer.error && !answer.message ? { ...answer, message: 'That did not work. Try again.' } : answer;
    } catch { return { error: 'offline', message: 'The connection dropped. Try again.' }; }
  },
});

/** One button under the note. */
function offer(text, action) {
  if (note.querySelector('button')?.textContent === text) return;
  const button = document.createElement('button');
  button.textContent = text;
  button.onclick = action;
  note.append(document.createElement('br'), button);
}

/** Shows one of the two halves of the page: 'live' or 'plan'. A character being played stays so. */
function show(tab) {
  if (tab === 'plan' && activeGame && !activeGame.planners) tab = 'live';
  const live = tab === 'live', followed = run && isPlaying();
  for (const [name, on] of [['live', live], ['plan', !live]]) {
    $(name).hidden = !on;
    $(`tab-${name}`).setAttribute('aria-pressed', on);
  }
  $('character').hidden = !live;
  document.body.classList.toggle('planning', !live);
  changed = true;
  if (live) { hidePlanners(); if (!followed) follow(); } else { if (!followed) run++; showPlanners(); }
}

$('play').onclick = async () => {
  $('play').disabled = true;
  const why = await start();
  $('play').disabled = false;
  if (why) { say(why); offer('Watch', () => say('')); }
};
addEventListener('keydown', event => {
  if (event.key === 'Enter' && !event.repeat && !$('live').hidden && !$('play').hidden && !$('play').disabled && (event.target === document.body || event.target === canvas)) $('play').click();
});
$('stop').onclick = () => stop();
$('join').onclick = async () => {
  $('join').disabled = true;
  $('birth-said').textContent = '';
  $('birth-said').textContent = await join();
  $('join').disabled = false;
};
$('setup').onclick = () => openSetup();
$('leave').onclick = async () => { await stop(); follow(); };
slot.onchange = async () => { if (isPlaying()) await stop(); follow(); };
if (gameSelect) {
  gameSelect.onchange = async () => {
    const next = games.find(g => g.id === gameSelect.value);
    if (!next || next === activeGame) return;
    if (isPlaying()) await stop();
    activeGame = next;
    applyGameFeatures(activeGame);
    slot.value = '';
    if (!$('live').hidden) follow();
  };
}
startVerify({ post, browse });
$('tab-live').onclick = () => show('live');
$('tab-plan').onclick = () => show('plan');
loadGames().then(ok => { if (ok) show('live'); });
