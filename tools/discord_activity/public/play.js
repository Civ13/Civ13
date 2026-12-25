// Playing the character shown: clicks, keys, the right-click menu, chat, questions and the game's
// windows. What the player does goes to the game in order; what the game says comes with the frames.
import { VIEW } from './scene.js';
import { choices, chooseByKey, number, tabs } from './choices.js';
import { fitting, spoken, topics } from './commands.js';
import { ACTIONS, ALSO, covering, meaning, PAGE, PHONE, PHONE_NAMES, saying, shown } from './keys.js';
import { Sounds } from './sound.js';

const $ = id => document.getElementById(id), canvas = $('view');
const precise = matchMedia('(pointer: fine)'); // a mouse, not a finger
const HOLD_MS = 450, WALK_MS = 500, LINES = 400, SLOP = 10;
const el = (tag, props = {}, ...inside) => { const e = Object.assign(document.createElement(tag), props); e.append(...inside); return e; };

const sounds = new Sounds();
let loops = {}, land = ''; // what goes on and on where the character is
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

/** Closes the thing on top. Returns false when nothing was open. */
function back() {
  if (!$('menu').hidden) closeMenu();
  else if (document.body.classList.contains('top-open')) openTop(false);
  else if (panels.size) { const [name] = [...panels].sort(([, a], [, b]) => b.box.style.zIndex - a.box.style.zIndex)[0]; shut(name); send({ do: 'close', window: name }); }
  else return false;
  canvas.focus({ preventScroll: true });
  return true;
}
/** The menu with the other characters, the planners and the way out. */
function openTop(on) { document.body.classList.toggle('top-open', on); }
$('open-top').onclick = () => openTop(!document.body.classList.contains('top-open'));

const typing = target => /^(INPUT|TEXTAREA|SELECT)$/.test(target.tagName);
function talk(how) {
  if (how !== 'chat') $('how').value = how;
  ways();
  $('words').focus();
}
addEventListener('keydown', event => {
  if (!playing || $('live').hidden) return;
  if (chooseByKey(event)) { event.preventDefault(); return; }
  if (document.querySelector('dialog[open]')) return;
  const what = meaning(event);
  if (what?.page === 'back') {
    event.preventDefault();
    if (typing(event.target)) canvas.focus({ preventScroll: true }); else if (!back()) openTop(true);
    return;
  }
  if (!what || typing(event.target)) return;
  if (event.target.tagName === 'BUTTON' && ['Enter', 'Tab'].includes(event.key)) return;
  event.preventDefault();
  if (event.repeat) return;
  if (what.walk) { held.set(event.code, what.walk); walk(); }
  else if (what.press) send({ do: 'press', key: what.press });
  else if (what.page === 'commands') openCommands();
  else if (what.page === 'keys') openKeys();
  else talk(what.page);
});
addEventListener('keyup', event => { if (held.delete(event.code)) walk(); });
addEventListener('blur', stand);
document.addEventListener('visibilitychange', stand);

$('pad').querySelector('[data-press]').onclick = () => send({ do: 'press', key: 'use' });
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

/** A HUD button's name with the key that does the same. */
function hinted(name) {
  const action = ACTIONS.find(a => a.id === name);
  return action ? `${action.does} (${shown(action.key)})` : name;
}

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
  if (event.pointerType === 'mouse' && playing) { const { hit } = aim(event); canvas.title = hit?.hud ? hinted(hit.name) : ''; }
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
/** Opens the menu of what was pointed at: its commands, and a tab for each other thing on the tile. */
async function openMenu(aimed) {
  const { hit, at } = aimed;
  if (!hit) return;
  closeMenu();
  const mine = menus, answer = await link.post({ op: 'menu', ...(hit.id ? { id: hit.id } : {}), ...(hit.hud ? {} : { x: hit.x, y: hit.y }) });
  if (mine !== menus) return;
  if (answer.error) return tell(answer.message);
  // The HUD's own buttons have no menu: for them this is a right click.
  if (!answer.things.length) return click('click', aimed, {}, 'right');
  const things = [], alike = new Map();
  // What was pointed at comes first, and things that are alike share a tab.
  for (const thing of answer.things.sort((a, b) => (b.here ?? 0) - (a.here ?? 0))) {
    const key = JSON.stringify([thing.name, thing.commands]);
    if (alike.has(key)) alike.get(key).count++; else { things.push(thing); alike.set(key, thing); thing.count = 1; }
  }
  const body = document.createElement('div');
  const pick = i => {
    const thing = things[i], target = named(thing), rows = Object.entries(thing.commands).filter(([id]) => !thing.me || OWN.has(id));
    body.replaceChildren(choices([
      ...rows.map(([id, name]) => ({ text: name, pick() { closeMenu(); canvas.focus({ preventScroll: true }); send({ do: 'verb', verb: id, ...target }); } })),
      ...(thing.me ? [{ text: 'All commands', pick() { closeMenu(); openCommands(); } }] : []),
    ]));
    place(at);
    if (precise.matches) body.querySelector('button')?.focus();
  };
  $('menu').replaceChildren(tabs(things.map(({ name, count }) => count > 1 ? `${name} (${count})` : name), 0, pick), body);
  pick(0);
}
// Of the character's own hundred commands, the few that belong in the menu over them.
const OWN = new Set(['examinate', 'lay_down', 'body_status', 'open_emote_panel', 'introduce_yourself', 'bathe', 'memory']);
addEventListener('pointerdown', event => {
  if (!$('menu').hidden && !$('menu').contains(event.target)) closeMenu();
  if (!event.target.closest('header, #open-top, #acts')) openTop(false);
}, true);

