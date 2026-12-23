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
  ['aim', 'holster', 'face', 'mode', 'tactic', 'secondary attack', 'combat stance'],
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
const known = new Map([...ACTIONS.map(a => [a.key, { press: a.id }]), ['y', { press: 'use' }], ...PAGE.map(p => [p.key, { page: p.id }])]);
const NAMES = { escape: 'Esc', delete: 'Del', enter: 'Enter', tab: 'Tab' };

/** A key as it is written on a button. */
export const shown = key => key.split('+').map(part => part === 'shift' ? '⇧' : part === 'ctrl' ? 'Ctrl ' : NAMES[part] ?? part.toUpperCase()).join('');

/** What a key press means: {walk: direction}, {press: action}, {page: part of the page} or null. */
export function meaning(event) {
  if (event.altKey || event.metaKey) return null;
  const key = event.key.toLowerCase(), pad = /^Numpad([1-9])$/.exec(event.code ?? '');
  if (event.ctrlKey) return known.get(`ctrl+${key}`) ?? null;
  if (pad && /^\d$/.test(key)) return pad[1] === '7' || pad[1] === '9' ? null : { press: `zone${pad[1]}` };
  if (WALK[key]) return { walk: WALK[key] };
  // Some keyboards need Shift for a mark or a digit that others don't.
  const digit = /^Digit([1-4])$/.exec(event.code ?? '')?.[1];
  if (key === 'tab' && event.shiftKey) return null; // the way off the view without a mouse
  if (known.get(key)?.page) return known.get(key);
  if (digit) return known.get(digit);
  const plain = event.code === 'Comma' ? ',' : key;
  return known.get(event.shiftKey ? `shift+${plain}` : plain) ?? null;
}
