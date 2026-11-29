// Headless Chromium test of on-device chat translation (docs/chat-translation.md).
// A fake Translator and LanguageDetector stand in for the browser's built-in
// ones; no server, BYOND or network. Set CHROME_BIN (or CHROMIUM_PATH) and
// CHAT_TEST_TMP. CHAT_SCREENSHOT=<path> saves a picture of translated chat.
'use strict';
const fs = require('fs');
const path = require('path');
const http = require('http');
const chrome = process.env.CHROME_BIN || process.env.CHROMIUM_PATH;
const scratch = process.env.CHAT_TEST_TMP;
if (!chrome || !scratch) throw new Error('Set CHROME_BIN (or CHROMIUM_PATH) and CHAT_TEST_TMP');
fs.mkdirSync(scratch, { recursive: true });
process.env.TMPDIR = scratch; process.env.TEMP = scratch; process.env.TMP = scratch;
const root = path.resolve(__dirname, '../..');
const modulePath = process.env.PLAYWRIGHT_CORE_PATH || path.join(root, 'tgui/node_modules/playwright-core');
const lock = JSON.parse(fs.readFileSync(path.join(root, 'tgui/package-lock.json'), 'utf8'));
const pinned = lock.packages['node_modules/playwright-core'].version;
const installed = JSON.parse(fs.readFileSync(path.join(modulePath, 'package.json'), 'utf8')).version;
if (installed !== pinned) throw new Error('playwright-core does not match the repository lock');
const { chromium } = require(modulePath);
let html = fs.readFileSync(path.join(root, 'interface/chat/chat.html'), 'utf8');
const bridge = "window.location.href = 'byond://?chat_ready=1';";
if (html.split(bridge).length !== 2) throw new Error('Chat ready bridge anchor changed');
html = html.replace(bridge, 'window.__chatTestReady = true;');
const dir = fs.mkdtempSync(path.join(scratch, 'chat-translate-'));
const fixture = path.join(dir, 'fixture.html');
fs.writeFileSync(fixture, html);
const fonts = ['Alegreya-Regular.ttf', 'Alegreya-Bold.ttf', 'Alegreya-Italic.ttf', 'Alegreya-BoldItalic.ttf', 'Alegreya-Black.ttf', 'Wizard.ttf'];
for (const name of fonts) {
  fs.copyFileSync(path.join(root, 'interface/fonts', name), path.join(dir, name));
}
fs.copyFileSync(path.join(root, 'code/js/purify.min.js'), path.join(dir, 'purify.min.js'));

// Fake on-device APIs. Spanish and German are "detected" by keyword; es->en is
// installed, de->en must be downloaded first. Every call is recorded.
const fakeApis = `
  window.__tr = { detected: [], translated: [], created: [], availability: [] };
  const words = { es: ['hola', 'amigo', 'hierro', 'rio'], de: ['eisen', 'fluss', 'danke'] };
  const dict = { 'hola amigo': 'hello friend', 'vendo hierro en el rio': 'selling iron at the river', 'danke fur das eisen': 'thanks for the iron' };
  const ready = { 'es>en': 'available', 'de>en': 'downloadable', 'es>de': 'available', 'en>de': 'available' };
  window.LanguageDetector = {
    availability: async () => 'available',
    create: async () => ({ detect: async text => {
      window.__tr.detected.push(text);
      const lower = text.toLowerCase();
      for (const lang in words) if (words[lang].some(w => lower.includes(w))) return [{ detectedLanguage: lang, confidence: 0.95 }];
      if (/^[a-z ,.!?'"]+$/i.test(text)) return [{ detectedLanguage: 'en', confidence: 0.9 }];
      return [{ detectedLanguage: 'und', confidence: 0.2 }];
    } }),
  };
  window.Translator = {
    availability: async o => { const k = o.sourceLanguage + '>' + o.targetLanguage; window.__tr.availability.push(k); return ready[k] || 'unavailable'; },
    create: async o => {
      const k = o.sourceLanguage + '>' + o.targetLanguage;
      window.__tr.created.push(k);
      if (ready[k] === 'downloadable') { if (!navigator.userActivation || !navigator.userActivation.isActive) throw new Error('needs a click'); ready[k] = 'available'; }
      return { translate: async text => { window.__tr.translated.push(k + ':' + text); const out = dict[text.toLowerCase()]; return out ? out : '[' + o.targetLanguage + '] ' + text; } };
    },
  };
`;

