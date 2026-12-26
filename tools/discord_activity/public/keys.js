// What the player's keys and buttons do. The keys are the ones the game itself starts with
// (code/modules/client/action_keybindings.dm and interface/skin.dmf); what each press does is in
// agent_discord_play.dm, press().

/** [id, name on its button or '', key, what it does, group] */
export const ACTIONS = [
  ['help', 'Help', '1', 'Help intent', 'Fighting'],
  ['disarm', 'Disarm', '2', 'Disarm intent', 'Fighting'],
  ['grab', 'Grab', '3', 'Grab intent', 'Fighting'],
  ['harm', 'Harm', '4', 'Harm intent', 'Fighting'],
  ['use', 'Use', 'z', 'Use what you hold', 'Hands'],
  ['swap', 'Swap', 'x', 'Swap hands', 'Hands'],
  ['drop', 'Drop', 'q', 'Drop what you hold', 'Hands'],
  ['throw', 'Throw', 'r', 'Throw at what you click next', 'Hands'],
  ['run', 'Run', 'm', 'Run or walk', 'Moving'],
  ['bag', 'Bag', 'p', 'Open what is on your back', 'Bags'],
  ['equip', 'Wear', 'e', 'Put on or stow what you hold', 'Hands'],
  ['crouch', 'Crouch', 'shift+,', 'Crouch or stand', 'Moving'],
  ['prone', 'Lie', ',', 'Lie down or stand', 'Moving'],
  ['belt', 'Belt', 'k', 'Open what is on your belt', 'Bags'],
  ['pockets', 'Pockets', 'shift+i', 'Open your pockets and webbing', 'Bags'],
  ['craft', 'Craft', 'shift+c', 'Craft with what is in reach', 'Hands'],
  ['resist', 'Resist', 'ctrl+b', 'Break free, or put out a fire on you', 'Fighting'],
  ['unpull', 'Let go', 'delete', 'Stop pulling', 'Moving'],
  ['aim', 'Aim', 'j', 'Aim a gun at people, or stop', 'Fighting'],
  ['sights', 'Sights', 'space', 'Use sights, drone or tank gun', 'Fighting'],
  ['holster', 'Holster', 'h', 'Holster or draw', 'Fighting'],
  ['buckle', '', 'b', 'Sit down on the seat here, or get up', 'Moving'],
  ['sprint', '', 'shift+m', 'Sprint', 'Moving'],
  ['face', '', 'f', 'Keep facing one way', 'Moving'],
  ['other', '', 'c', 'Second use of what you hold', 'Hands'],
  ['attack', '', 'l', 'Attack who is in front of you', 'Fighting'],
  ['mode', '', 'v', 'Dodge or parry', 'Fighting'],
  ['tactic', '', 'n', 'Change tactic', 'Fighting'],
  ['secondary attack', '', 'u', 'Kick, jump or bite with middle click', 'Fighting'],
].map(([id, name, key, does, group]) => ({ id, name, key, does, group }));

/** The buttons of a phone, one row for each time More is pressed. Use is in the middle of the walking buttons. */
export const PHONE = [
  ['help', 'disarm', 'grab', 'harm', 'swap', 'drop', 'throw', 'resist', 'run', 'bag', 'equip'],
  ['crouch', 'prone', 'sprint', 'buckle', 'belt', 'pockets', 'craft', 'unpull', 'other', 'commands'],
  ['aim', 'sights', 'holster', 'face', 'mode', 'tactic', 'secondary attack', 'combat stance'],
];
/** Names for the ones that have no button beside a keyboard. */
export const PHONE_NAMES = { sprint: 'Sprint', buckle: 'Sit', other: 'Second use', face: 'Face', mode: 'Dodge', tactic: 'Charge', 'secondary attack': 'Kick', 'combat stance': 'Stance' };
/** What a button says while the game shows this picture on its own. */
const STATES = { dodge: 'Dodge', parry: 'Parry', charge: 'Charge', aim: 'Focus', rush: 'Rush', defend: 'Defend', kick: 'Kick', jump: 'Jump', bite: 'Bite' };

