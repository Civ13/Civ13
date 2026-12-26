// Playing the character shown: clicks, keys, the right-click menu, chat, questions and the game's
// windows. What the player does goes to the game in order; what the game says comes with the frames.
import { VIEW } from './scene.js';
import { choices, chooseByKey, number, tabs } from './choices.js';
import { fitting, spoken, topics } from './commands.js';
import { ACTIONS, ALSO, consumeModifiers, covering, createModifierState, cycleModifier, meaning, PAGE, PHONE, PHONE_NAMES, resolveBindings, saying, shown } from './keys.js';
import { createFrameDialogHost } from './dialog-bridge.js';
import { createDrawerState, filterMenuGroups, formatStatusSnapshot, handleMenuNavKey, hoverLabelForHit, openTileInspector, recordRecentCommand, selectDrawerTab, shouldShowMenuFilter, toggleDrawer } from './inspector.js';
import { Sounds } from './sound.js';
import { clampView, DEFAULT_VIEW, formatZoom, pinchMetrics, pinchView, settleView, wheelView } from './zoom.js';

const $ = id => document.getElementById(id), canvas = $('view');
const precise = matchMedia('(pointer: fine)'); // a mouse, not a finger
const narrowView = matchMedia('(max-width: 900px), (pointer: coarse)');
const HOLD_MS = 450, WALK_MS = 500, LINES = 400, SLOP = 10;
const el = (tag, props = {}, ...inside) => { const e = Object.assign(document.createElement(tag), props); e.append(...inside); return e; };

const sounds = new Sounds();
let loops = {}, land = '', soundScope = ''; // what goes on and on where the character is
let link = null; // {scene, post(body), note(text)}, from app.js
let playing = false, asleep = false, sending = false;
let line = []; // what the player did that isn't sent yet
let recentCommands = []; // in-memory last 6 executed commands for the self context menu
let lastStatus = null; // latest play.status snapshot from frames
let drawer = createDrawerState({ narrow: narrowView.matches });
let verbsCache = null, verbsTab = 0, verbsQuery = '', verbsLoading = false;
let tileResult = null, tileLoading = false, tileLabel = '';
let bindings = resolveBindings();
let lastKeybindingsJson = '';
let modState = createModifierState();
const frameDialogs = $('frame-dialog') ? createFrameDialogHost({
  dialog: $('frame-dialog'),
  title: $('frame-dialog-title'),
  text: $('frame-dialog-text'),
  input: $('frame-dialog-input'),
  form: $('frame-dialog-form'),
  ok: $('frame-dialog-ok'),
  cancel: $('frame-dialog-cancel'),
}) : null;

const TOUCH_OVERLAY_KEY = 'civ13-touch-overlay';

function onActivate(target, fn) {
  if (!target) return;
  let activePtr = null;
  let ignoreNextClickUntil = 0;
  target.addEventListener('pointerdown', event => {
    if (event.button > 0) return;
    activePtr = event.pointerId;
  });
  target.addEventListener('pointerup', event => {
    if (event.pointerId !== activePtr) return;
    activePtr = null;
    const rect = target.getBoundingClientRect();
    const unlaid = rect.width === 0 && rect.height === 0;
    const inside = unlaid || (event.clientX === 0 && event.clientY === 0)
      || (event.clientX >= rect.left && event.clientX <= rect.right && event.clientY >= rect.top && event.clientY <= rect.bottom);
    if (!inside) return;
    ignoreNextClickUntil = performance.now() + 400;
    fn(event);
  });
  target.addEventListener('pointercancel', event => {
    if (event.pointerId === activePtr) activePtr = null;
  });
  target.addEventListener('click', event => {
    if (event.detail > 0 && performance.now() < ignoreNextClickUntil) return;
    fn(event);
  });
}

