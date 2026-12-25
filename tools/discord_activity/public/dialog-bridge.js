// Pure helpers and parent-side modal <dialog> queue for sandboxed game/planner iframes.
// page-shim.js posts { op: 'dialog', kind: 'alert'|'confirm'|'prompt', id, text, defaultValue? }
// and receives { op: 'dialog_reply', id, ok, value? }.

const ALLOWED_KINDS = new Set(['alert', 'confirm', 'prompt']);
const MAX_TEXT = 4000;
const MAX_DEFAULT = 1000;
const MAX_QUEUE = 12;

/** Normalizes an untrusted dialog postMessage payload, or returns null when invalid. */
export function parseDialogRequest(data) {
  if (!data || typeof data !== 'object' || data.op !== 'dialog') return null;
  const { kind, id } = data;
  if (!ALLOWED_KINDS.has(kind)) return null;
  if (!Number.isInteger(id) || id < 1 || id > 1_000_000_000) return null;
  const text = String(data.text ?? '').slice(0, MAX_TEXT);
  const out = { kind, id, text };
  if (kind === 'prompt') out.defaultValue = String(data.defaultValue ?? '').slice(0, MAX_DEFAULT);
  return out;
}

/** Pure state machine matching page-shim.js's async-grant-and-replay contract. */
export function createDialogState({ now = () => Date.now(), ttlMs = 10000 } = {}) {
  let nextId = 0;
  const pending = new Map(); // id -> { kind, key, text, defaultValue?, trigger }
  const pendingByKey = new Map(); // key -> id
  const grants = new Map(); // key -> { ok, value, expires }
  const keyOf = (kind, text) => `${kind}\0${text}`;

  function takeGrant(key) {
    const entry = grants.get(key);
    if (!entry) return null;
    grants.delete(key);
    if (now() > entry.expires) return null;
    return entry;
  }

  function clearGrant(kind, text) {
    grants.delete(keyOf(kind, text));
  }

  function alert(text) {
    const msg = String(text ?? '').slice(0, MAX_TEXT);
    return { op: 'dialog', kind: 'alert', id: ++nextId, text: msg };
  }

  /** Returns { result, request } where request is null when a one-shot grant was consumed or already pending. */
  function confirm(text, trigger = null) {
    const msg = String(text ?? '').slice(0, MAX_TEXT);
    const key = keyOf('confirm', msg);
    const granted = takeGrant(key);
    if (granted) return { result: Boolean(granted.ok), request: null };
    if (pendingByKey.has(key)) return { result: false, request: null };
    const id = ++nextId;
    pending.set(id, { kind: 'confirm', key, text: msg, trigger });
    pendingByKey.set(key, id);
    return { result: false, request: { op: 'dialog', kind: 'confirm', id, text: msg } };
  }

  /** Returns { result, request } where result is null until a one-shot OK grant is replayed. */
  function prompt(text, defaultValue = '', trigger = null) {
    const msg = String(text ?? '').slice(0, MAX_TEXT);
    const def = String(defaultValue ?? '').slice(0, MAX_DEFAULT);
    const key = keyOf('prompt', msg);
    const granted = takeGrant(key);
    if (granted) return { result: granted.ok ? String(granted.value ?? '') : null, request: null };
    if (pendingByKey.has(key)) return { result: null, request: null };
    const id = ++nextId;
    pending.set(id, { kind: 'prompt', key, text: msg, defaultValue: def, trigger });
    pendingByKey.set(key, id);
    return { result: null, request: { op: 'dialog', kind: 'prompt', id, text: msg, defaultValue: def } };
  }

  /** Applies a parent dialog_reply. Returns { replay, trigger, kind, text } when the action should be replayed. */
  function reply(data) {
    if (!data || typeof data !== 'object' || data.op !== 'dialog_reply') return null;
    const entry = pending.get(data.id);
    if (!entry) return null;
    pending.delete(data.id);
    pendingByKey.delete(entry.key);
    if (entry.kind === 'alert') return { replay: false, trigger: null, kind: entry.kind, text: entry.text };
    const ok = Boolean(data.ok);
    if (!ok) return { replay: false, trigger: null, kind: entry.kind, text: entry.text };
    const value = entry.kind === 'prompt' ? String(data.value ?? '').slice(0, MAX_DEFAULT) : '';
    grants.set(entry.key, { ok: true, value, expires: now() + ttlMs });
    return { replay: true, trigger: entry.trigger, kind: entry.kind, text: entry.text };
  }

  function reset() {
    pending.clear();
    pendingByKey.clear();
    grants.clear();
  }

  return { alert, confirm, prompt, reply, clearGrant, reset, get pendingCount() { return pending.size; } };
}

const hosts = new WeakMap();

/**
 * Wires a single parent <dialog id="frame-dialog"> element to serve queued requests
 * from any number of sandboxed iframes. Reuses the existing host when called more
 * than once for the same dialog element. Uses textContent only (strict CSP safe).
 */
export function createFrameDialogHost({ dialog, title, text, input, form, ok, cancel }) {
  if (hosts.has(dialog)) return hosts.get(dialog);
  const queue = [];
  let active = null;

  function finish(okResult, value = '') {
    if (!active) return;
    const current = active;
    active = null;
    if (dialog.open) dialog.close();
    if (current.target?.postMessage) {
      current.target.postMessage({ op: 'dialog_reply', id: current.req.id, ok: okResult, value }, '*');
    }
    showNext();
  }

  function showNext() {
    if (active || dialog.open || !queue.length) return;
    active = queue.shift();
    const { req, label } = active;
    title.textContent = label || (req.kind === 'alert' ? 'Notice' : req.kind === 'confirm' ? 'Confirm' : 'Input');
    text.textContent = req.text;
    const isPrompt = req.kind === 'prompt';
    const isAlert = req.kind === 'alert';
    input.hidden = !isPrompt;
    input.value = isPrompt ? req.defaultValue : '';
    cancel.hidden = isAlert;
    ok.textContent = isAlert ? 'OK' : req.kind === 'confirm' ? 'Yes' : 'OK';
    cancel.textContent = req.kind === 'confirm' ? 'No' : 'Cancel';
    dialog.showModal();
    if (isPrompt) {
      input.focus();
      input.select();
    } else {
      ok.focus();
    }
  }

  form.onsubmit = event => {
    event.preventDefault();
    if (!active) return;
    finish(true, active.req.kind === 'prompt' ? input.value : '');
  };
  cancel.onclick = () => finish(false, '');
  dialog.oncancel = event => {
    event.preventDefault();
    finish(false, '');
  };

  function enqueue(target, raw, label = '') {
    const req = parseDialogRequest(raw);
    if (!req || !target) return false;
    if (queue.length >= MAX_QUEUE) {
      target.postMessage?.({ op: 'dialog_reply', id: req.id, ok: false, value: '' }, '*');
      return false;
    }
    queue.push({ target, req, label });
    showNext();
    return true;
  }

  function cancelFor(target) {
    for (let i = queue.length - 1; i >= 0; i--) {
      if (queue[i].target === target) queue.splice(i, 1);
    }
    if (active && active.target === target) {
      active = null;
      if (dialog.open) dialog.close();
      showNext();
    }
  }

  function clear() {
    queue.length = 0;
    if (active) {
      active = null;
      if (dialog.open) dialog.close();
    }
  }

  const host = { enqueue, cancelFor, clear, resume: showNext };
  hosts.set(dialog, host);
  return host;
}
