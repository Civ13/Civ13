// Playing the character shown: clicks, keys, the right-click menu, chat, questions and the game's
// windows. What the player does goes to the game in order; what the game says comes with the frames.
import { VIEW } from './scene.js';
import { fitting, spoken } from './commands.js';

const $ = id => document.getElementById(id), canvas = $('view');
const precise = matchMedia('(pointer: fine)'); // a mouse, not a finger
const HOLD_MS = 450, WALK_MS = 500, LINES = 400, SLOP = 10;
const KEYS = { w: 1, arrowup: 1, s: 2, arrowdown: 2, d: 4, arrowright: 4, a: 8, arrowleft: 8 };
// The game's own keys.
const PRESS = { q: 'drop', x: 'swap', y: 'use', z: 'use', r: 'throw', e: 'equip', 1: 'help', 2: 'disarm', 3: 'grab', 4: 'harm' };
const TALK = { t: 'say', f3: 'emote', '/': 'command', enter: 'say' }; // Enter keeps what was chosen
const el = (tag, props = {}, ...inside) => { const e = Object.assign(document.createElement(tag), props); e.append(...inside); return e; };

let link = null; // {scene, post(body), note(text)}, from app.js
let playing = false, asleep = false, sending = false;
let line = []; // what the player did that isn't sent yet

/** Sends what the player did. While one request travels, the rest wait and go together. */
async function flush() {
  if (sending) return;
  sending = true;
  while (line.length && playing) {
    const inputs = line.splice(0, 12), answer = await link.post({ op: 'input', inputs });
    if (answer.error) { line = []; tell(answer.message); }
  }
  sending = false;
}
function send(...inputs) {
  if (!playing) return;
  // Only the last of several steps in one go matters.
  if (inputs[0].do === 'walk') line = line.filter(i => i.do !== 'walk');
  line.push(...inputs);
  flush();
}

// --- Walking ---------------------------------------------------------------------

const held = new Map(); // key or finger -> direction
let steps = 0, going = 0;
function walk() {
  let d = 0;
  for (const bit of held.values()) d |= bit;
  if ((d & 3) === 3) d &= ~3;
  if ((d & 12) === 12) d &= ~12;
  if (d !== going) { going = d; send({ do: 'walk', dir: d }); }
  clearInterval(steps);
  if (d) steps = setInterval(() => send({ do: 'walk', dir: going }), WALK_MS);
}
function stand() { if (held.size) { held.clear(); walk(); } }

const typing = target => /^(INPUT|TEXTAREA|SELECT)$/.test(target.tagName) || document.querySelector('dialog[open]');
addEventListener('keydown', event => {
  if (!playing || $('live').hidden) return;
  if (event.key === 'Escape') { closeMenu(); if (event.target === $('words')) canvas.focus(); return; }
  if (typing(event.target) || event.ctrlKey || event.metaKey || event.altKey) return;
  const key = event.key.toLowerCase();
  if (KEYS[key]) { event.preventDefault(); if (!event.repeat) { held.set(event.code, KEYS[key]); walk(); } return; }
  if (event.repeat || event.target.tagName === 'BUTTON' && (key === 'enter' || key === ' ')) return;
  if (TALK[key]) { event.preventDefault(); if (key !== 'enter') $('how').value = TALK[key]; ways(); $('words').focus(); return; }
  if (PRESS[key]) { event.preventDefault(); send({ do: 'press', key: PRESS[key] }); }
});
addEventListener('keyup', event => { if (held.delete(event.code)) walk(); });
addEventListener('blur', stand);
document.addEventListener('visibilitychange', stand);

