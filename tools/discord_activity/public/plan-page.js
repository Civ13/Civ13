// Runs in a planner page, after page-shim.js: takes what the page would send to the game to the
// app around it.
(function () {
  const parts = {}; // a long drawing is sent in parts: ship, rail and house
  const { tell, call } = civ13;

  civ13.follow = link => {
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
  };
})();