function loadTouchOverlayPref() {
  try {
    const saved = localStorage.getItem(TOUCH_OVERLAY_KEY);
    if (saved === '1') return true;
    if (saved === '0') return false;
  } catch { /* storage disabled */ }
  return matchMedia('(pointer: coarse)').matches || matchMedia('(max-width: 900px)').matches;
}
let touchOverlayVisible = loadTouchOverlayPref();
let releaseTouchDpadCapture = null;
function renderTouchOverlay() {
  const overlayEl = $('touch-overlay'), toggle = $('touch-toggle'), wrap = $('chat-wrap');
  if (overlayEl) overlayEl.hidden = !touchOverlayVisible;
  if (wrap) wrap.classList.toggle('has-touch-overlay', touchOverlayVisible);
  if (toggle) {
    toggle.setAttribute('aria-pressed', String(touchOverlayVisible));
    toggle.title = touchOverlayVisible ? 'Hide touch controls' : 'Show touch controls';
  }
  if (!touchOverlayVisible) {
    releaseTouchDpadCapture?.();
    let released = false;
    for (const key of [...held.keys()]) {
      if (key.startsWith('dpad:')) {
        held.delete(key);
        released = true;
      }
    }
    if (released) walk();
  }
}
onActivate($('touch-toggle'), () => {
  touchOverlayVisible = !touchOverlayVisible;
  try { localStorage.setItem(TOUCH_OVERLAY_KEY, touchOverlayVisible ? '1' : '0'); } catch { /* storage disabled */ }
  renderTouchOverlay();
});

function renderModifiers() {
  for (const btn of document.querySelectorAll('#mods [data-mod], #touch-mods [data-mod]')) {
    const state = modState[btn.dataset.mod] ?? 'off';
    btn.dataset.state = state;
    btn.setAttribute('aria-pressed', String(state !== 'off'));
  }
}
for (const btn of document.querySelectorAll('#mods [data-mod], #touch-mods [data-mod]')) {
  onActivate(btn, () => {
    modState = cycleModifier(modState, btn.dataset.mod);
    renderModifiers();
    if (precise.matches) canvas.focus({ preventScroll: true });
  });
}
renderModifiers();
function applyKeybindings(overrides) {
  const normalized = overrides && typeof overrides === 'object' && !Array.isArray(overrides) ? overrides : {};
  const json = JSON.stringify(normalized);
  if (json === lastKeybindingsJson) return;
  lastKeybindingsJson = json;
  bindings = resolveBindings(normalized);
  for (const btn of $('acts').querySelectorAll('[data-press]')) {
    const id = btn.dataset.press;
    if (!bindings.keysByAction.has(id)) continue;
    const key = bindings.keysByAction.get(id);
    const kbd = btn.querySelector('kbd');
    if (kbd) {
      kbd.textContent = shown(key);
      kbd.hidden = !key;
    }
  }
}

const remember = entry => { recentCommands = recordRecentCommand(recentCommands, entry); };
const setHover = text => {
  const bar = $('hover-bar');
  canvas.title = text;
  if (!bar) return;
  bar.textContent = text;
  bar.hidden = !text;
};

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
  // Keep queued movement starts ahead of stop (dir: 0) so quick taps don't drop a step while a flush is in flight.
  if (inputs[0].do === 'walk') {
    if (inputs[0].dir !== 0) line = line.filter(i => i.do !== 'walk');
    else line = line.filter(i => !(i.do === 'walk' && i.dir === 0));
  }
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
  if (!$('menu').hidden && $('menu').contains(event.target)) return;
  if (chooseByKey(event)) { event.preventDefault(); return; }
  if (document.querySelector('dialog[open]')) return;
  const what = meaning(event, bindings.map);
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

function bindDpad(container) {
  if (!container) return () => {};
  const activePtrs = new Set();
  const let_go = event => {
    activePtrs.delete(event.pointerId);
    if (held.delete(`dpad:${event.pointerId}`)) walk();
  };
  container.addEventListener('pointerdown', event => {
    const btn = event.target.closest('[data-dir]');
    const d = Number(btn?.dataset.dir);
    if (!d) return;
    event.preventDefault();
    activePtrs.add(event.pointerId);
    try { container.setPointerCapture?.(event.pointerId); } catch { /* synthetic events without active pointer */ }
    held.set(`dpad:${event.pointerId}`, d);
    walk();
  });
  // A thumb may slide from one arrow or diagonal target to the next.
  container.addEventListener('pointermove', event => {
    const key = `dpad:${event.pointerId}`;
    if (!held.has(key)) return;
    const d = Number(document.elementFromPoint(event.clientX, event.clientY)?.closest('#touch-dpad [data-dir], #pad [data-dir]')?.dataset.dir);
    if (d && d !== held.get(key)) { held.set(key, d); walk(); }
  });
  container.addEventListener('pointerup', let_go);
  container.addEventListener('pointercancel', let_go);
  container.addEventListener('contextmenu', event => event.preventDefault());
  return () => {
    for (const pid of activePtrs) {
      try { if (container.hasPointerCapture?.(pid)) container.releasePointerCapture(pid); } catch { /* ignore */ }
    }
    activePtrs.clear();
  };
}
if ($('pad')?.querySelector('[data-press]')) {
  $('pad').querySelector('[data-press]').onclick = () => send({ do: 'press', key: 'use' });
}
bindDpad($('pad'));
releaseTouchDpadCapture = bindDpad($('touch-dpad'));
renderTouchOverlay();

