// Civ13 launcher web panel, phase 1: pair this device, then show the read-only region board.
// Strict CSP: no inline script or style, and server text only ever goes in through textContent.
(function () {
  'use strict';

  var REFRESH_MS = 30000;
  var TIMEOUT_MS = 15000;
  var STALE_MS = 90000;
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

  var paired = false, busy = false, timer = null;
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
    deviceLine.textContent = name ? 'Paired as ' + name + '. Read-only view.' : 'Read-only view.';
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
    if (!paired || busy) return;
    busy = true;
    lastTry = Date.now();
    clearTimeout(timer);
    refreshButton.classList.add('spin');
    refreshButton.setAttribute('aria-busy', 'true');
    if (manual) live.textContent = 'Refreshing...';
    api('/api/status').then(function (result) {
      if (result.status === 401) { showPair('This device is not paired any more. Pair it again.'); return; }
      if (!result.ok || !result.data || typeof result.data !== 'object') {
        failed(errorText(result, 'The launcher answered with error ' + result.status + '.'), manual);
        return;
      }
      setOffline('');
      shownAt = new Date();
      if (result.text !== shownText) { shownText = result.text; render(result.data); }
      showChecked(result.data);
      if (manual) live.textContent = 'Board updated. ' + checked.textContent + '.';
    }).catch(function () {
      failed(navigator.onLine === false ? 'This device is offline.' : 'Can\'t reach the launcher.', manual);
    }).finally(function () {
      busy = false;
      refreshButton.classList.remove('spin');
      refreshButton.removeAttribute('aria-busy');
      schedule();
    });
  }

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
    if (Date.now() - lastTry > 5000) refresh(false); else schedule();
  });
  window.addEventListener('online', function () { refresh(false); });

  // ---- Board rendering ----

  function problemBlock(problem, where, href) {
    var needs = problem.severity === 'needs-you';
    var block = el('li', 'prob ' + (needs ? 'bad' : 'busy'));
    block.appendChild(glyph(needs ? 'alert' : 'arc'));
    var body = el('div', 'prob-body');
    if (where) {
      var link = el(href ? 'a' : 'span', 'prob-where', where);
      if (href) link.href = href;
      body.appendChild(link);
    }
    var text = el('p');
    text.appendChild(el('span', 'prob-kind', needs ? 'Needs you: ' : 'Waiting: '));
    text.appendChild(document.createTextNode(str(problem.text) || 'Problem'));
    body.appendChild(text);
    var step = str(problem.nextStep);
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
    if (saved) fact(facts, 'Last save', function (cell) {
      cell.appendChild(timeNode(saved, dayTime(saved)));
      cell.appendChild(el('span', 'sub', ago(saved)));
    });
    if (str(region.clock)) fact(facts, 'Clock', str(region.clock));
    node.appendChild(facts);

    if (str(region.notes)) node.appendChild(el('p', 'notes', str(region.notes)));
    return node;
  }

  function tile(count, tone, mark, label, alarm) {
    var node = el('li', 'tile' + (alarm && count ? ' alarm' : ''));
    node.appendChild(el('span', 'tile-n', count));
    var text = el('span', 'tile-l ' + (alarm && !count ? 'idle' : tone));
    text.appendChild(glyph(mark));
    text.appendChild(el('span', null, label));
    node.appendChild(text);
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
    var regions = list(data.regions).filter(function (region) { return region && typeof region === 'object'; });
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
  }

  // ---- Start ----

  $('refresh-icon').appendChild(glyph('refresh'));
  api('/api/session').then(function (result) {
    if (result.ok && result.data && result.data.paired) showBoard(result.data.device, false);
    else if (result.ok || result.status === 401) showPair('');
    else showPair(errorText(result, 'The launcher answered with error ' + result.status + '.'));
  }).catch(function () {
    loading.textContent = 'Can\'t reach the launcher. Check that the web panel is still running on the PC, then reload this page.';
  });
})();