function openSheet(title, ...body) {
  openTop(false);
  stand();
  $('choose-title').textContent = title;
  $('choose-body').replaceChildren(...body);
  $('choose').showModal();
}

const USED = 'civ13-commands'; // the ones used last, on this device
const used = () => { try { return JSON.parse(localStorage.getItem(USED)) ?? []; } catch { return []; } };
function ran(id) { try { localStorage.setItem(USED, JSON.stringify([id, ...used().filter(other => other !== id)].slice(0, 12))); } catch { /* storage is off: nothing is kept */ } }

/** All of the character's commands by topic, those used last first. */
async function openCommands() {
  if ($('choose').open) return;
  const answer = await link.post({ op: 'commands' });
  if (answer.error) return tell(answer.message);
  if ($('choose').open || !playing) return;
  const items = Array.isArray(answer.items) ? answer.items : [];
  const find = el('input', { type: 'search', placeholder: 'Find a command', ariaLabel: 'Find a command' }), list = el('div', { className: 'fill' });
  const dispatch = ({ id, itemId }) => send(itemId ? { do: 'verb', verb: id, id: itemId } : { do: 'verb', verb: id, own: 1 });
  const show = rows => list.replaceChildren(choices(rows.map(({ id, name, itemId }) => ({ text: name, pick() { $('choose').close(); if (!itemId) ran(id); dispatch({ id, itemId }); } }))));
  const groups = topics(answer.tabs, items), all = groups.flatMap(([, rows]) => rows), last = used().map(id => all.find(row => !row.itemId && row.id === id)).filter(Boolean);
  if (last.length) groups.unshift(['Used last', last]);
  let at = 0;
  const row = tabs(groups.map(([name]) => name), 0, i => { at = i; find.value = ''; show(groups[i][1]); });
  find.oninput = () => {
    const want = find.value.trim();
    row.classList.toggle('off', want !== '');
    show(want ? fitting(answer.tabs, want, items) : groups[at][1]);
  };
  show(groups[0][1]);
  openSheet('Commands', find, row, list);
  if (precise.matches) list.querySelector('button')?.focus(); else find.blur(); // or the keyboard covers half of a phone
}
$('choose-close').onclick = () => $('choose').close();
$('choose').onclose = () => canvas.focus({ preventScroll: true });

function openKeys() {
  const groups = new Map(['Moving', 'This page', 'Hands', 'Bags', 'Talking', 'Fighting'].map(name => [name, []]));
  for (const { group, does, key, shown: text } of [...ALSO, ...ACTIONS, ...PAGE]) {
    groups.get(group).push(el('div', {}, el('kbd', { textContent: text ?? shown(key) }), el('span', { textContent: does })));
  }
  openSheet('Keys', el('div', { className: 'keys' }, ...[...groups].map(([name, rows]) => el('section', {}, el('h3', { textContent: name }), ...rows))));
}