// --- Pointing ------------------------------------------------------------------------

/** Where an event is on the view, in its pixels from the bottom left, and what lies there. */
function aim(event) {
  const box = canvas.getBoundingClientRect(), now = performance.now();
  const sx = Math.floor((event.clientX - box.left) / box.width * VIEW), sy = Math.floor((box.bottom - event.clientY) / box.height * VIEW);
  const hit = sx < 0 || sy < 0 || sx >= VIEW || sy >= VIEW ? null : link.scene.under(sx, sy, now);
  return { sx, sy, hit, at: [event.clientX, event.clientY] };
}
const named = ({ id, x, y }) => id ? { id } : { x, y };
const click = (what, { hit, sx, sy }, mods, button) => {
  if (hit) send({ do: what, ...named(hit), button, ix: hit.ix, iy: hit.iy, sx, sy, ...(mods.shiftKey && { shift: 1 }), ...(mods.ctrlKey && { ctrl: 1 }), ...(mods.altKey && { alt: 1 }) });
};

/** A HUD button's name with the key that does the same. */
function hinted(name) {
  const action = ACTIONS.find(a => a.id === name);
  const key = action ? bindings.keysByAction.get(action.id) : null;
  return action ? (key ? `${action.does} (${shown(key)})` : action.does) : name;
}

let viewZoom = { ...DEFAULT_VIEW };
const touches = new Map();
let pinch = null, pinched = false;
function stageBounds() {
  const stage = $('stage');
  const stageBox = stage.getBoundingClientRect();
  return {
    centerX: stageBox.left + stageBox.width / 2,
    centerY: stageBox.top + stageBox.height / 2,
    stageW: stageBox.width,
    stageH: stageBox.height,
    canvasW: canvas.offsetWidth || canvas.clientWidth,
    canvasH: canvas.offsetHeight || canvas.clientHeight,
  };
}
function applyZoom(next) {
  viewZoom = next;
  const pill = $('view-zoom');
  if (viewZoom.scale <= 1) {
    canvas.style.transform = '';
    if (pill) pill.hidden = true;
    return;
  }
  canvas.style.transform = `translate(${viewZoom.tx.toFixed(1)}px, ${viewZoom.ty.toFixed(1)}px) scale(${viewZoom.scale.toFixed(4)})`;
  if (pill) {
    pill.textContent = formatZoom(viewZoom.scale);
    pill.hidden = false;
  }
}
function resetZoom() {
  touches.clear();
  pinch = null;
  pinched = false;
  applyZoom({ ...DEFAULT_VIEW });
}
function endTouch(event) {
  if (event.pointerType !== 'touch') return false;
  touches.delete(event.pointerId);
  if (touches.size < 2) {
    pinch = null;
    if (pinched) applyZoom(settleView(viewZoom, stageBounds()));
    const wasPinched = pinched;
    if (touches.size === 0) pinched = false;
    return wasPinched;
  }
  return pinched;
}
if ($('view-zoom')) {
  $('view-zoom').onclick = () => {
    applyZoom({ ...DEFAULT_VIEW });
    canvas.focus({ preventScroll: true });
  };
}
if (typeof ResizeObserver === 'function' && $('stage')) {
  new ResizeObserver(() => {
    if (viewZoom.scale > 1) applyZoom(clampView(viewZoom, stageBounds()));
  }).observe($('stage'));
}
canvas.addEventListener('touchstart', event => {
  if (event.touches.length >= 2) event.preventDefault();
}, { passive: false });
canvas.addEventListener('wheel', event => {
  if (!event.ctrlKey) return;
  event.preventDefault();
  applyZoom(wheelView(viewZoom, event, stageBounds()));
}, { passive: false });

