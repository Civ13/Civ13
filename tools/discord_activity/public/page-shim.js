// Runs first inside a page that was made for a window in the game. planners.mjs leads every link
// such a page sends to the game here; plan-page.js or game-page.js decides where it goes. It also
// calls the page's functions with the app's answers.
(function () {
  const tell = message => parent.postMessage(message, '*');
  const call = (fn, text) => {
    if (typeof window[fn] === 'function') window[fn](text === null ? undefined : text);
    else if (fn === 'receiveUpdateData' && typeof window.update === 'function') window.update(text);
  };
  window.civ13 = { tell, call, follow() {}, set go(link) { this.follow(String(link)); } };

  // Discord blocks pop-ups and sandboxed iframes suppress native alert/confirm/prompt.
  // Route them to a real modal <dialog> in the parent page. Because JS confirm()/prompt()
  // are synchronous, the first call posts the dialog request and returns false/null; once
  // the player confirms in the parent <dialog>, the reply grants a single immediate replay
  // of the triggering click, link or form submit.
  let nextDialogId = 0, lastTrigger = null, clearTriggerTimer = 0;
  const pendingDialogs = new Map(), pendingKeys = new Map(), dialogGrants = new Map();
  const GRANT_TTL_MS = 10000;
  const dialogKey = (kind, text) => `${kind}\0${text}`;
  const takeGrant = key => {
    const entry = dialogGrants.get(key);
    if (!entry) return null;
    dialogGrants.delete(key);
    return Date.now() <= entry.expires ? entry : null;
  };
  const scheduleClearTrigger = () => {
    clearTimeout(clearTriggerTimer);
    clearTriggerTimer = setTimeout(() => { lastTrigger = null; }, 0);
  };
  document.addEventListener('click', event => {
    const target = event.target && event.target.nodeType === 1 ? event.target : null;
    lastTrigger = target ? { kind: 'click', target, link: target.closest && target.closest('a[href]') } : null;
    scheduleClearTrigger();
  }, true);
  document.addEventListener('submit', event => {
    const form = event.target && event.target.tagName === 'FORM' ? event.target : null;
    lastTrigger = form ? { kind: 'submit', form, submitter: event.submitter || null } : null;
    scheduleClearTrigger();
  }, true);

  function replayTrigger(trigger) {
    if (!trigger) return;
    if (trigger.kind === 'submit' && trigger.form?.isConnected) {
      if (typeof trigger.form.requestSubmit === 'function') {
        const sub = trigger.submitter?.isConnected ? trigger.submitter : undefined;
        trigger.form.requestSubmit(sub);
      } else {
        trigger.form.submit();
      }
      return;
    }
    if (trigger.kind === 'click') {
      if (trigger.target?.isConnected) trigger.target.click();
      else if (trigger.link?.isConnected) trigger.link.click();
    }
  }

  window.alert = text => {
    tell({ op: 'dialog', kind: 'alert', id: ++nextDialogId, text: String(text ?? '') });
  };
  window.confirm = text => {
    const msg = String(text ?? ''), key = dialogKey('confirm', msg);
    const granted = takeGrant(key);
    if (granted) return Boolean(granted.ok);
    if (pendingKeys.has(key)) return false;
    const id = ++nextDialogId;
    pendingDialogs.set(id, { kind: 'confirm', key, text: msg, trigger: lastTrigger });
    pendingKeys.set(key, id);
    tell({ op: 'dialog', kind: 'confirm', id, text: msg });
    return false;
  };
  window.prompt = (text, defaultValue = '') => {
    const msg = String(text ?? ''), def = String(defaultValue ?? ''), key = dialogKey('prompt', msg);
    const granted = takeGrant(key);
    if (granted) return granted.ok ? String(granted.value ?? '') : null;
    if (pendingKeys.has(key)) return null;
    const id = ++nextDialogId;
    pendingDialogs.set(id, { kind: 'prompt', key, text: msg, defaultValue: def, trigger: lastTrigger });
    pendingKeys.set(key, id);
    tell({ op: 'dialog', kind: 'prompt', id, text: msg, defaultValue: def });
    return null;
  };

  // Discord's page rules (its Content-Security-Policy) run no script written inside a page: neither
  // <script> text nor onclick="...". They do allow script files and code made while running, so
  // the page's own scripts are run as files and its on... attributes become ordinary handlers.
  const EVENTS = ['blur', 'change', 'click', 'contextmenu', 'dblclick', 'error', 'focus', 'input', 'keydown', 'keyup', 'load', 'mousedown',
    'mouseenter', 'mouseleave', 'mousemove', 'mouseout', 'mouseover', 'mouseup', 'resize', 'submit', 'wheel'].map(name => 'on' + name);
  const ANY = EVENTS.map(name => `[${name}]`).join(), made = new Map();
  function handler(code) {
    // The names a browser gives such code: the element's own, its form's, then the document's.
    if (!made.has(code)) made.set(code, new Function('event', `with (document) with (this.form || {}) with (this) {${code}\n}`));
    return made.get(code);
  }
  function wire(element) {
    for (const name of EVENTS) if (element.hasAttribute(name)) element[name] = handler(element.getAttribute(name));
  }
  new MutationObserver(changes => {
    for (const { type, target, addedNodes } of changes) {
      if (type === 'attributes') { wire(target); continue; }
      for (const node of addedNodes) {
        if (node.nodeType !== 1) continue;
        if (node.matches(ANY)) wire(node);
        node.querySelectorAll(ANY).forEach(wire);
      }
    }
  }).observe(document, { childList: true, subtree: true, attributes: true, attributeFilter: EVENTS });
  document.addEventListener('DOMContentLoaded', () => {
    for (const old of document.querySelectorAll('script[type="text/game"]')) {
      const script = document.createElement('script');
      script.async = false; // in the page's order, and all before its load event
      script.src = URL.createObjectURL(new Blob([old.textContent], { type: 'text/javascript' }));
      old.replaceWith(script);
    }
  });

  addEventListener('click', event => {
    if (event.defaultPrevented) return;
    const link = event.target.closest && event.target.closest('a[href]');
    if (!link) return;
    event.preventDefault();
    civ13.follow(link.getAttribute('href'));
  });
  addEventListener('message', event => {
    if (event.source !== parent) return;
    const data = event.data ?? {};
    if (data.op === 'dialog_reply') {
      const entry = pendingDialogs.get(data.id);
      if (!entry) return;
      pendingDialogs.delete(data.id);
      pendingKeys.delete(entry.key);
      if (entry.kind === 'alert' || !data.ok) return;
      dialogGrants.set(entry.key, { ok: true, value: entry.kind === 'prompt' ? String(data.value ?? '') : '', expires: Date.now() + GRANT_TTL_MS });
      try {
        replayTrigger(entry.trigger);
      } finally {
        dialogGrants.delete(entry.key);
      }
      return;
    }
    const { calls, html } = data;
    if (html) document.body.innerHTML = new DOMParser().parseFromString(html, 'text/html').body.innerHTML;
    for (const [fn, text] of calls || []) call(fn, text);
  });
  addEventListener('load', () => tell({ op: 'ready' }));
})();