for (const pad of $('pad').children) {
  const d = Number(pad.dataset.dir);
  if (!d) continue;
  const let_go = event => { if (held.delete(`pad${event.pointerId}`)) walk(); };
  pad.onpointerdown = event => { event.preventDefault(); $('pad').setPointerCapture(event.pointerId); held.set(`pad${event.pointerId}`, d); walk(); };
  $('pad').addEventListener('pointerup', let_go);
  $('pad').addEventListener('pointercancel', let_go);
}
// A thumb may slide from one arrow to the next.
$('pad').onpointermove = event => {
  const key = `pad${event.pointerId}`;
  if (!held.has(key)) return;
  const d = Number(document.elementFromPoint(event.clientX, event.clientY)?.closest('#pad button')?.dataset.dir);
  if (d && d !== held.get(key)) { held.set(key, d); walk(); }
};
$('pad').oncontextmenu = event => event.preventDefault();

// --- Pointing ------------------------------------------------------------------------

/** Where an event is on the view, in its pixels from the bottom left, and what lies there. */
function aim(event) {
  const box = canvas.getBoundingClientRect(), now = performance.now();
  const sx = Math.floor((event.clientX - box.left) / box.width * VIEW), sy = Math.floor((box.bottom - event.clientY) / box.height * VIEW);
  const hit = sx < 0 || sy < 0 || sx >= VIEW || sy >= VIEW ? null : link.scene.under(sx, sy, now);
  return { sx, sy, hit, at: [event.clientX, event.clientY] };
}
const named = ({ id, x, y }) => id ? { id } : { x, y };
const click = (what, { hit, sx, sy }, event, button) => {
  if (hit) send({ do: what, ...named(hit), button, ix: hit.ix, iy: hit.iy, sx, sy, ...(event.shiftKey && { shift: 1 }), ...(event.ctrlKey && { ctrl: 1 }), ...(event.altKey && { alt: 1 }) });
};

let down = null, holding = 0;
canvas.onpointerdown = event => {
  if (!playing || event.button > 1) return;
  closeMenu();
  canvas.focus({ preventScroll: true });
  if (event.button === 1) event.preventDefault();
  down = { ...aim(event), id: event.pointerId };
  canvas.setPointerCapture(event.pointerId);
  clearTimeout(holding);
  if (event.pointerType !== 'mouse') holding = setTimeout(() => { const from = down; down = null; if (from) openMenu(from); }, HOLD_MS);
};
canvas.onpointermove = event => {
  if (down && Math.hypot(event.clientX - down.at[0], event.clientY - down.at[1]) > SLOP) clearTimeout(holding);
  if (event.pointerType === 'mouse' && playing) { const { hit } = aim(event); canvas.title = hit?.hud ? hit.name : ''; }
};
canvas.onpointercancel = () => { clearTimeout(holding); down = null; };
canvas.onpointerup = event => {
  clearTimeout(holding);
  const from = down;
  down = null;
  if (!from || event.pointerId !== from.id) return;
  const to = aim(event);
  if (event.button === 1) return click('click', from, event, 'middle');
  const dragged = Math.hypot(event.clientX - from.at[0], event.clientY - from.at[1]) > SLOP;
  if (dragged && from.hit?.id && to.hit && (to.hit.id !== from.hit.id)) {
    const over = named(to.hit);
    return send({ do: 'drag', id: from.hit.id, ...(over.id ? { to: over.id } : { tx: over.x, ty: over.y }) });
  }
  if (!dragged || from.hit?.id === to.hit?.id) click('click', from, event, 'left');
};
canvas.ondblclick = event => { if (playing) click('double', aim(event), event, 'left'); };
canvas.oncontextmenu = event => { event.preventDefault(); if (playing && down === null && event.pointerType !== 'touch') openMenu(aim(event)); };

// --- The right-click menu --------------------------------------------------------------

let menus = 0;
function closeMenu() { menus++; $('menu').hidden = true; }
function place(at) {
  const menu = $('menu');
  menu.hidden = false;
  menu.style.left = `${Math.max(4, Math.min(at[0], innerWidth - menu.offsetWidth - 4))}px`;
  menu.style.top = `${Math.max(4, Math.min(at[1], innerHeight - menu.offsetHeight - 4))}px`;
}
const command = (text, input) => el('button', { textContent: text, className: 'item', onclick() { closeMenu(); canvas.focus({ preventScroll: true }); send(input); } });

