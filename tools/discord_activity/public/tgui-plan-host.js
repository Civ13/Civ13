// Sandboxed iframe bridge for the unified TGUI DesignPlanner bundle in Discord Activity.
// Kept in its own file so Discord CSP (no 'unsafe-inline') allows it cleanly.
(function () {
  var queue = [];
  window.Civ13Tgui = {
    queue: queue,
    ready: function () { parent.postMessage({ op: 'tgui_ready' }, '*'); },
    send: function (type, payload) { parent.postMessage({ op: 'tgui_send', type: String(type || ''), payload: payload || {} }, '*'); },
    acceptSnapshot: function () { return true; },
    fallback: function () { parent.postMessage({ op: 'say', text: 'This planner window could not be shown.' }, '*'); },
  };
  addEventListener('message', function (event) {
    if (event.source !== parent || !event.data || event.data.op !== 'tgui_update') return;
    var raw = JSON.stringify(event.data.snapshot);
    if (typeof window.receiveUpdateData === 'function') window.receiveUpdateData(raw);
    else queue.push(raw);
  });
})();
