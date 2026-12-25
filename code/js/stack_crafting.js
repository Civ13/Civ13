/* Held-material recipe browsing only. Crafting remains an explicit Topic action.
 * ES5 syntax for Dream Seeker's embedded browser. No external dependencies. */
(function () {
    'use strict';
    var search = document.getElementById('craft-search');
    var category = document.getElementById('craft-category');
    if (!search || !category) return;
    var rows = document.querySelectorAll('.craft-row');
    var count = document.getElementById('craft-count');
    var empty = document.getElementById('craft-empty');
    // Optional so older windows without the tick box keep working.
    var makeable = document.getElementById('craft-makeable');
    var key = 'held-crafting:' + document.body.getAttribute('data-stack');
    var entries = [];
    var i;
    for (i = 0; i < rows.length; i++) {
        entries.push({node: rows[i], text: rows[i].getAttribute('data-search').toLowerCase(),
            category: rows[i].getAttribute('data-category'),
            makeable: rows[i].getAttribute('data-makeable') === '1'});
    }
    // Best effort per-window state across stock refreshes. Never stored on the
    // shared material datum; unavailable storage must not disable the menu.
    try {
        var saved = JSON.parse(window.sessionStorage.getItem(key));
        if (saved && typeof saved.query === 'string') search.value = saved.query.slice(0, 64);
        if (saved && typeof saved.category === 'string') category.value = saved.category;
    } catch (ignore) {}
    function filter() {
        var query = search.value.slice(0, 64).toLowerCase().replace(/^\s+|\s+$/g, '');
        var words = query ? query.split(/\s+/) : [];
        var visible = 0;
        // A search always spans categories, including when entered from a tab.
        if (query) category.value = '';
        for (var n = 0; n < entries.length; n++) {
            var entry = entries[n];
            var matches = (!category.value || entry.category === category.value) &&
                (!makeable || !makeable.checked || entry.makeable);
            for (var w = 0; w < words.length && matches; w++) {
                matches = entry.text.indexOf(words[w]) !== -1;
            }
            entry.node.style.display = matches ? '' : 'none';
            if (matches) visible++;
        }
        count.textContent = ' ' + visible + ' of ' + entries.length + ' recipes';
        empty.style.display = visible ? 'none' : '';
        try {
            window.sessionStorage.setItem(key, JSON.stringify({query: search.value.slice(0, 64), category: category.value}));
        } catch (ignore) {}
    }
    search.oninput = filter;
    search.onkeydown = function (event) {
        event = event || window.event;
        if (event.keyCode === 27) {
            search.value = '';
            filter();
        }
        // Enter must never craft an arbitrary first match.
        if (event.keyCode === 13) {
            if (event.preventDefault) event.preventDefault();
            return false;
        }
    };
    category.onchange = function () {
        search.value = '';
        filter();
    };
    function safeByondHref(url) {
        if (typeof url !== 'string') return '';
        var m = /^(byond:\/\/)?\?([A-Za-z0-9_.,:;=&%\[\]-]*)$/i.exec(url);
        if (!m) return '';
        var parts = m[2].split(';');
        var rebuilt = [];
        for (var j = 0; j < parts.length; j++) {
            var eq = parts[j].indexOf('=');
            if (eq === -1) {
                rebuilt.push(encodeURIComponent(parts[j]).replace(/%5B/gi, '[').replace(/%5D/gi, ']'));
            } else {
                var k = parts[j].slice(0, eq);
                var v = parts[j].slice(eq + 1);
                try { k = decodeURIComponent(k); } catch (e) {}
                try { v = decodeURIComponent(v); } catch (e) {}
                rebuilt.push(
                    encodeURIComponent(k).replace(/%5B/gi, '[').replace(/%5D/gi, ']') + '=' +
                    encodeURIComponent(v).replace(/%5B/gi, '[').replace(/%5D/gi, ']')
                );
            }
        }
        return (m[1] ? 'byond://?' : '?') + rebuilt.join(';');
    }
    if (makeable) {
        // The server remembers the choice per player; this request never crafts.
        makeable.onclick = function () {
            filter();
            var pref = safeByondHref(makeable.getAttribute('data-pref'));
            if (pref) window.location.href = pref + (makeable.checked ? '1' : '0');
        };
    }
    document.getElementById('craft-clear').onclick = function () {
        search.value = '';
        category.value = '';
        filter();
        search.focus();
    };
    var details = document.querySelectorAll('[data-craft-details]');
    for (i = 0; i < details.length; i++) {
        var panel = document.getElementById(details[i].getAttribute('data-craft-details'));
        panel.style.display = 'none';
        details[i].setAttribute('aria-expanded', 'false');
        details[i].onclick = function () {
            var target = document.getElementById(this.getAttribute('data-craft-details'));
            var open = target.style.display === 'none';
            target.style.display = open ? '' : 'none';
            this.setAttribute('aria-expanded', open ? 'true' : 'false');
        };
    }
    var batches = document.querySelectorAll('[data-craft-quantity]');
    for (i = 0; i < batches.length; i++) {
        batches[i].onclick = function () {
            var select = document.getElementById(this.getAttribute('data-craft-quantity'));
            // Values are server-produced links retaining original sublist/index.
            // Changing a quantity alone never submits a craft action.
            var href = select && safeByondHref(select.value);
            if (href) window.location.href = href;
        };
    }
    filter();
}());
