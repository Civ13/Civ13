// The planners: picks one, renders either the unified TGUI DesignPlanner (structured JSON mode)
// or the legacy game HTML page in a frame, and keeps designs in this browser. A design is its
// code, which any design sheet in the game can import.
import { createFrameDialogHost } from './dialog-bridge.js';

const $ = id => document.getElementById(id);
const frameDialogs = $('frame-dialog') ? createFrameDialogHost({
  dialog: $('frame-dialog'),
  title: $('frame-dialog-title'),
  text: $('frame-dialog-text'),
  input: $('frame-dialog-input'),
  form: $('frame-dialog-form'),
  ok: $('frame-dialog-ok'),
  cancel: $('frame-dialog-cancel'),
}) : null;
// kind: [name, what it plans, the window's width and height in the game]
const KINDS = {
  CAR: ['Vehicle or plane', 'Cars, trucks, tanks and planes', 1000, 730],
  SHIP: ['Ship', 'Hulls, decks, sails and engines', 1180, 780],
  SUB: ['Submarine', 'Pressure hull and fittings', 900, 580],
  AIR: ['Airship', 'Gas cells, deck and engine', 1080, 760],
  TRAIN: ['Train', 'Engines, cars and what is in them', 1120, 720],
  CRAFT: ['Spacecraft', 'Modules on one or more decks', 1120, 720],
  ROCKET: ['Rocket', 'Stages, tanks and payload', 1180, 760],
  HOUSE: ['House', 'Walls, floors, roofs and furniture', 1180, 760],
  HARBOR: ['Harbor', 'Piers, slipways, docks and boathouses', 850, 750],
  WATER: ['Waterworks', 'Aqueducts and sewers', 840, 680],
  RAIL: ['Railway', 'Track and curves', 1070, 775],
  MECH: ['Contraption', 'Levers, cords, gates and bells', 780, 640],
  STATION: ['Space station', 'Modules around a core', 1120, 720],
  SEABASE: ['Underwater base', 'Modules on the sea floor', 1120, 720],
};
const GROUPS = [['Vehicles', ['CAR', 'SHIP', 'SUB', 'AIR', 'TRAIN', 'CRAFT', 'ROCKET']], ['Buildings', ['HOUSE', 'HARBOR', 'WATER', 'RAIL', 'MECH', 'STATION', 'SEABASE']]];
const KEPT = 60, FAILED = "The game isn't answering right now.";
const DESIGN_PLANNER_TEMPLATE = 'design_planner.tmpl';

const store = {
  read(key, none) { try { return JSON.parse(localStorage.getItem(key)) ?? none; } catch { return none; } },
  write(key, value) { try { localStorage.setItem(key, JSON.stringify(value)); return true; } catch { return false; } },
};
const designs = () => store.read('civ13.designs', []).filter(d => KINDS[d?.kind] && typeof d.code === 'string');
/** The kind a design code is for, or null. */
const kindOf = code => { const kind = /^C13([A-Z]+)\//.exec(code)?.[1]; return KINDS[kind] ? kind : null; };
const isJsonAnswer = answer => Boolean(answer && (answer.mode === 'json' || answer.template === DESIGN_PLANNER_TEMPLATE || (answer.data && answer.data.catalog)));
const escapeAttr = text => String(text ?? '').replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));

/**
 * Minimal sandboxed host page for the unified TGUI DesignPlanner bundle in JSON mode.
 * Avoids inline HTML rewriting, page-shim.js and Blob/Function evaluation completely.
 */