// The buttons beside the chat. A phone has more of them, a page at a time, with the last button to turn the page.
{
  const button = (name, key, props) => { const b = el('button', { className: 'plain', ...props }, el('span', { textContent: name })); if (key) b.append(el('kbd', { textContent: shown(key) })); return b; };
  const press = ({ id, name, key, does }) => { const b = button(name, key, { title: does, onclick: () => send({ do: 'press', key: id }) }); b.dataset.press = id; return b; };
  const all = ACTIONS.filter(a => a.name || PHONE_NAMES[a.id]).map(a => { const b = press({ ...a, name: a.name || PHONE_NAMES[a.id] }); b.classList.toggle('extra', !a.name); return b; });
  const stance = button(PHONE_NAMES['combat stance'], '', { className: 'plain extra', title: 'Combat stance', onclick() { const id = overlay.get('combat stance')?.id; if (id) send({ do: 'click', id, button: 'left', ix: 16, iy: 16, sx: 0, sy: 0 }); } });
  stance.dataset.press = 'combat stance';
  const turn = to => { $('acts').dataset.page = to; more.firstChild.textContent = ['More', 'Fighting', 'Back'][to]; };
  const more = button('', '', { id: 'more', onclick: () => turn((Number($('acts').dataset.page) + 1) % PHONE.length) });
  turn(0);
  const commands = button('Commands', 'tab', { id: 'all', onclick: openCommands });
  commands.dataset.press = 'commands';
  all.push(stance, commands, button('Keys', '?', { id: 'keys', onclick: openKeys }), button('Menu', 'escape', { id: 'menu-button', onclick: () => $('open-top').click() }));
  PHONE.forEach((ids, page) => ids.forEach((id, i) => { const b = all.find(one => one.dataset.press === id); b.classList.add(`page${page}`); b.style.setProperty('--at', i); }));
  $('acts').append(...all, more);
  $('acts').addEventListener('click', event => { if (event.detail && precise.matches && !document.querySelector('dialog[open]')) canvas.focus({ preventScroll: true }); });
}
// Not only with the news: sound may start, or be turned on, long after a loop was named.
setInterval(() => { if (playing) sounds.loops(land, loops); }, 500);
$('volume').value = sounds.volume;
$('volume').oninput = () => { sounds.volume = Number($('volume').value); };
$('wake').onclick = () => send({ do: 'press', key: 'wake' });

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
let known = null, knownItems = [], fits = [], chosen = -1; // the character's commands, those that fit, and the one Enter runs
/** Asks which commands the character has now. */
async function learn() {
  const answer = await link.post({ op: 'commands' });
  if (answer.error) return tell(answer.message);
  known = answer.tabs;
  knownItems = Array.isArray(answer.items) ? answer.items : [];
  suggest();
}
function run({ id, itemId }) {
  send(itemId ? { do: 'verb', verb: id, id: itemId } : { do: 'verb', verb: id, own: 1 });
  said();
  if (!precise.matches) $('words').blur(); // the list and the keyboard cover a phone
}
function suggest() {
  const typed = $('words').value, on = $('how').value === 'command' && document.activeElement === $('words') && !spoken(typed);
  fits = known && $('how').value === 'command' ? fitting(known, typed, knownItems) : [];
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
    if (ask.choices.length <= 3) buttons.push(...ask.choices.map((name, i) => el('button', { type: 'button', textContent: name, onclick: () => give(i + 1) })));
    else {
      const block = choices(ask.choices.map((name, i) => ({ text: name, pick: () => give(i + 1) })));
      if (ask.choices.length > 12) {
        field = el('input', { type: 'search', placeholder: 'Find', ariaLabel: 'Find a choice' });
        field.oninput = () => { for (const row of block.children) row.hidden = !row.querySelector('span').textContent.toLowerCase().includes(field.value.trim().toLowerCase()); number(block); };
        body.push(field);
      }
      body.push(el('div', { className: 'fill' }, block));
    }
  } else {
    field = ask.kind === 'message' ? el('textarea', { rows: 6 }) : el('input', { type: { num: 'number', color: 'color' }[ask.kind] ?? 'text', step: 'any' });
    field.value = ask.default ?? (ask.kind === 'color' ? '#ffffff' : '');
    field.setAttribute('aria-labelledby', 'ask-text');
    body.push(field);
    buttons.push(el('button', { textContent: 'OK' }));
  }
  if (ask.cancel && !ask.choices?.includes('Cancel')) buttons.push(el('button', { type: 'button', className: 'plain', textContent: 'Cancel', onclick: () => give(null) }));
  dialog.classList.toggle('wide', ask.choices?.length > 12);
  $('ask-title').textContent = ask.title;
  $('ask-title').hidden = !ask.title;
  $('ask-text').replaceChildren(clean(ask.text));
  $('ask-body').replaceChildren(...body, el('div', { className: 'row' }, ...buttons));
  $('ask-body').onsubmit = event => { event.preventDefault(); if (!ask.choices) give(ask.kind === 'num' ? Number(field.value) : field.value); };
  dialog.oncancel = event => { event.preventDefault(); if (ask.cancel) give(null); };
  stand();
  dialog.showModal();
  if (!ask.choices) field.focus();
  else if (precise.matches) dialog.querySelector('.choices button')?.focus();
  else field?.blur();
}

// --- The game's windows ----------------------------------------------------------------------------

