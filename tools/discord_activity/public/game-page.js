// Runs in a window of the game shown in the app, after page-shim.js: passes the window's links to
// the game through the app around it.
(function () {
  const { tell } = civ13;
  const isTgui = () => Boolean(document.getElementById('tgui:windowId') || window.Byond?.windowId);
  civ13.follow = link => {
    if (/^(byond:\/\/)?\?/i.test(link)) return tell({ op: 'link', href: link });
    if (/^byond:\/\/winset\?.*windowclose/i.test(link) || (!isTgui() && /^byond:\/\/winset\?.*is-visible=(false|0)/i.test(link))) return tell({ op: 'close' });
    if (link[0] === '#') document.getElementById(link.slice(1))?.scrollIntoView();
  };
  window.cef_to_byond = link => civ13.follow(String(link));
  // BYOND/TGUI bridge for Kepler Station and other TGUI windows running in the sandboxed iframe.
  const encodeParams = params => {
    const qs = new URLSearchParams();
    if (params && typeof params === 'object') {
      for (const [k, v] of Object.entries(params)) qs.append(k, v === null || v === undefined ? '' : String(v));
    }
    return qs.toString();
  };
  const subscribers = [], topicSubscribers = new Map();
  const Byond = window.Byond = {
    ...(window.Byond ?? {}),
    IS_BYOND: true,
    IS_LTE_IE8: false,
    IS_LTE_IE9: false,
    IS_LTE_IE10: false,
    IS_LTE_IE11: false,
    sendMessage(type, payload) {
      if (type && typeof type === 'object') {
        const { type: msgType, payload: msgPayload, ...rest } = type;
        return tell({ op: 'tgui', type: String(msgType ?? ''), payload: msgPayload !== undefined ? msgPayload : rest });
      }
      return tell({ op: 'tgui', type: String(type ?? ''), ...(payload !== undefined && { payload }) });
    },
    call(path = '', params = null) {
      const qs = encodeParams(params);
      return civ13.follow(path ? `byond://${path}?${qs}` : `byond://?${qs}`);
    },
    callAsync(path = '', params = null) {
      Byond.call(path, params);
      return Promise.resolve({});
    },
    topic(params) { return Byond.call('', params); },
    command(command) { return Byond.call('winset', { command }); },
    winset(id, propName, propValue) {
      if (id && typeof id === 'object') return Byond.call('winset', id);
      const props = typeof propName === 'string' ? { [propName]: propValue } : { ...(propName ?? {}) };
      props.id = id;
      return Byond.call('winset', props);
    },
    winget(id, propName) {
      return Promise.resolve(propName && propName !== '*' && !Array.isArray(propName) ? '' : {});
    },
    parseJson(json) {
      return JSON.parse(json, (_, value) => (value && typeof value === 'object' && value.__number__ !== undefined) ? parseFloat(value.__number__) : value);
    },
    subscribe(listener) { if (typeof listener === 'function') subscribers.push(listener); },
    subscribeTo(type, listener) {
      if (typeof listener !== 'function') return;
      if (!topicSubscribers.has(type)) topicSubscribers.set(type, []);
      topicSubscribers.get(type).push(listener);
    },
  };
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
  addEventListener('message', event => {
    if (event.source !== parent) return;
    if (event.data?.scroll) scrollTo(0, event.data.scroll);
    if (event.data?.op === 'tgui') {
      const { type, payload } = event.data;
      for (const fn of subscribers) fn(type, payload);
      for (const fn of topicSubscribers.get(type) ?? []) fn(payload);
    }
  });
})();