let down = null, holding = 0;
canvas.onpointerdown = event => {
  if (event.pointerType === 'touch') {
    touches.set(event.pointerId, { x: event.clientX, y: event.clientY });
    canvas.setPointerCapture(event.pointerId);
    if (touches.size >= 2) {
      clearTimeout(holding);
      down = null;
      pinched = true;
      const [p1, p2] = [...touches.values()];
      pinch = { startState: { ...viewZoom }, startPinch: pinchMetrics(p1, p2) };
      return;
    }
    if (pinched) return;
  }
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
  if (event.pointerType === 'touch' && touches.has(event.pointerId)) {
    touches.set(event.pointerId, { x: event.clientX, y: event.clientY });
    if (pinch && touches.size >= 2) {
      const [p1, p2] = [...touches.values()];
      applyZoom(pinchView(pinch.startState, pinch.startPinch, pinchMetrics(p1, p2), stageBounds()));
      return;
    }
    if (pinched) return;
  }
  if (down && Math.hypot(event.clientX - down.at[0], event.clientY - down.at[1]) > SLOP) clearTimeout(holding);
  if (event.pointerType === 'mouse' && playing) {
    const { hit } = aim(event);
    setHover(hoverLabelForHit(hit, hinted));
  }
};
canvas.onpointerleave = () => setHover('');
canvas.onpointercancel = event => { clearTimeout(holding); down = null; endTouch(event); };
canvas.onpointerup = event => {
  clearTimeout(holding);
  const from = down;
  down = null;
  if (endTouch(event)) return;
  if (!from || event.pointerId !== from.id) return;
  const to = aim(event);
  if (event.button === 1) {
    const mods = consumeModifiers(modState, event);
    modState = mods.next;
    renderModifiers();
    return click('click', from, mods, 'middle');
  }
  const dragged = Math.hypot(event.clientX - from.at[0], event.clientY - from.at[1]) > SLOP;
  if (dragged && from.hit?.id && to.hit && (to.hit.id !== from.hit.id)) {
    const over = named(to.hit);
    const mods = consumeModifiers(modState, event);
    modState = mods.next;
    renderModifiers();
    return send({ do: 'drag', id: from.hit.id, ...(over.id ? { to: over.id } : { tx: over.x, ty: over.y }), ...(mods.shiftKey && { shift: 1 }), ...(mods.ctrlKey && { ctrl: 1 }), ...(mods.altKey && { alt: 1 }) });
  }
  if (!dragged && event.altKey && event.button === 0 && from.hit && !from.hit.hud) {
    return inspectTile(from);
  }
  if (!dragged || from.hit?.id === to.hit?.id) {
    const mods = consumeModifiers(modState, event);
    modState = mods.next;
    renderModifiers();
    click('click', from, mods, mods.rightClick ? 'right' : 'left');
  }
};
canvas.ondblclick = event => {
  if (!playing) return;
  const mods = consumeModifiers(modState, event);
  modState = mods.next;
  renderModifiers();
  click('double', aim(event), mods, mods.rightClick ? 'right' : 'left');
};
canvas.oncontextmenu = event => { event.preventDefault(); if (playing && down === null && event.pointerType !== 'touch') openMenu(aim(event)); };

// --- The right-click menu --------------------------------------------------------------

