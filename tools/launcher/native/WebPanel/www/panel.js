// Civ13 launcher web panel: pair this device, show the region board, and send actions to the launcher.
// Phones the PC marked Operator also get the Operator page: lookups in a running world, and changing one plain
// value at a time (/api/operator). A change is asked for, confirmed in the same sheet, then sent once.
// The same goes for the admin verbs the PC owner put on the phone's list.
// Every action is asked for first (/api/prepare), confirmed in the sheet, then sent once (/api/act).
// Strict CSP: no inline script or style, and server text only ever goes in through textContent.
(function () {
  'use strict';

  var REFRESH_MS = 30000;
  var TIMEOUT_MS = 15000;
  var STALE_MS = 90000;
  var RECEIPT_MS = 3000;
  var UNPAIRED = 'This device is not paired any more. Pair it again.';
  var SVG = 'http://www.w3.org/2000/svg';

  // The launcher's glyphs (StatusPaint.Glyph) on a 12 x 12 grid: [filled?, path].
  var GLYPHS = {
    dot: [1, 'M6 1a5 5 0 1 0 0 10A5 5 0 0 0 6 1z'],
    ring: [0, 'M6 2a4 4 0 1 0 0 8A4 4 0 0 0 6 2z'],
    moon: [1, 'M10.6 7.7A5 5 0 0 1 4.3 1.4a5 5 0 1 0 6.3 6.3z'],
    arc: [0, 'M8 2.54A4 4 0 1 1 2.54 4'],
    alert: [1, 'M6 .6 11.8 11H.2zM5.35 4.4v3.4h1.3V4.4zM5.35 8.6v1.3h1.3V8.6z'],
    check: [0, 'M1.5 6.6l3.1 3.2 6.3-7.2'],
    down: [0, 'M6 1v9.4M1.9 6.3 6 10.5l4.1-4.2'],
    box: [1, 'M2 2h8v8H2z'],
    dash: [0, 'M2 6h8'],
    slash: [0, 'M6 2a4 4 0 1 0 0 8A4 4 0 0 0 6 2zM3.2 3.2l5.6 5.6'],
    cross: [0, 'M2.5 2.5l7 7M9.5 2.5l-7 7'],
    refresh: [0, 'M10 6a4 4 0 1 1-1.2-2.85M10.2 1.2v2.3H7.9'],
    next: [0, 'M4.2 2l4 4-4 4'],
    back: [0, 'M7.8 2l-4 4 4 4'],
    pencil: [0, 'M1.8 10.2l.7-2.9 5.9-5.9 2.2 2.2-5.9 5.9zM7.2 2.6l2.2 2.2']
  };
  // Same tone and glyph per state as StatusPaint.For(RegionRun) and For(RegionBuild).
  var RUN = {
    running: ['good', 'dot', 'Running'],
    asleep: ['info', 'moon', 'Asleep'],
    working: ['busy', 'arc', 'Working'],
    remote: ['info', 'box', 'Remote'],
    stopped: ['idle', 'ring', 'Stopped'],
    unknown: ['bad', 'alert', 'Unknown']
  };
  var BUILD = {
    current: ['good', 'check', 'Up to date'],
    behind: ['busy', 'down', 'Behind'],
    built: ['info', 'box', 'Built'],
    building: ['busy', 'arc', 'Building'],
    failed: ['bad', 'alert', 'Failed'],
    unknown: ['idle', 'dash', 'Unknown']
  };

  var RESULT = {
    running: ['busy', 'arc', 'Running'],
    done: ['good', 'check', 'Done'],
    refused: ['bad', 'slash', 'Refused'],
    failed: ['bad', 'alert', 'Failed'],
    unknown: ['busy', 'alert', 'Unknown']
  };

  function $(id) { return document.getElementById(id); }

  function el(tag, cls, text) {
    var node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text != null) node.textContent = String(text);
    return node;
  }

  function glyph(name) {
    var spec = GLYPHS[name] || GLYPHS.dash;
    var svg = document.createElementNS(SVG, 'svg');
    svg.setAttribute('viewBox', '0 0 12 12');
    svg.setAttribute('class', 'glyph ' + (spec[0] ? 'glyph-f' : 'glyph-s'));
    svg.setAttribute('aria-hidden', 'true');
    svg.setAttribute('focusable', 'false');
    var path = document.createElementNS(SVG, 'path');
    path.setAttribute('d', spec[1]);
    svg.appendChild(path);
    return svg;
  }

  function pill(tone, mark, text) {
    var node = el('span', 'pill ' + tone);
    node.appendChild(glyph(mark));
    node.appendChild(el('span', null, text));
    return node;
  }

  function str(value) { return typeof value === 'string' ? value.trim() : ''; }
  function list(value) { return Array.isArray(value) ? value : []; }
  function things(value) { return list(value).filter(function (item) { return item && typeof item === 'object'; }); }

  function parseDate(value) {
    if (typeof value !== 'string' || !value) return null;
    var date = new Date(value);
    return isNaN(date.getTime()) ? null : date;
  }

  function clockTime(date, seconds) {
    var options = { hour: '2-digit', minute: '2-digit' };
    if (seconds) options.second = '2-digit';
    try { return date.toLocaleTimeString([], options); } catch (e) { return date.toTimeString().slice(0, seconds ? 8 : 5); }
  }

  function dayTime(date) {
    var now = new Date();
    if (date.toDateString() === now.toDateString()) return clockTime(date);
    var day;
    try { day = date.toLocaleDateString([], { day: 'numeric', month: 'short' }); } catch (e) { day = date.toDateString(); }
    return day + ', ' + clockTime(date);
  }

  function ago(date) {
    var minutes = Math.round((Date.now() - date.getTime()) / 60000);
    if (minutes < 1) return 'just now';
    if (minutes < 60) return minutes + ' min ago';
    var hours = Math.round(minutes / 60);
    if (hours < 48) return hours + ' h ago';
    return Math.round(hours / 24) + ' days ago';
  }

  function timeNode(date, text) {
    var node = el('time', null, text);
    node.dateTime = date.toISOString();
    return node;
  }

  // ---- API ----

  function api(path, body) {
    var options = { credentials: 'same-origin', cache: 'no-store', headers: { Accept: 'application/json' } };
    if (body) {
      options.method = 'POST';
      options.headers['Content-Type'] = 'application/json';
      options.body = JSON.stringify(body);
    }
    var timer = null;
    if (window.AbortController) {
      var abort = new AbortController();
      options.signal = abort.signal;
      timer = setTimeout(function () { abort.abort(); }, TIMEOUT_MS);
    }
    return fetch(path, options).then(function (response) {
      return response.text().then(function (text) {
        var data = null;
        try { data = text ? JSON.parse(text) : null; } catch (e) { data = null; }
        return { ok: response.ok, status: response.status, data: data, text: text };
      });
    }).finally(function () { if (timer) clearTimeout(timer); });
  }

  function errorText(result, fallback) {
    var text = result && result.data && str(result.data.error);
    return text || fallback;
  }

  // ---- Screens ----

  var loading = $('loading'), pairView = $('pair'), boardView = $('board');
  var pairForm = $('pair-form'), pairCode = $('pair-code'), pairName = $('pair-name'), pairError = $('pair-error'), pairGo = $('pair-go');
  var refreshButton = $('refresh'), checked = $('checked'), live = $('live'), offline = $('offline'), content = $('content'), deviceLine = $('device');

  var recent = $('recent'), receiptList = $('receipts');
  var toast = $('toast'), toastIcon = $('toast-icon'), toastText = $('toast-text'), toastClose = $('toast-close');
  var sheet = $('confirm'), sheetTitle = $('confirm-title'), sheetQuestion = $('confirm-question'), sheetLeft = $('confirm-left');
  var sheetError = $('confirm-error'), sheetCancel = $('confirm-cancel'), sheetGo = $('confirm-go'), sheetChange = $('confirm-change');

  var paired = false, busy = false, again = false, timer = null;
  var shownText = null, shownAt = null, lastTry = 0;

  function guessName() {
    var agent = navigator.userAgent || '';
    if (/iPhone/.test(agent)) return 'iPhone';
    if (/iPad/.test(agent)) return 'iPad';
    if (/Android/.test(agent)) return /Mobile/.test(agent) ? 'Android phone' : 'Android tablet';
    if (/Mobi/.test(agent)) return 'Phone';
    return 'Browser';
  }

  function showPair(message) {
    paired = false;
    clearTimeout(timer);
    shownText = null; shownAt = null;
    content.textContent = '';
    dropAsk();
    hideToast();
    clearTimeout(pollTimer);
    receipts = []; kept = {}; names = {}; offered = [];
    resetOperator();
    renderReceipts();
    loading.hidden = true; boardView.hidden = true; pairView.hidden = false;
    if (!pairName.value) pairName.value = guessName();
    pairCode.value = '';
    setPairError(message || '');
    pairCode.focus();
  }

  function setPairError(message) {
    pairError.textContent = message;
    pairError.hidden = !message;
    if (message) pairCode.setAttribute('aria-invalid', 'true'); else pairCode.removeAttribute('aria-invalid');
  }

  function showBoard(device, focus) {
    paired = true;
    loading.hidden = true; pairView.hidden = true; boardView.hidden = false;
    var name = str(device);
    deviceLine.textContent = name ? 'Paired as ' + name + '.' : '';
    if (focus) $('board-title').focus();
    refresh(false);
  }

  // ---- Pairing ----

  pairCode.addEventListener('input', function () {
    var digits = pairCode.value.replace(/\D+/g, '').slice(0, 8);
    if (digits !== pairCode.value) pairCode.value = digits;
    if (!pairError.hidden) setPairError('');
  });

  pairForm.addEventListener('submit', function (event) {
    event.preventDefault();
    if (pairGo.disabled) return;
    var code = pairCode.value.replace(/\D+/g, '');
    var name = pairName.value.trim().slice(0, 40);
    if (code.length !== 8) { setPairError('Type the 8-digit code shown in the launcher.'); pairCode.focus(); return; }
    if (!name) { setPairError('Give this device a name.'); pairName.focus(); return; }
    setPairError('');
    pairGo.disabled = true;
    pairGo.textContent = 'Pairing...';
    api('/api/pair', { code: code, name: name }).then(function (result) {
      if (result.ok && result.data && result.data.paired) { showBoard(result.data.device || name, true); return; }
      var fallback = result.status === 429 ? 'Too many tries. Wait a little, then get a new code from the launcher.'
        : result.status === 403 ? 'That code is wrong or has expired. Check the launcher for the current code.'
        : 'Pairing did not work (error ' + result.status + ').';
      setPairError(errorText(result, fallback));
      pairCode.select();
    }).catch(function () {
      setPairError('Could not reach the launcher. Check that this device is on the same network and the web panel is still running.');
    }).finally(function () {
      pairGo.disabled = false;
      pairGo.textContent = 'Pair';
    });
  });

  // ---- Board refresh ----

  function schedule() {
    clearTimeout(timer);
    if (paired && !document.hidden) timer = setTimeout(function () { refresh(false); }, REFRESH_MS);
  }

  function setOffline(message) {
    if (!message) { offline.hidden = true; offline.textContent = ''; return; }
    if (offline.dataset.text === message && !offline.hidden) return;
    offline.dataset.text = message;
    offline.textContent = '';
    offline.appendChild(glyph('alert'));
    offline.appendChild(el('span', null, message));
    offline.hidden = false;
  }

  function refresh(manual) {
    if (!paired) return;
    if (busy) { again = true; return; }
    busy = true;
    lastTry = Date.now();
    clearTimeout(timer);
    refreshButton.classList.add('spin');
    refreshButton.setAttribute('aria-busy', 'true');
    if (manual) live.textContent = 'Refreshing...';
    api('/api/status').then(function (result) {
      if (result.status === 401) { showPair(UNPAIRED); return; }
      if (!result.ok || !result.data || typeof result.data !== 'object') {
        failed(errorText(result, 'The launcher answered with error ' + result.status + '.'), manual);
        return;
      }
      setOffline('');
      shownAt = new Date();
      if (result.text !== shownText) { shownText = result.text; render(result.data); }
      setReceipts(result.data.receipts, true);
      showChecked(result.data);
      if (manual) live.textContent = 'Board updated. ' + checked.textContent + '.';
    }).catch(function () {
      failed(unreachable(), manual);
    }).finally(function () {
      busy = false;
      if (!op.loads) refreshButton.classList.remove('spin');
      refreshButton.removeAttribute('aria-busy');
      if (again && paired) { again = false; refresh(false); } else { again = false; schedule(); }
    });
  }

  function unreachable() { return navigator.onLine === false ? 'This device is offline.' : 'Can\'t reach the launcher.'; }

  function failed(reason, manual) {
    var kept = shownAt ? ' Showing the last board, from ' + clockTime(shownAt) + '.' : '';
    setOffline(reason + kept + ' Trying again every 30 seconds.');
    if (!shownAt) checked.textContent = 'No status yet';
    if (manual) live.textContent = reason;
  }

  function showChecked(data) {
    checked.textContent = '';
    var at = parseDate(data.checkedAt);
    if (!at) { checked.textContent = 'Not checked yet'; return; }
    checked.appendChild(document.createTextNode('Checked '));
    checked.appendChild(timeNode(at, clockTime(at, true)));
    if (Date.now() - at.getTime() > STALE_MS) {
      checked.appendChild(document.createTextNode(' - '));
      checked.appendChild(el('span', 'late', ago(at)));
    }
  }

  refreshButton.addEventListener('click', function () { if (op.open) opReload(); else refresh(true); });
  document.addEventListener('visibilitychange', function () {
    if (document.hidden) { clearTimeout(timer); return; }
    if (!paired) return;
    if (Date.now() - lastTry > 5000) refresh(false); else { schedule(); pollReceipts(); }
  });
  window.addEventListener('online', function () { refresh(false); });

  // ---- Board rendering ----

  function problemBlock(problem, where, href) {
    var needs = problem.severity === 'needs-you';
    var block = el('li', 'prob ' + (needs ? 'bad' : 'busy'));
    block.appendChild(glyph(needs ? 'alert' : 'arc'));
    // In the Needs you list the whole row is one link to its region's card, which has the next step and the buttons.
    var body = el(href ? 'a' : 'div', 'prob-body');
    if (href) body.href = href;
    if (where) body.appendChild(el('span', 'prob-where', where));
    var text = el(where ? 'span' : 'p', where ? 'prob-text' : null);
    if (!where) text.appendChild(el('span', 'prob-kind', needs ? 'Needs you: ' : 'Waiting: '));
    text.appendChild(document.createTextNode(str(problem.text) || 'Problem'));
    body.appendChild(text);
    var step = where ? '' : str(problem.nextStep);
    if (step) {
      var next = el('p', 'prob-next');
      next.appendChild(el('b', null, 'Next: '));
      next.appendChild(document.createTextNode(step));
      body.appendChild(next);
    }
    block.appendChild(body);
    return block;
  }

  function fact(facts, label, value) {
    facts.appendChild(el('dt', null, label));
    var cell = el('dd');
    if (typeof value === 'string') cell.textContent = value; else value(cell);
    facts.appendChild(cell);
  }

  function card(region, index) {
    var run = RUN[region.run] || RUN.unknown;
    var build = BUILD[region.build] || BUILD.unknown;
    var problems = list(region.problems);
    var needs = problems.some(function (problem) { return problem && problem.severity === 'needs-you'; });
    var name = str(region.name) || str(region.id) || 'Region';
    // Acknowledging answers the problem block, so those buttons sit right under it.
    var actions = things(region.actions);
    var acks = problems.length ? actions.filter(function (action) { return action.id === 'ack'; }) : [];
    var others = actions.filter(function (action) { return acks.indexOf(action) < 0; });

    var node = el('li', 'card ' + (needs ? 'bad' : run[0]));
    node.id = 'region-' + index;
    var head = el('div', 'card-head');
    var title = el('div', 'card-name');
    title.appendChild(el('h3', null, name));
    if (region.mainland) title.appendChild(el('span', 'tag', 'mainland'));
    head.appendChild(title);
    head.appendChild(pill(run[0], run[1], run[2]));
    node.appendChild(head);
    var runText = str(region.runText);
    if (runText && runText.toLowerCase() !== run[2].toLowerCase()) node.appendChild(el('p', 'run-text', runText));

    if (problems.length) {
      var blocks = el('ul', 'card-probs');
      blocks.setAttribute('aria-label', 'Problems in ' + name);
      problems.forEach(function (problem) { if (problem) blocks.appendChild(problemBlock(problem)); });
      node.appendChild(blocks);
      var ackRow = actionRow(acks, name);
      if (ackRow) node.appendChild(ackRow);
    }

    var facts = el('dl', 'facts');
    if (typeof region.players === 'number') fact(facts, 'Players', String(region.players));
    fact(facts, 'Build', function (cell) {
      cell.appendChild(pill(build[0], build[1], build[2]));
      var buildText = str(region.buildText);
      if (buildText && buildText.toLowerCase() !== build[2].toLowerCase()) cell.appendChild(el('span', null, buildText));
    });
    if (str(region.activity)) fact(facts, 'Activity', str(region.activity));
    var saved = parseDate(region.lastSave);
    fact(facts, 'Last successful save', function (cell) {
      if (!saved) { cell.textContent = 'Unavailable'; return; }
      cell.appendChild(timeNode(saved, saved.toISOString().slice(0, 16).replace('T', ' ') + ' UTC'));
      cell.appendChild(el('span', 'sub', ago(saved)));
    });
    if (str(region.clock)) fact(facts, 'Clock', str(region.clock));
    node.appendChild(facts);

    if (str(region.notes)) node.appendChild(el('p', 'notes', str(region.notes)));
    var row = actionRow(others, name);
    if (row) node.appendChild(row);
    return node;
  }

  var SERVICES = { group: 'Host service', bot: 'Civilizationbot', translator: 'Chat translator' };

  function service(extra) {
    var name = str(extra.name) || SERVICES[extra.id] || str(extra.id) || 'Service';
    var node = el('li', 'service');
    var head = el('div', 'card-head');
    head.appendChild(el('h3', null, name));
    if (extra.running === true) head.appendChild(pill('good', 'dot', 'Running'));
    else if (extra.running === false) head.appendChild(pill('idle', 'ring', 'Stopped'));
    node.appendChild(head);
    if (str(extra.text)) node.appendChild(el('p', 'run-text', str(extra.text)));
    var row = actionRow(things(extra.actions), name);
    if (row) node.appendChild(row);
    return node;
  }

  function tile(count, tone, mark, label, alarm) {
    var node = el('li', 'tile' + (alarm && count ? ' alarm' : ''));
    var shade = alarm && !count ? 'idle' : tone;
    var number = el('span', 'tile-n ' + shade);
    number.appendChild(glyph(mark));
    number.appendChild(el('span', null, count));
    node.appendChild(number);
    node.appendChild(el('span', 'tile-l ' + shade, label));
    return node;
  }

  function section(title, id) {
    var node = el('section');
    var heading = el('h2', null, title);
    heading.id = id;
    node.setAttribute('aria-labelledby', id);
    node.appendChild(heading);
    return node;
  }

  function render(data) {
    var regions = things(data.regions);
    var extras = things(data.extras);
    var held = content.contains(document.activeElement) ? document.activeElement : null;
    offered = [];
    names = {};
    extras.forEach(function (extra) { if (str(extra.id)) names[str(extra.id)] = str(extra.name) || SERVICES[extra.id] || ''; });
    regions.forEach(function (region) { if (str(region.id)) names[str(region.id)] = str(region.name); });
    // Mainland first; otherwise the launcher's own order.
    regions = regions.map(function (region, at) { return [region, at]; }).sort(function (a, b) {
      return (b[0].mainland ? 1 : 0) - (a[0].mainland ? 1 : 0) || a[1] - b[1];
    }).map(function (pair) { return pair[0]; });

    var counts = { running: 0, asleep: 0, stopped: 0, working: 0, remote: 0, unknown: 0 };
    var needs = [];
    regions.forEach(function (region, index) {
      counts[RUN[region.run] ? region.run : 'unknown']++;
      list(region.problems).forEach(function (problem) {
        if (problem && problem.severity === 'needs-you') needs.push([problem, str(region.name) || str(region.id) || 'Region', '#region-' + index]);
      });
    });

    var root = document.createDocumentFragment();

    if (str(data.problem)) {
      var banner = el('p', 'banner bad');
      banner.appendChild(glyph('alert'));
      banner.appendChild(el('span', null, str(data.problem)));
      root.appendChild(banner);
    }

    var summary = el('ul', 'summary');
    summary.setAttribute('aria-label', 'Summary');
    summary.appendChild(tile(counts.running, 'good', 'dot', 'Running'));
    summary.appendChild(tile(counts.asleep, 'info', 'moon', 'Asleep'));
    summary.appendChild(tile(counts.stopped, 'idle', 'ring', 'Stopped'));
    summary.appendChild(tile(needs.length, 'bad', 'alert', 'Needs you', true));
    root.appendChild(summary);
    if (counts.working || counts.remote || counts.unknown) {
      var extra = el('p', 'extra');
      if (counts.working) extra.appendChild(pill('busy', 'arc', counts.working + ' working'));
      if (counts.remote) extra.appendChild(pill('info', 'box', counts.remote + ' remote'));
      if (counts.unknown) extra.appendChild(pill('bad', 'alert', counts.unknown + ' unknown'));
      root.appendChild(extra);
    }

    if (needs.length) {
      var urgent = section('Needs you', 'h-needs');
      var items = el('ul', 'needs');
      needs.forEach(function (entry) { items.appendChild(problemBlock(entry[0], entry[1], entry[2])); });
      urgent.appendChild(items);
      root.appendChild(urgent);
    }

    var board = section('Regions', 'h-regions');
    if (regions.length) {
      var cards = el('ul', 'cards');
      regions.forEach(function (region, index) { cards.appendChild(card(region, index)); });
      board.appendChild(cards);
    } else {
      board.appendChild(el('p', 'empty', 'No regions reported.'));
    }
    root.appendChild(board);

    if (extras.length) {
      var services = section('Services', 'h-services');
      var each = el('ul', 'services');
      extras.forEach(function (extra) { each.appendChild(service(extra)); });
      services.appendChild(each);
      root.appendChild(services);
    }

    var lines = list(data.manager).map(str).filter(Boolean);
    if (lines.length) {
      var manager = section('Manager', 'h-manager');
      var rows = el('ul', 'manager');
      lines.forEach(function (line) { rows.appendChild(el('li', null, line)); });
      manager.appendChild(rows);
      root.appendChild(manager);
    }

    content.textContent = '';
    content.appendChild(root);
    // Keep the keyboard on the same button across a redraw; if it is gone, park on the page title.
    if (held) focusAction(held.dataset.key);
  }

  // ---- Actions: ask, confirm, send once ----

  var offered = [];      // the actions on the board right now; a button points at one by index
  var names = {};        // region and service names by id, for the receipts
  var asking = false;    // a /api/prepare is on its way
  var ask = null;        // the confirmation the sheet is showing

  function actionRow(actions, where) {
    var row = el('div', 'acts');
    actions.forEach(function (action) {
      var id = str(action.id), target = str(action.target);
      if (!id || !target) return;
      var item = { action: id, target: target, arg: typeof action.arg === 'string' ? action.arg : null, label: str(action.label) || id, where: where };
      var button = el('button', 'act' + (action.caution ? ' caution' : ''), item.label);
      button.type = 'button';
      button.dataset.act = String(offered.push(item) - 1);
      button.dataset.key = JSON.stringify([item.action, item.target, item.arg]);
      button.setAttribute('aria-label', item.label + ', ' + where);
      row.appendChild(button);
    });
    return row.firstChild ? row : null;
  }

  function focusAction(key) {
    var found = null;
    if (key) Array.prototype.forEach.call(content.querySelectorAll('button[data-key]'), function (button) {
      if (!found && button.dataset.key === key) found = button;
    });
    (found || $('board-title')).focus({ preventScroll: true });
  }

  var toastTimer = null;

  // The visible result line; the same words go to the live region for screen readers.
  function notice(tone, mark, text, fade) {
    clearTimeout(toastTimer);
    toast.className = 'toast ' + tone;
    toastIcon.textContent = '';
    toastIcon.appendChild(glyph(mark));
    toastText.textContent = text;
    toast.hidden = false;
    boardView.classList.add('has-toast');
    live.textContent = text;
    if (fade) toastTimer = setTimeout(hideToast, 8000);
  }

  function hideToast() {
    clearTimeout(toastTimer);
    var inside = toast.contains(document.activeElement);
    toast.hidden = true;
    boardView.classList.remove('has-toast');
    if (inside && paired) $('board-title').focus({ preventScroll: true });
  }

  function trouble(text) { notice('bad', 'alert', text, false); }

  function prepare(item, button) {
    if (asking || ask) return;
    asking = true;
    button.setAttribute('aria-busy', 'true');
    api('/api/prepare', { action: item.action, target: item.target, arg: item.arg }).then(function (result) {
      if (result.status === 401) { showPair(UNPAIRED); return; }
      var data = result.data;
      if (result.ok && data && /^[0-9a-f]{64}$/.test(str(data.confirmation))) { openAsk(item, data, button.dataset.key); return; }
      var fallback = result.status === 409 ? 'That action is not available right now.'
        : result.status === 429 ? 'Too many requests. Wait a moment, then try again.'
        : result.ok ? 'The launcher sent an answer this page does not understand.'
        : 'The launcher answered with error ' + result.status + '.';
      trouble(errorText(result, fallback) + ' Nothing was sent.');
      if (result.status === 409) refresh(false);
    }).catch(function () {
      trouble(unreachable() + ' Nothing was sent.');
    }).finally(function () {
      asking = false;
      button.removeAttribute('aria-busy');
    });
  }

  function setSheetError(message) {
    sheetError.textContent = message;
    sheetError.hidden = !message;
  }

  function openAsk(item, data, key) {
    var seconds = typeof data.expiresIn === 'number' && data.expiresIn > 0 ? data.expiresIn : 60;
    var label = str(data.label) || item.label;
    var question = str(data.question) || label + ', ' + item.where + '?';
    ask = { token: str(data.confirmation), label: label, where: item.where, key: key, until: Date.now() + seconds * 1000, sending: false, tried: false, plain: false, timer: null };
    hideToast();
    if (typeof sheet.showModal !== 'function') { // a browser without <dialog>: its own confirm box asks instead
      ask.plain = true;
      if (window.confirm(question)) send(); else ask = null;
      return;
    }
    showSheet(question, label, data.caution);
  }

  // Shows the open confirmation in the sheet. A value change also shows what it is now and what it becomes.
  function showSheet(question, go, caution, before, after) {
    sheetTitle.textContent = ask.label;
    sheetQuestion.textContent = question;
    sheetChange.textContent = '';
    sheetChange.hidden = !(before && after);
    if (before && after) {
      sheetChange.appendChild(el('span', 'was mono', before));
      sheetChange.appendChild(glyph('next'));
      sheetChange.appendChild(el('span', 'sr', 'becomes'));
      sheetChange.appendChild(el('span', 'mono', after));
    }
    sheetGo.textContent = go;
    sheetGo.className = 'act go' + (caution ? ' caution' : '');
    sheetGo.disabled = false;
    sheetGo.removeAttribute('aria-busy');
    sheetCancel.disabled = false;
    setSheetError('');
    ask.timer = setInterval(tick, 250);
    tick();
    sheet.showModal();
  }

  function tick() {
    if (!ask) return;
    var left = Math.ceil((ask.until - Date.now()) / 1000);
    if (left > 0) { sheetLeft.textContent = 'Confirm within ' + left + ' s'; return; }
    sheetLeft.textContent = 'Time is up.';
    if (ask.sending) return; // the answer on its way decides
    var tried = ask.tried, label = ask.label, change = ask.change, verb = ask.verb;
    closeAsk();
    if (change) { if (!tried) changeExpired(change); return; }
    if (verb) { if (!tried) verbExpired(verb); return; }
    trouble(tried ? 'Could not find out whether "' + label + '" was sent before the confirmation ran out. Check Recent actions.'
      : 'The confirmation ran out, so "' + label + '" was not sent. Tap the action again.');
  }

  // Forget the open confirmation without touching the page (the sheet is already closing or gone).
  function dropAsk() {
    var was = ask;
    ask = null;
    if (!was) return null;
    clearInterval(was.timer);
    if (sheet.open) sheet.close();
    return was;
  }

  function closeAsk() {
    var was = dropAsk();
    if (!was) return;
    if (was.change) { // tried and left unanswered: only looking again can tell
      if (was.tried) changeUnsure(was.change, 'The launcher did not answer.'); else focusChange(was.change);
      return;
    }
    if (was.verb) {
      if (was.tried) verbUnsure(was.verb, 'The launcher did not answer.'); else if (verbShown(was.verb)) focusVerb(was.verb);
      return;
    }
    if (!content.contains(document.activeElement)) focusAction(was.key);
    if (was.tried) refresh(false); // it may have gone through: show what the launcher knows
  }

  function send() {
    var mine = ask;
    if (!mine || mine.sending) return;
    mine.sending = true;
    mine.tried = true;
    if (!mine.plain) {
      sheetGo.disabled = true;
      sheetCancel.disabled = true;
      sheetGo.textContent = 'Sending...';
      sheetGo.setAttribute('aria-busy', 'true');
      setSheetError('');
    }
    var change = mine.change, verb = mine.verb;
    (verb ? api('/api/operator', { action: 'confirm-verb', confirmation: mine.token })
      : change ? api('/api/operator', { action: 'confirm-change', confirmation: mine.token })
      : api('/api/act', { confirmation: mine.token })).then(function (result) {
      mine.sending = false;
      var data = result.data;
      if (result.ok && data && typeof data === 'object' && str(data.id)) {
        mine.tried = false;
        if (ask === mine) closeAsk();
        if (verb) verbDone(verb, data); else if (change) changeDone(change, data); else gotReceipt(data);
        return;
      }
      if (result.status === 401) { showPair(UNPAIRED); return; }
      if (result.ok || result.status === 429 || result.status >= 500) {
        stumble(mine, errorText(result, result.status === 429 ? 'Too many requests. Wait a moment.' : 'The launcher did not answer properly.'));
        return;
      }
      // 410 expired, 409 busy, 403: this confirmation is used up, so the sheet closes.
      mine.tried = false;
      if (ask === mine) closeAsk();
      if (verb) {
        if (result.status === 410) verbExpired(verb);
        else verbError(verb, errorText(result, 'The launcher answered with error ' + result.status + '.') + ' Nothing was run.');
        return;
      }
      if (change) {
        if (result.status === 410) changeExpired(change);
        else changeError(change, errorText(result, 'The launcher answered with error ' + result.status + '.') + ' Nothing was changed.');
        return;
      }
      trouble(errorText(result, result.status === 410 ? 'That confirmation has expired. Tap the action again.'
        : 'The launcher answered with error ' + result.status + '.'));
      refresh(false);
    }).catch(function () {
      mine.sending = false;
      stumble(mine, unreachable());
    });
  }

  // The answer never arrived. Sending the same confirmation again is safe: the launcher acts on it once.
  function stumble(mine, reason) {
    var open = ask === mine && !mine.plain && Date.now() < mine.until;
    if (!open) {
      if (mine.change) {
        mine.tried = false;
        if (ask === mine) closeAsk();
        changeUnsure(mine.change, reason);
        return;
      }
      if (mine.verb) {
        mine.tried = false;
        if (ask === mine) closeAsk();
        verbUnsure(mine.verb, reason);
        return;
      }
      if (ask === mine) closeAsk(); else refresh(false);
      trouble(reason + ' It is not known whether "' + mine.label + '" was sent. Check Recent actions.');
      return;
    }
    sheetGo.disabled = false;
    sheetCancel.disabled = false;
    sheetGo.removeAttribute('aria-busy');
    sheetGo.textContent = 'Try again';
    setSheetError(reason + ' Try again - it cannot be sent twice.');
    sheetGo.focus();
  }

  sheetGo.addEventListener('click', send);
  sheetCancel.addEventListener('click', function () { if (ask && !ask.sending) closeAsk(); });
  sheet.addEventListener('cancel', function (event) { if (ask && ask.sending) event.preventDefault(); });
  sheet.addEventListener('close', function () { if (ask) closeAsk(); }); // Escape or the back gesture
  toastClose.addEventListener('click', hideToast);
  content.addEventListener('click', function (event) {
    var button = event.target && event.target.closest ? event.target.closest('button[data-act]') : null;
    var item = button && offered[Number(button.dataset.act)];
    if (item) prepare(item, button);
  });

  // ---- Receipts ----

  var receipts = [];     // newest first
  var kept = {};         // receipts this page was just handed, until the launcher's list includes them
  var receiptsShown = '';
  var pollTimer = null, polling = false;

  function isRunning(receipt) { return receipt.result === 'running'; }
  function anyRunning() { return receipts.some(isRunning); }

  function what(receipt) {
    var label = str(receipt.label) || 'Action';
    var name = names[str(receipt.target)] || str(receipt.target);
    return name && label.toLowerCase().indexOf(name.toLowerCase()) < 0 ? [label, name] : [label, ''];
  }

  function tell(receipt) {
    var result = RESULT[receipt.result] || RESULT.unknown;
    var parts = what(receipt), message = str(receipt.message);
    var text = parts[0] + (parts[1] ? ', ' + parts[1] : '') + ': '
      + (isRunning(receipt) ? (message || 'Sent.') + ' Waiting for the result.' : result[2] + '.' + (message ? ' ' + message : ''));
    notice(result[0], result[1], text, receipt.result === 'done');
  }

  // Puts a receipt this page was just handed into Recent actions; answers the copy that is listed.
  function keepReceipt(receipt) {
    var id = str(receipt.id);
    setReceipts([receipt].concat(receipts.filter(function (item) { return str(item.id) !== id; })), true);
    var latest = receipts.find(function (item) { return str(item.id) === id; });
    kept[id] = { receipt: latest, at: Date.now() };
    return latest;
  }

  function gotReceipt(receipt) {
    tell(keepReceipt(receipt));
    refresh(false);
  }

  function setReceipts(value, fresh) {
    var next = things(value).filter(function (receipt) { return str(receipt.id); });
    // A board answer that left before the action was sent does not know its receipt yet: keep ours a little.
    Object.keys(kept).forEach(function (id) {
      var known = next.some(function (receipt) { return str(receipt.id) === id; });
      if (known || Date.now() - kept[id].at > 15000) delete kept[id];
      else next.unshift(kept[id].receipt);
    });
    var before = {};
    receipts.forEach(function (receipt) { before[str(receipt.id)] = receipt; });
    // A delayed board, poll or action response cannot put a finished receipt back in progress.
    next = next.map(function (receipt) {
      var old = before[str(receipt.id)];
      return old && !isRunning(old) && isRunning(receipt) ? old : receipt;
    });
    var ended = next.filter(function (receipt) {
      var old = before[str(receipt.id)];
      return old && isRunning(old) && !isRunning(receipt);
    });
    var wasRunning = anyRunning();
    receipts = next;
    renderReceipts();
    if (ended.length) tell(ended[0]);
    if (wasRunning && !anyRunning() && !fresh) refresh(false); // the board once more, now that it finished
    pollReceipts();
  }

  function pollReceipts() {
    clearTimeout(pollTimer);
    if (!paired || document.hidden || polling || !anyRunning()) return;
    pollTimer = setTimeout(function () {
      if (!paired || document.hidden || polling) return;
      polling = true;
      api('/api/receipts').then(function (result) {
        polling = false;
        if (result.status === 401) { showPair(UNPAIRED); return; }
        if (result.ok && result.data && typeof result.data === 'object') setReceipts(result.data.receipts, false);
        else pollReceipts();
      }).catch(function () {
        polling = false;
        pollReceipts();
      });
    }, RECEIPT_MS);
  }

  function renderReceipts() {
    var shown = receipts.slice(0, 10);
    var mark = JSON.stringify([shown, names]);
    if (mark === receiptsShown) return;
    receiptsShown = mark;
    receiptList.textContent = '';
    shown.forEach(function (receipt) {
      var result = RESULT[receipt.result] || RESULT.unknown;
      var parts = what(receipt);
      var row = el('li', 'receipt');
      var head = el('div', 'receipt-head');
      var title = el('p', 'receipt-what', parts[0]);
      if (parts[1]) title.appendChild(el('span', null, ' - ' + parts[1]));
      head.appendChild(title);
      var state = pill(result[0], result[1], result[2]);
      if (isRunning(receipt)) state.classList.add('turn');
      head.appendChild(state);
      row.appendChild(head);
      if (str(receipt.message)) row.appendChild(el('p', 'receipt-msg', str(receipt.message)));
      var meta = el('p', 'receipt-meta');
      var at = parseDate(receipt.at);
      if (at) meta.appendChild(timeNode(at, dayTime(at)));
      if (str(receipt.device)) meta.appendChild(document.createTextNode((at ? ' - ' : '') + str(receipt.device)));
      if (meta.firstChild) row.appendChild(meta);
      receiptList.appendChild(row);
    });
    recent.hidden = !shown.length;
  }

  // ---- Operator page: lookups in a running world, for phones the PC marked Operator ----

  var REF = /^\[0x[0-9a-fA-F]{1,10}\]$/, CKEY = /^[a-z0-9]{1,30}$/, TYPE = /^\/[a-z0-9_\/]{1,120}$/;
  var IDLE_DS = 3000; // a player counts as idle after 5 minutes; the world reports tenths of a second
  var STARTERS = ['/mob/living/human', '/obj/item', '/obj/structure'];
  var REGION_KEY = 'civ13.panel.operator.region';
  var NOT_UNDERSTOOD = 'The world sent an answer this page does not understand.';
  var LOOK_RADII = [7, 4, 2]; // tiles each way: 15 x 15, 9 x 9 and 5 x 5
  var BASE64 = /^[A-Za-z0-9+\/]+={0,2}$/;
  var JOB = /^[0-9a-f]{32}$/;
  var LOOK_POLL_MS = 1500, LOOK_WAIT_MS = 4 * 60 * 1000; // the first picture also sets up the renderer on the PC

  var tabs = $('tabs'), tabBoard = $('tab-board'), tabOp = $('tab-op'), boardPage = $('board-page');
  var opPage = $('op'), opNote = $('op-note'), opView = $('op-view');
  // seq drops answers that belong to an earlier region or sign-in; trail is the stack of open object views.
  var op = { on: false, open: false, regions: null, region: '', seq: 0, trail: [], home: null, opening: false, verbs: null, looking: null, leaving: false, loads: 0, boardScroll: 0, opScroll: 0, homeScroll: 0 };

  function isObj(value) { return !!value && typeof value === 'object' && !Array.isArray(value); }
  function whole(value, max) { return typeof value === 'number' && isFinite(value) && Math.floor(value) === value && value >= 1 && value <= max; }
  function turfTarget(thing) {
    return isObj(thing) && whole(thing.x, 9999) && whole(thing.y, 9999) && whole(thing.z, 999) ? 'turf:' + thing.x + ',' + thing.y + ',' + thing.z : null;
  }
  // What the launcher accepts as a lookup target: an object reference, or a map tile by its place.
  function targetOf(thing) {
    if (!isObj(thing)) return null;
    if (REF.test(str(thing.ref))) return str(thing.ref);
    return /^\/turf(\/|$)/.test(str(thing.type)) ? turfTarget(thing) : null;
  }
  function playerTarget(player) {
    return CKEY.test(str(player.ckey)) ? 'ckey:' + str(player.ckey) : targetOf(player.mob);
  }
  function leaf(type) { var parts = str(type).split('/'); return parts[parts.length - 1]; }
  function objName(thing) { return str(thing.name) || leaf(thing.type) || str(thing.ref) || 'Object'; }
  function place(thing) {
    return typeof thing.x === 'number' && typeof thing.y === 'number' && typeof thing.z === 'number' && (thing.x || thing.y || thing.z)
      ? thing.x + ', ' + thing.y + ', ' + thing.z : '';
  }
  function show(value) { return typeof value === 'number' && isFinite(value) ? String(Math.round(value * 100) / 100) : str(value); }
  function isList(value) { return isObj(value) && typeof value.list_len === 'number'; }
  function isThing(value) { return isObj(value) && (typeof value.ref === 'string' || (typeof value.type === 'string' && (value.name != null || value.x != null))); }

  // The words of a value, for the filter box.
  function valueText(value) {
    if (value == null) return 'null';
    if (typeof value !== 'object') return String(value);
    if (Array.isArray(value)) return value.map(valueText).join(' ');
    if (isList(value)) {
      return 'list ' + list(value.list).map(valueText).join(' ') + ' '
        + list(value.assoc).map(function (pair) { return list(pair).map(valueText).join(' '); }).join(' ');
    }
    return [str(value.name), str(value.type), str(value.ref)].filter(Boolean).join(' ');
  }

  function typeArg(text) {
    var type = str(text).toLowerCase().replace(/\/+$/, '');
    if (type && type.charAt(0) !== '/') type = '/' + type;
    return TYPE.test(type) && type.indexOf('//') < 0 ? type : null;
  }

  // What to send for a Find, or the sentence that says what to fix.
  function findArgs(type, name, level) {
    var args = { type: typeArg(type) };
    if (!args.type) return { error: 'Type a path such as /obj/item: lower-case letters, digits, _ and /.' };
    if (str(name)) args.name = str(name).slice(0, 60);
    if (str(level)) {
      var z = Number(str(level));
      if (!whole(z, 999)) return { error: 'Level is a whole number from 1 to 999.' };
      args.z = z;
    }
    return { args: args };
  }

  // One lookup. Answers { data }, { error: sentence } or { gone: true } when this device is no longer paired.
  function opAsk(body) {
    op.loads++;
    refreshButton.classList.add('spin');
    return api('/api/operator', body).then(function (result) {
      if (result.status === 401) { showPair(UNPAIRED); return { gone: true }; }
      if (result.ok && isObj(result.data)) return { data: result.data };
      return { error: errorText(result, result.status === 429 ? 'Too many lookups from this phone. Wait a minute.'
        : result.ok ? 'The launcher sent an answer this page does not understand.'
        : 'The launcher answered with error ' + result.status + '.') };
    }, function () {
      return { error: unreachable() };
    }).then(function (answer) {
      if (!--op.loads && !busy) refreshButton.classList.remove('spin');
      return answer;
    });
  }

  function read(action, args) {
    var body = { region: op.region, action: action };
    if (args) body.args = args;
    return opAsk(body);
  }

  function errorLine(text) {
    var node = el('p', 'error', text);
    node.setAttribute('role', 'alert');
    return node;
  }

  // The error sentence sits in the row that was tapped; the next tap there clears it.
  function setError(holder, text) {
    if (holder.opError) { holder.opError.hidden = true; holder.opError.textContent = ''; }
    if (!text) return;
    if (!holder.opError) holder.opError = holder.appendChild(errorLine(''));
    holder.opError.textContent = text;
    holder.opError.hidden = false;
  }

  function waitLine(text) { return el('p', 'wait', text); }

  function fill(slot) {
    slot.textContent = '';
    for (var i = 1; i < arguments.length; i++) if (arguments[i]) slot.appendChild(arguments[i]);
    return slot;
  }

  function scrollNow() { return window.pageYOffset || 0; }
  function scrollPage(y) { if (typeof window.scrollTo === 'function') window.scrollTo(0, y || 0); }
  function current(button, on) { if (on) button.setAttribute('aria-current', 'page'); else button.removeAttribute('aria-current'); }

  function setOperator(on, device) {
    op.on = !!on;
    tabs.hidden = !op.on;
    if (op.on) boardView.classList.add('has-tabs'); else boardView.classList.remove('has-tabs');
    var name = str(device);
    opNote.textContent = 'The world logs each lookup and change under this phone\'s name' + (name ? ', ' + name : '') + '.';
    if (!op.on) return;
    // Mark this history entry, so the phone's Back button steps out of object views instead of leaving the page.
    try { if (window.history && window.history.replaceState) window.history.replaceState({ opDepth: 0 }, ''); } catch (e) { /* history is optional */ }
  }

  function resetOperator() {
    op.seq++;
    op.on = false; op.regions = null; op.region = ''; op.trail = []; op.home = null; op.opening = false; op.verbs = null;
    tabs.hidden = true;
    boardView.classList.remove('has-tabs');
    opView.textContent = '';
    showTab(false);
  }

  function showTab(operator) {
    var open = !!operator && op.on;
    if (open !== op.open) {
      if (op.open) op.opScroll = scrollNow(); else op.boardScroll = scrollNow();
    }
    var changed = open !== op.open;
    op.open = open;
    opPage.hidden = !open;
    boardPage.hidden = open;
    checked.hidden = open;
    current(tabBoard, !open);
    current(tabOp, open);
    if (open && !op.home) { buildHome(); loadRegions(); }
    if (changed) scrollPage(open ? op.opScroll : op.boardScroll);
  }

  // ---- Operator: region home (world, players, find) ----

  function buildHome() {
    var home = op.home = { node: el('div') };
    var regions = section('Region', 'h-op-region');
    home.chips = regions.appendChild(el('div', 'chips'));
    home.chips.setAttribute('role', 'group');
    home.chips.setAttribute('aria-labelledby', 'h-op-region');
    home.halt = regions.appendChild(el('div'));
    home.node.appendChild(regions);

    home.body = home.node.appendChild(el('div'));
    var world = section('World', 'h-op-world');
    home.world = world.appendChild(el('div'));
    home.body.appendChild(world);
    var players = section('Players', 'h-op-players');
    home.playersTitle = players.firstChild;
    home.players = players.appendChild(el('div'));
    home.body.appendChild(players);
    var verbs = section('Verbs', 'h-op-verbs');
    home.verbs = verbs.appendChild(el('div'));
    home.body.appendChild(verbs);
    home.body.appendChild(buildFind(home));
    home.body.hidden = true;
    showTop();
  }

  function loadRegions() {
    var home = op.home, seq = ++op.seq;
    if (!op.regions) fill(home.chips, waitLine('Loading regions...'));
    setError(home.halt, '');
    opAsk({}).then(function (answer) {
      if (answer.gone || seq !== op.seq) return;
      if (answer.error) {
        if (!op.regions) fill(home.chips);
        setError(home.halt, answer.error);
        return;
      }
      op.regions = things(answer.data.regions).filter(function (region) { return str(region.id); });
      if (!op.regions.length) { fill(home.chips, el('p', 'empty', 'This PC has no regions to look into.')); home.body.hidden = true; return; }
      var saved = '';
      try { saved = window.localStorage.getItem(REGION_KEY) || ''; } catch (e) { saved = ''; }
      var known = function (id) { return op.regions.some(function (region) { return str(region.id) === id; }); };
      if (!known(op.region)) {
        var open = op.regions.filter(function (region) { return !str(region.stopped); })[0];
        op.region = known(saved) ? saved : str((open || op.regions[0]).id);
      }
      showRegions();
      loadWorld();
    });
  }

  function regionNow() {
    return list(op.regions).filter(function (region) { return str(region.id) === op.region; })[0] || null;
  }
  function regionName() { var region = regionNow(); return region ? str(region.name) || str(region.id) : 'Region'; }

  function showRegions() {
    var chips = op.home.chips;
    chips.textContent = '';
    op.regions.forEach(function (region) {
      var id = str(region.id);
      var chip = el('button', 'chip' + (str(region.stopped) ? ' off' : ''));
      chip.type = 'button';
      if (str(region.stopped)) chip.appendChild(glyph('slash'));
      chip.appendChild(el('span', null, str(region.name) || id));
      chip.setAttribute('aria-pressed', id === op.region ? 'true' : 'false');
      chip.addEventListener('click', function () { pickRegion(id); });
      chips.appendChild(chip);
    });
  }

  function pickRegion(id) {
    if (id === op.region) return;
    op.region = id;
    op.seq++;
    op.opening = false;
    try { window.localStorage.setItem(REGION_KEY, id); } catch (e) { /* remembering is optional */ }
    showRegions();
    var home = op.home;
    fill(home.found);
    setError(home.findBox, '');
    loadWorld();
  }

  function loadWorld() {
    var home = op.home, seq = op.seq, region = regionNow();
    var stopped = region ? str(region.stopped) : '';
    fill(home.halt);
    home.halt.opError = null;
    home.body.hidden = !!stopped;
    if (stopped) {
      op.verbs = null;
      var banner = el('p', 'banner busy');
      banner.appendChild(glyph('slash'));
      banner.appendChild(el('span', null, stopped));
      home.halt.appendChild(banner);
      return;
    }
    fill(home.world, waitLine('Asking ' + regionName() + '...'));
    fill(home.players, waitLine('Loading players...'));
    home.playersTitle.textContent = 'Players';
    read('status').then(function (answer) {
      if (answer.gone || seq !== op.seq) return;
      if (answer.error || !isObj(answer.data.result)) { fill(home.world, errorLine(answer.error || NOT_UNDERSTOOD)); return; }
      fill(home.world, worldCard(answer.data.result));
    });
    read('players').then(function (answer) {
      if (answer.gone || seq !== op.seq) return;
      if (answer.error) { fill(home.players, errorLine(answer.error)); return; }
      var result = answer.data.result;
      var rows = Array.isArray(result) ? things(result)
        : isObj(result) ? things(result.players || result.results || result.list || Object.keys(result).map(function (key) { return result[key]; }))
        : null;
      if (!rows) { fill(home.players, errorLine(NOT_UNDERSTOOD)); return; }
      home.playersTitle.textContent = 'Players (' + rows.length + ')';
      if (!rows.length) { fill(home.players, el('p', 'empty', 'Nobody is connected.')); return; }
      var items = el('ul', 'rows');
      rows.forEach(function (player) { items.appendChild(playerRow(player)); });
      fill(home.players, items);
    });
    loadVerbs();
  }

  function worldCard(status) {
    var node = el('div', 'box');
    var facts = el('dl', 'facts plain-top');
    var map = isObj(status.map) ? show(status.map.title) : '';
    if (map) fact(facts, 'Map', map);
    [['Round time', status.round_duration], ['Players', status.players], ['Admins', status.admins],
      ['Season', status.season], ['Time of day', status.time_of_day]].forEach(function (pair) {
      if (show(pair[1])) fact(facts, pair[0], show(pair[1]));
    });
    var saving = isObj(status.persistence) ? status.persistence : {};
    if (saving.save_in_progress || saving.restart_busy) {
      fact(facts, 'Right now', function (cell) {
        if (saving.save_in_progress) cell.appendChild(pill('busy', 'arc', 'Saving'));
        if (saving.restart_busy) cell.appendChild(pill('busy', 'arc', 'Restarting'));
      });
    }
    if (!facts.firstChild) return el('p', 'empty', 'The world answered with no details.');
    node.appendChild(facts);
    return node;
  }

  // A tappable list row: name, a smaller line or two, marks, and a chevron. Without a target it is plain text.
  function row(target, name, subs, marks, label) {
    var item = el('li');
    var body = el(target ? 'button' : 'div', 'row');
    var main = el('span', 'row-main');
    main.appendChild(el('span', 'row-name', name));
    subs.forEach(function (sub) { if (sub && sub[1]) main.appendChild(el('span', 'row-sub' + (sub[0] ? ' mono' : ''), sub[1])); });
    if (marks && marks.length) {
      var line = el('span', 'row-marks');
      marks.forEach(function (mark) { line.appendChild(mark); });
      main.appendChild(line);
    }
    body.appendChild(main);
    if (target) {
      body.type = 'button';
      body.appendChild(el('span', 'row-go')).appendChild(glyph('next'));
      body.addEventListener('click', function () { openTarget(target, body, item); });
      if (label) body.setAttribute('aria-label', label);
    }
    item.appendChild(body);
    return item;
  }

  function thingRow(thing) {
    return row(targetOf(thing), objName(thing), [[1, str(thing.type)], [0, place(thing)]]);
  }

  function playerRow(player) {
    var mob = isObj(player.mob) ? player.mob : {};
    var key = str(player.key) || str(player.ckey) || 'Player';
    var marks = [];
    if (str(player.admin_rank)) marks.push(pill('info', 'dot', str(player.admin_rank)));
    if (player.stat === 2) marks.push(pill('bad', 'cross', 'Dead'));
    else if (player.stat === 1) marks.push(pill('busy', 'moon', 'Unconscious'));
    var illness = player.illness;
    if (str(illness) || (Array.isArray(illness) && illness.length) || (isObj(illness) && Object.keys(illness).length)) marks.push(pill('busy', 'alert', str(illness) || 'Ill'));
    if (typeof player.inactivity === 'number' && player.inactivity >= IDLE_DS) marks.push(pill('idle', 'ring', 'Idle ' + Math.round(player.inactivity / 600) + ' min'));
    if (player.agent_controlled) marks.push(pill('idle', 'box', 'Agent'));
    var where = [str(player.area), place(mob)].filter(Boolean).join(' - ');
    var health = typeof player.health === 'number' ? 'Health ' + show(player.health) : '';
    return row(playerTarget(player), str(mob.name) || key, [[0, str(mob.name) ? key : ''], [0, [where, health].filter(Boolean).join(' - ')]], marks);
  }

  // ---- Operator: find ----

  function field(box, id, label, attrs) {
    var wrap = el('div', 'field');
    var caption = el('label', null, label);
    caption.htmlFor = id;
    var input = el('input');
    input.id = id;
    input.type = 'text';
    input.autocomplete = 'off';
    input.spellcheck = false;
    input.setAttribute('autocapitalize', 'off');
    input.setAttribute('autocorrect', 'off');
    Object.keys(attrs).forEach(function (key) { input.setAttribute(key, attrs[key]); });
    input.value = '';
    wrap.appendChild(caption);
    wrap.appendChild(input);
    box.appendChild(wrap);
    input.wrap = wrap;
    return input;
  }

  function buildFind(home) {
    var node = section('Find', 'h-op-find');
    var form = el('form', 'box find');
    form.noValidate = true;
    var type = field(form, 'op-type', 'Type', { placeholder: '/obj/item', maxlength: '121', enterkeyhint: 'search', inputmode: 'url' });
    type.className = 'mono';
    var starters = el('div', 'chips small');
    starters.setAttribute('role', 'group');
    starters.setAttribute('aria-label', 'Common types');
    STARTERS.forEach(function (path) {
      var chip = el('button', 'chip mono', path);
      chip.type = 'button';
      chip.addEventListener('click', function () { type.value = path; setError(form, ''); type.focus(); });
      starters.appendChild(chip);
    });
    form.appendChild(starters);
    var pair = form.appendChild(el('div', 'pair-fields'));
    var name = field(pair, 'op-name', 'Name contains', { placeholder: 'Any', maxlength: '60', enterkeyhint: 'search' });
    var level = field(pair, 'op-level', 'Level', { placeholder: 'Any', maxlength: '3', inputmode: 'numeric', enterkeyhint: 'search' });
    var go = el('button', 'act go wide', 'Find');
    go.type = 'submit';
    form.appendChild(go);
    home.findBox = form;
    home.found = el('div', 'found');
    form.addEventListener('submit', function (event) {
      event.preventDefault();
      if (go.disabled) return;
      var asked = findArgs(type.value, name.value, level.value);
      setError(form, asked.error || '');
      if (asked.error) return;
      type.value = asked.args.type;
      var seq = op.seq;
      go.disabled = true;
      go.textContent = 'Finding...';
      read('find', asked.args).then(function (answer) {
        go.disabled = false;
        go.textContent = 'Find';
        if (answer.gone || seq !== op.seq) return;
        var result = answer.error ? null : answer.data.result;
        if (answer.error || !isObj(result)) { setError(form, answer.error || NOT_UNDERSTOOD); return; }
        showFound(home.found, things(result.results), result);
      });
    });
    node.appendChild(form);
    node.appendChild(home.found);
    return node;
  }

  function showFound(slot, results, result) {
    fill(slot);
    if (!results.length) { slot.appendChild(el('p', 'empty', 'Nothing found.')); live.textContent = 'Nothing found.'; return; }
    var note = result.scan_capped ? 'The search stopped early, so there may be more. Narrow the type, name or level.'
      : result.limited ? 'Showing the first ' + results.length + '. Narrow the type, name or level to see others.' : '';
    slot.appendChild(el('p', 'hint count', results.length + ' found'));
    var items = el('ul', 'rows');
    results.forEach(function (thing) { items.appendChild(thingRow(thing)); });
    slot.appendChild(items);
    if (note) slot.appendChild(el('p', 'hint', note));
    live.textContent = results.length + ' found.';
  }

  // ---- Operator: object views and the trail back ----

  function showTop() {
    var top = op.trail.length ? op.trail[op.trail.length - 1] : op.home;
    fill(opView, top ? top.node : null);
    if (top && top.crumbs) top.crumbs.scrollLeft = top.crumbs.scrollWidth || 0; // a long trail shows its end, where you are
  }

  function hist() { return window.history && typeof window.history.pushState === 'function' ? window.history : null; }

  // Looks the target up first; the page moves on only when the world answered, so an error stays beside the tap.
  function openTarget(target, button, holder) {
    if (op.opening || !target) return;
    op.opening = true;
    setError(holder, '');
    button.setAttribute('aria-busy', 'true');
    var seq = op.seq;
    read('inspect', { target: target }).then(function (answer) {
      button.removeAttribute('aria-busy');
      op.opening = false;
      if (answer.gone || seq !== op.seq) return;
      if (answer.error || !isObj(answer.data.result)) { setError(holder, answer.error || NOT_UNDERSTOOD); return; }
      var view = { target: target, node: el('div'), from: button, scroll: 0, name: objName(answer.data.result) };
      if (op.trail.length) op.trail[op.trail.length - 1].scroll = scrollNow(); else op.homeScroll = scrollNow();
      op.trail.push(view);
      try { if (hist()) hist().pushState({ opDepth: op.trail.length }, ''); } catch (e) { /* history is optional */ }
      fillView(view, answer.data.result);
      showTop();
      scrollPage(0);
      view.title.focus({ preventScroll: true });
      live.textContent = 'Showing ' + view.name + '.';
      loadValues(view);
    });
  }

  // Back to the view at this depth (0 is the region home). The browser's own Back does the same through popstate.
  function goTo(depth) {
    if (depth >= op.trail.length) return;
    var steps = op.trail.length - depth, state = hist() && hist().state;
    if (state && state.opDepth === op.trail.length) {
      if (!op.leaving) { op.leaving = true; hist().go(-steps); }
      return;
    }
    cut(depth);
  }

  function cut(depth) {
    if (depth >= op.trail.length) return;
    var from = op.trail[depth].from;
    if (ask && (ask.change || ask.verb)) dropAsk(); // the phone's Back button left the object a change or a verb was being confirmed on
    op.trail.length = depth;
    op.opening = false;
    showTop();
    scrollPage(depth ? op.trail[depth - 1].scroll : op.homeScroll);
    if (from && typeof from.focus === 'function') from.focus({ preventScroll: true });
  }

  function trailNav(view) {
    var nav = el('nav', 'trail');
    nav.setAttribute('aria-label', 'Trail');
    var at = op.trail.indexOf(view);
    var back = el('button', 'act trail-back');
    back.type = 'button';
    back.appendChild(glyph('back'));
    back.appendChild(el('span', null, 'Back'));
    back.addEventListener('click', function () { goTo(at); });
    nav.appendChild(back);
    var crumbs = el('ol', 'crumbs');
    [regionName()].concat(op.trail.slice(0, at + 1).map(function (entry) { return entry.name; })).forEach(function (name, depth) {
      var item = el('li');
      if (depth > at) {
        var here = el('span', 'crumb here', name);
        here.setAttribute('aria-current', 'page');
        item.appendChild(here);
      } else {
        var crumb = el('button', 'crumb', name);
        crumb.type = 'button';
        crumb.addEventListener('click', function () { goTo(depth); });
        item.appendChild(crumb);
      }
      crumbs.appendChild(item);
    });
    nav.appendChild(crumbs);
    view.crumbs = crumbs;
    return nav;
  }

  // A value that opens another object when tapped.
  function thingLink(thing, holder) {
    var target = targetOf(thing), name = objName(thing), type = str(thing.type);
    var node = el(target ? 'button' : 'span', target ? 'link' : 'v-thing');
    node.appendChild(el('span', 'link-name', name));
    if (type && type !== name) node.appendChild(el('span', 'link-sub mono', type));
    if (target) {
      node.type = 'button';
      node.addEventListener('click', function () { openTarget(target, node, holder); });
    }
    return node;
  }

  function fillView(view, data) {
    var node = fill(view.node);
    node.appendChild(trailNav(view));
    view.name = objName(data);
    view.problem = node.appendChild(el('div'));

    var card = el('div', 'card ' + (data.stat === 2 ? 'bad' : data.stat === 1 ? 'busy' : 'info'));
    var head = el('div', 'card-head');
    view.title = el('h3', null, view.name);
    view.title.tabIndex = -1;
    head.appendChild(view.title);
    if (data.stat === 2) head.appendChild(pill('bad', 'cross', 'Dead'));
    else if (data.stat === 1) head.appendChild(pill('busy', 'moon', 'Unconscious'));
    card.appendChild(head);
    if (str(data.type)) card.appendChild(el('p', 'run-text mono', str(data.type)));
    if (str(data.desc)) card.appendChild(el('p', 'desc', str(data.desc)));

    var facts = el('dl', 'facts');
    var isTurf = /^\/turf(\/|$)/.test(str(data.type));
    var where = place(data), tile = turfTarget(data);
    if (where) {
      fact(facts, 'Location', function (cell) {
        if (!tile || isTurf) { cell.textContent = where; return; }
        var link = el('button', 'link', where);
        link.type = 'button';
        link.setAttribute('aria-label', 'Map tile ' + where);
        link.addEventListener('click', function () { openTarget(tile, link, cell); });
        cell.appendChild(link);
      });
    }
    var area = isObj(data.area) ? objName(data.area) : show(data.area);
    if (area) fact(facts, 'Area', area);
    // On a map tile the Location line already leads to it; "Inside" is for things carried or stored in something.
    if (isObj(data.loc) && !/^\/(turf|area)(\/|$)/.test(str(data.loc.type))) {
      fact(facts, 'Inside', function (cell) { cell.appendChild(thingLink(data.loc, cell)); });
    }
    if (str(data.ckey)) fact(facts, 'Player', str(data.ckey));
    if (typeof data.health === 'number') {
      fact(facts, 'Health', show(data.health) + (typeof data.max_health === 'number' ? ' of ' + show(data.max_health) : ''));
    }
    if (data.density != null) fact(facts, 'Solid', data.density ? 'Yes' : 'No');
    if (str(data.ref)) fact(facts, 'Reference', function (cell) { cell.appendChild(el('span', 'mono', str(data.ref))); });
    if (facts.firstChild) card.appendChild(facts);
    node.appendChild(card);
    view.lookable = /^\/(mob|obj|turf)(\/|$)/.test(str(data.type));
    view.lookSlot = node.appendChild(el('div'));
    showLook(view);
    view.runSlot = node.appendChild(el('div'));
    showRunHere(view);

    var inside = things(data.contents);
    var total = typeof data.contents_len === 'number' ? data.contents_len : inside.length;
    var contents = section('Contents (' + total + ')', 'h-op-contents');
    if (inside.length) {
      var items = el('ul', 'rows');
      inside.forEach(function (thing) { items.appendChild(thingRow(thing)); });
      contents.appendChild(items);
      if (total > inside.length) contents.appendChild(el('p', 'hint', 'Showing the first ' + inside.length + ' of ' + total + '.'));
    } else {
      contents.appendChild(el('p', 'empty', total ? 'The world did not list them.' : 'Nothing inside.'));
    }
    node.appendChild(contents);

    var values = section('Values', 'h-op-values');
    view.values = values.appendChild(el('div'));
    node.appendChild(values);
  }

  function loadValues(view) {
    var seq = op.seq;
    fill(view.values, waitLine('Loading values...'));
    read('get_vars', { target: view.target }).then(function (answer) {
      if (answer.gone || seq !== op.seq || op.trail.indexOf(view) < 0) return;
      var result = answer.error ? null : answer.data.result;
      if (answer.error || !isObj(result) || !isObj(result.vars)) { fill(view.values, errorLine(answer.error || NOT_UNDERSTOOD)); return; }
      view.editing = null;
      showValues(view, result.vars);
    });
  }

  function reloadView(view) {
    var seq = op.seq;
    setError(view.problem, '');
    read('inspect', { target: view.target }).then(function (answer) {
      if (answer.gone || seq !== op.seq || op.trail[op.trail.length - 1] !== view) return;
      if (answer.error || !isObj(answer.data.result)) { setError(view.problem, answer.error || NOT_UNDERSTOOD); return; }
      fillView(view, answer.data.result);
      live.textContent = view.name + ' updated.';
      loadValues(view);
    });
  }

  function valueNode(value, holder, nested) {
    if (value == null) return el('span', 'v-none', 'null');
    if (typeof value === 'number' || typeof value === 'boolean') return el('span', 'v-num', String(value));
    if (typeof value === 'string') return value ? el('span', 'v-str', '"' + value + '"') : el('span', 'v-none', '""');
    if (Array.isArray(value)) value = { list_len: value.length, list: value };
    if (isList(value)) return listNode(value, holder, nested);
    if (isThing(value)) return thingLink(value, holder);
    if (typeof value.type === 'string') return el('span', 'v-type mono', value.type);
    var text = '';
    try { text = JSON.stringify(value); } catch (e) { text = ''; }
    return el('span', 'v-str', text.length > 200 ? text.slice(0, 200) + '...' : text);
  }

  function listNode(value, holder, nested) {
    var plain = list(value.list), pairs = list(value.assoc), count = value.list_len;
    var title = count ? 'List of ' + count : 'Empty list';
    var shown = plain.length + pairs.length;
    if (!shown || nested) return el('span', 'v-none', title);
    var node = el('details', 'v-list');
    node.appendChild(el('summary', null, title));
    var items = el('ol', 'v-items');
    plain.forEach(function (entry) { items.appendChild(el('li')).appendChild(valueNode(entry, holder, true)); });
    pairs.forEach(function (pair) {
      var item = items.appendChild(el('li'));
      item.appendChild(valueNode(list(pair)[0], holder, true));
      item.appendChild(el('span', 'v-eq', '='));
      item.appendChild(valueNode(list(pair)[1], holder, true));
    });
    node.appendChild(items);
    if (value.truncated || shown < count) node.appendChild(el('p', 'hint', 'Showing the first ' + shown + ' of ' + count + '.'));
    node.open = shown <= 3;
    return node;
  }

  function showValues(view, vars) {
    var slot = view.values;
    var names = Object.keys(vars).sort(function (a, b) { return a.toLowerCase() < b.toLowerCase() ? -1 : a.toLowerCase() > b.toLowerCase() ? 1 : 0; });
    if (!names.length) { fill(slot, el('p', 'empty', 'No values.')); return; }
    var filter = el('input', 'filter');
    filter.type = 'search';
    filter.autocomplete = 'off';
    filter.spellcheck = false;
    filter.setAttribute('autocapitalize', 'off');
    filter.setAttribute('autocorrect', 'off');
    filter.setAttribute('enterkeyhint', 'search');
    filter.setAttribute('placeholder', 'Filter by name or value');
    filter.setAttribute('aria-label', 'Filter values by name or value');
    filter.value = '';
    var count = el('p', 'hint count');
    count.setAttribute('role', 'status');
    var items = el('ul', 'rows vals');
    var none = el('p', 'empty', 'No value matches.');
    var rows = view.entries = names.map(function (name) {
      var item = el('li', 'val');
      var line = item.appendChild(el('div', 'val-row'));
      var main = line.appendChild(el('div', 'val-main'));
      main.appendChild(el('span', 'val-name mono', name));
      var entry = { node: item, name: name, cell: main.appendChild(el('div', 'val-v')), form: null };
      entry.edit = line.appendChild(el('button', 'val-edit'));
      entry.edit.type = 'button';
      entry.edit.appendChild(glyph('pencil'));
      entry.edit.setAttribute('aria-label', 'Change ' + name);
      entry.edit.setAttribute('aria-expanded', 'false');
      entry.edit.addEventListener('click', function () { toggleEditor(view, entry); });
      entry.box = item.appendChild(el('div'));
      entry.result = item.appendChild(el('div', 'val-result'));
      entry.result.hidden = true;
      drawValue(entry, vars[name]);
      items.appendChild(item);
      return entry;
    });
    function apply() {
      var words = str(filter.value).toLowerCase().split(/\s+/).filter(Boolean), kept = 0;
      rows.forEach(function (entry) {
        var match = words.every(function (word) { return entry.words.indexOf(word) >= 0; });
        entry.node.hidden = !match;
        if (match) kept++;
      });
      count.textContent = words.length ? kept + ' of ' + rows.length + ' values' : rows.length + ' values';
      none.hidden = kept > 0;
      items.hidden = !kept;
    }
    filter.addEventListener('input', apply);
    apply();
    fill(slot, filter, count, items, none);
  }

  // ---- Operator: change one plain value (ask, confirm in the sheet, then the receipt in the row) ----

  // Names the launcher never sets from a phone; their rows get no pencil.
  var NEVER_SET = ['ckey', 'key', 'client', 'computer_id', 'address', 'lastKnownIP', 'holder', 'vars', 'type', 'parent_type',
    'tag', 'gc_destroyed', 'loc', 'locs', 'contents', 'x', 'y', 'z', 'token', 'password'];
  var VAR = /^[A-Za-z_][A-Za-z0-9_]{0,63}$/, NUMBER = /^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?$/i, CONTROL = /[\u0000-\u001f\u007f-\u009f]/;
  var MAX_TEXT = 200, MAX_NUMBER = 1e15;
  var KINDS = [['number', 'Number'], ['text', 'Text'], ['nothing', 'Nothing']];

  // number, text or nothing for a value the phone can change; '' for objects, lists and text it could not type back.
  function kindOf(value) {
    if (value == null) return 'nothing';
    if (typeof value === 'number') return isFinite(value) ? 'number' : '';
    return typeof value === 'string' && value.length <= MAX_TEXT && !CONTROL.test(value) ? 'text' : '';
  }
  function canChange(name, value) { return VAR.test(name) && NEVER_SET.indexOf(name) < 0 && !!kindOf(value); }

  // What to send as the new value, or the sentence that says what to fix.
  function newValue(kind, text) {
    if (kind === 'nothing') return { value: null };
    if (kind === 'text') {
      text = String(text == null ? '' : text);
      if (text.length > MAX_TEXT) return { error: 'Text can be ' + MAX_TEXT + ' characters at most.' };
      if (CONTROL.test(text)) return { error: 'Text cannot have line breaks.' };
      return { value: text };
    }
    var typed = str(text).replace(',', '.');
    var number = NUMBER.test(typed) ? Number(typed) : NaN;
    if (!isFinite(number)) return { error: 'Type a number, such as 7 or -0.5.' };
    if (Math.abs(number) > MAX_NUMBER) return { error: 'That number is too large.' };
    return { value: number };
  }

  function drawValue(entry, value) {
    entry.value = value;
    entry.words = (entry.name + ' ' + valueText(value)).toLowerCase();
    fill(entry.cell, valueNode(value, entry.node, false));
    entry.edit.hidden = !canChange(entry.name, value);
  }

  function closeEditor(view) {
    var entry = view.editing;
    view.editing = null;
    if (!entry) return;
    entry.form = null;
    fill(entry.box);
    entry.edit.setAttribute('aria-expanded', 'false');
  }

  function toggleEditor(view, entry) {
    if (ask || (entry.form && entry.form.asking)) return;
    var open = view.editing === entry;
    closeEditor(view);
    if (open) return;
    if (!canChange(entry.name, entry.value)) return;
    setError(entry.node, '');
    fill(entry.result).hidden = true;

    var form = entry.form = { node: el('form', 'edit'), kind: kindOf(entry.value), asking: false, again: false };
    form.node.noValidate = true;
    var kinds = form.node.appendChild(el('div', 'chips small'));
    kinds.setAttribute('role', 'group');
    kinds.setAttribute('aria-label', 'Kind of value');
    var chips = KINDS.map(function (kind) {
      var chip = kinds.appendChild(el('button', 'chip', kind[1]));
      chip.type = 'button';
      chip.addEventListener('click', function () { pick(kind[0]); form.input.focus(); });
      return chip;
    });
    form.input = field(form.node, 'op-new-value', 'New value for ' + entry.name, { maxlength: String(MAX_TEXT), enterkeyhint: 'done' });
    form.input.value = entry.value == null ? '' : String(entry.value);
    form.none = form.node.appendChild(el('p', 'hint', 'Nothing clears the value. It is not the same as 0 or empty text.'));
    var acts = form.node.appendChild(el('div', 'edit-acts'));
    form.cancel = acts.appendChild(el('button', 'act', 'Cancel'));
    form.cancel.type = 'button';
    form.go = acts.appendChild(el('button', 'act go', 'Change'));
    form.go.type = 'submit';

    function fresh() { // what was typed changed, so an earlier complaint no longer applies
      setError(form.node, '');
      if (form.again) { form.again = false; form.go.textContent = 'Change'; }
    }
    function pick(kind) {
      form.kind = kind;
      KINDS.forEach(function (each, at) { chips[at].setAttribute('aria-pressed', each[0] === kind ? 'true' : 'false'); });
      form.input.wrap.hidden = kind === 'nothing';
      form.none.hidden = kind !== 'nothing';
      form.input.className = kind === 'number' ? 'mono' : '';
      fresh();
    }
    pick(form.kind);
    form.input.addEventListener('input', fresh);
    form.cancel.addEventListener('click', function () { if (form.asking) return; closeEditor(view); entry.edit.focus({ preventScroll: true }); });
    form.node.addEventListener('submit', function (event) { event.preventDefault(); askChange(view, entry, form); });

    view.editing = entry;
    entry.edit.setAttribute('aria-expanded', 'true');
    fill(entry.box, form.node);
    if (form.kind === 'nothing') chips[2].focus({ preventScroll: true });
    else { form.input.focus({ preventScroll: true }); if (typeof form.input.select === 'function') form.input.select(); }
  }

  // Asks the launcher for the change. It reads the value now and answers with the question to confirm.
  function askChange(view, entry, form) {
    if (form.asking || asking || ask) return;
    var next = newValue(form.kind, form.input.value);
    if (!next.error && next.value === entry.value) next = { error: 'It already has that value.' };
    setError(form.node, next.error || '');
    if (next.error) { if (form.kind !== 'nothing') form.input.focus(); return; }
    var seq = op.seq;
    asking = form.asking = true;
    form.go.disabled = true;
    form.go.textContent = 'Asking...';
    opAsk({ action: 'change', region: op.region, target: view.target, name: entry.name, value: next.value }).then(function (answer) {
      asking = form.asking = false;
      form.go.disabled = false;
      form.go.textContent = form.again ? 'Ask again' : 'Change';
      if (answer.gone || seq !== op.seq || entry.form !== form || op.trail[op.trail.length - 1] !== view) return;
      if (answer.error || !/^[0-9a-f]{64}$/.test(str(answer.data.confirmation))) {
        setError(form.node, (answer.error || 'The launcher sent an answer this page does not understand.') + ' Nothing was changed.');
        return;
      }
      form.again = false;
      form.go.textContent = 'Change';
      openChange(view, entry, answer.data);
    });
  }

  function openChange(view, entry, data) {
    var seconds = typeof data.expiresIn === 'number' && data.expiresIn > 0 ? data.expiresIn : 60;
    var question = str(data.question) || 'Change ' + entry.name + ' on ' + view.name + '?';
    ask = { token: str(data.confirmation), label: 'Change ' + entry.name, where: view.name, key: null, until: Date.now() + seconds * 1000,
      sending: false, tried: false, plain: false, timer: null, change: { view: view, entry: entry } };
    if (typeof sheet.showModal !== 'function') { // a browser without <dialog>: its own confirm box asks instead
      ask.plain = true;
      if (window.confirm(question)) send(); else ask = null;
      return;
    }
    showSheet(question, 'Confirm', data.caution, str(data.before), str(data.after));
  }

  function changeShown(change) { return op.trail.indexOf(change.view) >= 0 && list(change.view.entries).indexOf(change.entry) >= 0; }

  function focusChange(change) {
    var form = change.entry.form;
    (form ? form.go : change.entry.edit).focus({ preventScroll: true });
  }

  // The confirmation ran out or was replaced: the editor stays open with what was typed, ready to ask again.
  function changeExpired(change) {
    var form = change.entry.form;
    if (form) { form.again = true; form.go.textContent = 'Ask again'; }
    changeError(change, 'That confirmation has expired, so nothing was changed.');
  }

  function changeError(change, text) {
    if (!changeShown(change)) { trouble(text); return; }
    var form = change.entry.form;
    setError(form ? form.node : change.entry.node, text);
    live.textContent = text;
  }

  // The answer never arrived and the confirmation is gone, so only looking again can tell.
  function changeUnsure(change, reason) {
    showResult(change, { result: 'unknown', label: 'Set ' + change.entry.name, message: reason + ' It is not known whether ' + change.entry.name + ' was changed.' });
  }

  function changeDone(change, receipt) {
    showResult(change, keepReceipt(receipt) || receipt);
  }

  var RESULT_TEXT = { done: 'Changed.', refused: 'Not changed.', running: 'Sent. Waiting for the result.', unknown: 'It is not known whether it changed.' };

  // The receipt, in the row it is about. Done reads the value again; anything else keeps the old value and offers to look.
  function showResult(change, receipt) {
    var view = change.view, entry = change.entry;
    if (!changeShown(change)) { tell(receipt); return; }
    var result = RESULT[receipt.result] ? receipt.result : 'unknown';
    var message = str(receipt.message) || RESULT_TEXT[result] || RESULT_TEXT.unknown;
    if (view.editing === entry) closeEditor(view);
    setError(entry.node, '');
    var slot = fill(entry.result, pill(RESULT[result][0], RESULT[result][1], RESULT[result][2]), el('p', null, message));
    slot.hidden = false;
    live.textContent = (str(receipt.label) || 'Change') + ': ' + RESULT[result][2] + '. ' + message;
    if (result === 'done') { reread(view, entry, null); entry.edit.focus({ preventScroll: true }); return; }
    var look = slot.appendChild(el('button', 'act', 'Look again'));
    look.type = 'button';
    look.addEventListener('click', function () { reread(view, entry, look); });
    look.focus({ preventScroll: true });
  }

  // Reads this one value again and redraws its row.
  function reread(view, entry, button) {
    if (entry.reading) return;
    entry.reading = true;
    var seq = op.seq;
    if (button) { button.disabled = true; button.textContent = 'Looking...'; }
    setError(entry.node, '');
    read('get_vars', { target: view.target, names: [entry.name] }).then(function (answer) {
      entry.reading = false;
      if (button) { button.disabled = false; button.textContent = 'Look again'; }
      if (answer.gone || seq !== op.seq || !changeShown({ view: view, entry: entry })) return;
      var result = answer.error ? null : answer.data.result;
      var vars = isObj(result) && isObj(result.vars) ? result.vars : null;
      if (!vars || !Object.prototype.hasOwnProperty.call(vars, entry.name)) {
        setError(entry.node, (answer.error || NOT_UNDERSTOOD) + ' The value shown may be out of date.');
        return;
      }
      drawValue(entry, vars[entry.name]);
      if (!button) return;
      // The old result no longer describes what is shown.
      fill(entry.result).hidden = true;
      live.textContent = entry.name + ' updated.';
      (entry.edit.hidden ? view.title : entry.edit).focus({ preventScroll: true });
    });
  }

  // ---- Operator: admin verbs from the PC's list (ask, confirm in the sheet, then the receipt under the verb) ----

  var ARG_LABEL = { target: 'Target', number: 'Number', text: 'Text' };
  var ARG_WORDS = { target: 'a target', number: 'a number', text: 'text' };
  var VERB_TEXT = { done: 'Done.', refused: 'Not run.', failed: 'It failed.', running: 'Sent. Waiting for the result.', unknown: 'It is not known whether it ran.' };
  var BAD_TARGET = 'Type a player as ckey:name, a map tile as turf:x,y,z or an object reference such as [0x2000017].';

  // The verbs this page can ask for: a plain name and up to four arguments of a kind it knows.
  function verbList(value) {
    return things(value).filter(function (verb) {
      return VAR.test(str(verb.verb)) && list(verb.args).length <= 4 && list(verb.args).every(function (kind) { return typeof kind === 'string' && !!ARG_LABEL[kind]; });
    }).map(function (verb) { return { verb: str(verb.verb), label: str(verb.label) || str(verb.verb), args: list(verb.args).slice() }; });
  }

  function targets(verb) { return verb.args.filter(function (kind) { return kind === 'target'; }).length; }

  function loadVerbs() {
    var home = op.home, seq = op.seq;
    op.verbs = null;
    home.verbScope = null;
    fill(home.verbs, waitLine('Loading verbs...'));
    op.trail.forEach(showRunHere);
    read('verbs').then(function (answer) {
      if (answer.gone || seq !== op.seq) return;
      if (answer.error || !Array.isArray(answer.data.verbs)) {
        fill(home.verbs, errorLine(answer.error || 'The launcher sent an answer this page does not understand.'));
        return;
      }
      op.verbs = verbList(answer.data.verbs);
      showVerbs();
      op.trail.forEach(showRunHere);
    });
  }

  // The region's list: one row a verb, its form and its last result under it.
  function showVerbs() {
    var home = op.home;
    if (!op.verbs.length) {
      fill(home.verbs, el('p', 'empty', 'The PC owner chooses which verbs a phone may run, in the launcher\'s Phone panel.'));
      return;
    }
    var scope = home.verbScope = { target: null, view: null, open: null };
    var items = el('ul', 'rows');
    op.verbs.forEach(function (verb) {
      var item = items.appendChild(el('li'));
      var button = item.appendChild(el('button', 'row'));
      button.type = 'button';
      var main = button.appendChild(el('span', 'row-main'));
      main.appendChild(el('span', 'row-name', verb.label));
      main.appendChild(el('span', 'row-sub mono', verb.verb));
      if (verb.args.length) main.appendChild(el('span', 'row-sub', 'Asks for ' + verb.args.map(function (kind) { return ARG_WORDS[kind]; }).join(', ')));
      button.appendChild(el('span', 'row-go')).appendChild(glyph('next'));
      var run = { verb: verb, scope: scope, node: item, button: button, box: item.appendChild(el('div', 'verb-box')), result: item.appendChild(el('div', 'val-result verb-result')), form: null, asking: false };
      run.result.hidden = true;
      button.addEventListener('click', function () { pickVerb(run); });
    });
    fill(home.verbs, items);
  }

  // On an object: the verbs that take one target, with this object as that target.
  function showRunHere(view) {
    if (!view.runSlot) return;
    view.verbScope = null;
    var verbs = list(op.verbs).filter(function (verb) { return targets(verb) === 1; });
    if (!verbs.length) { fill(view.runSlot); return; }
    var scope = view.verbScope = { target: view.target, view: view, open: null };
    var part = section('Run on this', 'h-op-run');
    part.className = 'run-here';
    var chips = part.appendChild(el('div', 'chips small'));
    chips.setAttribute('role', 'group');
    chips.setAttribute('aria-labelledby', 'h-op-run');
    var notes = part.appendChild(el('div', 'verb-note'));
    var box = part.appendChild(el('div', 'verb-here'));
    var result = part.appendChild(el('div', 'val-result verb-result'));
    result.hidden = true;
    verbs.forEach(function (verb) {
      var chip = chips.appendChild(el('button', 'chip', verb.label));
      chip.type = 'button';
      chip.setAttribute('aria-label', 'Run ' + verb.label + ' on ' + view.name);
      var run = { verb: verb, scope: scope, node: notes, button: chip, box: box, result: result, form: null, asking: false };
      chip.addEventListener('click', function () { pickVerb(run); });
    });
    fill(view.runSlot, part);
  }

  function verbShown(run) {
    var scope = run.scope;
    return scope.view ? op.trail.indexOf(scope.view) >= 0 && scope.view.verbScope === scope : !!op.home && op.home.verbScope === scope;
  }

  function closeVerb(scope) {
    var run = scope.open;
    scope.open = null;
    if (!run) return;
    run.form = null;
    fill(run.box);
    run.button.setAttribute('aria-expanded', 'false');
  }

  // What to send for one argument, or the sentence that says what to fix.
  function verbArg(kind, text) {
    if (kind === 'number') return newValue('number', text);
    if (kind === 'text') {
      if (!str(text)) return { error: 'Type some text.' };
      return newValue('text', text);
    }
    var typed = str(text);
    if (REF.test(typed)) return { value: typed };
    var lower = typed.toLowerCase().replace(/\s+/g, '');
    if (lower.indexOf('ckey:') === 0 && CKEY.test(lower.slice(5))) return { value: lower };
    var at = /^turf:(\d{1,4}),(\d{1,4}),(\d{1,3})$/.exec(lower);
    if (at && whole(Number(at[1]), 9999) && whole(Number(at[2]), 9999) && whole(Number(at[3]), 999)) {
      return { value: 'turf:' + Number(at[1]) + ',' + Number(at[2]) + ',' + Number(at[3]) };
    }
    return { error: BAD_TARGET };
  }

  // A tap on a verb: straight to the question when there is nothing to type, else its form. A second tap closes the form.
  function pickVerb(run) {
    if (ask || asking || run.asking) return;
    var scope = run.scope, verb = run.verb, open = scope.open === run;
    if (scope.open && scope.open.form && scope.open.form.asking) return;
    closeVerb(scope);
    if (open) return;
    setError(run.node, '');
    fill(run.result).hidden = true;
    var typed = verb.args.filter(function (kind) { return !(kind === 'target' && scope.target); });
    if (!typed.length) { askVerb(run, verb.args.map(function () { return scope.target; })); return; }

    var form = run.form = { node: el('form', 'edit'), inputs: [], asking: false, again: false };
    form.node.noValidate = true;
    form.node.setAttribute('aria-label', verb.label);
    if (scope.target) form.node.appendChild(el('p', 'hint', verb.label + ' runs on ' + scope.view.name + '.'));
    var seen = {};
    verb.args.forEach(function (kind, at) {
      if (kind === 'target' && scope.target) { form.inputs.push(null); return; }
      seen[kind] = (seen[kind] || 0) + 1;
      var many = typed.filter(function (each) { return each === kind; }).length > 1;
      var label = ARG_LABEL[kind] + (many ? ' ' + seen[kind] : '');
      var input = field(form.node, 'op-verb-arg-' + at, label, kind === 'target' ? { placeholder: 'ckey:name or turf:x,y,z', maxlength: '40', enterkeyhint: 'done' }
        : kind === 'number' ? { maxlength: '24', inputmode: 'decimal', enterkeyhint: 'done' } : { maxlength: String(MAX_TEXT), enterkeyhint: 'done' });
      if (kind !== 'text') input.className = 'mono';
      input.label = label;
      input.addEventListener('input', fresh);
      form.inputs.push(input);
      if (kind === 'target') {
        form.node.appendChild(el('p', 'hint', 'A player as ckey:name or a map tile as turf:x,y,z.'
          + (targets(verb) === 1 ? ' For an object, open it and choose ' + verb.label + ' under Run on this.' : '')));
      }
    });
    var acts = form.node.appendChild(el('div', 'edit-acts'));
    form.cancel = acts.appendChild(el('button', 'act', 'Cancel'));
    form.cancel.type = 'button';
    form.go = acts.appendChild(el('button', 'act go', 'Run'));
    form.go.type = 'submit';
    function fresh() { // what was typed changed, so an earlier complaint no longer applies
      setError(form.node, '');
      if (form.again) { form.again = false; form.go.textContent = 'Run'; }
    }
    form.cancel.addEventListener('click', function () { if (form.asking) return; closeVerb(scope); run.button.focus({ preventScroll: true }); });
    form.node.addEventListener('submit', function (event) {
      event.preventDefault();
      if (form.asking || asking || ask) return;
      var args = [], wrong = null, bad = null;
      verb.args.forEach(function (kind, at) {
        var input = form.inputs[at];
        if (!input) { args.push(scope.target); return; }
        var next = verbArg(kind, input.value);
        if (next.error && !wrong) { wrong = (typed.length > 1 ? input.label + ': ' : '') + next.error; bad = input; }
        args.push(next.value);
      });
      setError(form.node, wrong || '');
      if (wrong) { bad.focus(); return; }
      askVerb(run, args);
    });
    scope.open = run;
    run.button.setAttribute('aria-expanded', 'true');
    fill(run.box, form.node);
    var first = form.inputs.filter(Boolean)[0];
    first.focus({ preventScroll: true });
  }

  // Asks the launcher to run the verb. It checks the verb and its arguments and answers with the question to confirm.
  function askVerb(run, args) {
    var form = run.form;
    if (asking || ask || run.asking) return;
    var seq = op.seq;
    asking = run.asking = true;
    if (form) { form.asking = true; form.go.disabled = true; form.go.textContent = 'Asking...'; }
    else run.button.setAttribute('aria-busy', 'true');
    opAsk({ action: 'run-verb', region: op.region, verb: run.verb.verb, args: args }).then(function (answer) {
      asking = run.asking = false;
      if (form) { form.asking = false; form.go.disabled = false; form.go.textContent = form.again ? 'Ask again' : 'Run'; }
      else run.button.removeAttribute('aria-busy');
      if (answer.gone || seq !== op.seq || run.form !== form || !verbShown(run)) return;
      if (answer.error || !/^[0-9a-f]{64}$/.test(str(answer.data.confirmation))) {
        verbError(run, (answer.error || 'The launcher sent an answer this page does not understand.') + ' Nothing was run.');
        return;
      }
      if (form) { form.again = false; form.go.textContent = 'Run'; }
      openVerb(run, answer.data);
    });
  }

  function openVerb(run, data) {
    var seconds = typeof data.expiresIn === 'number' && data.expiresIn > 0 ? data.expiresIn : 60;
    var question = str(data.question) || 'Run ' + run.verb.label + ' in ' + regionName() + '?';
    ask = { token: str(data.confirmation), label: run.verb.label, where: regionName(), key: null, until: Date.now() + seconds * 1000,
      sending: false, tried: false, plain: false, timer: null, verb: run };
    if (typeof sheet.showModal !== 'function') { // a browser without <dialog>: its own confirm box asks instead
      ask.plain = true;
      if (window.confirm(question)) send(); else ask = null;
      return;
    }
    showSheet(question, 'Run', data.caution);
  }

  function focusVerb(run) {
    (run.form ? run.form.go : run.button).focus({ preventScroll: true });
  }

  // The confirmation ran out or was replaced: an open form keeps what was typed, ready to ask again.
  function verbExpired(run) {
    var form = run.form;
    if (form) { form.again = true; form.go.textContent = 'Ask again'; }
    verbError(run, 'That confirmation has expired, so nothing was run.' + (form ? '' : ' Tap ' + run.verb.label + ' to ask again.'));
  }

  function verbError(run, text) {
    if (!verbShown(run)) { trouble(text); return; }
    setError(run.form ? run.form.node : run.node, text);
    live.textContent = text;
  }

  // The answer never arrived and the confirmation is gone, so only the PC can tell.
  function verbUnsure(run, reason) {
    showVerbResult(run, { result: 'unknown', label: 'Run ' + run.verb.label, message: reason + ' It is not known whether ' + run.verb.label + ' ran. Check Recent actions, or on the PC.' });
  }

  function verbDone(run, receipt) {
    showVerbResult(run, keepReceipt(receipt) || receipt);
  }

  // The receipt, under the verb it is about: what ran, how it ended and what the world said.
  function showVerbResult(run, receipt) {
    if (!verbShown(run)) { tell(receipt); return; }
    var scope = run.scope;
    var result = RESULT[receipt.result] ? receipt.result : 'unknown';
    var message = str(receipt.message) || VERB_TEXT[result] || VERB_TEXT.unknown;
    var label = str(receipt.label) || 'Run ' + run.verb.label;
    if (scope.open === run) closeVerb(scope);
    setError(run.node, '');
    fill(run.result, pill(RESULT[result][0], RESULT[result][1], RESULT[result][2]), el('span', 'verb-what', label), el('p', 'verb-out', message)).hidden = false;
    live.textContent = label + ': ' + RESULT[result][2] + '. ' + message;
    run.button.focus({ preventScroll: true });
    if (result === 'done' && scope.view && op.trail[op.trail.length - 1] === scope.view) loadValues(scope.view); // it may have changed what is shown
  }

  // ---- A picture of the view around a player, an object or a map tile ----

  // What is chosen and shown lives on the view, so the picture stays when the object's page is read again.
  function showLook(view) {
    if (!view.lookSlot) return;
    if (!view.lookable) { fill(view.lookSlot); return; }
    var look = view.look || (view.look = { radius: LOOK_RADII[0], busy: false, shot: null, error: '', go: null, chips: [] });
    var focus = document.activeElement, held = focus && (focus === look.go ? -1 : look.chips.indexOf(focus) + 1);
    var part = section('View around this', 'h-op-look');
    part.className = 'look';
    var bar = part.appendChild(el('div', 'look-bar'));
    var sizes = bar.appendChild(el('div', 'look-sizes'));
    sizes.setAttribute('role', 'group');
    sizes.setAttribute('aria-labelledby', 'op-look-radius');
    sizes.appendChild(el('span', 'look-label', 'Radius')).id = 'op-look-radius';
    look.chips = LOOK_RADII.map(function (radius) {
      var chip = sizes.appendChild(el('button', 'chip', radius));
      chip.type = 'button';
      chip.setAttribute('aria-label', radius + ' tiles');
      chip.setAttribute('aria-pressed', radius === look.radius ? 'true' : 'false');
      if (look.busy) chip.setAttribute('aria-disabled', 'true');
      chip.addEventListener('click', function () {
        if (look.busy || look.radius === radius) return;
        look.radius = radius;
        showLook(view);
      });
      return chip;
    });
    var go = look.go = bar.appendChild(el('button', 'act look-go'));
    go.type = 'button';
    if (look.shot && !look.busy) go.appendChild(glyph('refresh'));
    go.appendChild(el('span', null, look.busy ? 'Taking picture...' : look.shot ? 'Take again' : 'Take picture'));
    if (look.busy) { go.setAttribute('aria-busy', 'true'); go.setAttribute('aria-disabled', 'true'); }
    go.addEventListener('click', function () { takeLook(view); });

    if (look.shot || look.busy) {
      var frame = part.appendChild(el('figure', 'look-frame' + (look.busy ? ' taking' : '')));
      var square = frame.appendChild(el('div', 'look-square'));
      if (look.shot) square.appendChild(look.shot.canvas);
      if (look.busy) square.appendChild(el('p', 'look-wait', 'Taking the picture. This can take a few seconds.'));
      if (look.shot) {
        var caption = frame.appendChild(el('figcaption', 'look-cap'));
        caption.appendChild(el('span', 'look-name', look.shot.name));
        caption.appendChild(el('span', 'look-sub', 'Radius ' + look.shot.radius + ' - Taken ' + clockTime(look.shot.at)));
      }
    }
    if (look.error) part.appendChild(errorLine(look.error));
    fill(view.lookSlot, part);
    var next = held === -1 ? go : held ? look.chips[held - 1] : null;
    if (next) next.focus({ preventScroll: true });
  }

  // One picture at a time: the button waits for the answer, and so does every other object's button.
  function takeLook(view) {
    var look = view.look;
    if (look.busy) return;
    if (op.looking && op.looking.seq === op.seq) {
      look.error = 'Another picture is still being taken. Try again when it is done.';
      showLook(view);
      return;
    }
    var seq = op.seq, radius = look.radius, mark = op.looking = { seq: seq };
    look.busy = true;
    look.error = '';
    showLook(view);
    live.textContent = 'Taking the picture...';
    function done(error) {
      look.busy = false;
      if (op.looking === mark) op.looking = null;
      if (seq !== op.seq) return;
      look.error = error;
      live.textContent = error || 'Picture of ' + look.shot.name + ' shown.';
      if (op.trail.indexOf(view) >= 0) showLook(view);
    }
    // The launcher answers with a job at once and draws in the background; the page asks for the result until it is ready.
    var deadline = Date.now() + LOOK_WAIT_MS;
    function settle(answer) {
      if (answer.gone) { look.busy = false; if (op.looking === mark) op.looking = null; return; }
      if (answer.error) { done(answer.error); return; }
      var data = answer.data;
      if (data.pending === true && JOB.test(str(data.job))) {
        if (Date.now() > deadline) { done('The picture is taking too long. Try again in a moment.'); return; }
        setTimeout(function () {
          if (seq !== op.seq) { done(''); return; }
          opAsk({ action: 'view-result', job: data.job }).then(settle);
        }, LOOK_POLL_MS);
        return;
      }
      var png = str(data.png);
      if (!BASE64.test(png)) { done(NOT_UNDERSTOOD); return; }
      drawPicture(png).then(function (canvas) {
        var name = str(data.name) || view.name, shown = whole(data.radius, LOOK_RADII[0]) ? data.radius : radius;
        canvas.setAttribute('role', 'img');
        canvas.setAttribute('aria-label', 'View around ' + name + ', radius ' + shown);
        look.shot = { canvas: canvas, name: name, radius: shown, at: new Date() };
        done('');
      }, function () { done('This browser could not show the picture.'); });
    }
    opAsk({ action: 'view', region: op.region, target: view.target, radius: radius }).then(settle);
  }

  // The PNG is drawn onto a canvas from its bytes, since the page's security policy loads no picture from a data address.
  function drawPicture(png) {
    return new Promise(function (resolve, reject) {
      var canvas = el('canvas', 'look-pic');
      function paint(image) {
        if (!whole(image.width, 4096) || !whole(image.height, 4096)) throw new Error('size');
        canvas.width = image.width;
        canvas.height = image.height;
        canvas.getContext('2d').drawImage(image, 0, 0);
        resolve(canvas);
      }
      if (typeof window.createImageBitmap === 'function' && typeof window.atob === 'function' && typeof window.Blob === 'function') {
        var raw = window.atob(png), bytes = new Uint8Array(raw.length);
        for (var i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
        window.createImageBitmap(new window.Blob([bytes], { type: 'image/png' })).then(function (bitmap) {
          paint(bitmap);
          if (typeof bitmap.close === 'function') bitmap.close();
        }).then(null, reject);
        return;
      }
      // No data: or blob: pictures under the page's policy, so a browser without createImageBitmap cannot show it.
      reject(new Error('no decoder'));
    });
  }

  function opReload() {
    if (!op.home) return;
    live.textContent = 'Refreshing...';
    if (op.trail.length) reloadView(op.trail[op.trail.length - 1]); else loadRegions();
  }

  tabBoard.addEventListener('click', function () { showTab(false); });
  tabOp.addEventListener('click', function () { showTab(true); });
  window.addEventListener('popstate', function (event) {
    op.leaving = false;
    var depth = event && event.state ? event.state.opDepth : null;
    if (typeof depth === 'number' && depth < op.trail.length) cut(depth);
  });

  // ---- Start ----

  // The certificate download is plain HTTP on the next port up, open only while a pairing code is.
  if (window.location && window.location.hostname) {
    $('pair-cert').textContent = 'http://' + window.location.hostname + ':' + (Number(window.location.port || 443) + 1) + '/ca.cer';
  }
  $('refresh-icon').appendChild(glyph('refresh'));
  toastClose.appendChild(glyph('cross'));
  api('/api/session').then(function (result) {
    if (result.ok && result.data && result.data.paired) { setOperator(result.data.operator === true, result.data.device); showBoard(result.data.device, false); }
    else if (result.ok || result.status === 401) showPair('');
    else showPair(errorText(result, 'The launcher answered with error ' + result.status + '.'));
  }).catch(function () {
    loading.textContent = 'Can\'t reach the launcher. Check that the web panel is still running on the PC, then reload this page.';
  });
})();