const COVERED = {
  help: 'help', disarm: 'disarm', grab: 'grab', harm: 'harm', intent: 'help', throw: 'throw', drop: 'drop', equip: 'equip', craft: 'craft', resist: 'resist', pull: 'unpull', 'swap hand': 'swap',
  m_intent: 'run', stance: 'crouch', 'toggle gun mode': 'aim', fixeye: 'face', mode: 'mode', tactic: 'tactic', 'secondary attack': 'secondary attack', 'combat stance': 'combat stance',
};
/** The phone button that does the same as this part of the game's overlay, or undefined. */
export const covering = name => Object.hasOwn(COVERED, name.split(': ')[0]) ? COVERED[name.split(': ')[0]] : undefined;
/** Whether a phone leaves this part out: it has the button itself, or pressing it would do nothing. */
export const spare = name => covering(name) !== undefined || name === 'tap step' || / \(no way (up|down) here\)$/.test(name);
/** What the phone button says for the overlay's `name` and picture, where that tells more than its own name. */
export const saying = (name, picture) => name.startsWith('combat stance: ') ? `Stance: ${name.slice(15)}` : ['mode', 'tactic', 'secondary attack'].includes(name) ? STATES[picture] : undefined;

/** Keys of the page itself: they open something here and send nothing. */
export const PAGE = [
  ['say', 't', 'Say', 'Talking'], ['emote', 'f3', 'Emote', 'Talking'], ['command', '/', 'Type a command', 'Talking'], ['chat', 'enter', 'Write in the chat', 'Talking'],
  ['commands', 'tab', 'All commands', 'This page'], ['keys', '?', 'These keys', 'This page'], ['back', 'escape', 'Close what is open, or the menu', 'This page'],
].map(([id, key, does, group]) => ({ id, key, does, group }));

/** Shown with the others, but worked out elsewhere. */
export const ALSO = [
  ['W A S D', 'Walk', 'Moving'], ['1 to 9', 'Choose from a menu', 'This page'], ['Right click', 'What you can do with it', 'Hands'], ['Number pad', 'Aim at a part of the body', 'Fighting'],
].map(([shown, does, group]) => ({ shown, does, group }));

const WALK = { w: 1, arrowup: 1, s: 2, arrowdown: 2, d: 4, arrowright: 4, a: 8, arrowleft: 8 };
const BASE_ENTRIES = [...ACTIONS.map(a => [a.key, { press: a.id }]), ['y', { press: 'use' }], ...PAGE.map(p => [p.key, { page: p.id }])];
const known = new Map(BASE_ENTRIES);
const NAMES = { escape: 'Esc', delete: 'Del', enter: 'Enter', tab: 'Tab', space: 'Space' };
const BINDING_TO_ACTION = {
  prone: 'prone',
  crouch: 'crouch',
  aim: 'aim',
  sights: 'sights',
  run: 'run',
  sprint: 'sprint',
  defense: 'mode',
  secondary: 'secondary attack',
  tactics: 'tactic',
  face: 'face',
  buckle: 'buckle',
  equip: 'equip',
  holster: 'holster',
  attack: 'attack',
  storage_back: 'bag',
  storage_belt: 'belt',
  storage_clothing: 'pockets',
  resist: 'resist',
  craft: 'craft',
};

/** Normalizes a BYOND hotkeymode keybinding string (e.g. 'CTRL+SHIFT+C', 'Space', 'NONE'), or null if invalid. */
export function normalizeBindingKey(raw) {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim().toLowerCase();
  if (!trimmed || trimmed === 'none') return 'none';
  const parts = trimmed.split('+').map(p => p.trim()).filter(Boolean);
  if (!parts.length) return null;
  let ctrl = false, shift = false;
  const keyParts = [];
  for (const part of parts) {
    if (part === 'ctrl' || part === 'control') ctrl = true;
    else if (part === 'shift') shift = true;
    else if (part === 'spacebar' || part === ' ') keyParts.push('space');
    else if (part === 'comma') keyParts.push(',');
    else keyParts.push(part);
  }
  if (keyParts.length !== 1) return null;
  const base = keyParts[0];
  if (!/^([a-z0-9,.]|space|delete|f([1-9]|1[0-2]))$/.test(base)) return null;
  return `${ctrl ? 'ctrl+' : ''}${shift ? 'shift+' : ''}${base}`;
}