let menus = 0;
function closeMenu(returnFocus = false) {
  menus++;
  $('menu').hidden = true;
  if (returnFocus) canvas.focus({ preventScroll: true });
}
function place(at) {
  const menu = $('menu');
  menu.hidden = false;
  menu.style.left = `${Math.max(4, Math.min(at[0], innerWidth - menu.offsetWidth - 4))}px`;
  menu.style.top = `${Math.max(4, Math.min(at[1], innerHeight - menu.offsetHeight - 4))}px`;
}
function menuFocusables() {
  const menu = $('menu');
  return [...menu.querySelectorAll('summary, .item')].filter(node => {
    if (node.hidden || node.closest('[hidden]')) return false;
    if (node.tagName === 'SUMMARY') return true;
    const details = node.closest('details');
    return !details || details.open;
  });
}
function runMenuItem(entry, target = { own: 1 }) {
  closeMenu(true);
  if (entry.custom) return entry.custom();
  if (entry.itemId) {
    remember({ id: entry.id, name: entry.text, own: false, itemId: entry.itemId });
    send({ do: 'verb', verb: entry.id, id: entry.itemId });
    return;
  }
  if (target.own) {
    ran(entry.id);
    remember({ id: entry.id, name: entry.text, own: true });
  }
  send({ do: 'verb', verb: entry.id, ...target });
}
$('menu').addEventListener('keydown', event => {
  if ($('menu').hidden) return;
  const search = $('menu').querySelector('.menu-filter');
  const hasSearchFocus = Boolean(search && document.activeElement === search);
  const focusables = menuFocusables();
  const active = document.activeElement;
  const currentIndex = focusables.indexOf(active);
  const isSummary = active?.tagName === 'SUMMARY';
  const parentDetails = active?.closest('details');
  const action = handleMenuNavKey(event.key, {
    currentIndex,
    count: focusables.length,
    isSummary,
    isOpen: Boolean(parentDetails?.open),
    hasSearchFocus,
  });
  if (!action) {
    if (!hasSearchFocus && search && !event.ctrlKey && !event.altKey && !event.metaKey && /^\p{L}$/u.test(event.key)) {
      search.focus();
    }
    return;
  }
  event.preventDefault();
  event.stopPropagation();
  if (action.type === 'close') return closeMenu(true);
  if (action.type === 'move') {
    const next = focusables[action.index];
    next?.focus();
    next?.scrollIntoView({ block: 'nearest' });
    return;
  }
  if (action.type === 'expand' && parentDetails) {
    parentDetails.open = true;
    return;
  }
  if (action.type === 'collapse' && parentDetails) {
    parentDetails.open = false;
    parentDetails.querySelector('summary')?.focus();
    return;
  }
  if (action.type === 'activate') {
    if (hasSearchFocus) {
      const firstItem = focusables.find(node => node.classList.contains('item'));
      firstItem?.click();
      return;
    }
    if (isSummary && parentDetails) {
      parentDetails.open = !parentDetails.open;
      return;
    }
    active?.click();
  }
});
/** Opens the menu of what was pointed at: grouped collapsible sections, optional filter, and recent commands for self. */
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
  // What was pointed at comes first, and things that are alike share a group.
  for (const thing of answer.things.sort((a, b) => (b.here ?? 0) - (a.here ?? 0))) {
    const key = JSON.stringify([thing.name, thing.commands]);
    if (alike.has(key)) alike.get(key).count++; else { things.push(thing); alike.set(key, thing); thing.count = 1; }
  }
  const clickedSelf = Boolean(things[0]?.me);
  const groups = [];
  if (clickedSelf && recentCommands.length) {
    groups.push({
      label: 'Recent',
      recent: true,
      defaultOpen: true,
      items: recentCommands.map(cmd => ({
        id: cmd.id,
        text: cmd.name,
        itemId: cmd.itemId,
        target: cmd.itemId ? { id: cmd.itemId } : { own: 1 },
      })),
    });
  }
  things.forEach((thing, idx) => {
    const target = thing.me ? { own: 1 } : named(thing);
    const rows = Object.entries(thing.commands).filter(([id]) => !thing.me || OWN.has(id));
    const items = rows.map(([id, name]) => ({ id, text: name, target }));
    if (thing.me) items.push({ id: '__all__', text: 'All commands', custom: () => openCommands() });
    if (!items.length) return;
    groups.push({
      label: thing.count > 1 ? `${thing.name} (${thing.count})` : thing.name,
      defaultOpen: idx === 0,
      items,
    });
  });
  const totalButtons = groups.reduce((sum, group) => sum + group.items.length, 0);
  const showFilter = shouldShowMenuFilter(totalButtons);
  const container = el('div', { className: 'menu-groups' });
  const renderGroups = (query = '') => {
    const filtering = Boolean(query.trim());
    const visible = filterMenuGroups(groups, query);
    if (!visible.length) {
      container.replaceChildren(el('div', { className: 'menu-empty', textContent: 'No matching actions.' }));
      return;
    }
    container.replaceChildren(...visible.map(group => {
      const details = el('details', { className: group.recent ? 'menu-group recent' : 'menu-group', open: filtering || group.defaultOpen });
      const summary = el('summary', { textContent: group.label });
      const list = el('div', { className: 'choices' }, ...group.items.map(entry =>
        el('button', { type: 'button', className: 'item', onclick: () => runMenuItem(entry, entry.target) }, el('span', { textContent: entry.text }))
      ));
      details.append(summary, list);
      return details;
    }));
  };
  const nodes = [];
  if (showFilter) {
    const filter = el('input', { type: 'search', className: 'menu-filter', placeholder: 'Filter actions', ariaLabel: 'Filter menu actions' });
    filter.oninput = () => renderGroups(filter.value);
    nodes.push(filter);
  }
  nodes.push(container);
  renderGroups('');
  $('menu').replaceChildren(...nodes);
  place(at);
  if (precise.matches) {
    const firstItem = menuFocusables().find(node => node.classList.contains('item'));
    firstItem?.focus();
  }
}
// Of the character's own hundred commands, the few that belong in the menu over them.
const OWN = new Set(['examinate', 'lay_down', 'body_status', 'open_emote_panel', 'introduce_yourself', 'bathe', 'memory']);
addEventListener('pointerdown', event => {
  if (!$('menu').hidden && !$('menu').contains(event.target)) closeMenu();
  if (!event.target.closest('header, #open-top, #acts')) openTop(false);
}, true);

