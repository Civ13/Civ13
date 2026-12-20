// Civ13 launcher web panel: pair this device, show the region board, and send actions to the launcher.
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
    refresh: [0, 'M10 6a4 4 0 1 1-1.2-2.85M10.2 1.2v2.3H7.9']
  };
  // Same tone and glyph per state as StatusPaint.For(RegionRun) and For(RegionBuild).
  var RUN = {
    running: ['good', 'dot', 'Running'],
    asleep: ['info', 'moon', 'Asleep'],
    working: ['busy', 'arc', 'Working'],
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
  var sheetError = $('confirm-error'), sheetCancel = $('confirm-cancel'), sheetGo = $('confirm-go');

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
      refreshButton.classList.remove('spin');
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

  refreshButton.addEventListener('click', function () { refresh(true); });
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

    var counts = { running: 0, asleep: 0, stopped: 0, working: 0, unknown: 0 };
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
    if (counts.working || counts.unknown) {
      var extra = el('p', 'extra');
      if (counts.working) extra.appendChild(pill('busy', 'arc', counts.working + ' working'));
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
    sheetTitle.textContent = label;
    sheetQuestion.textContent = question;
    sheetGo.textContent = label;
    sheetGo.className = 'act go' + (data.caution ? ' caution' : '');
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
    var tried = ask.tried, label = ask.label;
    closeAsk();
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
    api('/api/act', { confirmation: mine.token }).then(function (result) {
      mine.sending = false;
      var data = result.data;
      if (result.ok && data && typeof data === 'object' && str(data.id)) {
        mine.tried = false;
        if (ask === mine) closeAsk();
        gotReceipt(data);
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

  function gotReceipt(receipt) {
    var id = str(receipt.id);
    setReceipts([receipt].concat(receipts.filter(function (item) { return str(item.id) !== id; })), true);
    var latest = receipts.find(function (item) { return str(item.id) === id; });
    kept[id] = { receipt: latest, at: Date.now() };
    tell(latest);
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

  // ---- Start ----

  // The certificate download is plain HTTP on the next port up, open only while a pairing code is.
  if (window.location && window.location.hostname) {
    $('pair-cert').textContent = 'http://' + window.location.hostname + ':' + (Number(window.location.port || 443) + 1) + '/ca.cer';
  }
  $('refresh-icon').appendChild(glyph('refresh'));
  toastClose.appendChild(glyph('cross'));
  api('/api/session').then(function (result) {
    if (result.ok && result.data && result.data.paired) showBoard(result.data.device, false);
    else if (result.ok || result.status === 401) showPair('');
    else showPair(errorText(result, 'The launcher answered with error ' + result.status + '.'));
  }).catch(function () {
    loading.textContent = 'Can\'t reach the launcher. Check that the web panel is still running on the PC, then reload this page.';
  });
})();
