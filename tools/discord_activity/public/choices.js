// Things to choose from, laid out in columns so that they fit without scrolling. With a mouse the
// first nine carry a number key.
const el = (tag, props = {}, ...inside) => { const e = Object.assign(document.createElement(tag), props); e.append(...inside); return e; };

/** A block of buttons for rows of {text, pick}. */
export function choices(rows) {
  const block = el('div', { className: 'choices' }, ...rows.map(({ text, pick }) => el('button', { type: 'button', className: 'item', onclick: pick }, el('span', { textContent: text }))));
  number(block);
  return block;
}

/** Writes the number keys on the buttons that show. */
export function number(block) {
  block.querySelectorAll('kbd').forEach(k => k.remove());
  [...block.children].filter(b => !b.hidden).slice(0, 9).forEach((b, i) => b.prepend(el('kbd', { textContent: i + 1 })));
}

/** One row of tabs. pick(index) is called for the one chosen. */
export function tabs(names, at, pick) {
  const row = el('div', { className: 'tabs' }, ...names.map((name, i) => el('button', { type: 'button', textContent: name, ariaPressed: i === at, onclick() { [...row.children].forEach((b, n) => { b.ariaPressed = n === i; }); pick(i); } })));
  return row;
}

/** Number and arrow keys in the block on top. Returns whether the key was for it. */
export function chooseByKey(event) {
  const dialog = document.querySelector('dialog[open]');
  const block = dialog ? dialog.querySelector('.choices') : document.querySelector('#menu:not([hidden]) .choices');
  if (!block || event.ctrlKey || event.altKey || event.metaKey) return false;
  const typing = /^(INPUT|TEXTAREA)$/.test(event.target.tagName), shown = [...block.children].filter(b => !b.hidden);
  if (/^[1-9]$/.test(event.key) && !typing) { shown[event.key - 1]?.click(); return true; }
  if (typing && event.key === 'Enter') { shown[0]?.click(); return true; }
  // Letters look for a name.
  if (!typing && /^\p{L}$/u.test(event.key)) { block.closest('dialog')?.querySelector('input[type=search]')?.focus(); return false; }
  const at = shown.indexOf(document.activeElement), wide = shown.filter(b => b.offsetTop === shown[0].offsetTop).length;
  const step = { ArrowDown: at < 0 ? 1 : wide, ArrowUp: -wide, ...(!typing && { ArrowRight: 1, ArrowLeft: -1 }) }[event.key];
  if (!step || !shown.length) return false;
  shown[Math.max(0, Math.min(shown.length - 1, at + step))].focus();
  return true;
}