// --- Collapsible inspector drawer (Status / Tile / Verbs) -------------------------------

function renderDrawerChrome() {
  const sec = $('inspector'), toggle = $('inspector-toggle'), tabsRow = $('inspector-tabs'), panel = $('inspector-panel');
  if (!sec || !toggle || !tabsRow || !panel) return;
  sec.classList.toggle('collapsed', !drawer.open);
  toggle.setAttribute('aria-expanded', String(drawer.open));
  tabsRow.hidden = !drawer.open;
  panel.hidden = !drawer.open;
  for (const btn of tabsRow.querySelectorAll('[data-inspector-tab]')) {
    const active = btn.dataset.inspectorTab === drawer.tab;
    btn.setAttribute('aria-selected', String(active));
  }
  for (const tab of ['status', 'tile', 'verbs']) {
    const pane = $(`inspector-${tab}`);
    if (pane) pane.hidden = !drawer.open || drawer.tab !== tab;
  }
}

function renderStatusPanel() {
  const pane = $('inspector-status');
  if (!pane) return;
  const view = formatStatusSnapshot(lastStatus);
  if (!view) {
    pane.replaceChildren(el('p', { className: 'hint', textContent: 'Waiting for character status...' }));
    return;
  }
  const badgeClass = view.condition === 'Dead' || view.condition === 'Critical' ? 'stat-badge bad'
    : view.condition === 'Injured' || view.condition === 'Unconscious' ? 'stat-badge warn' : 'stat-badge';
  const head = el('div', { className: 'stat-head' },
    el('b', { textContent: view.name || 'Character' }),
    el('span', { className: badgeClass, textContent: view.condition }),
  );
  const bars = el('div', { className: 'stat-bars' }, ...view.bars.map(bar => {
    const fill = el('div', { className: `stat-fill${bar.tone === 'good' ? '' : ` ${bar.tone}`}` });
    fill.style.width = `${bar.pct}%`;
    return el('div', { className: 'stat-bar' },
      el('span', { textContent: bar.label }),
      el('div', { className: 'stat-track' }, fill),
      el('small', { textContent: bar.value }),
    );
  }));
  const rows = el('dl', { className: 'stat-rows' }, ...view.rows.flatMap(row => [
    el('dt', { textContent: row.label }),
    el('dd', { textContent: row.value }),
  ]));
  const nodes = [head];
  if (view.bars.length) nodes.push(bars);
  nodes.push(rows);
  if (view.flags.length) {
    nodes.push(el('div', { className: 'stat-flags' }, ...view.flags.map(flag => el('span', { className: 'stat-flag', textContent: flag }))));
  }
  pane.replaceChildren(...nodes);
}

function renderTilePanel() {
  const pane = $('inspector-tile');
  if (!pane) return;
  if (tileLoading) {
    pane.replaceChildren(el('p', { className: 'hint', textContent: 'Inspecting tile...' }));
    return;
  }
  if (!tileResult || !tileResult.length) {
    pane.replaceChildren(
      el('p', { className: 'hint', textContent: 'Alt-click a tile or press Inspect to list objects there.' }),
    );
    return;
  }
  const head = el('div', { className: 'tile-head' },
    el('span', { textContent: tileLabel || 'Tile contents' }),
    el('span', { textContent: `${tileResult.length} atom${tileResult.length === 1 ? '' : 's'}` }),
  );
  const atoms = tileResult.map(thing => {
    const target = thing.me ? { own: 1 } : named(thing);
    const cmds = Object.entries(thing.commands ?? {});
    const priority = ['examinate', 'pointed', 'pulled'];
    cmds.sort(([a], [b]) => {
      const ia = priority.indexOf(a), ib = priority.indexOf(b);
      if (ia !== -1 || ib !== -1) return (ia === -1 ? 99 : ia) - (ib === -1 ? 99 : ib);
      return a.localeCompare(b);
    });
    const actions = cmds.map(([id, label]) => el('button', {
      type: 'button',
      className: 'plain',
      textContent: label,
      onclick: () => {
        if (target.own) {
          ran(id);
          remember({ id, name: label, own: true });
        }
        send({ do: 'verb', verb: id, ...target });
      },
    }));
    return el('div', { className: 'tile-atom' },
      el('div', { className: 'tile-atom-name', textContent: thing.name || 'Unknown' }),
      actions.length ? el('div', { className: 'tile-actions' }, ...actions) : el('p', { className: 'hint', textContent: 'No actions' }),
    );
  });
  pane.replaceChildren(head, ...atoms);
}

