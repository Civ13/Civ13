// The page Discord opens: says hello to the Discord client, then follows the live view.
import { showPlanners, hidePlanners } from '/planners.js';

const TILES = 15, applicationId = document.querySelector('script[data-application]').dataset.application;
const $ = id => document.getElementById(id), canvas = $('view'), note = $('note'), slot = $('slot');
const sleep = ms => new Promise(r => setTimeout(r, ms));

// The handshake of Discord's Embedded App SDK, the only part of it needed here: without it
// Discord keeps its loading screen up.
const params = new URLSearchParams(location.search), frame = params.get('frame_id');
if (frame && window.parent !== window) {
  (window.parent.opener ?? window.parent).postMessage([0, { v: 1, encoding: 'json', client_id: applicationId, frame_id: frame, ...(params.get('platform') === 'desktop' ? { sdk_version: '2.5.0' } : {}) }], document.referrer || '*');
}

const drawer = new Worker('/draw.js', { type: 'module' });
let drawn = null;
drawer.onmessage = ({ data }) => { paint(data); drawn?.(); };
drawer.onerror = () => { say('The picture could not be drawn on this device.'); drawn?.(); };

function paint({ width, height, rgba, region: [x1, , , y2], center: [cx, cy], number, ms }) {
  const size = canvas.width / TILES, g = canvas.getContext('2d');
  // Near the edge of the world the picture is cut short: keep the character in the middle.
  const left = (x1 - (cx - (TILES - 1) / 2)) * size, top = (cy + (TILES - 1) / 2 - y2) * size;
  g.fillStyle = '#000';
  g.fillRect(0, 0, canvas.width, canvas.height);
  g.putImageData(new ImageData(new Uint8ClampedArray(rgba.buffer), width, height), left, top);
  canvas.classList.remove('stale');
  canvas.dataset.frame = number;
  canvas.dataset.ms = ms.toFixed(0);
}

function say(text) {
  if (note.firstChild?.textContent !== text) note.textContent = text;
  canvas.classList.toggle('stale', text !== '');
}

async function ask(url, options) {
  const response = await fetch(url, options), body = await response.json().catch(() => ({}));
  return { status: response.status, body };
}

let run = 0;
async function follow() {
  const mine = ++run;
  let view = null, after = 0, wait = 1000;
  say('Connecting to the game');
  while (mine === run) {
    try {
      if (!view) {
        const opened = await ask('/api/watch', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ slot: Number(slot.value) || null }) });
        if (opened.status !== 200) {
          say(opened.body.message ?? "The game isn't answering right now.");
          if (opened.status === 401 || opened.status === 403) return;
          offer('Open the planners', () => show('plan'));
          await sleep(5000);
          continue;
        }
        view = opened.body.view; after = 0;
      }
      const { status, body } = await ask(`/api/frame?view=${view}&after=${after}`);
      if (mine !== run) return;
      if (status === 410) { say(body.message); return offer('Watch here', follow); }
      if (status === 401 || status === 403) return say(body.message);
      if (status !== 200) throw new Error(String(status));
      wait = 1000;
      if (body.waiting) { say(body.message); offer('Open the planners', () => show('plan')); await sleep(3000); continue; }
      if (body.same) continue;
      const done = new Promise(r => { drawn = r; });
      drawer.postMessage(body);
      after = body.number;
      $('who').textContent = body.name;
      say('');
      await done;
    } catch {
      if (mine !== run) return;
      say('The connection dropped. Trying again.');
      await sleep(wait);
      wait = Math.min(wait * 2, 15000);
    }
  }
}

/** One button under the note. */
function offer(text, action) {
  if (note.querySelector('button')?.textContent === text) return;
  const button = document.createElement('button');
  button.textContent = text;
  button.onclick = action;
  note.append(document.createElement('br'), button);
}

/** Shows one of the two halves of the page: 'live' or 'plan'. */
function show(tab) {
  const live = tab === 'live';
  for (const [name, on] of [['live', live], ['plan', !live]]) {
    $(name).hidden = !on;
    $(`tab-${name}`).setAttribute('aria-pressed', on);
  }
  $('character').hidden = !live;
  if (live) { hidePlanners(); follow(); } else { run++; showPlanners(); }
}

slot.onchange = follow;
$('tab-live').onclick = () => show('live');
$('tab-plan').onclick = () => show('plan');
show('live');