/** Applies saved hotkeymode overrides on top of defaults without colliding with page or walk keys. */
export function resolveBindings(overrides = null) {
  const map = new Map(BASE_ENTRIES);
  const keysByAction = new Map(ACTIONS.map(a => [a.id, a.key]));
  if (overrides && typeof overrides === 'object' && !Array.isArray(overrides)) {
    const pageKeys = new Set(PAGE.map(p => p.key));
    for (const [bindingId, rawKey] of Object.entries(overrides)) {
      const actionId = Object.hasOwn(BINDING_TO_ACTION, bindingId) ? BINDING_TO_ACTION[bindingId] : null;
      if (!actionId || !keysByAction.has(actionId)) continue;
      const norm = normalizeBindingKey(rawKey);
      if (!norm) continue;
      if (norm !== 'none' && (WALK[norm] || pageKeys.has(norm))) continue;
      const prev = keysByAction.get(actionId);
      if (prev && map.get(prev)?.press === actionId) map.delete(prev);
      if (norm === 'none') {
        keysByAction.set(actionId, null);
      } else {
        keysByAction.set(actionId, norm);
        map.set(norm, { press: actionId });
      }
    }
  }
  return { map, keysByAction };
}

/** A key as it is written on a button. */
export const shown = key => key ? key.split('+').map(part => part === 'shift' ? '⇧' : part === 'ctrl' ? 'Ctrl ' : NAMES[part] ?? part.toUpperCase()).join('') : '';

/** What a key press means: {walk: direction}, {press: action}, {page: part of the page} or null. */
export function meaning(event, keymap = known) {
  if (event.altKey || event.metaKey) return null;
  const rawKey = String(event.key ?? '').toLowerCase();
  const key = rawKey === ' ' || event.code === 'Space' ? 'space' : rawKey;
  const pad = /^Numpad([1-9])$/.exec(event.code ?? '');
  if (event.ctrlKey) {
    if (event.shiftKey) return keymap.get(`ctrl+shift+${event.code === 'Comma' ? ',' : key}`) ?? null;
    return keymap.get(`ctrl+${event.code === 'Comma' ? ',' : key}`) ?? null;
  }
  if (pad && /^\d$/.test(rawKey)) return pad[1] === '7' || pad[1] === '9' ? null : { press: `zone${pad[1]}` };
  if (WALK[key]) return { walk: WALK[key] };
  // Some keyboards need Shift for a mark or a digit that others don't.
  const digit = /^Digit([1-4])$/.exec(event.code ?? '')?.[1];
  if (key === 'tab' && event.shiftKey) return null; // the way off the view without a mouse
  if (keymap.get(key)?.page) return keymap.get(key);
  if (digit) return keymap.get(digit);
  const plain = event.code === 'Comma' ? ',' : key;
  return keymap.get(event.shiftKey ? `shift+${plain}` : plain) ?? null;
}

/** Touch/mobile modifier toggle state: 'off' | 'once' | 'lock' for shift, ctrl, alt and right. */
export function createModifierState() {
  return { shift: 'off', ctrl: 'off', alt: 'off', right: 'off' };
}

/** Cycles one modifier button between off -> once -> lock -> off. */
export function cycleModifier(state, mod) {
  if (!['shift', 'ctrl', 'alt', 'right'].includes(mod)) return state;
  const order = { off: 'once', once: 'lock', lock: 'off' };
  return { ...state, [mod]: order[state[mod]] ?? 'once' };
}

/** Combines toggled modifiers with physical event keys, clearing any 'once' toggles. */
export function consumeModifiers(state, event = {}) {
  const next = { ...state };
  const shiftKey = Boolean(event.shiftKey) || state.shift !== 'off';
  const ctrlKey = Boolean(event.ctrlKey) || state.ctrl !== 'off';
  const altKey = Boolean(event.altKey) || state.alt !== 'off';
  const rightClick = event.button === 2 || state.right !== 'off';
  for (const mod of ['shift', 'ctrl', 'alt', 'right']) {
    if (next[mod] === 'once') next[mod] = 'off';
  }
  return { shiftKey, ctrlKey, altKey, rightClick, next };
}
