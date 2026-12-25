// Runs in a window of the game shown in the app, after page-shim.js: passes the window's links to
// the game through the app around it.
(function () {
  const { tell } = civ13;
  civ13.follow = link => {
    if (/^(byond:\/\/)?\?/i.test(link)) return tell({ op: 'link', href: link });
    if (/^byond:\/\/winset\?.*(windowclose|is-visible=(false|0))/i.test(link)) return tell({ op: 'close' });
    if (link[0] === '#') document.getElementById(link.slice(1))?.scrollIntoView();
  };
  window.cef_to_byond = link => civ13.follow(String(link));
  // The modern windows start only in a browser they know. This one can run them.
  if (!/(Chrome|Edg)\/\d/.test(navigator.userAgent)) Object.defineProperty(navigator, 'userAgent', { value: `${navigator.userAgent} Chrome/123` });

  addEventListener('submit', event => {
    if (event.defaultPrevented) return;
    event.preventDefault();
    const form = event.target, fields = new URLSearchParams();
    for (const [name, value] of new FormData(form, event.submitter)) if (typeof value === 'string') fields.append(name, value);
    const action = (form.getAttribute('action') || '').replace(/^byond:\/\//i, '').replace(/^\?/, '');
    civ13.follow(`byond://?${[action, fields].filter(String).join('&')}`);
  });
  // The app takes the keys that walk or close, unless the player is writing here. It hears of every
  // key let go, so that nobody walks on when the writing starts with a key still down.
  for (const type of ['keydown', 'keyup']) {
    addEventListener(type, event => {
      const up = type === 'keyup';
      if (!up && (event.repeat || event.ctrlKey || event.altKey || event.metaKey || event.key !== 'Escape' && event.target.closest?.('input, textarea, select, [contenteditable]'))) return;
      tell({ op: 'key', key: event.key, code: event.code, up });
    });
  }
  // Pictures only a game client has been given.
  addEventListener('error', event => { if (event.target.tagName === 'IMG') event.target.style.visibility = 'hidden'; }, true);
  let resting = 0;
  addEventListener('scroll', () => { clearTimeout(resting); resting = setTimeout(() => tell({ op: 'scrolled', y: scrollY }), 100); });
  addEventListener('message', event => { if (event.source === parent && event.data.scroll) scrollTo(0, event.data.scroll); });
})();