function buildTguiPlannerHostHtml(kind, answer) {
  const base = `/plan/${encodeURIComponent(kind)}/`;
  const tguiBase = typeof answer.tgui_base === 'string' && /^\/window\/[\w/-]+$/.test(answer.tgui_base)
    ? answer.tgui_base
    : '/window/civ13/default';
  const title = escapeAttr(answer.title || KINDS[kind]?.[0] || kind);
  return `<!DOCTYPE html>
<html lang="en"><head>
<meta charset="utf-8">
<base href="${base}">
<title>${title}</title>
<link rel="stylesheet" href="${tguiBase}/civ13-tgui.css">
<script>
(function () {
  var queue = [];
  window.Civ13Tgui = {
    queue: queue,
    ready: function () { parent.postMessage({ op: 'tgui_ready' }, '*'); },
    send: function (type, payload) { parent.postMessage({ op: 'tgui_send', type: String(type || ''), payload: payload || {} }, '*'); },
    acceptSnapshot: function () { return true; },
    fallback: function () { parent.postMessage({ op: 'say', text: 'This planner window could not be shown.' }, '*'); }
  };
  addEventListener('message', function (event) {
    if (event.source !== parent || !event.data || event.data.op !== 'tgui_update') return;
    var raw = JSON.stringify(event.data.snapshot);
    if (typeof window.receiveUpdateData === 'function') window.receiveUpdateData(raw);
    else queue.push(raw);
  });
})();
</script>
</head>
<body><div id="root"></div><script src="${tguiBase}/civ13-tgui.js"></script></body></html>`;
}

let kind = null, frame = null, frameMode = 'legacy', first = null, state = {}, turn = 0, close = null; // close up or the whole page; null until picked