const say = s => encodeURIComponent(s);
const failures = [];
const check = (ok, label) => { if (!ok) failures.push(label); };
const settle = page => page.waitForTimeout(150);

// Chromium does not guarantee localStorage persistence for file: URLs. Use
// one origin with separate browser profiles so storage isolation is real.
const assets = new Set(['fixture.html', 'purify.min.js', ...fonts]);
const fixtureServer = http.createServer((req, res) => {
  const name = req.url.slice(1);
  if (!assets.has(name)) { res.writeHead(404).end(); return; }
  const mime = name.endsWith('.html') ? 'text/html; charset=utf-8' :
    name.endsWith('.js') ? 'application/javascript' : 'font/ttf';
  res.writeHead(200, { 'Content-Type': mime, 'Cache-Control': 'no-store' });
  res.end(fs.readFileSync(path.join(dir, name)));
});

(async function () {
  let context, secondContext;
  const errors = [];
  try {
    await new Promise((resolve, reject) => {
      fixtureServer.once('error', reject);
      fixtureServer.listen(0, '127.0.0.1', resolve);
    });
    const origin = 'http://127.0.0.1:' + fixtureServer.address().port;
    const fixtureUrl = origin + '/fixture.html';
    const localOnly = route => {
      const url = new URL(route.request().url());
      return url.origin === origin || url.protocol === 'data:' ? route.continue() : route.abort();
    };
    context = await chromium.launchPersistentContext(path.join(dir, 'profile'), {
      executablePath: chrome, headless: true, viewport: { width: 560, height: 460 }, timeout: 15000, locale: 'en-US',
      args: ['--disable-background-networking', '--disable-extensions', '--disable-sync', '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1'],
    });
    await context.route('**/*', localOnly);
    const page = context.pages()[0] || await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.addInitScript(fakeApis);
    // A stand-in desktop language list, set through localStorage before a load.
    await page.addInitScript(() => {
      try {
        const fake = localStorage.getItem('__test_langs');
        if (fake) Object.defineProperty(navigator, 'languages', { get: () => JSON.parse(fake) });
      } catch (e) { /* none */ }
    });
    const load = async () => {
      await page.goto(fixtureUrl, { waitUntil: 'load', timeout: 15000 });
      await page.waitForFunction(() => window.__chatTestReady === true, null, { timeout: 15000 });
      // Stand-in for the world, which saves the choice with game preferences.
      await page.evaluate(() => { window.__prefsSent = []; window.chatSendTranslatePrefs = (mode, lang, scope) => { window.__prefsSent.push(mode + ':' + lang); window.__savedTranslation = { mode, lang, scope }; }; });
    };
    const setMode = mode => page.evaluate(m => { const box = document.getElementById('chat-translate-mode'); box.value = m; box.dispatchEvent(new Event('change')); }, mode);
    await load();
    await page.evaluate(() => localStorage.clear());
    await load();
    const translations = () => page.evaluate(() => Array.from(document.querySelectorAll('#messages > .message')).map(m => {
      const t = m.querySelector('.chat-translation');
      return { text: m.textContent, tr: t ? t.textContent : null, setup: !!m.querySelector('.chat-translate-setup') };
    }));

    // Defaults on an English desktop: off, English (Val, 2026-11-22).
    check(await page.evaluate(() => document.getElementById('chat-translate-mode').value) === 'demand', 'an English desktop starts with the Translate button only');
    check(await page.evaluate(() => document.getElementById('chat-translate-lang').value) === 'en', 'default language is English');
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Lucia:</EM> <span class='message chat-tr'>hola amigo</span></span>"));
    await settle(page);
    check((await page.evaluate(() => window.__tr.detected.length)) === 0, 'nothing is translated until it is turned on');

    // With it off, a line that may be in another language offers a Translate
    // button; nothing is sent until it is pressed. English lines offer none.
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Cy:</EM> <span class='message chat-tr'>the storm is coming</span></span>"));
    await settle(page);
    let offers = await page.evaluate(() => Array.from(document.querySelectorAll('#messages > .message')).map(m => !!m.querySelector('.chat-translate-offer button')));
    check(offers[0] === true && offers[1] === false, 'Translate offered on the Spanish line only: ' + JSON.stringify(offers));
    await page.click('.chat-translate-offer button');
    await settle(page);
    let firstLine = await page.evaluate(() => { const m = document.querySelector('#messages > .message'); const t = m.querySelector('.chat-translation'); return { tr: t ? t.textContent : null, offer: !!m.querySelector('.chat-translate-offer') }; });
    check(firstLine.tr === 'Translated from Spanish:hello friend' && !firstLine.offer, 'pressing Translate shows the translation: ' + JSON.stringify(firstLine));
    check((await page.evaluate(() => document.getElementById('chat-translate-mode').value === 'auto')) === false, 'pressing Translate leaves automatic translation off');
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Bo:</EM> <span class='message chat-tr'>zzq vvk pplm</span></span>"));
    await settle(page);
    await page.click('#messages > .message:last-child .chat-translate-offer button');
    await settle(page);
    check((await page.evaluate(() => document.querySelector('#messages > .message:last-child .chat-translate-offer').textContent)).indexOf('No translation') === 0, 'a line with nothing to translate says so');
    await page.evaluate(() => window.clearChat());

    // A desktop in another language starts on, into that language; the
    // first offered language in the list wins, and regions are ignored.
    const firstRun = async langs => {
      await page.evaluate(l => { localStorage.clear(); localStorage.setItem('__test_langs', JSON.stringify(l)); }, langs);
      await load();
      return page.evaluate(() => ({ on: document.getElementById('chat-translate-mode').value === 'auto', lang: document.getElementById('chat-translate-lang').value }));
    };
    let first = await firstRun(['pt-BR', 'en-US']);
    check(first.on && first.lang === 'pt', 'Portuguese desktop starts on, into Portuguese: ' + JSON.stringify(first));
    first = await firstRun(['xx-YY', 'fr']);
    check(first.on && first.lang === 'fr', 'unoffered languages are skipped: ' + JSON.stringify(first));
    first = await firstRun(['en-GB', 'de-DE']);
    check(!first.on && first.lang === 'en', 'English first means off: ' + JSON.stringify(first));
    // A saved choice always wins over the desktop.
    await page.evaluate(() => { localStorage.clear(); localStorage.setItem('__test_langs', JSON.stringify(['de-DE'])); localStorage.setItem('civ13-chat-translate-v2', JSON.stringify({ enabled: false, lang: 'de' })); });
    await load();
    check(!(await page.evaluate(() => document.getElementById('chat-translate-mode').value === 'auto')), 'a saved "off" stays off on a German desktop');
    // An old v1 setting keeps its language; a non-English one turns it on.
    await page.evaluate(() => { localStorage.clear(); localStorage.setItem('civ13-chat-translate-v1', JSON.stringify({ enabled: false, lang: 'de' })); });
    await load();
    check(await page.evaluate(() => document.getElementById('chat-translate-lang').value) === 'de', 'old saved language is kept');
    check(await page.evaluate(() => document.getElementById('chat-translate-mode').value === 'auto'), 'old non-English language starts on');
    await page.evaluate(() => { localStorage.clear(); localStorage.setItem('civ13-chat-translate-v1', JSON.stringify({ enabled: true, lang: 'en' })); });
    await load();
    check(!(await page.evaluate(() => document.getElementById('chat-translate-mode').value === 'auto')), 'old English setting on an English desktop starts off');
    await page.evaluate(() => localStorage.clear());
    await load();
    await setMode('auto');
    check(JSON.parse(await page.evaluate(() => localStorage.getItem('civ13-chat-translate-v2'))).mode === 'auto', 'turning it on is saved');
    check((await page.evaluate(() => window.__prefsSent)).join() === 'auto:en', 'the choice is sent to be saved with game preferences');
    await load();
    check(await page.evaluate(() => document.getElementById('chat-translate-mode').value === 'auto'), 'turned on stays on after reload');

    await page.evaluate(msgs => msgs.forEach(m => window.receiveMessage(m)), [
      say("<span class='ooc'><span class='ooc'>OOC: <EM>Lucia:</EM> <span class='message chat-tr'>hola amigo</span></span></span>"),
      say("<span class='say'><span class='name'>Ada</span> says, \"<span class='chat-tr'>Vendo hierro en el rio</span>\"</span>"),
      say("<span class='say'><span class='name'>Bo</span> says, \"<span class='chat-notr'>hola amigo hierro</span>\"</span>"),
      say("<span class='ooc'>OOC: <EM>Cy:</EM> <span class='message chat-tr'>the storm is coming</span></span>"),
      say("<span class='emote'><b>Lucia</b> <span class='chat-tr'>dice hola a todos</span></span>"),
      say("<span class='notice'>Thibault Sommer makes a trench.</span>"),
      say("<span class='ooc'>OOC: <EM>Cy:</EM> <span class='message chat-tr'>ok</span></span>"),
    ]);
    await settle(page);
    let lines = await translations();
    if (process.env.CHAT_DEBUG) console.log(JSON.stringify(lines, null, 1), JSON.stringify(await page.evaluate(() => window.__tr)));
    check(lines[0].tr === 'Translated from Spanish:hello friend', 'OOC Spanish body translated into English: ' + lines[0].tr);
    check(lines[1].tr === 'Translated from Spanish:selling iron at the river', 'understood Spanish speech translated');
    check(lines[2].tr === null && !lines[2].setup, 'garbled (chat-notr) speech is never translated');
    check(lines[3].tr === null, 'English line is left alone');
    check(lines[4].tr && lines[4].tr.indexOf('Translated from Spanish') === 0, 'typed emote words translated');
    check(lines[5].tr === null && lines[6].tr === null, 'game messages and too-short lines are left alone');
    const sent = await page.evaluate(() => window.__tr.detected);
    check(!sent.some(s => s.indexOf('trench') !== -1 || s === 'ok'), 'unmarked game messages and too-short lines never reach the detector');
    check(sent.indexOf('hola amigo') !== -1 && !sent.some(s => s.indexOf('Lucia:') !== -1), 'only the marked body is sent to the translator, not the name');
    check(!sent.some(s => s.indexOf('hola amigo hierro') !== -1), 'garbled text never reaches the detector');
    check(lines[0].text.indexOf('hola amigo') !== -1, 'original text stays on screen');

    // A pair that needs a download offers a button and never downloads on arrival.
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Hans:</EM> <span class='message chat-tr'>Danke fur das Eisen</span></span>"));
    await page.waitForSelector('.chat-translate-setup button', { timeout: 5000 }).catch(() => {});
    lines = await translations();
    check(lines[7].setup && lines[7].tr === null, 'a downloadable pair shows a download button');
    check((await page.evaluate(() => window.__tr.created)).indexOf('de>en') === -1, 'no download starts without a click');
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Hans:</EM> <span class='message chat-tr'>Eisen am Fluss</span></span>"));
    await settle(page);
    lines = await translations();
    check(!lines[8].setup, 'each pair is offered once');
    if (await page.$('.chat-translate-setup button')) await page.click('.chat-translate-setup button');
    await settle(page);
    lines = await translations();
    check(lines[7].tr === 'Translated from German:thanks for the iron', 'clicking downloads and translates that line: ' + lines[5].tr);

    // History keeps originals only and is never translated on restore.
    await page.evaluate(() => { window.setChatIdentity('alice'); });
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Lucia:</EM> <span class='message chat-tr'>hola amigo</span></span>"));
    await settle(page);
    if (process.env.CHAT_SCREENSHOT) await page.screenshot({ path: process.env.CHAT_SCREENSHOT });
    const stored = await page.evaluate(() => { window.dispatchEvent(new Event('pagehide')); return localStorage.getItem('civ13-chat-history-v1:alice') || ''; });
    check(stored.indexOf('hola amigo') !== -1, 'history saved');
    check(stored.indexOf('chat-translation') === -1 && stored.indexOf('hello friend') === -1, 'translations are not saved in history');
    const before = (await page.evaluate(() => window.__tr.detected.length));
    await load();
    await page.evaluate(() => window.setChatIdentity('alice'));
    await settle(page);
    check((await page.evaluate(() => window.__tr.detected.length)) === 0, 'restored history is not sent for translation (was ' + before + ' before reload)');
    check((await page.evaluate(() => document.querySelectorAll('.chat-translation').length)) === 0, 'restored lines show no translation');

    // Off stops new work and shows no Translate buttons (Val, 2026-11-29);
    // changing language drops queued results.
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Lucia:</EM> <span class='message chat-tr'>hola amigo</span></span>"));
    await setMode('demand');
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Lucia:</EM> <span class='message chat-tr'>hola de nuevo</span></span>"));
    await settle(page);
    check((await page.evaluate(() => document.querySelectorAll('.chat-translate-offer').length)) === 1, 'on demand offers a Translate button: ' + (await page.evaluate(() => document.querySelectorAll('.chat-translate-offer').length)));
    await setMode('off');
    check((await page.evaluate(() => document.querySelectorAll('.chat-translate-offer').length)) === 0, 'turning it off removes Translate buttons on screen');
    const detectedOff = await page.evaluate(() => window.__tr.detected.length);
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Lucia:</EM> <span class='message chat-tr'>hola otra vez</span></span>"));
    await settle(page);
    check((await page.evaluate(() => window.__tr.detected.length)) === detectedOff, 'off means nothing is translated');
    check((await page.evaluate(() => document.querySelectorAll('.chat-translate-offer').length)) === 0, 'off means no Translate buttons');
    check((await page.evaluate(() => document.getElementById('chat-translate-status').textContent)).indexOf('no Translate buttons') !== -1, 'status says it is off');
    await page.evaluate(() => {
      const on = document.getElementById('chat-translate-mode'); on.value = 'auto'; on.dispatchEvent(new Event('change'));
      const sel = document.getElementById('chat-translate-lang'); sel.value = 'de'; sel.dispatchEvent(new Event('change'));
    });
    check(JSON.parse(await page.evaluate(() => localStorage.getItem('civ13-chat-translate-v2'))).lang === 'de', 'language choice saved on this computer');
    await page.evaluate(m => window.receiveMessage(m), say("<span class='ooc'>OOC: <EM>Cy:</EM> <span class='message chat-tr'>the storm is coming</span></span>"));
    await settle(page);
    const last = (await translations()).pop();
    check(last.tr === 'Translated from English:[de] the storm is coming', 'English reader text translated into German when German is chosen: ' + last.tr);

    // Server translation: when the server offers it, the page sends only the
    // marked body with the reader's language and shows the server's answer.
    // An empty answer moves straight on to the next line.
    await page.evaluate(() => {
      window.__sent = [];
      window.chatSendTranslate = (id, lang, text) => {
        window.__sent.push({ id, lang, text });
        setTimeout(() => window.receiveTranslation(id, lang === 'en' && /hola/.test(text) ? 'es' : lang, lang === 'en' && /hola/.test(text) ? 'hi friend (server)' : ''), 20);
      };
      window.setTranslateServer('1');
      const sel = document.getElementById('chat-translate-lang'); sel.value = 'en'; sel.dispatchEvent(new Event('change'));
    });
    check((await page.evaluate(() => document.getElementById('chat-translate-status').textContent)).indexOf('game server translates') !== -1, 'status says the server translates');
    const detectedBefore = await page.evaluate(() => window.__tr.detected.length);
    await page.evaluate(msgs => msgs.forEach(m => window.receiveMessage(m)), [
      say("<span class='ooc'>OOC: <EM>Cy:</EM> <span class='message chat-tr'>the rain is coming</span></span>"),
      say("<span class='ooc'>OOC: <EM>Lucia:</EM> <span class='message chat-tr'>hola mundo</span></span>"),
      say("<span class='say'><span class='name'>Bo</span> says, \"<span class='chat-notr'>hola hierro</span>\"</span>"),
    ]);
    await settle(page);
    await settle(page);
    const sentToServer = await page.evaluate(() => window.__sent);
    check(sentToServer.length === 1 && sentToServer[0].text === 'hola mundo' && sentToServer[0].lang === 'en', 'server gets marked non-English bodies with the language, plain English stays home: ' + JSON.stringify(sentToServer));
    check((await page.evaluate(() => window.__tr.detected.length)) === detectedBefore, 'on-device detector unused in server mode');
    lines = await translations();
    check(lines[lines.length - 2].tr === 'Translated from Spanish:hi friend (server)', 'server translation shown: ' + lines[lines.length - 2].tr);
    check(lines[lines.length - 3].tr === null && lines[lines.length - 1].tr === null, 'empty answers and garbled speech show nothing');
    await page.evaluate(() => window.setTranslateServer('0'));

    // The world's saved choice wins over this computer's copy; with none
    // saved there yet, a choice made here is copied into game preferences.
    await page.evaluate(() => { window.__prefsSent = []; window.setTranslatePrefs('off', 'fr'); });
    check(await page.evaluate(() => document.getElementById('chat-translate-mode').value + ':' + document.getElementById('chat-translate-lang').value) === 'off:fr', 'saved game preferences are applied');
    check(JSON.parse(await page.evaluate(() => localStorage.getItem('civ13-chat-translate-v2'))).mode === 'off', 'and copied to this computer');
    check((await page.evaluate(() => window.__prefsSent.length)) === 0, 'applying the saved choice does not send it back');
    await page.evaluate(() => window.setTranslatePrefs('bogus', 'xx'));
    check(await page.evaluate(() => document.getElementById('chat-translate-mode').value) === 'off', 'an unknown mode is ignored');
    await page.evaluate(() => window.setTranslatePrefs('', ''));
    check((await page.evaluate(() => window.__prefsSent)).join() === 'off:fr', 'empty game preferences get this computer\'s choice');
    await page.evaluate(() => localStorage.clear());
    await load();
    await page.evaluate(() => window.setTranslatePrefs('', ''));
    check((await page.evaluate(() => window.__prefsSent.length)) === 0, 'a desktop default is never saved for the player');
    await setMode('auto');

    // Bursts are bounded.
    await page.evaluate(() => { for (let i = 0; i < 200; i++) window.receiveMessage(encodeURIComponent("<span class='ooc'>OOC: <EM>X:</EM> <span class='message chat-tr'>hola amigo " + i + '</span></span>')); });
    await page.waitForTimeout(600);
    const burst = await page.evaluate(() => window.__tr.detected.length);
    check(burst <= 25, 'a burst of 200 lines is capped (' + burst + ' detected)');

    // A tag identifies the speaker, not their displayed name. Exercise the
    // regular chat insertion path and use the server stub to observe dispatch.
    await page.evaluate(() => {
      localStorage.clear();
      localStorage.setItem('__test_langs', JSON.stringify(['de-DE']));
    });
    await load();
    await page.evaluate(() => {
      window.setChatIdentity('tagtest');
      window.__tagRequests = [];
      window.chatSendTranslate = (id, lang, text) => {
        window.__tagRequests.push({ id, lang, text });
        setTimeout(() => window.receiveTranslation(id, 'es', 'tag-test ' + text), 30);
      };
      window.setTranslateServer('1');
      const on = document.getElementById('chat-translate-mode');
      on.value = 'demand'; on.dispatchEvent(new Event('change'));
      const lang = document.getElementById('chat-translate-lang');
      lang.value = 'system'; lang.dispatchEvent(new Event('change'));
    });
    check((await page.evaluate(() => window.__prefsSent)).includes('demand:system'), 'the account saves System rather than the device language');
    const alice = 'ic_' + 'a'.repeat(32), other = 'ic_' + 'b'.repeat(32);
    const line = (id, text, klass = 'chat-tr') =>
      say("<span class='say'><span class='name'>Same Name</span> says, <span class='" + klass +
        "' data-chat-translate-sender='" + id + "'>" + text + '</span></span>');
    const insert = async (...msgs) => page.evaluate(messages => messages.forEach(m => window.receiveMessage(m)), msgs);
    const requests = () => page.evaluate(() => window.__tagRequests);
    await insert(line(alice, 'hola primera'));
    await page.click('#messages > .message:last-child .chat-translate-sender-choice button');
    await settle(page);
    check((await requests()).length === 0, 'tagging does not translate an existing message');
    const taggedChoice = await page.evaluate(() => window.__savedTranslation);
    check(taggedChoice.mode === 'auto' && taggedChoice.lang === 'system', 'tagging saves automatic mode with symbolic System');
    secondContext = await chromium.launchPersistentContext(path.join(dir, 'second-profile'), {
      executablePath: chrome, headless: true, locale: 'fr-FR',
      args: ['--disable-background-networking', '--disable-extensions', '--disable-sync', '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1'],
    });
    await secondContext.route('**/*', localOnly);
    const second = secondContext.pages()[0] || await secondContext.newPage();
    second.on('pageerror', error => errors.push(error.message));
    await second.goto(fixtureUrl, { waitUntil: 'load' });
    await second.waitForFunction(() => window.__chatTestReady === true);
    check(await second.evaluate(() => !localStorage.getItem('civ13-chat-translate-v2')), 'a second player device has no local translation preferences');
    await second.evaluate(({ choice, messages }) => {
      window.__freshDeviceRequests = [];
      window.chatSendTranslatePrefs = () => {};
      window.setTranslateServer('1');
      window.setTranslatePrefs(choice.mode, choice.lang, choice.scope);
      window.chatSendTranslate = (id, lang, text) => {
        window.__freshDeviceRequests.push({ lang, text });
        window.receiveTranslation(id, lang, '');
      };
      messages.forEach(message => window.receiveMessage(message));
    }, { choice: taggedChoice, messages: [line(other, 'hola de otro'), line(alice, 'hola sin etiquetas en este equipo'),
      say("<span class='chat-tr'>hola sin nombre</span>")] });
    await settle(second);
    check(await second.locator('#chat-translate-scope').inputValue() === 'selected', 'tagged-only scope follows the account to a clean device');
    const beforeEveryone = await second.evaluate(() => window.__freshDeviceRequests.length);
    check(beforeEveryone === 0, 'a clean device does not auto-translate any untagged line');
    check(await second.locator('.chat-translate-offer button').count() === 3, 'one-off translation is still available');
    await second.evaluate(msg => {
      window.setTranslatePrefs('auto', 'system', 'all');
      window.receiveMessage(msg);
    }, line(other, 'hola después de todos'));
    await second.waitForFunction(count => window.__freshDeviceRequests.length > count, beforeEveryone);
    check(await second.evaluate(() => window.__freshDeviceRequests.at(-1).lang) === 'fr', 'an explicit Everyone account choice still works in the second device language');
    await secondContext.close();
    secondContext = null;
    await insert(line(other, 'hola diferente'), line(alice, 'hola elegida'), line(alice, 'hola oculta', 'chat-notr'));
    await settle(page);
    let filtered = await requests();
    check(filtered.length === 1 && filtered[0].lang === 'de' && filtered[0].text === 'hola elegida', 'only the tag reaches the selected system locale: ' + JSON.stringify(filtered));
    check(await page.locator('#messages > .message:last-child .chat-translate-sender-choice').count() === 0, 'unreadable speech has no tag control');
    check(await page.locator('.chat-translation').count() === 1, 'one selected translation is shown');
    check(await page.locator('#messages > .message').nth(1).locator('.chat-translate-offer button').count() === 1, 'untagged lines can still be translated manually');

    await page.evaluate(() => {
      const lang = document.getElementById('chat-translate-lang');
      lang.value = 'en'; lang.dispatchEvent(new Event('change'));
      window.chatSendTranslate = (id, lang, text) => window.__tagRequests.push({ id, lang, text });
    });
    await insert(line(alice, 'hola cancelada'));
    await page.waitForFunction(() => window.__tagRequests.length === 2);
    await page.click('#messages > .message:last-child .chat-translate-sender-choice button');
    await page.evaluate(() => {
      const item = window.__tagRequests[1];
      window.receiveTranslation(item.id, 'es', 'must not surface after untagging');
    });
    await insert(line(alice, 'hola sin etiqueta'));
    await settle(page);
    filtered = await requests();
    check(filtered.length === 2 && filtered[1].lang === 'en', 'English overrides the system and untagging stops requests');
    check(await page.locator('.chat-translation').count() === 1, 'late response from the untagged speaker is discarded');
    await page.click('#messages > .message:last-child .chat-translate-sender-choice button');
    const taggedHistory = await page.evaluate(() => {
      window.dispatchEvent(new Event('pagehide'));
      return localStorage.getItem('civ13-chat-history-v1:tagtest') || '';
    });
    check(taggedHistory.includes('hola elegida') && !taggedHistory.includes('data-chat-translate-sender') &&
      !taggedHistory.includes('chat-translate-sender-choice'), 'history preserves originals and strips tag metadata');
    await load();
    const savedTags = await page.evaluate(() => JSON.parse(localStorage.getItem('civ13-chat-translate-v2')));
    check(savedTags.scope === 'selected' && savedTags.speakers.join() === alice && savedTags.lang === 'en',
      'speaker choices and English target persist across a chat reload');
    // A symbolic saved target follows the second device, while English
    // stays fixed. An account Off cancels any request the old cache began.
    for (const [locale, expected] of [['de-DE', 'de'], ['fr-FR', 'fr']]) {
      await page.evaluate(locale => localStorage.setItem('__test_langs', JSON.stringify([locale])), locale);
      await load();
      await page.evaluate(() => {
        window.__tagRequests = [];
        window.chatSendTranslate = (id, lang, text) => {
          window.__tagRequests.push({ id, lang, text });
          if (window.__tagRequests.length < 3) window.receiveTranslation(id, lang, '');
        };
        window.setTranslateServer('1');
        window.setTranslatePrefs('auto', 'system');
      });
      check(await page.locator('#chat-translate-lang').inputValue() === 'system', 'keeps System selection on ' + locale);
      await insert(line(alice, 'hola sistema ' + locale));
      await page.waitForFunction(() => window.__tagRequests.length === 1);
      check((await requests())[0].lang === expected, 'System resolves on ' + locale);
      await page.evaluate(() => window.setTranslatePrefs('auto', 'en'));
      await insert(line(alice, 'hola inglés ' + locale));
      await page.waitForFunction(() => window.__tagRequests.length === 2);
      check((await requests())[1].lang === 'en', 'explicit English stays fixed on ' + locale);
      await insert(line(alice, 'hola pendiente ' + locale));
      await page.waitForFunction(() => window.__tagRequests.length === 3);
      await page.evaluate(() => {
        window.setTranslatePrefs('off', 'system');
        window.receiveTranslation(window.__tagRequests[2].id, 'es', 'late answer');
      });
      await insert(line(alice, 'hola apagada ' + locale));
      await settle(page);
      check((await requests()).length === 3 && await page.locator('.chat-translation, .chat-translate-offer, .chat-translate-sender-choice').count() === 0,
        'saved Off suppresses both controls and late answers on ' + locale);
    }
    check(errors.length === 0, 'no page errors: ' + errors.join('; '));
  } finally {
    if (secondContext) await secondContext.close();
    if (context) await context.close();
    if (fixtureServer.listening) await new Promise(resolve => fixtureServer.close(resolve));
  }
  if (failures.length) {
    console.error('FAIL\n- ' + failures.join('\n- '));
    process.exit(1);
  }
  console.log('chat translation: all checks passed');
})().catch(e => { console.error(e); process.exit(1); });