async function openMenu(aimed) {
  const { hit, at } = aimed;
  if (!hit) return;
  closeMenu();
  const mine = menus, answer = await link.post({ op: 'menu', ...(hit.id ? { id: hit.id } : {}), ...(hit.hud ? {} : { x: hit.x, y: hit.y }) });
  if (mine !== menus) return;
  if (answer.error) return tell(answer.message);
  // The HUD's own buttons have no menu: for them this is a right click.
  if (!answer.things.length) return click('click', aimed, {}, 'right');
  const groups = answer.things.map(thing => {
    const target = named(thing), group = el('details', { name: 'thing', open: answer.things.length === 1 || Boolean(thing.here) });
    group.append(el('summary', { textContent: thing.name }), ...Object.entries(thing.commands).map(([id, name]) => command(name, { do: 'verb', verb: id, ...target })));
    group.ontoggle = () => place(at);
    return group;
  });
  // What was pointed at comes first.
  groups.sort((a, b) => b.open - a.open);
  $('menu').replaceChildren(...groups);
  place(at);
  $('menu').scrollTop = 0;
  $('menu').querySelector('summary').focus();
}
addEventListener('pointerdown', event => { if (!$('menu').hidden && !$('menu').contains(event.target)) closeMenu(); }, true);

$('commands').onclick = async () => {
  const answer = await link.post({ op: 'commands' });
  if (answer.error) return tell(answer.message);
  const find = el('input', { type: 'search', placeholder: 'Find a command', ariaLabel: 'Find a command' }), list = el('div', { className: 'list' });
  const fill = () => {
    const want = find.value.trim().toLowerCase();
    list.replaceChildren(...Object.entries(answer.tabs).sort(([a], [b]) => a.localeCompare(b)).flatMap(([tab, commands]) => {
      const rows = Object.entries(commands).filter(([, name]) => `${tab} ${name}`.toLowerCase().includes(want)).sort(([, a], [, b]) => a.localeCompare(b));
      return rows.length ? [el('h3', { textContent: tab }), ...rows.map(([id, name]) => el('button', { textContent: name, className: 'item', onclick() { $('choose').close(); send({ do: 'verb', verb: id, own: 1 }); } }))] : [];
    }));
  };
  find.oninput = fill;
  fill();
  $('choose-title').textContent = 'Commands';
  $('choose-body').replaceChildren(find, list);
  $('choose').showModal();
  if (!precise.matches) find.blur(); // or the keyboard covers half of a phone
};
$('choose-close').onclick = () => $('choose').close();

for (const button of document.querySelectorAll('[data-press]')) button.onclick = () => send({ do: 'press', key: button.dataset.press });

// --- Chat --------------------------------------------------------------------------------