/** One planner request at a time: the service answers one per person. */
let line = Promise.resolve();
function ask(body) {
  const mine = line.then(async () => {
    for (let tries = 0; ; tries++) {
      try {
        const response = await fetch('/api/plan', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
        const answer = await response.json();
        if (response.status === 401) window.dispatchEvent(new CustomEvent('civ13-signin', { detail: answer }));
        if (response.status !== 409 || tries > 4) return answer;
      } catch { return { error: 'offline', message: 'The connection dropped. Try again.' }; }
      await new Promise(r => setTimeout(r, 300));
    }
  });
  line = mine;
  return mine;
}

let quiet = 0;
function say(text) {
  $('said').textContent = text;
  clearTimeout(quiet);
  if (text) quiet = setTimeout(() => { $('said').textContent = ''; }, 6000);
}

function fit() {
  if (!kind) return;
  const [, , width, height] = KINDS[kind], room = $('room'), paper = $('paper');
  const whole = Math.min(1, room.clientWidth / width, Math.max(room.clientHeight / height, 0.75 * room.clientWidth / width));
  const near = close ?? whole < 0.6, scale = near ? Math.max(0.85, whole) : whole;
  const w = Math.max(width, Math.floor(room.clientWidth / scale)), h = Math.max(height, Math.floor(room.clientHeight / scale));
  $('zoom').hidden = whole > 0.8;
  $('zoom').textContent = near ? 'Whole page' : 'Close up';
  paper.style.width = `${Math.floor(w * scale)}px`;
  paper.style.height = `${Math.floor(h * scale)}px`;
  if (frame) Object.assign(frame.style, { width: `${w}px`, height: `${h}px`, transform: `scale(${scale})` });
}

const last = () => `civ13.last.${kind}`;
function keep(answer) {
  const code = answer.code ?? answer.data?.state?.code;
  if (!code) return;
  const name = answer.name ?? answer.data?.state?.name;
  state = { code, name, tool: answer.tool, selection: answer.selection };
  store.write(last(), code);
}

function buildJsonSnapshot(answer) {
  return {
    config: {
      template: DESIGN_PLANNER_TEMPLATE,
      title: answer.title || KINDS[kind]?.[0] || kind,
      status: 2,
      ref: 'discord-plan',
      window: 'plan',
      generation: turn,
    },
    data: answer.data ?? {},
  };
}

async function open(wanted, code) {
  const mine = ++turn;
  kind = wanted;
  state = {};
  frameMode = 'legacy';
  $('shelf').hidden = true;
  $('desk').hidden = false;
  $('kind').textContent = KINDS[kind][0];
  if (frame?.contentWindow) frameDialogs?.cancelFor(frame.contentWindow);
  $('paper').replaceChildren();
  frame = null;
  say('Opening');
  let answer = await ask({ op: 'page', kind, code, format: 'json' });
  if (mine !== turn) return;
  if (answer.error === 'bad_design' && code) {
    store.write(last(), null);
    answer = await ask({ op: 'page', kind, format: 'json' });
    if (mine !== turn) return;
    if (!answer.error) answer.note = "That design couldn't be read, so this is a blank one.";
  }
  if (answer.error) return say(answer.message ?? FAILED);
  keep(answer);
  if (code && !state.code) state.code = code;

  frame = document.createElement('iframe');
  frame.title = `${KINDS[kind][0]} planner`;
  if (isJsonAnswer(answer)) {
    frameMode = 'json';
    first = buildJsonSnapshot(answer);
    frame.srcdoc = buildTguiPlannerHostHtml(kind, answer);
  } else {
    frameMode = 'legacy';
    first = { calls: answer.calls };
    frame.srcdoc = answer.html;
  }
  $('paper').append(frame);
  fit();
  say(answer.note ?? '');
}

/** Puts the drawing in the list, over the one of the same kind and name. */
function save({ code, name }) {
  if (!code) return;
  const all = designs().filter(d => d.kind !== kind || d.name !== name);
  all.unshift({ kind, name, code });
  if (!store.write('civ13.designs', all.slice(0, KEPT))) return say("This device won't keep designs. Copy the design code instead.");
  if (frameMode === 'json' || kind === 'MECH' || kind === 'HARBOR') say('Saved in the app.');
}

async function handleTguiAction(type, payload = {}) {
  if (!type.startsWith('act/')) return;
  const action = type.slice(4);
  if (action === 'export_code') {
    if (payload.code) state = { ...state, code: String(payload.code), name: String(payload.name || state.name || '') };
    return share();
  }
  if (action === 'import_code') {
    const pasted = typeof payload.code === 'string' ? payload.code.trim() : '';
    if (!pasted) return paste();
    const wanted = kindOf(pasted);
    if (!wanted) return say("That isn't a vehicle or building design code.");
    return open(wanted, pasted);
  }
  const at = turn;
  let answer;
  if (action === 'save' || action === 'preview') {
    const saving = action === 'save';
    answer = await ask({
      op: 'check',
      kind,
      code: String(payload.code || state.code || ''),
      name: String(payload.name || state.name || ''),
      ...(payload.state ? { payload: String(payload.state) } : {}),
      ...(saving ? { save: '1' } : {}),
      format: 'json',
    });
    if (at !== turn) return;
    if (!answer.error) {
      keep(answer);
      if (saving) save(state);
    }
  } else {
    answer = await ask({
      op: 'act',
      kind,
      action,
      code: String(payload.code || state.code || ''),
      name: String(payload.name || state.name || ''),
      payload: JSON.stringify(payload),
      format: 'json',
    });
    if (at !== turn) return;
    if (!answer.error) keep(answer);
  }
  answerPage(answer);
}

const told = {
  ready() { frame.contentWindow.postMessage(first, '*'); },
  tgui_ready() { frame?.contentWindow.postMessage({ op: 'tgui_update', snapshot: first }, '*'); },
  tgui_send({ type, payload }) { return handleTguiAction(String(type ?? ''), payload && typeof payload === 'object' ? payload : {}); },
  say({ text }) { say(text); },
  dialog(data) { frameDialogs?.enqueue(frame.contentWindow, data, $('kind')?.textContent || 'Planner'); },
  import() { paste(); },
  async room({ room, size, layout, side, stone, wooden }) { answerPage(await ask({ op: 'room', kind, room, size, layout, side, stone, wooden })); },
  async check({ mode, code, name }) {
    const at = turn, saving = mode !== 'preview', answer = await ask({ op: 'check', kind, code, name, ...(saving ? { save: '1' } : {}) });
    if (at !== turn) return;
    if (!answer.error) {
      keep(answer);
      if (saving) save(state);
      if (mode === 'export') share();
    }
    answerPage(answer);
  },
  async step({ action, value }) {
    if (action === 'import') return paste();
    if (action === 'save') return save(state);
    if (action === 'export') return share();
    const at = turn, answer = await ask({ op: 'step', kind, code: state.code, tool: state.tool, selection: state.selection ?? undefined, action, value });
    if (at !== turn) return;
    if (!answer.error) keep(answer);
    answerPage(answer);
  },
};
function answerPage(answer) {
  if (answer.error) return say(answer.message ?? FAILED);
  if (frameMode === 'json' && isJsonAnswer(answer)) {
    frame?.contentWindow.postMessage({ op: 'tgui_update', snapshot: buildJsonSnapshot(answer) }, '*');
    if (answer.note) say(answer.note);
    return;
  }
  frame?.contentWindow.postMessage({ calls: answer.calls, html: answer.html }, '*');
}
addEventListener('message', event => {
  if (frame && event.source === frame.contentWindow && Object.hasOwn(told, event.data?.op)) told[event.data.op](event.data);
});

function dialog(title, help, text, go, action) {
  $('code-title').textContent = title;
  $('code-help').textContent = help;
  $('code-text').value = text;
  $('code-text').readOnly = text !== '';
  $('code-said').textContent = '';
  $('code-go').textContent = go;
  $('code-go').onclick = action;
  if (!$('code').open) $('code').showModal();
  $('code-text').select();
}

function share(design = { kind, ...state }) {
  if (!design.code) return say('Draw something first.');
  dialog(`${KINDS[design.kind][0]}: ${design.name || 'design code'}`, 'In the game, use Import a design code on a design sheet to draw it there.', design.code, 'Copy', async () => {
    const box = $('code-text');
    box.focus();
    box.select();
    // Discord may not let the page use the clipboard directly.
    let done = false;
    try { await navigator.clipboard.writeText(box.value); done = true; } catch { done = document.execCommand('copy'); }
    $('code-said').textContent = done ? 'Copied.' : "Copying isn't allowed here. Select the text and copy it.";
  });
}

function paste() {
  dialog('Open a design code', 'Paste a code from the game or a friend. It starts with C13.', '', 'Open', () => {
    const code = $('code-text').value.trim(), wanted = kindOf(code);
    if (!wanted) { $('code-said').textContent = "That isn't a vehicle or building design code."; return; }
    $('code').close();
    open(wanted, code);
  });
}

function button(text, action, plain) {
  const b = document.createElement('button');
  b.textContent = text;
  b.onclick = action;
  if (plain) b.className = 'plain';
  return b;
}

function shelf() {
  turn++;
  if (frame?.contentWindow) frameDialogs?.cancelFor(frame.contentWindow);
  kind = frame = null;
  frameMode = 'legacy';
  $('paper').replaceChildren();
  $('desk').hidden = true;
  $('shelf').hidden = false;
  if (!$('kinds').firstChild) {
    for (const [title, kinds] of GROUPS) {
      const heading = document.createElement('h2'), grid = document.createElement('div');
      heading.textContent = title;
      grid.className = 'grid';
      for (const k of kinds) {
        const card = button('', () => open(k, store.read(`civ13.last.${k}`, undefined) ?? undefined)), name = document.createElement('b'), what = document.createElement('span');
        card.className = 'card';
        card.dataset.kind = k;
        name.textContent = KINDS[k][0];
        what.textContent = KINDS[k][1];
        card.append(name, what);
        grid.append(card);
      }
      $('kinds').append(heading, grid);
    }
  }
  const all = designs();
  $('none').hidden = all.length > 0;
  $('designs').replaceChildren(...all.map(d => {
    const row = document.createElement('li'), name = document.createElement('b'), what = document.createElement('span');
    name.textContent = d.name || 'Unnamed';
    what.textContent = KINDS[d.kind][0];
    let sure = false;
    const away = button('Delete', () => {
      if (!sure) { sure = true; away.textContent = 'Delete it?'; return; }
      store.write('civ13.designs', designs().filter(o => o.kind !== d.kind || o.name !== d.name));
      shelf();
    }, true);
    row.append(name, what, button('Open', () => open(d.kind, d.code)), button('Design code', () => share(d), true), away);
    return row;
  }));
}

$('back').onclick = shelf;
$('fresh').onclick = () => {
  const b = $('fresh');
  if (b.dataset.sure) { delete b.dataset.sure; b.textContent = 'Start over'; store.write(last(), null); open(kind); return; }
  b.dataset.sure = '1';
  b.textContent = 'Clear this drawing?';
  setTimeout(() => { delete b.dataset.sure; b.textContent = 'Start over'; }, 5000);
};
$('zoom').onclick = () => { close = $('zoom').textContent === 'Close up'; fit(); };
$('share').onclick = () => share();
$('paste').onclick = paste;
$('code-close').onclick = () => $('code').close();
new ResizeObserver(fit).observe($('room'));

/** Shows the planners where they were left. */
export function showPlanners() { if (!kind) shelf(); else fit(); }
export function hidePlanners() { say(''); }
