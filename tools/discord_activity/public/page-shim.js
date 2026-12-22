// Runs first inside a page that was made for a window in the game. planners.mjs leads every link
// such a page sends to the game here; plan-page.js or game-page.js decides where it goes. It also
// calls the page's functions with the app's answers.
(function () {
  const asked = {}; // questions waiting for a second press
  const tell = message => parent.postMessage(message, '*');
  const call = (fn, text) => { if (typeof window[fn] === 'function') window[fn](text === null ? undefined : text); };
  window.civ13 = { tell, call, follow() {}, set go(link) { this.follow(String(link)); } };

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
    for (const old of document.querySelectorAll('script[type="text/game"]')) {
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
    civ13.follow(link.getAttribute('href'));
  });
  addEventListener('message', event => {
    if (event.source !== parent) return;
    const { calls, html } = event.data;
    if (html) document.body.innerHTML = new DOMParser().parseFromString(html, 'text/html').body.innerHTML;
    for (const [fn, text] of calls || []) call(fn, text);
  });
  addEventListener('load', () => tell({ op: 'ready' }));
})();