const panels = new Map(); // window -> {box, frame, scroll}
const places = new Map(); // window -> where the player put it
let top = 1;
/** Before a window goes: a key held down in it can no longer tell that it was let go. */
function leave(panel) { if (panel?.frame && document.activeElement === panel.frame) stand(); }
function shut(name) { const panel = panels.get(name); leave(panel); panel?.box.remove(); panels.delete(name); }
/** A window's place, kept where its bar can be reached. */
const within = (left, top, w) => ({ left: `${Math.max(60 - w, Math.min(innerWidth - 60, left))}px`, top: `${Math.max(0, Math.min(innerHeight - 40, top))}px` });
function openWindow(name, { title, width, height, html }) {
  let panel = panels.get(name);
  if (!panel) {
    const bar = el('div', { className: 'bar' }, el('b'), el('button', { className: 'plain', textContent: 'Close', onclick() { shut(name); send({ do: 'close', window: name }); } }));
    const box = el('section', { className: 'window' }, bar), n = panels.size;
    panel = { box, scroll: 0, waiting: [] };
    panels.set(name, panel);
    const w = Math.min(width || 480, innerWidth - 16), h = Math.min((height || 480) + 40, innerHeight - 16);
    Object.assign(box.style, { width: `${w}px`, height: `${h}px`, left: `${Math.max(8, innerWidth - w - 8 - n * 24)}px`, top: `${8 + n * 24}px` }, places.has(name) && within(...places.get(name), w));
    box.onpointerdown = () => { box.style.zIndex = ++top; };
    let grip = null;
    bar.onpointerdown = event => { if (event.target.tagName !== 'BUTTON') { grip = [event.clientX - box.offsetLeft, event.clientY - box.offsetTop]; bar.setPointerCapture(event.pointerId); } };
    bar.onpointermove = event => { if (grip) Object.assign(box.style, within(event.clientX - grip[0], event.clientY - grip[1], w)); };
    bar.onpointerup = bar.onpointercancel = () => { if (grip) places.set(name, [parseFloat(box.style.left), parseFloat(box.style.top)]); grip = null; };
    $('windows').append(box);
  }
  panel.box.style.zIndex = ++top;
  const name_ = title || 'Window';
  panel.box.setAttribute('aria-label', name_);
  panel.box.querySelector('b').textContent = name_;
  leave(panel);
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
    // Its keys reach the game too, but only those that walk or close it.
    if (op === 'key') {
      const { key, code, up } = event.data, what = meaning({ key: String(key), code: String(code) });
      if (up ? held.delete(code) : what?.walk && playing && !held.has(code) && held.set(code, what.walk)) walk();
      if (!up && what?.page === 'back') back();
    }
    if (op === 'ready') {
      panel.ready = true;
      panel.frame.contentWindow.postMessage({ scroll: panel.scroll, calls: panel.waiting.map(json => ['receiveUpdateData', json]) }, '*');
    }
    return;
  }
});

// --- What the frames say -----------------------------------------------------------------------------

const LIT = new Set(['help', 'disarm', 'grab', 'harm', 'throw', 'run', 'sprint', 'crouch', 'prone', 'aim', 'face', 'unpull']); // buttons that stay on
const overlay = new Map(); // phone button -> the part of the game's overlay it stands for: {id, name, picture}
/** Lets the buttons say what the parts of the overlay they replace would have shown. */
function read(scene) {
  overlay.clear();
  for (const [look, , id, name] of scene.overlay) { const button = covering(name); if (button) overlay.set(button, { id, name, picture: scene.appearances[look - 1]?.icon_state }); }
  for (const button of $('acts').querySelectorAll('.extra')) {
    const part = overlay.get(button.dataset.press), says = (part && saying(part.name, part.picture)) ?? PHONE_NAMES[button.dataset.press];
    if (button.firstChild.textContent !== says) button.firstChild.textContent = says;
  }
}
function buttons() {
  $('wake').hidden = !playing || !asleep;
  document.body.classList.toggle('playing', playing);
  if (!playing) openTop(false);
}
/** Takes the play part of a frame. */
export function hear(frame) {
  if (frame.ended) tell(frame.ended);
  if (Boolean(frame.playing) !== playing) {
    playing = Boolean(frame.playing);
    if (!playing) quiet();
  }
  asleep = Boolean(frame.asleep);
  land = frame.land;
  buttons();
  if (frame.screen) read(link.scene);
  const news = frame.play;
  if (news) {
    $('wake').textContent = news.waking ? 'Waking up' : 'Wake up';
    $('wake').disabled = Boolean(news.waking);
    const on = new Set([...news.on ?? [], ...(news.throwing ? ['throw'] : [])]);
    if (on.has('sprint')) on.add('run');
    if (overlay.get('unpull')?.picture === 'pull1') on.add('unpull');
    for (const button of $('acts').querySelectorAll('[data-press]')) if (LIT.has(button.dataset.press)) button.ariaPressed = on.has(button.dataset.press);
    loops = Array.isArray(news.loops) ? {} : news.loops ?? {};
    for (const sound of news.sounds ?? []) sounds.play(land, sound);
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
  knownItems = [];
  loops = {};
  sounds.quiet();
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
export const hearing = () => sounds.state; // for the tests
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
