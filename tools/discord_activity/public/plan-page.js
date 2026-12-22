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