const KEPT = new Set('B I U EM STRONG SPAN FONT BR P DIV SMALL BIG H1 H2 H3 H4 HR UL OL LI TABLE TBODY THEAD TR TD TH CENTER SUB SUP A'.split(' '));
const DROPPED = new Set('SCRIPT STYLE IFRAME OBJECT EMBED TITLE HEAD TEMPLATE SVG MATH'.split(' '));
const COLOUR = /^(#[0-9a-f]{3,8}|[a-z]{3,20}|rgb\([\d ,.%]+\))$/i;
/** A line of the game's chat with only the marks of text left. */
function clean(html) {
  const out = document.createDocumentFragment();
  const copy = (from, to) => {
    for (const node of from.childNodes) {
      if (node.nodeType === 3) { to.append(node.data); continue; }
      if (node.nodeType !== 1 || DROPPED.has(node.tagName)) continue;
      if (!KEPT.has(node.tagName)) { copy(node, to); continue; }
      const e = document.createElement(node.tagName === 'A' ? 'button' : node.tagName);
      if (node.tagName === 'A') {
        const href = node.getAttribute('href') ?? '';
        if (!/^(byond:\/\/)?\?/i.test(href)) { copy(node, to); continue; }
        e.className = 'link';
        e.onclick = () => send({ do: 'link', href });
      } else if (node.getAttribute('class')) e.className = node.getAttribute('class').split(/\s+/).filter(Boolean).map(name => `g-${name}`).join(' ');
      const colour = node.getAttribute('color') ?? node.style.color;
      if (COLOUR.test(colour ?? '')) e.style.color = colour;
      if (node.style.fontWeight === 'bold') e.style.fontWeight = 'bold';
      copy(node, e);
      to.append(e);
    }
  };
  copy(new DOMParser().parseFromString(html, 'text/html').body, out);
  return out;
}
function chat(...lines) {
  const log = $('log'), low = log.scrollHeight - log.scrollTop - log.clientHeight < 40;
  for (const text of lines) if (text.textContent.trim()) log.append(el('div', {}, text));
  while (log.children.length > LINES) log.firstChild.remove();
  if (low) log.scrollTop = log.scrollHeight;
}
/** Something the app itself says. */
const tell = text => { if (text) chat(el('span', { className: 'g-notice', textContent: text })); };
const said = () => {
  $('words').value = '';
  suggest();
  if (precise.matches) canvas.focus({ preventScroll: true });
};
$('talk').onsubmit = async event => {
  event.preventDefault();
  const text = $('words').value.trim();
  if (!text) return said();
  if ($('how').value !== 'command') { send({ do: $('how').value, text }); return said(); }
  const speech = spoken(text);
  if (speech) { send(speech); return said(); }
  if (!known) await learn();
  if (fits[chosen]) run(fits[chosen]);
  else if (known) tell(`Your character has no command called "${text}".`);
};

// Commands by name: what fits what was typed stands above the line.
const WAYS = { say: ['Words', 'What your character says'], emote: ['Like: waves', 'What others see your character do'], command: ['Like: Rest', 'A command'] };
let known = null, fits = [], chosen = -1; // the character's commands, those that fit, and the one Enter runs
/** Asks which commands the character has now. */
async function learn() {
  const answer = await link.post({ op: 'commands' });
  if (answer.error) return tell(answer.message);
  known = answer.tabs;
  suggest();
}
function run({ id }) {
  send({ do: 'verb', verb: id, own: 1 });
  said();
  if (!precise.matches) $('words').blur(); // the list and the keyboard cover a phone
}
function suggest() {
  const typed = $('words').value, on = $('how').value === 'command' && document.activeElement === $('words') && !spoken(typed);
  fits = known && $('how').value === 'command' ? fitting(known, typed) : [];
  chosen = typed.trim() && fits.length ? 0 : -1;
  $('fits').replaceChildren(...fits.map((fit, i) => el('button', { type: 'button', id: `fit${i}`, role: 'option', tabIndex: -1, className: 'item', onclick: () => run(fit) }, el('span', { textContent: fit.name }), el('small', { textContent: fit.tab }))));
  $('fits').hidden = !on || !fits.length;
  $('fits').scrollTop = 0;
  mark();
}
function mark() {
  [...$('fits').children].forEach((row, i) => row.setAttribute('aria-selected', i === chosen));
  if (chosen < 0) return $('words').removeAttribute('aria-activedescendant');
  $('words').setAttribute('aria-activedescendant', `fit${chosen}`);
  $('fits').children[chosen].scrollIntoView({ block: 'nearest' });
}
function ways() {
  const [hint, label] = WAYS[$('how').value];
  $('words').placeholder = hint;
  $('words').setAttribute('aria-label', label);
}
ways();
$('how').onchange = () => { ways(); $('words').focus(); suggest(); };
$('words').oninput = suggest;
$('words').onfocus = () => { suggest(); if (playing && $('how').value === 'command') learn(); };
$('words').onblur = () => { $('fits').hidden = true; };
$('fits').onmousedown = event => event.preventDefault(); // the line keeps the focus
$('words').onkeydown = event => {
  if ($('fits').hidden) return;
  const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
  if (step) { event.preventDefault(); chosen = chosen < 0 && step < 0 ? fits.length - 1 : (chosen + step + fits.length) % fits.length; mark(); }
  const fit = fits[Math.max(chosen, 0)];
  if (event.key === 'Tab' && !event.shiftKey && $('words').value !== fit.name) { event.preventDefault(); $('words').value = fit.name; suggest(); }
};

// --- Questions --------------------------------------------------------------------------------

let asked = null;
function question(asks) {
  if (asked && asks[asked]) return;
  const dialog = $('ask');
  if (asked) { asked = null; dialog.close(); }
  const [key, ask] = Object.entries(asks)[0] ?? [];
  if (!key || dialog.open) return;
  asked = key;
  const give = value => { if (asked !== key) return; asked = null; dialog.close(); send({ do: 'answer', ask: key, value }); };
  const body = [], buttons = [];
  let field = null;
  if (ask.choices) {
    const rows = ask.choices.map((name, i) => el('button', { type: 'button', textContent: name, className: 'item', onclick: () => give(i + 1) }));
    if (rows.length <= 3) { for (const row of rows) row.className = ''; buttons.push(...rows); }
    else {
      const list = el('div', { className: 'list' }, ...rows);
      if (rows.length > 12) {
        field = el('input', { type: 'search', placeholder: 'Find', ariaLabel: 'Find a choice' });
        field.oninput = () => { for (const row of rows) row.hidden = !row.textContent.toLowerCase().includes(field.value.trim().toLowerCase()); };
        body.push(field);
      }
      body.push(list);
    }
  } else {
    field = ask.kind === 'message' ? el('textarea', { rows: 6 }) : el('input', { type: { num: 'number', color: 'color' }[ask.kind] ?? 'text', step: 'any' });
    field.value = ask.default ?? (ask.kind === 'color' ? '#ffffff' : '');
    field.setAttribute('aria-labelledby', 'ask-text');
    body.push(field);
    buttons.push(el('button', { textContent: 'OK' }));
  }
  if (ask.cancel && !ask.choices?.includes('Cancel')) buttons.push(el('button', { type: 'button', className: 'plain', textContent: 'Cancel', onclick: () => give(null) }));
  $('ask-title').textContent = ask.title;
  $('ask-title').hidden = !ask.title;
  $('ask-text').replaceChildren(clean(ask.text));
  $('ask-body').replaceChildren(...body, el('div', { className: 'row' }, ...buttons));
  $('ask-body').onsubmit = event => { event.preventDefault(); if (!ask.choices) give(ask.kind === 'num' ? Number(field.value) : field.value); };
  dialog.oncancel = event => { event.preventDefault(); if (ask.cancel) give(null); };
  stand();
  dialog.showModal();
  if (precise.matches || !ask.choices) field?.focus(); else field?.blur();
}

// --- The game's windows ----------------------------------------------------------------------------

const panels = new Map(); // window -> {box, frame, scroll}
let top = 1;
function shut(name) { panels.get(name)?.box.remove(); panels.delete(name); }
function openWindow(name, { title, width, height, html }) {
  let panel = panels.get(name);
  if (!panel) {
    const bar = el('div', { className: 'bar' }, el('b'), el('button', { className: 'plain', textContent: 'Close', onclick() { shut(name); send({ do: 'close', window: name }); } }));
    const box = el('section', { className: 'window' }, bar), n = panels.size;
    panel = { box, scroll: 0, waiting: [] };
    panels.set(name, panel);
    const w = Math.min(width || 480, innerWidth - 16), h = Math.min((height || 480) + 40, innerHeight - 16);
    Object.assign(box.style, { width: `${w}px`, height: `${h}px`, left: `${Math.max(8, (innerWidth - w) / 2 + n * 24)}px`, top: `${Math.max(8, (innerHeight - h) / 2 + n * 24)}px` });
    box.onpointerdown = () => { box.style.zIndex = ++top; };
    let grip = null;
    bar.onpointerdown = event => { if (event.target.tagName !== 'BUTTON') { grip = [event.clientX - box.offsetLeft, event.clientY - box.offsetTop]; bar.setPointerCapture(event.pointerId); } };
    bar.onpointermove = event => { if (grip) { box.style.left = `${Math.max(60 - w, Math.min(innerWidth - 60, event.clientX - grip[0]))}px`; box.style.top = `${Math.max(0, Math.min(innerHeight - 40, event.clientY - grip[1]))}px`; } };
    bar.onpointerup = bar.onpointercancel = () => { grip = null; };
    $('windows').append(box);
  }
  panel.box.style.zIndex = ++top;
  const name_ = title || 'Window';
  panel.box.setAttribute('aria-label', name_);
  panel.box.querySelector('b').textContent = name_;
  panel.frame?.remove();
  panel.ready = false;
  panel.waiting = [];
  panel.frame = el('iframe', { title: name_, srcdoc: html });
  // Its text may come from other players: it gets no part of this page.
  panel.frame.sandbox = 'allow-scripts allow-forms';
  panel.box.append(panel.frame);
}
function windowData(name, json) {
  const panel = panels.get(name);
  if (!panel) return;
  if (panel.ready) panel.frame.contentWindow.postMessage({ calls: [['receiveUpdateData', json]] }, '*'); else panel.waiting = [json];
}
addEventListener('message', event => {
  for (const [name, panel] of panels) {
    if (event.source !== panel.frame?.contentWindow) continue;
    const { op, href, y, text } = event.data ?? {};
    if (op === 'link' && typeof href === 'string') send({ do: 'link', window: name, href });
    if (op === 'close') { shut(name); send({ do: 'close', window: name }); }
    if (op === 'scrolled') panel.scroll = Number(y) || 0;
    if (op === 'say') tell(String(text));
    if (op === 'ready') {
      panel.ready = true;
      panel.frame.contentWindow.postMessage({ scroll: panel.scroll, calls: panel.waiting.map(json => ['receiveUpdateData', json]) }, '*');
    }
    return;
  }
});

// --- What the frames say -----------------------------------------------------------------------------

function buttons() {
  $('wake').hidden = !playing || !asleep;
  document.body.classList.toggle('playing', playing);
}
/** Takes the play part of a frame. */
export function hear(frame) {
  if (frame.ended) tell(frame.ended);
  if (Boolean(frame.playing) !== playing) {
    playing = Boolean(frame.playing);
    if (!playing) quiet();
  }
  asleep = Boolean(frame.asleep);
  buttons();
  const news = frame.play;
  if (news) {
    $('wake').textContent = news.waking ? 'Waking up' : 'Wake up';
    $('wake').disabled = Boolean(news.waking);
    for (const button of document.querySelectorAll('[data-press="throw"]')) button.setAttribute('aria-pressed', Boolean(news.throwing));
    if (news.lines) chat(...news.lines.map(clean));
    const open = new Set(news.open);
    for (const name of panels.keys()) if (!open.has(name)) shut(name);
    for (const [name, page] of Object.entries(news.pages ?? {})) openWindow(name, page);
    for (const [name, json] of Object.entries(news.data ?? {})) windowData(name, json);
    question(Array.isArray(news.asks) ? {} : news.asks);
  }
}
/** Puts away everything that belongs to playing. */
export function quiet() {
  playing = false;
  line = [];
  known = null;
  held.clear();
  clearInterval(steps);
  going = 0;
  closeMenu();
  question({});
  for (const name of [...panels.keys()]) shut(name);
  if ($('choose').open) $('choose').close();
  buttons();
}
export const isPlaying = () => playing;
export function connect(to) { link = to; }
/** Starts playing the character on view. */
export async function start() {
  $('log').replaceChildren();
  const answer = await link.post({ op: 'start' });
  if (answer.error) return answer.message;
  canvas.focus({ preventScroll: true });
  return '';
}
/** Starts the character that was set up. Answers why it can't, or ''. */
export async function join() {
  while (playing && (line.length || sending)) { flush(); await new Promise(done => setTimeout(done, 20)); } // the last edits first
  const answer = await link.post({ op: 'join' });
  if (answer.error) return answer.message;
  canvas.focus({ preventScroll: true });
  return '';
}
export const openSetup = () => link.post({ op: 'setup' });
export const stop = () => link.post({ op: 'stop' });