async function inspectTile(aimed) {
  if (!playing) return;
  const hit = aimed?.hit ?? (link?.scene?.center ? { x: link.scene.center[0], y: link.scene.center[1] } : null);
  if (!hit || hit.hud) return;
  drawer = openTileInspector(drawer);
  tileLoading = true;
  tileLabel = Number.isFinite(hit.x) && Number.isFinite(hit.y) ? `Tile (${hit.x}, ${hit.y})` : (hit.name || 'Tile contents');
  renderDrawerChrome();
  renderTilePanel();
  const answer = await link.post({ op: 'menu', ...(hit.id ? { id: hit.id } : {}), ...(Number.isFinite(hit.x) && Number.isFinite(hit.y) ? { x: hit.x, y: hit.y } : {}) });
  tileLoading = false;
  if (answer.error) {
    tileResult = null;
    tell(answer.message);
  } else {
    tileResult = (answer.things ?? []).slice().sort((a, b) => (b.here ?? 0) - (a.here ?? 0));
  }
  renderTilePanel();
}

function renderVerbsPanel() {
  const pane = $('inspector-verbs');
  if (!pane) return;
  if (verbsLoading && !verbsCache) {
    pane.replaceChildren(el('p', { className: 'hint', textContent: 'Loading verbs...' }));
    return;
  }
  if (!verbsCache) {
    pane.replaceChildren(el('button', { type: 'button', className: 'plain', textContent: 'Load verbs', onclick: () => loadVerbs(true) }));
    return;
  }
  const items = Array.isArray(verbsCache.items) ? verbsCache.items : [];
  const groups = topics(verbsCache.tabs, items);
  if (verbsTab >= groups.length) verbsTab = 0;
  const search = el('input', { type: 'search', value: verbsQuery, placeholder: 'Filter verbs', ariaLabel: 'Filter verbs' });
  const refresh = el('button', { type: 'button', className: 'plain', textContent: 'Refresh', onclick: () => loadVerbs(true) });
  const list = el('div', { className: 'verbs-list' });
  const showRows = rows => {
    if (!rows.length) {
      list.replaceChildren(el('p', { className: 'hint', textContent: 'No matching verbs.' }));
      return;
    }
    list.replaceChildren(el('div', { className: 'choices' }, ...rows.map(({ id, name, itemId }) =>
      el('button', {
        type: 'button',
        className: 'item',
        onclick: () => {
          if (itemId) {
            remember({ id, name, own: false, itemId });
            send({ do: 'verb', verb: id, id: itemId });
          } else {
            ran(id);
            remember({ id, name, own: true });
            send({ do: 'verb', verb: id, own: 1 });
          }
        },
      }, el('span', { textContent: name }))
    )));
  };
  const tabsBar = groups.length ? tabs(groups.map(([name]) => name), verbsTab, i => {
    verbsTab = i;
    verbsQuery = '';
    search.value = '';
    tabsBar.classList.remove('off');
    showRows(groups[i][1]);
  }) : el('div');
  const applyFilter = () => {
    const want = verbsQuery.trim();
    tabsBar.classList.toggle('off', want !== '');
    showRows(want ? fitting(verbsCache.tabs, want, items) : (groups[verbsTab]?.[1] ?? []));
  };
  search.oninput = () => {
    verbsQuery = search.value;
    applyFilter();
  };
  applyFilter();
  pane.replaceChildren(el('div', { className: 'verbs-top' }, search, refresh), tabsBar, list);
}

async function loadVerbs(force = false) {
  if (!playing || (verbsLoading && !force)) return;
  if (verbsCache && !force) return renderVerbsPanel();
  verbsLoading = true;
  if (!verbsCache) renderVerbsPanel();
  const answer = await link.post({ op: 'commands' });
  verbsLoading = false;
  if (answer.error) {
    tell(answer.message);
  } else {
    verbsCache = { tabs: answer.tabs ?? {}, items: Array.isArray(answer.items) ? answer.items : [] };
    known = verbsCache.tabs;
    knownItems = verbsCache.items;
  }
  renderVerbsPanel();
}

