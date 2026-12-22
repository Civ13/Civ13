// Runs first inside a planner page, which was made for a window in the game. It takes what the
// page would send to the game (server.mjs leads every such link here) to the app around it,
// and calls the page's functions with the answers.
(function () {
  const parts = {}; // a long drawing is sent in parts: ship, rail and house
  const asked = {}; // questions waiting for a second press
  const tell = message => parent.postMessage(message, '*');
  const call = (fn, text) => { if (typeof window[fn] === 'function') window[fn](text === null ? undefined : text); };

  function go(link) {
    const q = {};
    for (const pair of String(link).split('?').slice(1).join('?').split(/[;&]/)) {
      const at = pair.indexOf('=');
      if (at > 0) q[pair.slice(0, at)] = decodeURIComponent(pair.slice(at + 1));
    }
    const topic = Object.keys(q).find(k => k !== 'src'), action = q[topic];
    if (topic === 'contraption' || topic === 'harbor') return tell({ op: 'step', action, value: q.detail || q.value || '' });
    if (action === 'import') return tell({ op: 'import' });
    if (action === 'room') return tell({ op: 'room', room: q.kind, size: q.size, layout: q.layout, side: q.side, stone: q.stone, wooden: q.wooden });
    if (action === 'begin') { Object.assign(parts, { got: [], mode: q.mode, name: q.name }); return setTimeout(call, 0, topic + 'Ack', '0'); }
    if (action === 'part') { parts.got.push(q.d || ''); return setTimeout(call, 0, topic + 'Ack', String(parts.got.length)); }
    if (action === 'end') return tell({ op: 'check', mode: parts.mode, code: parts.got.join(''), name: parts.name || '' });
    tell({ op: 'check', mode: action, code: q.code || '', name: q.name || '' });
  }
  window.civ13 = { set go(link) { go(link); } };

  // Discord blocks pop-ups: the first press shows the question, the second is the yes.
  window.confirm = text => {
    const yes = Date.now() - (asked[text] || 0) < 6000;
    asked[text] = yes ? 0 : Date.now();
    if (!yes) tell({ op: 'say', text: `${text} Press again for yes.` });
    return yes;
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
    for (const old of document.querySelectorAll('script[type="text/planner"]')) {
      const script = document.createElement('script');
      script.async = false; // in the page's order, and all before its load event
      script.src = URL.createObjectURL(new Blob([old.textContent], { type: 'text/javascript' }));
      old.replaceWith(script);
    }
  });

  addEventListener('click', event => {
    const link = event.target.closest && event.target.closest('a[href]');
    if (!link) return;
    event.preventDefault();
    go(link.getAttribute('href'));
  });
  addEventListener('message', event => {
    if (event.source !== parent) return;
    const { calls, html } = event.data;
    if (html) document.body.innerHTML = new DOMParser().parseFromString(html, 'text/html').body.innerHTML;
    for (const [fn, text] of calls || []) call(fn, text);
  });
  addEventListener('load', () => tell({ op: 'ready' }));
})();