if ($('inspector-toggle')) {
  $('inspector-toggle').onclick = () => {
    drawer = toggleDrawer(drawer);
    renderDrawerChrome();
    if (drawer.open && drawer.tab === 'verbs' && !verbsCache) loadVerbs();
  };
  for (const btn of $('inspector-tabs').querySelectorAll('[data-inspector-tab]')) {
    btn.onclick = () => {
      drawer = selectDrawerTab(drawer, btn.dataset.inspectorTab);
      renderDrawerChrome();
      if (drawer.tab === 'verbs' && !verbsCache) loadVerbs();
      if (drawer.tab === 'status') renderStatusPanel();
      if (drawer.tab === 'tile') renderTilePanel();
    };
  }
  $('tile-inspect-btn').onclick = () => inspectTile(null);
  renderDrawerChrome();
  renderStatusPanel();
  renderTilePanel();
}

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
  const dispatch = ({ id, name, itemId }) => {
    remember({ id, name, own: !itemId, itemId });
    send(itemId ? { do: 'verb', verb: id, id: itemId } : { do: 'verb', verb: id, own: 1 });
  };
  const show = rows => list.replaceChildren(choices(rows.map(({ id, name, itemId }) => ({ text: name, pick() { $('choose').close(); if (!itemId) ran(id); dispatch({ id, name, itemId }); } }))));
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
  for (const { group, does, key, shown: text, id } of [...ALSO, ...ACTIONS, ...PAGE]) {
    const effective = id && bindings.keysByAction.has(id) ? bindings.keysByAction.get(id) : key;
    const label = text ?? (effective ? shown(effective) : 'Unbound');
    groups.get(group).push(el('div', {}, el('kbd', { textContent: label }), el('span', { textContent: does })));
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
setInterval(() => { if (playing) sounds.loops(soundScope, loops); }, 500);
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
function run({ id, name, itemId }) {
  remember({ id, name, own: !itemId, itemId });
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
let top = 400;
/** Before a window goes: a key held down in it can no longer tell that it was let go. */
function leave(panel) { if (panel?.frame && document.activeElement === panel.frame) stand(); }
function shut(name) {
  const panel = panels.get(name);
  if (panel?.frame?.contentWindow) frameDialogs?.cancelFor(panel.frame.contentWindow);
  leave(panel);
  panel?.box.remove();
  panels.delete(name);
}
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
    if (op === 'tgui' && typeof event.data.type === 'string') {
      const qs = new URLSearchParams({ tgui: '1', type: event.data.type });
      if (event.data.payload !== undefined) qs.set('payload', typeof event.data.payload === 'string' ? event.data.payload : JSON.stringify(event.data.payload));
      send({ do: 'link', window: name, href: `byond://?${qs.toString()}` });
    }
    if (op === 'close') { shut(name); send({ do: 'close', window: name }); }
    if (op === 'scrolled') panel.scroll = Number(y) || 0;
    if (op === 'say') tell(String(text));
    if (op === 'dialog') frameDialogs?.enqueue(event.source, event.data, panel.box.querySelector('b')?.textContent || 'Window');
    // Its keys reach the game too, but only those that walk or close it.
    if (op === 'key') {
      const { key, code, up } = event.data, what = meaning({ key: String(key), code: String(code) }, bindings.map);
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
  soundScope = frame.game ? `${frame.game}/${frame.land}` : frame.land;
  buttons();
  if (frame.screen) read(link.scene);
  const news = frame.play;
  if (news) {
    $('wake').textContent = news.waking ? 'Waking up' : 'Wake up';
    $('wake').disabled = Boolean(news.waking);
    if (news.status) {
      lastStatus = news.status;
      renderStatusPanel();
    }
    if ('keybindings' in news) applyKeybindings(news.keybindings);
    const on = new Set([...news.on ?? [], ...(news.throwing ? ['throw'] : [])]);
    if (on.has('sprint')) on.add('run');
    if (overlay.get('unpull')?.picture === 'pull1') on.add('unpull');
    for (const button of $('acts').querySelectorAll('[data-press]')) if (LIT.has(button.dataset.press)) button.ariaPressed = on.has(button.dataset.press);
    loops = Array.isArray(news.loops) ? {} : news.loops ?? {};
    if (playing) sounds.loops(soundScope, loops);
    for (const sound of news.sounds ?? []) sounds.play(soundScope, sound);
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
  lastStatus = null;
  verbsCache = null;
  verbsQuery = '';
  tileResult = null;
  tileLabel = '';
  lastKeybindingsJson = '';
  applyKeybindings({});
  modState = createModifierState();
  renderModifiers();
  for (const panel of panels.values()) if (panel.frame?.contentWindow) frameDialogs?.cancelFor(panel.frame.contentWindow);
  setHover('');
  renderStatusPanel();
  renderTilePanel();
  renderVerbsPanel();
  resetZoom();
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
  sounds.wake();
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
